package;

import gx.display.RenderViewMode;
import gx.display.Sprite;
import gx.events.EnterFrameEvent;
import gx.events.Event;
import gx.textures.Texture;
import gxe.display3d.Model3D;
import gxe.display3d.View3D;
import gxe.display3d.light.DirectionalLight;
import haxe.io.Bytes;
import ship.assets.Assets;

/** A model from a GLB file, turning in the light. **/
class Main extends Sprite
{
	private var view:View3D;
	private var ship:Model3D;

	public function new()
	{
		super();
		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
	}

	private function onAddedToStage(_:Event):Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);

		view = new View3D(960.0, 540.0);
		view.renderViewMode = RenderViewMode.DIRECT;
		view.stage3D.clearColor = 0x0B121C;
		view.stage3D.clearAlpha = 1.0;
		view.stage3D.ambientLightColor = 0xC8DCFF;
		view.stage3D.ambientLightIntensity = 0.45;
		view.camera.z = -520.0;
		addChild(view);

		var light = new DirectionalLight(0xFFF4E0, 1.3);
		light.rotationX = 0.9;
		light.rotationY = -0.4;
		view.add3DChild(light);

		// The model names its picture, ship.png, so that is loaded first and handed over when it is asked for.
		runtime.assets.load(Assets.models.shippng, function(picture:Texture)
		{
			runtime.assets.load(Assets.models.ship, function(bytes:Bytes)
			{
				ship = Model3D.fromGlbBytes(bytes, picture, 0xFFFFFF, "models/ship.glb", function(_:String):Texture return picture);
				ship.z = 720.0;
				ship.scaleX = ship.scaleY = ship.scaleZ = 560.0;
				ship.rotationX = -0.5;
				ship.rotationZ = Math.PI; // glTF's Y points up, and the engine's points down
				view.add3DChild(ship);
				addEventListener(Event.ENTER_FRAME, onEnterFrame);
			}, onError);
		}, onError);
	}

	private function onEnterFrame(event:Event):Void
	{
		var frame:EnterFrameEvent = cast event;
		ship.rotationY += frame.passedTime * 0.6;
	}

	private function onError(error:Dynamic):Void
	{
		trace("The ship couldn't be loaded: " + error);
	}
}
