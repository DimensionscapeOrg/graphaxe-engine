package;

import gx.math.Rectangle;
import gxe.camera.Camera2D;
import gxe.camera.CameraFollow2D;
import gxe.camera.CameraFollowStyle2D;

/**
	What `CameraFollow2D` does when things change under it. `Smoke` has how it follows in the plain case. Run with
	`-cp tests -lib graphaxe-engine -main CameraFollowSmoke` on Neko.
**/
class CameraFollowSmoke
{
	static inline var FRAME:Float = 1.0 / 60.0;

	public static function main():Void
	{
		theZoneFitsTheCamera();
		aZoneOfTheGamesOwnStays();
		Sys.println("CameraFollowSmoke: passed");
	}

	/** A style's dead zone is a part of the camera's view, also of one that got its size, or was given, later. **/
	static function theZoneFitsTheCamera():Void
	{
		for (style in [LOCKON, PLATFORMER, TOPDOWN, TOPDOWN_TIGHT, SCREEN_BY_SCREEN, NO_DEAD_ZONE])
		{
			var target = new Target(1000.0, 700.0);
			var expected = new CameraFollow2D(new Camera2D(0.0, 0.0, 320.0, 180.0)).follow(target, style);
			expected.update(FRAME);

			var camera = new Camera2D();
			var resized = new CameraFollow2D(camera).follow(target, style);
			camera.setSize(320.0, 180.0);
			resized.update(FRAME);
			check(same(resized.deadzone, expected.deadzone), '$style after the camera got its size: ${resized.deadzone}, not ${expected.deadzone}');

			var given = new CameraFollow2D().follow(target, style).setCamera(new Camera2D(0.0, 0.0, 320.0, 180.0));
			given.snapToTarget();
			check(same(given.deadzone, expected.deadzone), '$style with a camera given later: ${given.deadzone}, not ${expected.deadzone}');
		}
	}

	/** One that the game set is not the style's to change. **/
	static function aZoneOfTheGamesOwnStays():Void
	{
		var camera = new Camera2D(0.0, 0.0, 320.0, 180.0);
		var follow = new CameraFollow2D(camera).follow(new Target(0.0, 0.0), TOPDOWN);
		follow.setDeadzone(10.0, 20.0, 30.0, 40.0);
		camera.setSize(640.0, 360.0);
		follow.update(FRAME);
		check(follow.deadzone.equals(new Rectangle(10.0, 20.0, 30.0, 40.0)), "one set by its numbers: " + follow.deadzone);

		follow.follow(follow.target, TOPDOWN);
		follow.deadzone.width = 7.0;
		camera.setSize(320.0, 180.0);
		follow.update(FRAME);
		check(follow.deadzone.width == 7.0, "one changed in place: " + follow.deadzone);

		follow.follow(follow.target, TOPDOWN).clearDeadzone();
		camera.setSize(640.0, 360.0);
		follow.update(FRAME);
		check(follow.deadzone == null, "none: " + follow.deadzone);

		follow.follow(follow.target, TOPDOWN);
		follow.deadzone = null;
		camera.setSize(320.0, 180.0);
		follow.update(FRAME);
		check(follow.deadzone == null, "and none by assignment: " + follow.deadzone);
	}

	static function same(a:Rectangle, b:Rectangle):Bool
	{
		return a == null ? b == null : b != null && a.equals(b);
	}

	static function check(condition:Bool, label:String):Void
	{
		if (!condition) throw label;
	}
}

private class Target
{
	public var x:Float;
	public var y:Float;
	public var width:Float = 32.0;
	public var height:Float = 32.0;

	public function new(x:Float, y:Float)
	{
		this.x = x;
		this.y = y;
	}
}
