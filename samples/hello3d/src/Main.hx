package;

import hello3d.assets.Assets;
import haxe.io.Bytes;
import haxe.io.Path;
import gx.display.Quad;
import gx.display.RenderViewMode;
import gx.display.Sprite;
import gx.events.EnterFrameEvent;
import gx.events.Event;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gxe.display3d.BillboardMode;
import gxe.display3d.light.DirectionalLight;
import gxe.display3d.Image3D;
import gxe.display3d.Model3D;
import gxe.display3d.Surface;
import gxe.display3d.View3D;

class Main extends Sprite
{
	private static inline var STAGE_WIDTH:Float = 960.0;
	private static inline var STAGE_HEIGHT:Float = 540.0;
	private static inline var FALLBACK_CUBE_OBJ:String = "
v -80 -80 -80
v 80 -80 -80
v 80 80 -80
v -80 80 -80
v -80 -80 80
v 80 -80 80
v 80 80 80
v -80 80 80
f 1 2 3 4
f 5 6 7 8
f 1 5 8 4
f 2 6 7 3
f 4 3 7 8
f 1 2 6 5
";

	private var pulseBar:Quad;
	private var beacon:Image3D;
	private var model:Model3D;
	private var modelAccent:Quad;
	private var surface:Surface;
	private var time:Float = 0.0;
	private var view3D:View3D;

	public function new()
	{
		super();
		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
	}

