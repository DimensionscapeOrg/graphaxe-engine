package;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.BatchShaderVariant;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;

/** Actual ordered batch evidence, cold programs and atomic publication. No GPU timing. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gxe.assets._internal.ResidencyCoordinator)
class PublicationShaderGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		if(runtime.isRenderScopeActive())throw "Publication shader oracle requires a safe boundary";
		var checks=0,errors:Array<String>=[],cases:Array<Dynamic>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<16)errors.push(label);}
		var gl:gx._internal.lime.rendering.GLRenderContext=cast runtime.context;
		for(kind in ["array","tree","migration"]) {
			gl.invalidate();gl.getMaxBatchTextureSlots();
			var savedSlots=gl.maxBatchTextureSlots,savedArrays=gl.textureArraysSupported;
			// A six-slot terminal bucket leaves the forecast four-slot program
			// cold; a four-slot baseline would already cover three samplers.
			gl.maxBatchTextureSlots=6;gl.textureArraysSupported=kind!="tree";
			var options=new AssetResidencyOptions();options.promotionMode=Immediate;
			options.minimumAgeSeconds=0;options.minimumUsedFrames=1;options.minimumBenefitFrames=1;
			options.migrationEnabled=false;options.minimumMigrationAgeSeconds=0;options.migrationIntervalSeconds=.01;
			var manager=new ResidencyCoordinator(options),painter=new Painter(),root=new Sprite();painter.textureUsageObserver=manager;
			var sources:Array<Texture>=[],families:Array<TextureArrayFamily>=[],target=runtime.createRenderTexture(96,64,true,false,1);
			var reference:gx.display.BitmapData=null;
			function advance(now:Float):Void manager.advance(now,kind!="tree",gl.getMaxTextureSize(),gl,gl,gl);
			function draw():Int return painter.renderToTarget(root,gl,target.renderTarget,96,64,new Matrix(),1,0x102030,1,true).drawCalls;
			try {
				var selected=kind=="migration" ? 10 : 6,count=selected+2;
				for(i in 0...count) {
					var texture=Texture.fromColor(8,8,(i*352971+0x123456)&0xFFFFFF);sources.push(texture);
					if(kind!="tree") {var family=new TextureArrayFamily("publication-"+kind+"-"+i);family.addTexture(texture);families.push(family);texture.data.allowFamilyPlacement=true;}
					texture.data.automaticBatching=i<selected;
					var image=new Image(texture);image.x=i%4*20+2;image.y=Std.int(i/4)*24+2;root.addChild(image);
				}
				advance(0);
				if(kind=="migration") {
					options.requireBatchBenefitEvidence=false;options.shaderWarmupEnabled=false;
					for(pair in 0...5) {
						for(i in pair*2...pair*2+2)manager.observeTexture(sources[i]);advance(.1+pair*.1);
					}
					check(manager.stats.families==5,"Migration begins with five live generations");
					options.requireBatchBenefitEvidence=true;options.shaderWarmupEnabled=true;options.migrationEnabled=true;
				}
				var before=draw();reference=gl.captureRenderTarget(target.renderTarget);
				var variant=new BatchShaderVariant(kind=="tree" ? MULTI_SAMPLER : MULTI_ARRAY_SAMPLER,3);
				check(before==2 && !gl.isBatchShaderReady(variant),kind+": real baseline leaves the predicted three-sampler program cold");
				var old=sources[0].data.placement,programs=gl.shaderProgramCompilations,uploads=gl.getTextureUploadCount();
				// Deliberately deny speculative compilation; this is not a production budget.
				manager.shaderWarmup.record(1000);advance(1);
				check(manager.stats.shaderPublicationDeferrals>0 && gl.shaderProgramCompilations==programs,kind+": cold publication waits without a synchronous compile");
				check(gl.getTextureUploadCount()==uploads && sources[0].data.placement==old && (old==null || old.valid),kind+": waiting preserves source backing without new texture uploads");
				check(draw()==before && gl.shaderProgramCompilations==programs,kind+": original path remains drawable without the new program");
				manager.shaderWarmup.advance(null,1,gx.utils.TimeTools.nowSeconds()+2,options,true);
				check(gl.isBatchShaderReady(variant) && gl.shaderProgramCompilations==programs+1,kind+": safe shader lane compiles the exact forecast variant");
				advance(1.1);programs=gl.shaderProgramCompilations;
				var after=draw();check(after==1 && gl.shaderProgramCompilations==programs,kind+": first promoted draw reuses the prepared program");
				check(sources[0].data.placement!=old && sources[0].data.placement.valid && (old==null || !old.valid),kind+": replacement publishes atomically and retires old placement");
				var actual=gl.captureRenderTarget(target.renderTarget);
				for(y in 0...64)for(x in 0...96)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),kind+": promoted pixels match original rendering");
				actual.dispose();check(lime.graphics.opengl.GL.getError()==lime.graphics.opengl.GL.NO_ERROR,kind+": no GL error");
				cases.push({kind:kind,before:before,after:after,shaderDeferrals:manager.stats.shaderPublicationDeferrals});
			} catch(error:Dynamic)errors.push(kind+": "+Std.string(error));
			manager.close();root.dispose();for(source in sources)source.dispose();for(f in families)f.dispose();
			if(reference!=null)reference.dispose();target.dispose();gl.maxBatchTextureSlots=savedSlots;gl.textureArraysSupported=savedArrays;
			runtime.invalidateRenderStateCache();
		}
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
}
