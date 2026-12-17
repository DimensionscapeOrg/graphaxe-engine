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
		roomByRoom();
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

	/** SCREEN_BY_SCREEN shows the room that the target is in, however it got there and however the camera moves. **/
	static function roomByRoom():Void
	{
		var camera = new Camera2D(0.0, 0.0, 320.0, 180.0);
		var target = new Target(100.0, 100.0);
		var follow = new CameraFollow2D(camera).follow(target, SCREEN_BY_SCREEN);
		function expect(x:Float, y:Float, label:String):Void
		{
			check(Math.abs(camera.scrollX - x) < 0.5 && Math.abs(camera.scrollY - y) < 0.5, '$label: ${camera.scrollX}, ${camera.scrollY}, not $x, $y');
		}
		function frames(count:Int):Void
		{
			for (_ in 0...count) follow.update(FRAME);
		}

		target.x = 310.0;
		frames(3);
		expect(0.0, 0.0, "it stays while a part of the target is still in the room");
		target.x = 320.0;
		frames(3);
		expect(320.0, 0.0, "and moves on once it has left");
		target.x = 300.0;
		frames(3);
		expect(320.0, 0.0, "the same the other way");
		target.x = 280.0;
		target.y = -40.0;
		frames(3);
		expect(0.0, -180.0, "where it leaves by a corner");

		target.x = 1000.0;
		target.y = 700.0;
		follow.snapToTarget();
		expect(960.0, 540.0, "a jump of several rooms takes one step");

		follow.followLerp = 0.1;
		target.x = 1300.0;
		frames(200);
		expect(1280.0, 540.0, "a camera that glides ends at the room next door");

		follow.followLerp = 1.0;
		camera.setScrollBounds(0.0, 1500.0, 0.0, 720.0);
		target.x = 2000.0;
		frames(60);
		target.x = 1000.0;
		frames(2);
		expect(960.0, 540.0, "it doesn't count the frames that the target was out of bounds");

		camera.zoom = 2.0;
		target.x = 100.0;
		target.y = 100.0;
		frames(3);
		check(camera.viewLeft <= 100.0 && camera.viewRight > 100.0 && camera.viewTop <= 100.0 && camera.viewBottom > 100.0,
			'zoomed in, rooms are as big as the view: ${camera.viewLeft}, ${camera.viewTop}');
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