	private function onAddedToStage(_):Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		build();
		addEventListener(Event.ENTER_FRAME, onEnterFrame);
	}

	private function build():Void
	{
		addChild(new Quad(STAGE_WIDTH, STAGE_HEIGHT, 0x07131B));

		var panelShadow = new Quad(712.0, 432.0, 0x03070A);
		panelShadow.x = 124.0;
		panelShadow.y = 58.0;
		panelShadow.alpha = 0.45;
		addChild(panelShadow);

		var panel = new Quad(704.0, 424.0, 0x0C1420);
		panel.x = 120.0;
		panel.y = 54.0;
		addChild(panel);

		view3D = new View3D(680.0, 400.0);
		view3D.x = 132.0;
		view3D.y = 66.0;
		view3D.renderViewMode = RenderViewMode.DIRECT;
		view3D.stage3D.clearColor = 0x0A1020;
		view3D.stage3D.clearAlpha = 1.0;
		view3D.stage3D.ambientLightColor = 0xD8E6FF;
		view3D.stage3D.ambientLightIntensity = 0.34;
		view3D.camera.x = 0.0;
		view3D.camera.y = 0.0;
		view3D.camera.z = -520.0;
		addChild(view3D);

		var keyLight = new DirectionalLight(0xFFF1D8, 1.25);
		keyLight.rotationX = -0.95;
		keyLight.rotationY = -0.35;
		view3D.add3DChild(keyLight);

		loadShipModel();

		beacon = new Image3D(Texture.fromColor(16, 16, 0x7FD8FF), 72.0, 72.0);
		beacon.billboardMode = BillboardMode.FULL;
		beacon.x = 500.0;
		beacon.y = 110.0;
		beacon.z = 700.0;
		view3D.add3DChild(beacon);

		surface = new Surface(buildConsoleSurface(), 180.0, 104.0);
		surface.x = 88.0;
		surface.y = 92.0;
		surface.z = 420.0;
		surface.rotationY = -0.42;
		surface.continuous = true;
		view3D.add3DChild(surface);

		var overlayRail = new Quad(12.0, 424.0, 0x61D39C);
		overlayRail.x = 120.0;
		overlayRail.y = 54.0;
		addChild(overlayRail);

		var overlayAccent = new Quad(172.0, 28.0, 0xA2E0FF);
		overlayAccent.x = 152.0;
		overlayAccent.y = 442.0;
		overlayAccent.alpha = 0.85;
		addChild(overlayAccent);

		modelAccent = new Quad(180.0, 6.0, 0xFFB347);
		modelAccent.x = 408.0;
		modelAccent.y = 442.0;
		modelAccent.alpha = 0.35;
		addChild(modelAccent);
	}

	private function buildConsoleSurface():Sprite
	{
		var root = new Sprite();
		var background = new Quad(180.0, 104.0, 0x112230);
		root.addChild(background);

		var frame = new Quad(180.0, 6.0, 0x2D4A63);
		root.addChild(frame);

		var line1 = new Quad(136.0, 10.0, 0x244157);
		line1.x = 20.0;
		line1.y = 26.0;
		root.addChild(line1);

		var line2 = new Quad(112.0, 10.0, 0x1B3447);
		line2.x = 20.0;
		line2.y = 46.0;
		root.addChild(line2);

		pulseBar = new Quad(52.0, 14.0, 0x63D7A6);
		pulseBar.x = 20.0;
		pulseBar.y = 72.0;
		root.addChild(pulseBar);

		return root;
	}

	private function onEnterFrame(event:Event):Void
	{
		var enterFrame:EnterFrameEvent = cast event;
		time += enterFrame.passedTime;

		if (model != null)
		{
			model.rotationY += enterFrame.passedTime * 0.75;
			model.rotationX = -0.18 + Math.sin(time * 0.75) * 0.18;
		}
		beacon.y = 110.0 + Math.sin(time * 2.1) * 18.0;
		view3D.camera.x = Math.sin(time * 0.45) * 36.0;
		pulseBar.width = 52.0 + (Math.sin(time * 3.0) * 0.5 + 0.5) * 72.0;
		modelAccent.alpha = model != null ? 0.9 : 0.35 + (Math.sin(time * 4.0) * 0.5 + 0.5) * 0.4;
	}

	private function loadShipModel():Void
	{
		var activeRuntime = runtime;
		if (activeRuntime == null)
		{
			installFallbackModel();
			return;
		}

		activeRuntime.assets.load(Assets.models.shippng, function(texture:Texture)
		{
			loadShipGlb(activeRuntime, texture);
		}, function(_:Dynamic)
		{
			loadShipGlb(activeRuntime, null);
		});
	}

	private function loadShipGlb(activeRuntime:GraphaxeRuntime, ?texture:Texture):Void
	{
		activeRuntime.assets.load(Assets.models.ship, function(glbBytes:Bytes)
		{
			var fallbackTexture = texture != null ? texture : Texture.fromColor(8, 8, 0xFFB347);
			var loaded = Model3D.fromGlbBytes(glbBytes, fallbackTexture, 0xFFFFFF, "models/ship.glb", function(path:String):Texture
			{
				return matchesSampleTexturePath(path, "ship.png") ? texture : null;
			});
			if (loaded.getMeshes().length > 0)
			{
				installModel(loaded);
				return;
			}

			loadShipObj(activeRuntime, texture);
		}, function(_:Dynamic)
		{
			loadShipObj(activeRuntime, texture);
		});
	}

	private function loadShipObj(activeRuntime:GraphaxeRuntime, ?resolvedTexture:Texture):Void
	{
		activeRuntime.assets.load(Assets.models.shipobj, function(objText:String)
		{
			activeRuntime.assets.load(Assets.models.shipmtl, function(mtlText:String)
			{
				if (resolvedTexture != null)
				{
					installShipModel(objText, mtlText, resolvedTexture);
					return;
				}

				activeRuntime.assets.load(Assets.models.shippng, function(texture:Texture)
				{
					installShipModel(objText, mtlText, texture);
				}, function(_:Dynamic)
				{
					installShipModel(objText, mtlText, null);
				});
			}, function(_:Dynamic)
			{
				installShipModel(objText, null, resolvedTexture);
			});
		}, function(_:Dynamic)
		{
			installFallbackModel();
		});
	}

	private function installFallbackModel():Void
	{
		installModel(Model3D.fromObjString(FALLBACK_CUBE_OBJ, Texture.fromColor(8, 8, 0xFFB347), 0xFFFFFF, "fallback-cube.obj"));
	}

	private function installShipModel(objText:String, ?mtlText:String, ?texture:Texture):Void
	{
		var fallbackTexture = Texture.fromColor(8, 8, 0xFFB347);
		var loaded = Model3D.fromObjString(objText, texture != null ? texture : fallbackTexture, 0xFFFFFF, "models/ship.obj");
		if (mtlText != null)
		{
			loaded.applyMtlString(mtlText, function(path:String):Texture
			{
				return matchesSampleTexturePath(path, "ship.png") ? texture : null;
			});
		}
		installModel(loaded);
	}

	private function installModel(nextModel:Model3D):Void
	{
		if (nextModel == null) return;

		if (model != null)
		{
			view3D.remove3DChild(model);
			model.dispose();
		}

		model = nextModel;
		model.x = -140.0;
		model.y = 0.0;
		model.z = 720.0;
		model.scaleX = 330.0;
		model.scaleY = 330.0;
		model.scaleZ = 330.0;
		model.rotationX = -0.18;
		model.rotationY = Math.PI;
		model.rotationZ = Math.PI;
		view3D.add3DChild(model);
	}

	private static function matchesSampleTexturePath(path:String, expectedFile:String):Bool
	{
		if (path == null || expectedFile == null) return false;
		var normalized = StringTools.replace(path.toLowerCase(), "\\", "/");
		return Path.withoutDirectory(normalized) == expectedFile.toLowerCase();
	}
}
