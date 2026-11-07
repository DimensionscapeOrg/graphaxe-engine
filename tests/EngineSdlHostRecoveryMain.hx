package;

#if (cpp && windows && graphaxe_sdl_context_tests && lime_cffi && !macro)
import gx.GraphaxeConfig;
import gx._internal.lime.GraphaxeApplication;
import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.GLRenderDevice;
import gx.display.BitmapData;
import gx.display.CacheMode;
import gx.display.Canvas;
import gx.display.Image;
import gx.display.Quad;
import gx.display.Sprite;
import gx.events.Event;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Window;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gxe.display3d.Image3D;
import gxe.display3d.View3D;
import gxe.rendering.Basic3DRenderer;
import lime._internal.backend.native.NativeOpenGLRenderContext;
import lime.graphics.RenderContext;
import lime.graphics.RenderContextType;
import lime.graphics.ImageFileFormat;
import lime.graphics.opengl.GL;

/** Opt-in SDL host test. Requires Lime rebuilt with LIME_CONTEXT_RECOVERY_TESTS. */
@:access(gx._internal.lime.GraphaxeApplication)
@:access(gx._internal.lime.rendering.GLRenderDevice)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.rendering.GLResourceOwner)
@:access(lime.graphics.opengl.GLObject)
@:access(lime.graphics.opengl.GL)
@:access(lime._internal.backend.native.NativeCFFI)
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.runtime.Window)
@:access(lime.ui.Window)
@:access(lime._internal.backend.native.NativeWindow)
@:access(lime._internal.backend.native.NativeOpenGLRenderContext)
@:access(lime.graphics.RenderContext)
@:access(gxe.rendering.Basic3DRenderer)
class EngineSdlHostRecoveryMain {
	static var output:String;
	static var app:GraphaxeApplication;
	static var checks = 0;
	static var errors:Array<String> = [];
	static var cycles = 0;
	static var windows:Array<HostScene> = [];
	static var frames = 0;
	static var replace:Dynamic;
	static var secondary:Window;
	static var localNameCollisions:Array<Dynamic> = [];
	static var destroyedContexts = 0;
	static var createdContexts = 0;
	static var finalClose = false;

	static function main():Void {
		output = Sys.getEnv("GRAPHAXE_SDL_TEST_OUTPUT");
		if (output == null || !sys.FileSystem.isDirectory(output)) throw "Provide an existing GRAPHAXE_SDL_TEST_OUTPUT directory";
		replace = lime.system.CFFI.load("lime", "lime_window_test_context_replacement", 2);
		var config = new GraphaxeConfig(96, 64);
		app = new GraphaxeApplication(config, null, function() return new Sprite());
		// Let the final native close return so its teardown can be asserted and
		// reported before the fixture exits with its own result code.
		app.onExit.add(function(_) {if (finalClose) app.onExit.cancel();}, false, 10000);
		app.createWindow({title:"GX SDL primary recovery", width:384, height:256, frameRate:60,
			context:{type:RenderContextType.OPENGL, depth:true, stencil:true, vsync:false}});
		app.onUpdate.add(step);
		app.preloader.load();
		Sys.exit(app.exec());
	}

	static function check(ok:Bool, label:String):Void {
		checks++;
		if (!ok) errors.push(label);
	}

