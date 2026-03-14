package;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.ITextureBatchCapabilityObserver;
import gx.rendering.ITextureUsageObserver;
import gx.rendering.Painter;
import gx.rendering.RenderContext;
import gx.rendering.SDFMaterial;
import gx.rendering.TextureBatchCapabilities;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureArrayFamily;
import gx.textures.TexturePlacement;
import gx.utils.TimeTools;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCostModel;

/** Cost estimates compared to real ordered GL submissions and pixels. The test
 * temporarily restricts capabilities, never changes the normal application profile. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
class CapabilityCostGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		var checks=0,errors:Array<String>=[],cases:Array<Dynamic>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<15)errors.push(label);}
		var gl:gx._internal.lime.rendering.GLRenderContext=cast runtime.context;
		var originalSlots=gl.maxBatchTextureSlots,originalArrays=gl.textureArraysSupported;
		for(arrays in [false,true]) for(mode in ["base",SDFMaterial.MODE_BASIC,SDFMaterial.MODE_SHADOW])
		for(representation in ["tree","array"]) for(count in [8,12]) {
			gl.maxBatchTextureSlots=4;gl.textureArraysSupported=arrays;
			var painter=new Painter(),root=new Sprite(),target=runtime.createRenderTexture(64,64,true,false,1);
			var textures:Array<Texture>=[],families:Array<TextureArrayFamily>=[],backings:Array<Texture>=[],placements:Array<TexturePlacement>=[];
			var options=new AssetResidencyOptions(),model=new ResidencyCostModel(options),observer=new CostOracleObserver(model);
			painter.textureUsageObserver=observer;
			var shared=new TextureArrayFamily("fallback-shared"),replacement=new TextureArrayFamily("prediction-replacement");
			for(i in 0...12) {
				var texture=Texture.fromColor(8,8,(i*352971+0x123456)&0xFFFFFF);textures.push(texture);
				if(arrays) {var f=new TextureArrayFamily("prediction-"+i);f.addTexture(texture);families.push(f);}
				else shared.addTexture(texture);
				texture.data.allowFamilyPlacement=true;
				var image=new Image(texture);image.x=i%4*14+.25;image.y=Std.int(i/4)*18+.5;
				if(mode!="base") {
					var sdf=new SDFMaterial();sdf.texture=texture;
					if(mode==SDFMaterial.MODE_SHADOW)sdf.setupDropShadow(.2,2,-2,0x2266EE,.7);
					image.material=sdf;
				}
				root.addChild(image);
			}
			var reference:gx.display.BitmapData=null;
			function draw():Int {
				var calls=painter.renderToTarget(root,gl,target.renderTarget,64,64,new Matrix(),1,0x102030,1,true).drawCalls;
				check(lime.graphics.opengl.GL.getError()==lime.graphics.opengl.GL.NO_ERROR,"Capability prediction GL error");
				return calls;
			}
			function medianCpu():Float {
				var samples:Array<Float>=[];
				for(i in 0...7) {var start=TimeTools.nowSeconds();draw();samples.push((TimeTools.nowSeconds()-start)*1000);}
				samples.sort(function(a,b)return a<b ? -1 : a>b ? 1 : 0);return samples[3];
			}
			try {
				model.beginFrame(1,0);draw();model.beginFrame(2,.1);
				var before=draw(),beforeMs=medianCpu();
				reference=gl.captureRenderTarget(target.renderTarget);
				var selected=[for(i in 0...count)textures[i].data];
				var estimate=model.evaluate(selected,representation=="array" ? count*256 : 16384,representation=="array" ? count*256 : 16384+count*256,representation=="array");
				if(representation=="array" && !arrays) {
					check(!estimate.accepted && estimate.savedDraws==0,"Disabled array candidate has no predicted payoff or allocation");
				} else if(representation=="array") {
					for(i in 0...count) {
						var backing=Texture.fromPixels(8,8,textures[i].data.pixels,new TextureOptions(1,false,true));
						backings.push(backing);replacement.addTexture(backing);
						var placement=new TexturePlacement(textures[i].data,backing,new Rectangle(0,0,8,8));
						placements.push(placement);textures[i].data.setPlacement(placement);
					}
				} else {
					var pixels=haxe.io.Bytes.alloc(64*64*4);
					for(i in 0...count) for(y in 0...10) for(x in 0...10) for(c in 0...4) {
						var sx=Std.int(Math.max(0,Math.min(7,x-1))),sy=Std.int(Math.max(0,Math.min(7,y-1)));
						pixels.set(((Std.int(i/4)*12+y)*64+i%4*12+x)*4+c,textures[i].data.pixels.get((sy*8+sx)*4+c));
					}
					var backing=Texture.fromPixels(64,64,pixels,new TextureOptions(1,false,true));backings.push(backing);
					for(i in 0...count) {
						var placement=new TexturePlacement(textures[i].data,backing,new Rectangle(i%4*12+1,Std.int(i/4)*12+1,8,8));
						placements.push(placement);textures[i].data.setPlacement(placement);
					}
				}
				var start=TimeTools.nowSeconds(),after=draw(),firstAfterMs=(TimeTools.nowSeconds()-start)*1000,afterMs=medianCpu();
				check(before-after==estimate.savedDraws,"Estimated saving equals actual submissions: "+arrays+" "+mode+" "+representation+" "+count+" "+before+"->"+after+" expected "+estimate.savedDraws);
				var actual=gl.captureRenderTarget(target.renderTarget);
				for(y in 0...64)for(x in 0...64)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),"Capability replacement pixels");
				actual.dispose();
				cases.push({arrays:arrays,mode:mode,representation:representation,selected:count,before:before,after:after,predicted:estimate.savedDraws,
					beforeMedianCpuMs:beforeMs,afterMedianCpuMs:afterMs,firstAfterCpuMs:firstAfterMs});
			} catch(error:Dynamic)errors.push(Std.string(error));
			for(p in placements)p.retire();root.dispose();for(t in textures)t.dispose();for(t in backings)t.dispose();
			for(f in families)f.dispose();shared.dispose();replacement.dispose();model.clear();
			if(reference!=null)reference.dispose();target.dispose();runtime.invalidateRenderStateCache();
			gl.maxBatchTextureSlots=originalSlots;gl.textureArraysSupported=originalArrays;
		}
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
}
private class CostOracleObserver implements ITextureUsageObserver implements ITextureBatchCapabilityObserver {
	var model:ResidencyCostModel;
	public function new(model:ResidencyCostModel)this.model=model;
	public function beforeRender(context:RenderContext):Void {}
	public function observeTexture(texture:Texture):Void {}
	public function replayRetainedFrame():Void {}
	public function getTextureEvidenceLimit():Int return 128;
	public function textureCapacityReached(textures:Array<Texture>,capacity:Int,breaks:Int):Void
		model.observe("legacy",[for(t in textures)t.data],capacity,breaks);
	public function textureCapacityReachedWithCapabilities(textures:Array<Texture>,capacity:Int,breaks:Int,profile:TextureBatchCapabilities):Void
		model.observe("ordered",[for(t in textures)t.data],capacity,breaks,profile);
}
