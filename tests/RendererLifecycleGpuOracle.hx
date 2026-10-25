package;

import gx.display.BitmapData;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Material;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gxe.display3d.Image3D;
import gxe.display3d.Mesh3D;
import gxe.display3d.View3D;
import gxe.rendering.Basic3DRenderer;
import gxe.rendering.RenderStats3D;
import lime.graphics.opengl.GL;

/** Actual GL cleanup and generation-reset checks. A reset is not physical driver loss. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.rendering.Basic3DRenderer)
class RendererLifecycleGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		if(runtime.isRenderScopeActive())throw "Lifecycle oracle requires a safe boundary";
		var checks=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<20)errors.push(label);}
		var previous=runtime.painter.textureUsageObserver;runtime.painter.textureUsageObserver=null;
		var renderer=new LifecycleCountedRenderer(),root=new Sprite(),view=new View3D(96,96,renderer);
		var texture=Texture.fromColor(8,8,0x88AA55),template=new Image3D(texture,32,32);
		var target=runtime.createRenderTexture(96,96,true,false,1),reference:BitmapData=null;
		var observer=new LifecycleCoordinator(new gxe.assets.AssetResidencyOptions());
		view.setRenderer(renderer,true);root.addChild(view);root.addChild(new gx.display.Quad(6,6,0x55BB88));runtime.stage.addChild(root);
		function draw():BitmapData {
			view.invalidate();runtime.renderToTexture(target,root,new Matrix(),1,true,0x152030,1);
			check(GL.getError()==GL.NO_ERROR,"Lifecycle draw GL error");return runtime.context.captureRenderTarget(target.renderTarget);
		}
		function samePixels(actual:BitmapData):Void {
			for(y in 0...96)for(x in 0...96)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),"Recovery preserves pixels");
		}
		try {
			check(runtime.supportsTextureArrays() && runtime.getGLInstancingContext().supportsIndexedInstancing(),"Native full-variant fixture capability");
			var signal=runtime.getTextureGenerationContext(),generation=signal.getTextureGeneration();
			check(runtime.getTextureGenerationContext()==signal && signal.getTextureGeneration()==generation,"Generation adapter is stable and allocation-free");
			var ready=false;
			for(index in 0...6) {
				var before=renderer.shaderCompilationCount;ready=renderer.warmup(runtime);
				check(renderer.shaderCompilationCount-before==1,"Default warmup compiles at most one variant");
				check(ready==(index==5),"Warmup reports readiness only after enabled variants complete");
			}
			check(renderer.warmup(runtime) && renderer.shaderCompilationCount==6,"Ready warmup is idempotent");
			var rejected=false;try renderer.warmup(runtime,0)catch(_:gx.errors.ArgumentError)rejected=true;
			check(rejected && renderer.shaderCompilationCount==6,"Invalid warmup budget cannot create resources");
			check(renderer.vertexBuffer==null && renderer.indexBuffer==null && renderer.instanceBuffer==null
				&& !renderer.gpuVertexHandles.iterator().hasNext(),"Warmup does not allocate geometry buffers");
			for(i in 0...4) {
				var material=new Material();material.texture=texture;var mesh=new Mesh3D(template.vertexData,template.indexData,material);
				mesh.x=i%2==0 ? -18 : 18;mesh.y=i<2 ? -18 : 18;mesh.z=100+i;view.add3DChild(mesh);
			}
			reference=draw();check(renderer.shaderCompilationCount==6,"First instanced draw needs no shader compilation after warmup");
			check(renderer.counters.draws==1 && renderer.counters.uploadBytes==780,"Cold geometry and instance upload accounting");
			check(renderer.warmupRejected,"Warmup refuses to run inside rendering");
			check(renderer.disposeRejected && !renderer.disposed,"Disposal refuses to delete resources inside rendering");
			check(reference.getPixel32(2,2)==0xFF55BB88,"2D sentinel remains intact");
			var next=draw();samePixels(next);next.dispose();
			check(renderer.counters.uploadBytes==576,"Warm geometry stays cached");
			// Explicitly discard the fixture's old GL objects, as a lost context would.
			for(state in renderer.cpuVariants)if(state!=null)GL.deleteProgram(state.program);
			for(state in renderer.gpuVariants)if(state!=null)GL.deleteProgram(state.program);
			for(handle in renderer.gpuVertexHandles)GL.deleteBuffer(handle.buffer);
			for(handle in renderer.gpuIndexHandles)GL.deleteBuffer(handle.buffer);
			GL.deleteBuffer(renderer.vertexBuffer);GL.deleteBuffer(renderer.indexBuffer);GL.deleteBuffer(renderer.instanceBuffer);
			runtime.invalidateContext();
			check(signal.getTextureGeneration()!=generation,"Runtime reset advances the same adapter's generation");
			var lost=new gxe.assets.AssetMemoryCollector();lost.collect(runtime,renderer);
			check(lost.result.gpuBuffers==0 && lost.result.gpuBufferBytes==0 && lost.result.programs==0,"Inspector excludes stale native generations before the next draw");
			check(lost.result.sourceCpuBytes==208 && lost.result.stagingCpuBytes>0,"Generation loss does not pretend retained CPU arrays vanished");
			next=draw();samePixels(next);next.dispose();
			check(renderer.shaderCompilationCount==7 && renderer.counters.uploadBytes==780,"Reset recompiles only the active instanced variant and uploads fresh geometry despite unchanged revisions");
			for(index in 0...6)if(renderer.warmup(runtime))break;
			check(renderer.shaderCompilationCount==12 && renderer.warmup(runtime),"Remaining variants can warm after reset");
			runtime.painter.textureUsageObserver=observer;
			next=draw();samePixels(next);next.dispose();check(renderer.counters.uploadBytes==576,"Recovered geometry remains cached");
			check(observer.stats.benefitWindows==1,"Renderer observations create bounded model evidence");
			var programs=[for(state in renderer.cpuVariants)if(state!=null)state.program];
			for(state in renderer.gpuVariants)if(state!=null)programs.push(state.program);
			var buffers=[renderer.vertexBuffer,renderer.indexBuffer,renderer.instanceBuffer];
			for(handle in renderer.gpuVertexHandles)buffers.push(handle.buffer);for(handle in renderer.gpuIndexHandles)buffers.push(handle.buffer);
			view.dispose();renderer.dispose();check(renderer.disposed && view.renderer==null,"Owned view disposes its renderer once");
			check(observer.stats.benefitWindows==0,"Disposal retires the renderer's model evidence");
			for(program in programs)check(!GL.isProgram(program),"Renderer-owned GL program deleted");
			for(buffer in buffers)check(!GL.isBuffer(buffer),"Renderer-owned GL buffer deleted");
			check(!texture.data.disposed && template.vertexData.numVertices==4 && template.indexData.numIndices==6,"Disposal preserves caller-owned source textures and geometry");
			check(!renderer.gpuVertexHandles.iterator().hasNext() && renderer.cpuVariants.length==0 && renderer.textureBinding.source==null,"Disposal drops cached source references and bindings");
			// Capability opt-outs do not warm variants that will not be used.
			var limited=new Basic3DRenderer();limited.textureArraysEnabled=false;limited.modelBatchingEnabled=false;
			check(limited.warmup(runtime,6) && limited.shaderCompilationCount==2,"Disabled arrays and instancing warm only base programs");
			limited.modelBatchingEnabled=true;check(limited.warmup(runtime,6) && limited.shaderCompilationCount==3,"Enabling instancing warms only its missing variant");
			limited.textureArraysEnabled=true;check(limited.warmup(runtime,6) && limited.shaderCompilationCount==6,"Enabling arrays warms only their missing variants");
			limited.dispose();check(GL.getError()==GL.NO_ERROR,"Cleanup GL error");
		} catch(error:Dynamic)errors.push(Std.string(error));
		runtime.painter.textureUsageObserver=previous;observer.finish();root.removeFromParent(true);renderer.dispose();template.dispose();texture.dispose();target.dispose();
		if(reference!=null)reference.dispose();runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,shaderCompilations:renderer.shaderCompilationCount};
	}
}

@:access(gxe.assets._internal.ResidencyCoordinator)
private class LifecycleCoordinator extends gxe.assets._internal.ResidencyCoordinator {
	public function new(options:gxe.assets.AssetResidencyOptions)super(options);
	override public function beforeRender(context:gx.rendering.RenderContext):Void {}
	public function finish():Void close();
}

@:access(gxe.rendering.Basic3DRenderer)
private class LifecycleCountedRenderer extends Basic3DRenderer {
	public var counters=new RenderStats3D();
	public var warmupRejected=false;
	public var disposeRejected=false;
	var sequence=0;
	public function new()super();
	override public function render(view:View3D,context:gx.gpu.GPUContext):Void {
		try warmup(context.runtime)catch(_:gx.errors.StateError)warmupRejected=true;
		if(resourceRuntime!=null)try dispose()catch(_:gx.errors.StateError)disposeRejected=true;
		counters.beginFrame(++sequence);activeStats=counters;
		try renderScene(view,context)catch(error:Dynamic){activeStats=null;throw error;}activeStats=null;
	}
}
