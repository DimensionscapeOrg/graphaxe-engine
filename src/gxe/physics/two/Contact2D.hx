package gxe.physics.two;

import gx.math.Point;

/**
 * Shared 2D contact payload for begin/end events.
 */
class Contact2D
{
	public var world:World2D = null;
	public var bodyA:Body2D = null;
	public var bodyB:Body2D = null;
	public var shapeA:Shape2D = null;
	public var shapeB:Shape2D = null;
	public var point(default, null):Point;
	public var normal(default, null):Point;
	public var pointCount:Int = 0;

	public function new()
	{
		point = new Point();
		normal = new Point();
	}

	public function set(world:World2D, bodyA:Body2D, bodyB:Body2D, shapeA:Shape2D, shapeB:Shape2D, pointX:Float = 0.0, pointY:Float = 0.0, normalX:Float = 0.0, normalY:Float = 0.0, pointCount:Int = 0):Contact2D
	{
		this.world = world;
		this.bodyA = bodyA;
		this.bodyB = bodyB;
		this.shapeA = shapeA;
		this.shapeB = shapeB;
		this.point.setTo(pointX, pointY);
		this.normal.setTo(normalX, normalY);
		this.pointCount = pointCount;
		return this;
	}
}
