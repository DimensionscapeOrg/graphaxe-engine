package;

import gx.display.BitmapData;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.Material;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureOptions;
import gx.textures.TexturePlacement;
import gx.textures.TextureSmoothing;
import gxe.display3d.Image3D;
import gxe.display3d.Mesh3D;
import gxe.display3d.View3D;
import gxe.display3d.light.DirectionalLight;
import gxe.rendering.Basic3DRenderer;
import gxe.rendering.RenderStats3D;
import lime.graphics.opengl.GL;

/** Actual indexed draws and pixels, not modeled draw savings or FPS promises. */
@:access(gx.runtime.GraphaxeRuntime)
class ModelInstancing3DGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		if(runtime.isRenderScopeActive())throw "Model oracle requires a safe render boundary";
		var checks=0,errors:Array<String>=[],cases:Array<Dynamic>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<20)errors.push(label);}
		var previous=runtime.painter.textureUsageObserver;runtime.painter.textureUsageObserver=null;
		var renderer=new CountedModelRenderer(),root=new Sprite(),view=new View3D(96,96,renderer);
		var target=runtime.createRenderTexture(96,96,true,false,1),sources:Array<Texture>=[],backings:Array<Texture>=[],placements:Array<TexturePlacement>=[];
		var family:TextureArrayFamily=null,meshes:Array<Mesh3D>=[],template:Image3D=null;
		var manager:ManualModelCoordinator=null;
		root.addChild(view);root.addChild(new gx.display.Quad(6,6,0x55BB88));runtime.stage.addChild(root);
		function draw():BitmapData {
			view.invalidate();runtime.renderToTexture(target,root,new Matrix(),1,true,0x152030,1);
			check(GL.getError()==GL.NO_ERROR,"Instanced draw GL error");return runtime.context.captureRenderTarget(target.renderTarget);
		}
		function compare(label:String,draws:Int,upload:Float=-1):Void {
			var actual=draw(),stats=renderer.counters;
			check(stats.draws==draws,label+" actual draw count "+stats.draws+" expected "+draws);
			check(stats.meshes==4 && stats.triangles==8,label+" instance and triangle accounting");
			if(upload>=0)check(stats.uploadBytes==upload,label+" cached geometry / instance upload "+stats.uploadBytes);
			cases.push({label:label,draws:stats.draws,meshes:stats.meshes,triangles:stats.triangles,uploadBytes:stats.uploadBytes});
			renderer.modelBatchingEnabled=false;
			var flags=[for(source in sources)source.data.automaticBatching];
			for(source in sources)source.data.automaticBatching=false;
			var expected=draw();
			for(i in 0...sources.length)sources[i].data.automaticBatching=flags[i];renderer.modelBatchingEnabled=true;
			for(y in 0...96)for(x in 0...96) {
				var a=actual.getPixel32(x,y),b=expected.getPixel32(x,y),equal=true;
				for(shift in [0,8,16,24])if(Math.abs(((a>>>shift)&255)-((b>>>shift)&255))>1)equal=false;
				check(equal,label+" original-source unbatched pixel");
			}
			check(actual.getPixel32(2,2)==0xFF55BB88,label+" surrounding 2D state/divisor restoration");
			check(actual.getPixel32(33,33)!=0xFF152030,label+" geometry contributes pixels");actual.dispose();expected.dispose();
		}
		try {
			var transport=runtime.getGLInstancingContext();
			check(transport!=null && transport.supportsIndexedInstancing(),"Native indexed instancing supported");
			for(i in 0...4) {
				var pixels=haxe.io.Bytes.alloc(8*8*4),packed=haxe.io.Bytes.alloc(16*16*4);
				for(y in 0...16)for(x in 0...16) {var at=(y*16+x)*4;packed.set(at,255);packed.set(at+2,255);packed.set(at+3,255);}
				for(y in 0...8)for(x in 0...8) {
					var at=(y*8+x)*4;pixels.set(at,40+x*20);pixels.set(at+1,30+y*22);pixels.set(at+2,30+i*50);pixels.set(at+3,255);
					packed.blit(((y+3)*16+x+4)*4,pixels,at,4);
				}
				sources.push(Texture.fromPixels(8,8,pixels,new TextureOptions(1,false,false)));
				backings.push(Texture.fromPixels(16,16,packed,new TextureOptions(1,false,false)));
			}
			template=new Image3D(sources[0],32,32);
			for(i in 0...4) {
				var material=new Material();material.texture=sources[0];
				var mesh=new Mesh3D(template.vertexData,template.indexData,material);mesh.x=i%2==0 ? -18 : 18;mesh.y=i<2 ? -18 : 18;
				mesh.z=100+i;meshes.push(mesh);view.add3DChild(mesh);
			}
			var warm=draw();warm.dispose();compare("Shared original geometry and texture",1,4*144);
			@:privateAccess renderer.canInstance=false;compare("Unavailable instancing transport fallback",4,0);@:privateAccess renderer.canInstance=true;
			for(i in 0...4)meshes[i].texture=sources[i];compare("Distinct original texture boundary",4,0);
			for(barrier in ["disabled","unsupported","transparent","repeat","lighting","opt-out"]) {
				var options=new gxe.assets.AssetResidencyOptions();options.minimumAgeSeconds=0;options.minimumUsedFrames=1;
				options.maintenanceMilliseconds=100;options.promotionMode=Immediate;
				manager=new ManualModelCoordinator(options);runtime.painter.textureUsageObserver=manager;
				if(barrier=="disabled")renderer.modelBatchingEnabled=false;
				if(barrier=="unsupported")@:privateAccess renderer.canInstance=false;
				for(i in 0...4) {
					if(barrier=="transparent")meshes[i].alpha=.6;
					if(barrier=="repeat")meshes[i].textureRepeat=true;
					if(barrier=="lighting")meshes[i].receivesLight=i%2==0;
					if(barrier=="opt-out")sources[i].data.automaticBatching=false;
				}
				for(frame in 0...6) {
					manager.advance(frame*.1,true,4096,cast runtime.context,cast runtime.context,cast runtime.context);
					var image=draw();image.dispose();
				}
				check(manager.stats.promoted==0 && renderer.counters.draws==4,"No promotion across "+barrier+" barrier");
				cases.push({label:"Model evidence "+barrier+" barrier",draws:renderer.counters.draws,promoted:manager.stats.promoted});
				runtime.painter.textureUsageObserver=null;manager.finish();manager=null;
				renderer.modelBatchingEnabled=true;@:privateAccess renderer.canInstance=true;
				for(i in 0...4){meshes[i].alpha=1;meshes[i].textureRepeat=false;meshes[i].receivesLight=true;sources[i].data.automaticBatching=true;}
			}
			// Real renderer observations drive the normal evidence gate and publication.
			// Use actual native preparation, without manufacturing 2D sampler pressure.
			for(arrays in [false,true]) {
				var options=new gxe.assets.AssetResidencyOptions();
				options.minimumAgeSeconds=0;options.minimumUsedFrames=1;options.maintenanceMilliseconds=100;
				options.promotionMode=Immediate;
				manager=new ManualModelCoordinator(options);runtime.painter.textureUsageObserver=manager;
				renderer.textureArraysEnabled=arrays;
				var before=draw(),beforeDraws=renderer.counters.draws;
				for(frame in 0...12) {
					manager.advance(frame*.1,arrays,4096,cast runtime.context,cast runtime.context,cast runtime.context);
					var warm=draw();warm.dispose();
				}
				var after=draw(),afterDraws=renderer.counters.draws;
				check(options.requireBatchBenefitEvidence && manager.stats.promoted==4,"Model-only evidence promotes four sources");
				check(beforeDraws==4 && afterDraws==1,"Automatic "+(arrays ? "array" : "tree")+" promotion changes actual model calls 4->1");
				check(manager.stats.lastEstimatedSavedDraws==beforeDraws-afterDraws,"Model promotion prediction equals actual saving");
				check(manager.stats.texturePressureEvents==0,"Model promotion requires no fictitious 2D pressure");
				for(y in 0...96)for(x in 0...96) {
					var a=before.getPixel32(x,y),b=after.getPixel32(x,y),equal=true;
					for(shift in [0,8,16,24])if(Math.abs(((a>>>shift)&255)-((b>>>shift)&255))>1)equal=false;
					check(equal,"Automatically promoted model preserves original pixels");
				}
				cases.push({label:"Automatic model "+(arrays ? "array" : "tree")+" promotion",before:beforeDraws,draws:afterDraws,predicted:manager.stats.lastEstimatedSavedDraws});
				before.dispose();after.dispose();runtime.painter.textureUsageObserver=null;manager.finish();manager=null;
			}
			renderer.textureArraysEnabled=true;
			family=new TextureArrayFamily("instanced-model-oracle");
			for(i in 0...4) {
				family.addTexture(backings[i]);var placement=new TexturePlacement(sources[i].data,backings[i],new Rectangle(4,3,8,8));
				sources[i].data.setPlacement(placement);placements.push(placement);
			}
			compare("Distinct packed layers and regions",1,4*144);
			renderer.textureArraysEnabled=false;compare("Array opt-out preserves originals",4,0);renderer.textureArraysEnabled=true;
			meshes[0].textureSmoothing=TextureSmoothing.NONE;compare("Sampler boundary",2);meshes[0].textureSmoothing=TextureSmoothing.BILINEAR;
			meshes[0].receivesLight=false;compare("Lighting-material boundary",2);meshes[0].receivesLight=true;
			view.stage3D.ambientLightIntensity=.4;var light=new DirectionalLight(0xABCDEF,.6);view.add3DChild(light);
			meshes[1].rotation.z=.1;meshes[2].scale.x=.85;compare("Per-instance transform and directional light",1,4*144);
			for(mesh in meshes)mesh.alpha=.6;compare("Transparent order remains separate",4,0);for(mesh in meshes)mesh.alpha=1;
			for(mesh in meshes)mesh.texture=null;compare("Untextured instances after array draws",1,4*144);
			for(i in 0...4)meshes[i].texture=sources[i];
			meshes[0].vertexData.setColor(0,0x99AABB);meshes[0].setVertexDataChanged();compare("Shared geometry revision refresh",1,4*144+4*12*4);
			compare("Warm revised geometry has only instance upload",1,4*144);
			sources[0].data.automaticBatching=false;compare("Immediate source opt-out boundary",2);sources[0].data.automaticBatching=true;
			for(p in placements)p.retire();compare("Retired placement originals",4,0);
			for(mesh in meshes)mesh.texture=sources[0];
			for(i in 0...256) {
				var material=new Material();material.texture=sources[0];var extra=new Mesh3D(template.vertexData,template.indexData,material);
				extra.z=110+i;view.add3DChild(extra);
			}
			var capacity=draw();capacity.dispose();
			check(renderer.counters.draws==2 && renderer.counters.meshes==260 && renderer.counters.triangles==520,"Bounded 256-instance runs split 260 meshes into two draws");
			check(renderer.counters.uploadBytes==260*144,"Bounded runs upload only per-instance records");
			// Restore four meshes, then exercise instanced 2D page transport as well.
			while(view.stage3D.numChildren>5)view.stage3D.removeChildAt(view.stage3D.numChildren-1).dispose();
			var pagePixels=haxe.io.Bytes.alloc(32*16*4);
			for(i in 0...4)for(y in 0...8)pagePixels.blit(((y+3)*32+i*8)*4,sources[i].data.pixels,y*8*4,8*4);
			var page=Texture.fromPixels(32,16,pagePixels,new TextureOptions(1,false,false));backings.push(page);
			for(i in 0...4) {
				meshes[i].texture=sources[i];var placement=new TexturePlacement(sources[i].data,page,new Rectangle(i*8,3,8,8));
				sources[i].data.setPlacement(placement);placements.push(placement);
			}
			compare("Packed 2D regions share one indexed draw",1,4*144);
		} catch(error:Dynamic)errors.push(Std.string(error));
		runtime.painter.textureUsageObserver=previous;if(manager!=null)manager.finish();root.removeFromParent(true);renderer.dispose();if(template!=null)template.dispose();
		for(p in placements)p.retire();if(family!=null)family.dispose();for(texture in backings)texture.dispose();for(texture in sources)texture.dispose();
		target.dispose();runtime.invalidateRenderStateCache();return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
}

/** The oracle advances maintenance explicitly; nested capture boundaries aren't frames. */
@:access(gxe.assets._internal.ResidencyCoordinator)
private class ManualModelCoordinator extends gxe.assets._internal.ResidencyCoordinator {
	public function new(options:gxe.assets.AssetResidencyOptions)super(options);
	override public function beforeRender(context:gx.rendering.RenderContext):Void {}
	public function finish():Void close();
}

/** Test-only collector: explicit capture work must not contaminate live-frame stats. */
@:access(gxe.rendering.Basic3DRenderer)
private class CountedModelRenderer extends Basic3DRenderer {
	public var counters=new RenderStats3D();
	var sequence:Int=0;
	public function new()super();
	override public function render(view:View3D,context:gx.gpu.GPUContext):Void {
		counters.beginFrame(++sequence);activeStats=counters;
		try renderScene(view,context) catch(error:Dynamic){activeStats=null;throw error;}
		activeStats=null;
	}
}
