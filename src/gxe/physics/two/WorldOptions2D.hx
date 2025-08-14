package gxe.physics.two;

import gx.math.Point;

/**
 * Shared world creation options for 2D physics.
 */
class WorldOptions2D
{
	public var backend:PhysicsBackendKind2D;
	public var gravity(default, null):Point;
	public var allowSleep:Bool;
	public var continuousCollision:Bool;
	@:dox(hide) public var haxeVelocityIterations:Int;
	@:dox(hide) public var haxePositionIterations:Int;
	@:dox(hide) public var nativeSubSteps:Int;

	public function new()
	{
		backend = PhysicsBackendKind2D.AUTO;
		gravity = new Point(0.0, 0.0);
		allowSleep = true;
		continuousCollision = true;
		haxeVelocityIterations = 8;
		haxePositionIterations = 3;
		nativeSubSteps = 4;
	}

	public function clone():WorldOptions2D
	{
		var copy = new WorldOptions2D();
		copy.backend = backend;
		copy.gravity.copyFrom(gravity);
		copy.allowSleep = allowSleep;
		copy.continuousCollision = continuousCollision;
		copy.haxeVelocityIterations = haxeVelocityIterations;
		copy.haxePositionIterations = haxePositionIterations;
		copy.nativeSubSteps = nativeSubSteps;
		return copy;
	}

	public function setGravity(x:Float, y:Float):WorldOptions2D
	{
		gravity.setTo(x, y);
		return this;
	}
}
