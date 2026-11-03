package;

#if (cpp && windows && graphaxe_engine_context_tests && lime_cffi && !macro)
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Sprite;
import gx.events.Event;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gxe.display3d.Image3D;
import gxe.display3d.Mesh3D;
import gxe.display3d.View3D;
import gxe.rendering.Basic3DRenderer;
import support.NativeRendererOwnershipOracle;
import support.NativeRendererOwnershipOracle.NativeOwnedName;
import support.NativeRendererOwnershipOracle.NativeOwnershipExtension;

/** Extends GX's actual native recreation fixture; no duplicate context driver. */
@:access(gxe.rendering.Basic3DRenderer)
@:access(gx.rendering.GLResourceOwner)
@:access(lime.graphics.opengl.GLObject)
@:access(lime.graphics.opengl.GL)
@:access(gx.runtime.GraphaxeRuntime)
class EngineNativeContextOwnershipOracle {
	public static function run(host:GLRenderContext):Dynamic return NativeRendererOwnershipOracle.runExtended(host,extendScene);
	static function extendScene(runtime:GraphaxeRuntime,root:Sprite,check:(Bool,String)->Void):NativeOwnershipExtension {
		var renderer=new Basic3DRenderer(),view=new View3D(32,24,renderer);
		var texture=Texture.fromColor(8,8,0xCC8844),template=new Image3D(texture,8,8);
		view.x=64;view.setRenderer(renderer,true);root.addChild(view);
		for(i in 0...4) {
			var material=new gx.rendering.Material();material.texture=texture;
			var mesh=new Mesh3D(template.vertexData,template.indexData,material);
			mesh.x=(i%2)*8-4;mesh.y=Std.int(i/2)*8-4;mesh.z=100;
			view.add3DChild(mesh);
		}
		var previousCompilations=0,losses=0;
		var lossDisposable=new Basic3DRenderer();
		var lastSnapshot:Array<NativeOwnedName>=[];
		var previousRuntime=GraphaxeRuntime.current;
		GraphaxeRuntime.__setCurrentRuntime(runtime);
		for(failure in ["source","link"]) {
			var testRenderer=new Basic3DRenderer(),gl=lime.graphics.opengl.GL.context;
			var fault=new ShaderFaultContext(failure),rejected=false;
			lime.graphics.opengl.GL.context=fault;
			try testRenderer.warmup(runtime)catch(_:Dynamic)rejected=true;
			lime.graphics.opengl.GL.context=gl;
			check(rejected && testRenderer.resources.native.count==0 && testRenderer.shaderCompilationCount==0,"Failed 3D shader creation retires every partial allocation: "+failure);
			testRenderer.warmup(runtime);check(testRenderer.shaderCompilationCount==1,"Shader warmup can retry after "+failure+" failure");
			testRenderer.dispose();
		}
		lossDisposable.warmup(runtime);
		GraphaxeRuntime.__setCurrentRuntime(previousRuntime);
		return {
			scope:"GX and GXE 3D native storage; no NanoVG or native video producers",
			snapshot:function():Array<NativeOwnedName> {
				check(renderer.resources.native.count>0 && renderer.geometryCacheStats.buffers==2,"3D shaders and cached mesh buffers have native ownership");
				previousCompilations=renderer.shaderCompilationCount;
				lastSnapshot=[for(object in renderer.resources.native.snapshot()) {object:object,id:object.id,type:renderer.resources.native.typeOf(object)}];
				if(!lossDisposable.disposed)lastSnapshot=lastSnapshot.concat([for(object in lossDisposable.resources.native.snapshot()) {object:object,id:object.id,type:lossDisposable.resources.native.typeOf(object)}]);
				// The final snapshot precedes a live reset: leave an owned program
				// current deliberately to exercise deferred-deletion semantics.
				if(losses==3)for(state in renderer.gpuVariants)if(state!=null){lime.graphics.opengl.GL.useProgram(state.program);break;}
				return lastSnapshot;
			},
			checkLost:function():Void {
				losses++;
				check(renderer.resources.native.count==0 && renderer.geometryCacheStats.buffers==0,"GXE abandons ownership and geometry budgets at loss, before recreation");
				check(renderer.cpuVariants.length==0 && renderer.gpuVariants.length==0 && renderer.resourceGeneration == -1,"3D shader caches become unavailable immediately at loss");
				check(runtime.hasEventListener(Event.CONTEXT_LOST),"Lost renderer remains subscribed for later recovery");
				if(!lossDisposable.disposed) {
					var gl=lime.graphics.opengl.GL.context,rejected=false;
					lime.graphics.opengl.GL.context=new LostCallGuard();
					try lossDisposable.dispose()catch(_:Dynamic)rejected=true;
					lime.graphics.opengl.GL.context=gl;
					check(!rejected && lossDisposable.disposed,"Disposing an already-abandoned renderer must make no GL calls");
					check(runtime.hasEventListener(Event.CONTEXT_LOST),"Disposing one lost renderer preserves another owner's subscription");
				}
			},
			checkRestored:function():Void {
				check(renderer.shaderCompilationCount>previousCompilations,"Unchanged View3D recompiles shaders after actual native loss");
				check(renderer.resourceGeneration==runtime.getTextureGenerationContext().getTextureGeneration(),"3D renderer adopts the restored generation");
				check(renderer.geometryCacheStats.generationDrops==losses*2,"Each lost retained geometry buffer is accounted once");
				check(renderer.geometryCacheStats.buffers==2 && renderer.resources.native.count>0,"Source geometry reuploads after actual recreation");
			},
			checkInvalidated:function():Void {
				check(renderer.resources.native.count==0 && renderer.resourceContext==null,"Live reset releases external resources before backend invalidation");
				check(!runtime.hasEventListener(Event.CONTEXT_LOST) && !runtime.hasEventListener(Event.CONTEXT_INVALIDATING),"Live reset removes renderer subscriptions until readoption");
				check(lime.graphics.opengl.GL.getInteger(lime.graphics.opengl.GL.CURRENT_PROGRAM)==0,"Live reset unbinds the retired current program");
				for(entry in lastSnapshot)check(!support.NativeContextOwnershipOracle.live(entry.type,entry.id),"Live reset actually deletes old 3D GPU storage");
			},
			checkRendered:function(pixels:gx.display.BitmapData):Void {
				var orange=0;
				for(y in 0...24)for(x in 64...96) {
					var pixel=pixels.getPixel32(x,y),red=(pixel>>16)&255,green=(pixel>>8)&255,blue=pixel&255;
					if(red>64 && red>green && green>blue)orange++;
				}
				check(orange>4,"3D meshes are visibly present, not matching blank captures");
			},
			checkDisposed:function():Void {
				check(renderer.disposed && renderer.resources.native.count==0,"Owned View3D disposal releases its renderer once");
				check(!runtime.hasEventListener(Event.CONTEXT_LOST) && !runtime.hasEventListener(Event.CONTEXT_INVALIDATING),"Disposal removes runtime lifecycle subscriptions");
				check(!texture.data.disposed,"3D cleanup preserves caller-owned texture data");
			},
			abandon:function():Void {
				renderer.resources.abandon();
				lossDisposable.resources.abandon();
				template.dispose();texture.dispose();
			}
		};
	}
}

private class ShaderFaultContext extends lime._internal.backend.native.NativeOpenGLRenderContext {
	var failure:String;
	public function new(failure:String) {super();this.failure=failure;}
	public override function shaderSource(shader:lime.graphics.opengl.GLShader,source:String):Void {
		if(failure=="source")throw "Injected shader-source failure";
		super.shaderSource(shader,source);
	}
	public override function linkProgram(program:lime.graphics.opengl.GLProgram):Void {
		if(failure=="link")throw "Injected program-link failure";
		super.linkProgram(program);
	}
}

private class LostCallGuard extends lime._internal.backend.native.NativeOpenGLRenderContext {
	public function new()super();
	public override function getInteger(name:Int):Int throw "GPU query during lost-renderer disposal";
	public override function deleteProgram(program:lime.graphics.opengl.GLProgram):Void throw "GPU deletion during lost-renderer disposal";
	public override function deleteBuffer(buffer:lime.graphics.opengl.GLBuffer):Void throw "GPU deletion during lost-renderer disposal";
}
#end
