package;

import gx.runtime.GraphaxeRuntime;
import gxe.rendering.Basic3DRenderer;
import gxe.assets._internal.ResidencyCoordinator;
import gxe.assets.AssetResidencyOptions;
import gx.utils.TimeTools;

/** Real GL programs through the existing maintenance pass, not a driver-time guarantee. */
@:access(gxe.rendering.Basic3DRenderer)
@:access(gxe.assets._internal.ResidencyCoordinator)
@:access(gx.runtime.GraphaxeRuntime)
class ShaderWarmupGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		if(runtime.isRenderScopeActive())throw "Shader warmup oracle requires a safe boundary";
		var checks=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<20)errors.push(label);}
		var options=new AssetResidencyOptions();options.minimumAgeSeconds=0;options.minimumUsedFrames=1;
		options.maintenanceMilliseconds=100;options.frameHeadroomBudget=false;
		var fixture=new WarmupCoordinator(runtime,options),previous=runtime.painter.textureUsageObserver;
		var renderer=new Basic3DRenderer(),cold:Basic3DRenderer=null,root=new gx.display.Sprite(),view=new gxe.display3d.View3D(64,64,renderer);
		var texture=gx.textures.Texture.fromColor(8,8,0x55AA88),image=new gxe.display3d.Image3D(texture,32,32);
		image.billboardMode=gxe.display3d.BillboardMode.FULL;
		var target=runtime.createRenderTexture(64,64,true,false,1);
		root.addChild(view);view.add3DChild(image);image.z=100;runtime.stage.addChild(root);
		runtime.painter.textureUsageObserver=fixture;
		function draw():Void {view.invalidate();runtime.renderToTexture(target,root,new gx.math.Matrix(),1,true,0x101820,1);}
		function advance():Void fixture.advance(TimeTools.nowSeconds(),runtime.supportsTextureArrays(),runtime.context.getMaxTextureSize());
		try {
			check(runtime.supportsTextureArrays(),"Fixture supports array variants");
			renderer.textureArraysEnabled=false;renderer.modelBatchingEnabled=false;draw();
			check(fixture.stats.maintenancePasses==0,"Explicit capture does not run automatic maintenance");
			check(renderer.shaderCompilationCount==1 && fixture.shaderWarmup.length==1,"A CPU draw prepares only its used variant and registers with the existing coordinator");
			advance();check(fixture.stats.shaderWarmupCompilations==0,"Ready renderer performs no automatic compilation");
			renderer.textureArraysEnabled=true;renderer.modelBatchingEnabled=true;
			advance();check(renderer.shaderCompilationCount==1,"Enabling unused features does not compile unrelated variants automatically");
			for(_ in 0...5) {
				var before=renderer.shaderCompilationCount;renderer.warmup(runtime,1);
				check(renderer.shaderCompilationCount-before==1,"Explicit all-variant loading still prepares at most one program per call");
			}
			check(renderer.shaderCompilationCount==6 && fixture.stats.shaderWarmupCompilations==0,"Explicit warmup retains full capability coverage without speculative automatic work");
			advance();check(renderer.shaderCompilationCount==6,"Ready maintenance is idempotent");
			check(renderer.instanceBuffer==null && !renderer.gpuVertexHandles.iterator().hasNext(),"Warmup creates no geometry or instance buffers");
			check(fixture.stats.shaderWarmupMilliseconds==0,"No-work pass reports zero warmup time");
			renderer.automaticShaderWarmup=false;advance();check(fixture.shaderWarmup.length==0,"Renderer opt-out retires queued reference");
			renderer.automaticShaderWarmup=true;draw();check(fixture.shaderWarmup.length==1,"Opt-in can register again");
			options.shaderWarmupEnabled=false;advance();check(fixture.shaderWarmup.length==0,"Engine option clears pending warmup tasks");
			draw();check(fixture.shaderWarmup.length==0,"Disabled engine policy cannot register from rendering");
			options.shaderWarmupEnabled=true;draw();renderer.dispose();
			check(fixture.shaderWarmup.length==0 && !texture.data.disposed,"Disposal cancels scheduling without releasing caller texture");
			cold=new Basic3DRenderer();cold.textureArraysEnabled=false;cold.modelBatchingEnabled=false;view.renderer=cold;draw();
			cold.textureArraysEnabled=true;cold.modelBatchingEnabled=true;options.frameHeadroomBudget=true;
			var requested=new gxe.assets._internal.ModelShaderWarmup([{renderer:cold,mask:2}],runtime.context,runtime.getTextureGenerationContext().getTextureGeneration());
			fixture.shaderWarmup.observe(requested,TimeTools.nowSeconds(),0,options.maxShaderWarmupTasks,true);
			fixture.renderStarting(10,1000);advance();
			check(cold.shaderCompilationCount==1 && fixture.stats.lastCpuBudgetMilliseconds==0,"Known busy capped frame cannot run opportunistic compilation");
			options.promotionMode=gxe.assets.AssetPromotionMode.Immediate;fixture.renderStarting(10,1000);advance();
			check(cold.shaderCompilationCount==1,"Immediate texture mode still honors shader headroom");
			options.frameHeadroomBudget=false;fixture.memoryPressureBytes=0;advance();
			check(cold.shaderCompilationCount==1,"Memory pressure suppresses shader warmup");
			fixture.memoryPressureBytes=null;advance();check(cold.shaderCompilationCount==1,"Post-pressure cooldown also applies to shader work");
			fixture.advance(TimeTools.nowSeconds()+options.preparationRetrySeconds+.01,runtime.supportsTextureArrays(),runtime.context.getMaxTextureSize());
			check(cold.shaderCompilationCount==2,"A later eligible boundary resumes only one variant");
			cold.dispose();advance();check(fixture.shaderWarmup.length==0,"Second renderer disposal retires outstanding non-owning dependencies");requested.dispose();
			check(lime.graphics.opengl.GL.getError()==lime.graphics.opengl.GL.NO_ERROR,"Warmup and rendering leave no GL error");
		} catch(error:Dynamic)errors.push(Std.string(error));
		runtime.painter.textureUsageObserver=previous;fixture.finish();root.removeFromParent(true);renderer.dispose();if(cold!=null)cold.dispose();texture.dispose();target.dispose();
		runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,shaderCompilations:renderer.shaderCompilationCount};
	}
}

@:access(gxe.assets._internal.ResidencyCoordinator)
private class WarmupCoordinator extends ResidencyCoordinator {
	var saved:ResidencyCoordinator;
	public function new(runtime:GraphaxeRuntime,options:AssetResidencyOptions) {
		super(options);this.runtime=runtime;owners=1;saved=ResidencyCoordinator.runtimes.get(runtime);ResidencyCoordinator.runtimes.set(runtime,this);
	}
	public function finish():Void {
		shaderWarmup.clear();geometryMaintenance.clear();if(saved!=null)ResidencyCoordinator.runtimes.set(runtime,saved);else ResidencyCoordinator.runtimes.remove(runtime);
	}
}