	static function step(_:Int):Void {
		try {
			if (app.runtime == null) return;
			if (frames++ == 0) {
				app.runtime.addEventListener(gx.events.UncaughtErrorEvent.UNCAUGHT_ERROR, onError);
				secondary = new Window(new Sprite(), {title:"GX SDL secondary recovery", width:384, height:256,
					context:{type:RenderContextType.OPENGL, depth:true, stencil:true, vsync:false}}, new GraphaxeConfig(96,64));
				return;
			}
			if (secondary.nativeWindow == null) return;
			secondary.ensureInitialized();
			if (windows.length == 0) {
				for (window in [app.runtimeWindow, secondary]) windows.push(prepare(window));
				check(lime._internal.backend.native.NativeCFFI.lime_window_get_context(app.window.__backend.handle)
					!= lime._internal.backend.native.NativeCFFI.lime_window_get_context(secondary.nativeWindow.__backend.handle), "Primary and secondary have different actual SDL contexts");
				for (scene in windows) {
					scene.baseline = draw(scene);
					check(scene.baseline.getPixel32(8,8) == 0xFF66AA33, "Initial SDL host texture pixels");
					check(scene.baseline.getPixel32(32,8) == 0xFF3355CC && scene.baseline.getPixel32(8,56) == 0xFFCCDD66, "Initial cached sprite and Canvas pixels");
					var meshPixels = 0;
					for (y in 0...24) for (x in 64...96) if (scene.baseline.getPixel32(x,y) != 0xFF112233) meshPixels++;
					check(meshPixels > 4 && scene.renderer.shaderCompilationCount > 0, "Initial SDL host has visible 3D output");
					capture(scene, scene.baseline, "baseline");
				}
				windows[0].window.activate();
				var shared = windows[0].runtime.prepareTexture(windows[0].texture);
				windows[1].window.activate();
				check(shared != null && GL.isTexture(cast shared.native), "Actual SDL contexts share texture storage");
				if (errors.length != 0) finish();
				return;
			}
			if (cycles < 3 && Sys.getEnv("GRAPHAXE_SDL_TEST_LIVE_ONLY") != "1") {
				recover();
				cycles++;
				return;
			}
			// Exercise actual SDL secondary close, with the primary current.
			app.runtimeWindow.activate();
			secondary.nativeWindow.close();
			check(secondary.disposed && windows[1].runtime.disposed, "SDL secondary close disposes its runtime");
			check(!app.runtime.disposed && Window.current == app.runtimeWindow, "Primary survives secondary close and becomes current");
			var pixels = draw(windows[0]);
			compare(windows[0].baseline, pixels, "Primary pixels survive secondary close");pixels.dispose();
			var primaryRuntime = app.runtime;
			finalClose = true;
			app.window.close();
			check(primaryRuntime.disposed && windows[0].renderer.disposed, "Actual SDL primary close releases runtime and 3D owner");
			finish();
		} catch (error:Dynamic) {
			errors.push(Std.string(error) + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
			finish();
		}
	}

	static function onError(event:gx.events.UncaughtErrorEvent):Void {
		event.handle();
		errors.push(event.error.details());
	}

	static function prepare(window:Window):HostScene {
		window.activate();
		var runtime = window.runtime;
		runtime.addEventListener(gx.events.UncaughtErrorEvent.UNCAUGHT_ERROR, onError);
		// Replace only the test device adapter, before populating the scene. Ordinary
		// production adapters retain their gated native recovery policy.
		runtime.invalidateContext();
		var device:GLRenderDevice = cast window.device;
		device.renderContext.dispose();
		var context = new HostTestContext(window.nativeWindow);
		device.renderContext = context;runtime.context = context;
		var root:Sprite = cast window.root;
		var texture = Texture.fromColor(16,16,0x66AA33);
		root.addChild(new Image(texture));
		var cache = new Sprite();cache.cacheMode = CacheMode.SOURCE;cache.x = 24;
		cache.addChild(new Quad(16,16,0x3355CC));root.addChild(cache);
		var text = new TextField(90,24,"SDL 123",new TextFormat("Arial",16,0xFFFFFF));text.y = 24;root.addChild(text);
		var canvas = new Canvas();canvas.y = 48;
		canvas.graphics.beginFill(0xCCDD66).drawRect(0,0,24,16).endFill();root.addChild(canvas);canvas.sync();
		var renderer = new Basic3DRenderer(), view = new View3D(32,24,renderer);
		view.x = 64;view.setRenderer(renderer,true);
		var mesh = new Image3D(texture,16,16);mesh.z = 100;view.add3DChild(mesh);root.addChild(view);
		return {window:window,runtime:runtime,context:context,root:root,texture:texture,
			target:new RenderTexture(runtime,96,64,true,false,1),baseline:null,renderer:renderer};
	}

	static function draw(scene:HostScene):BitmapData {
		scene.window.activate();
		scene.runtime.renderToTexture(scene.target,scene.root,null,1,true,0x112233,1);
		return scene.context.captureRenderTarget(scene.target.renderTarget);
	}

	static function recover():Void {
		var old = [for (scene in windows) scene.context.resources.native.snapshot()];
		for (a in old[0]) for (b in old[1]) {
			var type = windows[0].context.resources.native.typeOf(a);
			if (a.id == b.id && type == windows[1].context.resources.native.typeOf(b))
				localNameCollisions.push({cycle:cycles,id:a.id,type:Std.string(type),sameWrapper:a == b});
		}
		var generations = [for (scene in windows) scene.context.getTextureGeneration()];
		// All SDL contexts share their texture/buffer/program namespace. Destroy all
		// first, notify every owner next, and only then allow replacement allocation.
		for (scene in windows) {
			var destroyed:Bool = replace(scene.window.nativeWindow.__backend.handle,false);
			check(destroyed, "Destroy actual SDL context");
			if (!destroyed) throw "Could not destroy SDL context";
			destroyedContexts++;
		}
		for (scene in windows) {
			var nativeWindow = scene.window.nativeWindow;
			var gl:NativeOpenGLRenderContext = cast nativeWindow.context.gl;
			gl.__contextLost();@:privateAccess nativeWindow.context = null;
			if (GL.context == gl) GL.context = null;
			if (scene.window != secondary || Sys.getEnv("GRAPHAXE_SDL_TEST_SKIP_SECONDARY_LOSS") != "1")
				nativeWindow.onRenderContextLost.dispatch();
		}
		for (i in 0...windows.length) {
			var scene = windows[i];
			check(scene.runtime.contextLost && scene.runtime.contextAbandoned, "Real host callback suspends and abandons its runtime");
			check(scene.context.resources.native.count == 0, "Loss retires each host's ownership before recreation");
			for (object in old[i]) check(object.id == 0 && object.ptr == null, "Old SDL host wrapper is inert");
		}
		if (errors.length != 0) throw "SDL host loss failed; replacement not attempted";
		for (scene in windows) {
			var nativeWindow = scene.window.nativeWindow;
			var created:Bool = replace(nativeWindow.__backend.handle,true);
			check(created, "Recreate actual SDL context");
			if (!created) throw "Could not recreate SDL context";
			createdContexts++;
			var context = new RenderContext(), gl = new NativeOpenGLRenderContext();
			context.window = nativeWindow;context.gl = gl;context.gles2 = gl;context.webgl = gl;
			context.type = gl.type;context.version = Std.string(gl.version);context.attributes = nativeWindow.__attributes.context;
			@:privateAccess nativeWindow.context = context;
			if (GL.context == null) GL.context = gl;
		}
		for (scene in windows) scene.window.nativeWindow.onRenderContextRestored.dispatch(scene.window.nativeWindow.context);
		for (i in 0...windows.length) {
			var scene = windows[i];
			check(!scene.runtime.contextLost && !scene.runtime.faulted, "Host resumes after its context is current");
			check(scene.context.getTextureGeneration() == generations[i] + 1, "SDL recovery advances generation once");
			var pixels = draw(scene);compare(scene.baseline,pixels,"SDL recovered scene pixel parity");
			capture(scene,pixels,'restored-$cycles');pixels.dispose();
			check(scene.renderer.shaderCompilationCount >= cycles + 2, "3D shaders recompile through actual host callbacks");
			check(GL.getError() == GL.NO_ERROR, "Recovered SDL host has clean GL state");
		}
		cpp.vm.Gc.run(true);cpp.vm.Gc.run(true);
	}

	static function compare(a:BitmapData,b:BitmapData,label:String):Void {
		var different = 0;
		for (y in 0...64) for (x in 0...96) if (a.getPixel32(x,y) != b.getPixel32(x,y)) different++;
		check(different == 0,label + ' ($different pixels differ)');
	}

	static function capture(scene:HostScene,pixels:BitmapData,label:String):Void {
		sys.io.File.saveBytes(output + '/' + (scene.window == app.runtimeWindow ? 'primary' : 'secondary') + '-$label.png',pixels.image.encode(ImageFileFormat.PNG));
	}

	static function finish():Void {
		var report = {complete:true,success:errors.length == 0,assertions:checks,errors:errors,
			cycles:cycles,sdlWindows:2,physicalContextLoss:destroyedContexts > 0,
			destroyedContexts:destroyedContexts,createdContexts:createdContexts,
			localNameCollisions:localNameCollisions,
			scope:"Actual SDL primary/secondary shared-context replacement; test adapter and injected host notifications, not device-reset detection or sleep/wake"};
		sys.io.File.saveContent(output + "/result.json",haxe.Json.stringify(report,null,"  "));
		Sys.println(haxe.Json.stringify(report));
		Sys.exit(report.success ? 0 : 1);
	}
}

private typedef HostScene = {
	window:Window,runtime:GraphaxeRuntime,context:HostTestContext,root:Sprite,
	texture:Texture,target:RenderTexture,baseline:BitmapData,renderer:Basic3DRenderer
};

@:access(gx._internal.lime.rendering.GLRenderContext)
private class HostTestContext extends GLRenderContext {
	public override function abandonContext():Bool {
		abandonNativeResources();
		return true;
	}
}
#end
