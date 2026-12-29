package;

import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Material;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gxe.display3d.Image3D;
import gxe.display3d.Mesh3D;
import gxe.display3d.View3D;
import gxe.rendering.Basic3DRenderer;
import gxe.rendering.ModelShaderVariant;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import lime.graphics.opengl.GL;

/** Native mixed 2D + CPU/GPU/instanced 3D dependencies, pixels and atomic publication. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gxe.assets._internal.ResidencyCoordinator)
class ModelPublicationShaderGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		if(runtime.isRenderScopeActive())throw "Model publication oracle requires a safe boundary";
		var checks=0,errors:Array<String>=[],cases:Array<Dynamic>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<18)errors.push(label);}
		var gl:gx._internal.lime.rendering.GLRenderContext=cast runtime.context;
		for(kind in ["array","tree","migration","cancel","recovery"]) {
			var savedSlots=gl.getMaxBatchTextureSlots();gl.maxBatchTextureSlots=2;
			var options=new AssetResidencyOptions();options.promotionMode=Immediate;options.minimumBenefitFrames=1;
			options.minimumAgeSeconds=0;options.minimumUsedFrames=1;options.maintenanceMilliseconds=100;
			options.frameHeadroomBudget=false;options.migrationEnabled=false;options.minimumMigrationAgeSeconds=0;
			options.migrationIntervalSeconds=.01;options.minimumTreeOccupancy=.01;
			var owner=new ModelPublicationCoordinator(runtime,options),previous=runtime.painter.textureUsageObserver;
			runtime.painter.textureUsageObserver=owner;
			var renderer=new Basic3DRenderer(),root=new Sprite(),view=new View3D(128,128,renderer);
			var target=runtime.createRenderTexture(160,160,true,false,1),sources:Array<Texture>=[];
			var template:Image3D=null,solo:Image3D=null,reference:gx.display.BitmapData=null;
			root.addChild(view);runtime.stage.addChild(root);
			function draw():Void {view.invalidate();runtime.renderToTexture(target,root,new Matrix(),1,true,0x152030,1);}
			function advance(now:Float,arrays:Bool=true):Void owner.advance(now,arrays,gl.getMaxTextureSize(),gl,gl,gl);
			try {
				check(runtime.getGLInstancingContext().supportsIndexedInstancing(),"Indexed instancing available");
				var count=kind=="migration" ? 6 : 4;
				for(i in 0...count)sources.push(Texture.fromColor(8,8,(i*352971+0x234567)&0xFFFFFF));
				template=new Image3D(sources[0],24,24);solo=new Image3D(sources[0],18,18);
				for(i in 0...count) {
					var material=new Material();material.texture=sources[i];var mesh=new Mesh3D(template.vertexData,template.indexData,material);
					mesh.x=i%3*25-25;mesh.y=Std.int(i/3)*26-15;mesh.z=100+i;view.add3DChild(mesh);
					var icon=new gx.display.Image(sources[i]);icon.textureSmoothing=gx.textures.TextureSmoothing.NONE;
					icon.x=10+i*18;icon.y=140;root.addChild(icon);
				}
				var cpu=new Image3D(sources[0],18,18);cpu.billboardMode=gxe.display3d.BillboardMode.FULL;cpu.x=40;cpu.y=15;cpu.z=100;view.add3DChild(cpu);
				var material=new Material();material.texture=sources[0];var unique=new Mesh3D(solo.vertexData,solo.indexData,material);
				unique.x=-40;unique.y=20;unique.z=110;view.add3DChild(unique);
				// In a draw of its own: along with the icons it would be a reason to choose a page over an array
				var plain=new gx.display.Quad(5,5,0x55BB88);plain.blendMode=gx.display.BlendMode.NONE;root.addChild(plain);
				advance(0,kind!="tree");
				if(kind=="migration") {
					options.requireBatchBenefitEvidence=false;options.shaderWarmupEnabled=false;
					for(pair in 0...3){for(i in pair*2...pair*2+2)owner.observeTexture(sources[i]);advance(.1+pair*.1,false);}
					check(owner.stats.treePages==3,"Migration starts from three live CPU pages");
					options.requireBatchBenefitEvidence=true;options.shaderWarmupEnabled=true;options.migrationEnabled=true;
				}
				draw();reference=gl.captureRenderTarget(target.renderTarget);
				var array=kind!="tree",requested=[new ModelShaderVariant(false,array),new ModelShaderVariant(true,array),new ModelShaderVariant(true,array,true)];
				gl.beginFrame(new gx.runtime.Viewport(0,0,160,160),new Matrix(),0,1,false,target.renderTarget);
				var rejected=false;try renderer.prepareModelShader(runtime,requested[0])catch(_:gx.errors.StateError)rejected=true;
				check(rejected,"Exact model shader preparation rejects active render scopes");gl.endFrame();runtime.invalidateRenderStateCache();
				check(!renderer.isModelShaderReady(runtime,requested[2]),kind+": replacement instanced shader is cold");
				var old=sources[0].data.placement,compiled=renderer.shaderCompilationCount,uploads=gl.getTextureUploadCount();
				for(_ in 0...100)for(v in requested)renderer.isModelShaderReady(runtime,v);
				check(renderer.shaderCompilationCount==compiled && gl.getTextureUploadCount()==uploads,"3D readiness is metadata-only");
				owner.shaderWarmup.record(1000);advance(1,kind!="tree");
				check(owner.stats.shaderPublicationDeferrals>0 && sources[0].data.placement==old && (old==null || old.valid),kind+": cold requirements preserve original generation");
				check(renderer.shaderCompilationCount==compiled && gl.getTextureUploadCount()==uploads,kind+": publication does not compile or upload while waiting");
				draw();check(renderer.shaderCompilationCount==compiled,kind+": old path remains drawable");
				if(kind=="cancel" || kind=="recovery") {
					if(kind=="cancel")sources[0].data.automaticBatching=false;else gl.invalidate();
					advance(1.1);
					check(owner.stats.residentBytes==0 && sources[0].data.placement==null,"Cancellation/recovery drops unpublished resources and dependencies");
					if(kind=="recovery")check(!renderer.isModelShaderReady(runtime,new ModelShaderVariant(false,false)),"Stale renderer generations never report readiness");
				} else {
					var remaining=0;for(v in requested)if(!renderer.isModelShaderReady(runtime,v))remaining++;
					var plan=[for(need in owner.modelShaders.requirements(runtime,[for(s in sources)s.data],array,owner.costModel,owner.time))need.mask];
					for(_ in 0...5)owner.shaderWarmup.advance(runtime,1,gx.utils.TimeTools.nowSeconds()+2,options,true);
					check(renderer.shaderCompilationCount-compiled==remaining,kind+": only required missing 3D variants are prepared delta="+(renderer.shaderCompilationCount-compiled)+" wanted="+remaining+" plan="+plan+" queueError="+owner.shaderWarmup.lastError);
					advance(1.1,kind!="tree");compiled=renderer.shaderCompilationCount;var gxPrograms=gl.shaderProgramCompilations;
					draw();check(renderer.shaderCompilationCount==compiled && gl.shaderProgramCompilations==gxPrograms,kind+": first mixed draw creates no shader program");
					check(sources[0].data.placement!=old && sources[0].data.placement.valid && (old==null || !old.valid),kind+": complete replacement publishes atomically promoted="+owner.stats.promoted+" pending="+owner.stats.pendingPreparationBytes+","+owner.stats.pendingTreePreparationBytes+" failure="+owner.stats.preparationFailures);
					var actual=gl.captureRenderTarget(target.renderTarget);
					for(y in 0...160)for(x in 0...160) {
						var a=actual.getPixel32(x,y),b=reference.getPixel32(x,y),equal=true;
						for(shift in [0,8,16,24])if(Math.abs(((a>>>shift)&255)-((b>>>shift)&255))>1)equal=false;
						check(equal,kind+": original mixed-scene pixels");
					}
					check(actual.getPixel32(2,2)==0xFF55BB88,"3D preparation preserves surrounding 2D state");actual.dispose();
					renderer.automaticShaderWarmup=false;
					check(renderer.isModelShaderReady(runtime,requested[0]) && renderer.prepareModelShader(runtime,requested[0]) && renderer.shaderCompilationCount==compiled,"Renderer opt-out preserves cached readiness and explicit exact preparation");
				}
				check(GL.getError()==GL.NO_ERROR,kind+": no GL error");
				cases.push({kind:kind,shaderDeferrals:owner.stats.shaderPublicationDeferrals,modelPrograms:renderer.shaderCompilationCount,shaderError:owner.shaderWarmup.lastError,promoted:owner.stats.promoted});
			} catch(error:Dynamic)errors.push(kind+": "+Std.string(error));
			if(gl.isFrameActive())gl.endFrame();root.removeFromParent(true);renderer.dispose();if(template!=null)template.dispose();if(solo!=null)solo.dispose();
			runtime.painter.textureUsageObserver=previous;owner.finish();for(source in sources)source.dispose();
			if(reference!=null)reference.dispose();target.dispose();gl.maxBatchTextureSlots=savedSlots;runtime.invalidateRenderStateCache();
		}
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
}

@:access(gxe.assets._internal.ResidencyCoordinator)
private class ModelPublicationCoordinator extends ResidencyCoordinator {
	var saved:ResidencyCoordinator;
	public function new(runtime:GraphaxeRuntime,options:AssetResidencyOptions){super(options);this.runtime=runtime;owners=1;saved=ResidencyCoordinator.runtimes.get(runtime);ResidencyCoordinator.runtimes.set(runtime,this);}
	override public function beforeRender(context:gx.rendering.RenderContext):Void {}
	public function finish():Void {close();if(saved!=null && !ResidencyCoordinator.runtimes.exists(runtime))ResidencyCoordinator.runtimes.set(runtime,saved);}
}
