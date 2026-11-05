package;

#if (cpp && windows && graphaxe_engine_context_tests && lime_cffi && !macro)
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BitmapData;
import gx.display.Canvas;
import gx.display._internal.NanoVGCanvasRenderer;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;
import gx.ui.Button;
import gx.ui.RoundRectSkin;
import gx.ui.Theme;
import gx.ui.ThemeSkinSource;
import gx.ui.ThemeTextureMode;
import gx.video._internal.NativeVideoRenderPreference;
import gx.video._internal.NativeVideoRenderSelector;
import lime.graphics.ImageFileFormat;
import lime.graphics.opengl.GL.GLObjectType;
import support.NativeContextOwnershipOracle;
import support.NativeNanoVGOwnershipOracle;
import support.NativeRendererOwnershipOracle;
import support.NativeRendererOwnershipOracle.NativeOwnershipExtension;
import support.NativeVideoContextOwnershipOracle;

/** All native resource owners share one scene and one loss/restore sequence. */
@:access(EngineNativeContextOwnershipOracle)
@:access(support.NativeNanoVGOwnershipOracle)
@:access(gx.display._internal.NanoVGCanvasRenderer)
@:access(gx.ui.Theme)
@:access(gx.ui._internal.ThemeTextureCache)
class EngineCombinedRecoveryOracle {
	public static function run(host:GLRenderContext):Dynamic {
		var previous = NativeVideoRenderSelector.preference;
		var profiles:Array<Dynamic> = [], errors:Array<String> = [];
		var checks = 0, cycles = 0, reused = 0;
		var modes = [NativeVideoRenderPreference.FORCE_NATIVE_RGBA_TEXTURE,
			NativeVideoRenderPreference.FORCE_CPU_UPLOAD, NativeVideoRenderPreference.FORCE_DIRECT_YUV,
			NativeVideoRenderPreference.FORCE_GPU_COMPOSITE];
		for (mode in modes) {
			NativeVideoRenderSelector.preference = mode;
			var result = NativeRendererOwnershipOracle.runExtended(host, function(runtime, root, check) {
				var context:GLRenderContext = cast runtime.getTextureGenerationContext();
				var engine = EngineNativeContextOwnershipOracle.extendScene(runtime, root, check);
				var video = NativeVideoContextOwnershipOracle.createExtension(runtime, root, check, mode,
					new Rectangle(64, 48, 32, 16), true);
				var canvas = new Canvas(); canvas.y = 48;
				canvas.graphics.beginFill(0x4488AA).drawRect(0, 0, 24, 16).endFill();
				canvas.graphics.beginFill(0xCCDD66).drawCircle(15, 8, 4).endFill();
				root.addChild(canvas); canvas.sync();
				var themes:Array<Theme> = [];
				for (i in 0...2) {
					var theme = new RecoveryTheme();
					theme.textureMode = i == 0 ? ThemeTextureMode.ATLAS : ThemeTextureMode.PAGED_ATLAS;
					themes.push(theme);
					var button = new Button(i == 0 ? "A" : "P", false);
					button.minWidth = 0; button.minHeight = 0; button.padding.setTo(0, 0, 0, 0);
					button.textFormat.size = 8;
					button.skinFactory = function(_) return theme.createStretchSkin("recovery/button", null, new Rectangle(3, 3, 8, 10), 14, 16);
					button.setSize(14, 16); button.x = 32 + i * 16; button.y = 48;
					root.addChild(button); button.validate();
				}
				function checkThemeBackings():Void {
					for (theme in themes) {
						var bundle = theme.textureCache.getBundle(runtime);
						check(bundle != null && bundle.textures.exists("recovery/button")
							&& (theme.textureMode == ThemeTextureMode.ATLAS ? bundle.atlas != null && bundle.tree == null : bundle.tree != null && bundle.atlas == null),
							"UI uses its real generated atlas/paged backing, not a fallback skin");
					}
				}
				checkThemeBackings();
				var lastShared = NanoVGCanvasRenderer.sharedResourcesByContext.get(context);
				var rawNames:Array<{id:Int, type:GLObjectType}> = [];
				var captures = 0;
				return {
					scope:"Combined GX, GXE meshes, NanoVG Canvas, atlas/paged UI and native video",
					prepareDraw:video.prepareDraw,
					snapshot:function() {
						var owned = engine.snapshot(); video.snapshot();
						lastShared = NanoVGCanvasRenderer.sharedResourcesByContext.get(context);
						check(lastShared != null && lastShared.handle != null, "Combined scene actually uses a NanoVG owner");
						rawNames = NativeNanoVGOwnershipOracle.names(lastShared.handle);
						check(rawNames.length >= 7, "NanoVG shader, geometry and font storage participate in the shared namespace");
						return owned;
					},
					producerNames:function() return rawNames.concat(video.producerNames()),
					checkRendered:function(pixels:BitmapData) {
						engine.checkRendered(pixels); video.checkRendered(pixels);
						check(pixels.getPixel32(4, 52) == 0xFF4488AA && pixels.getPixel32(15, 56) == 0xFFCCDD66,
							"Standalone Canvas pixels are present alongside 3D/video/UI");
						for (x in [33, 49]) {
							var pixel = pixels.getPixel32(x, 56);
							check(((pixel >> 8) & 255) > 100 && (pixel & 255) > 100, "Generated theme button has visible skin pixels");
						}
						capture(pixels, mode, "baseline");
					},
					checkLost:function() {
						engine.checkLost(); video.checkLost();
						check(lastShared.handle == null && lastShared.drawContext == null
							&& !NanoVGCanvasRenderer.sharedResourcesByContext.exists(context), "Combined loss abandons only its NanoVG owner");
						// Negative control: hide one producer for the first recovered frame,
						// without fabricating stale GPU handles or changing live ownership.
						if (Sys.getEnv("GRAPHAXE_COMBINED_HIDE_CANVAS") == "1") canvas.visible = false;
					},
					checkRestored:function() {
						if (!canvas.visible) {canvas.visible = true; canvas.sync();}
						engine.checkRestored(); video.checkRestored();
						checkThemeBackings();
						var shared = NanoVGCanvasRenderer.sharedResourcesByContext.get(context);
						check(shared != null && shared != lastShared && shared.handle != null, "NanoVG lazily rebuilds beside recovered 3D/video owners");
					},
					checkInvalidated:function() {
						engine.checkInvalidated(); video.checkInvalidated();
						check(!NanoVGCanvasRenderer.sharedResourcesByContext.exists(context), "Live reset retires the combined NanoVG cache");
						for (entry in rawNames) check(!NativeContextOwnershipOracle.live(entry.type, entry.id), "Live reset deletes raw NanoVG GPU storage");
					},
					checkDisposed:function() {
						engine.checkDisposed(); video.checkDisposed();
						check(!NanoVGCanvasRenderer.sharedResourcesByContext.exists(context), "Combined device disposal releases NanoVG shared state");
					},
					abandon:function() {
						NanoVGCanvasRenderer.abandonSharedResources(context);
						video.abandon(); engine.abandon();
						for (theme in themes) theme.invalidateTextureCache();
					},
					afterDraw:function(pixels:BitmapData) {
						if (captures++ == 1) capture(pixels, mode, "restored");
					}
				};
			});
			profiles.push({mode:mode, result:result});
			checks += result.assertions; cycles += result.cycles; reused += result.reusedNames;
			for (message in (cast result.errors:Array<String>)) errors.push(mode + ": " + message);
		}
		NativeVideoRenderSelector.preference = previous;
		return {success:errors.length == 0, assertions:checks, errors:errors, profiles:profiles, cycles:cycles,
			reusedNames:reused, physicalContextLoss:cycles == modes.length * 3,
			scope:"Combined native GX/GXE/Canvas/UI/video recovery; no sleep/wake or driver reset"};
	}

	static function capture(pixels:BitmapData, mode:NativeVideoRenderPreference, suffix:String):Void {
		var output = Sys.getEnv("GRAPHAXE_VIDEO_TEST_OUTPUT");
		sys.io.File.saveBytes(output + "/combined-" + mode + "-" + suffix + ".png", pixels.image.encode(ImageFileFormat.PNG));
	}
}

private class RecoveryTheme extends Theme {
	public override function buildTextureSkinSources():Array<ThemeSkinSource> {
		return super.buildTextureSkinSources().concat([
			new ThemeSkinSource("recovery/button", function() return new RoundRectSkin(14, 16, 0x2288AA, 1, 3))
		]);
	}
}
#end
