package;

import gx.GraphaxeConfig;
import gx._internal.lime.GraphaxeApplication;
import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.GLRenderDevice;
import gx.display.Quad;
import gx.events.Event;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Window;
import gxe.game.GameApplication;
import gxe.rendering.Basic3DRenderer;

/** Primary/secondary close paths, using a live GL context and a 2D-only game. */
@:access(gx.runtime.Window)
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.GraphaxeApplication)
@:access(gx._internal.lime.rendering.GLRenderDevice)
@:access(gxe.rendering.Basic3DRenderer)
class EngineWindowCloseOracle {
	public static function run(host:GLRenderContext):Dynamic {
		var checks=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok)errors.push(label);}
		var previousRuntime=GraphaxeRuntime.current,previousWindow=Window.current;
		for(primary in [false,true])for(active in [true,false]) {
			var label=(primary?"primary":"secondary")+(active?" current":" inactive");
			var game=new GameApplication(null,96,64),window=Type.createEmptyInstance(Window);
			game.addChild(new Quad(16,16,0x55AA33));
			var config=new GraphaxeConfig(96,64),device=new GLRenderDevice(),context:GLRenderContext=cast device.context;
			var runtime=new GraphaxeRuntime(config,function()return game,context,null,null,true);
			window.runtime=runtime;window.device=device;window.root=game;window.config=config;window.managedExternally=primary;
			runtime.__setWindow(window);Window.current=window;runtime.__attachDeferredRoot();
			var renderer:Basic3DRenderer=cast game.view3D.renderer;
			var target=runtime.createRenderTexture(96,64,true,false,1),app=Type.createEmptyInstance(GraphaxeApplication);
			app.runtime=runtime;app.runtimeWindow=window;app.device=device;
			try {
				runtime.renderToTexture(target,game,null,1,true,0x112233,1);
				var pixels=context.captureRenderTarget(target.renderTarget);
				check(pixels.getPixel32(8,8)==0xFF55AA33,label+": 2D game pixels rendered");pixels.dispose();
				check(renderer.resourceRuntime==runtime && renderer.shaderCompilationCount==0,label+": empty default 3D host adopted the runtime without compiling 3D shaders");
				var ownerPresent=false;
				var observeOwner=function(_:Event) {
					ownerPresent=GraphaxeRuntime.current==runtime && runtime.window==window;
				};
				runtime.addEventListener(Event.CONTEXT_INVALIDATING,observeOwner,100);
				if(!active){Window.current=previousWindow;GraphaxeRuntime.__setCurrentRuntime(previousRuntime);}
				if(primary)app.disposeGraphaxe();else window.onWindowClose();
				check(ownerPresent,label+": runtime and owner window remain current during teardown");
				check(renderer.disposed && window.disposed && runtime.disposed,label+": close releases the default renderer and runtime");
				runtime.removeEventListener(Event.CONTEXT_INVALIDATING,observeOwner);
				check(!runtime.hasEventListener(Event.CONTEXT_LOST) && !runtime.hasEventListener(Event.CONTEXT_INVALIDATING),label+": renderer lifecycle listeners released");
				check(GraphaxeRuntime.current!=runtime && Window.current!=window,label+": closing owner is no longer current after cleanup");
			} catch(error:Dynamic) errors.push(label+": "+Std.string(error));
			// The broken baseline has already detached its wrapper. Keep cleanup on
			// this live namespace and do not leave test-owned names for later GC.
			GraphaxeRuntime.__setCurrentRuntime(runtime);Window.current=window;runtime.__setWindow(window);
			try {runtime.dispose();device.dispose();target.dispose();}catch(error:Dynamic)errors.push(label+" cleanup: "+Std.string(error));
			runtime.__setWindow(null);
			GraphaxeRuntime.__setCurrentRuntime(previousRuntime);Window.current=previousWindow;
		}
		host.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:4};
	}
}
