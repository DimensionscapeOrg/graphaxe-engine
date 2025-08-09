package gxe.physics.two;

import gx.math.Point;

/**
 * Closest-hit raycast result.
 */
class RaycastHit2D
{
	public var body:Body2D = null;
	public var shape:Shape2D = null;
	public var point(default, null):Point;
	public var normal(default, null):Point;
	public var fraction:Float = 0.0;
	public var distance:Float = 0.0;

	public function new()
	{
		point = new Point();
		normal = new Point();
	}

	public function clear():RaycastHit2D
	{
		body = null;
		shape = null;
		point.setTo(0.0, 0.0);
		normal.setTo(0.0, 0.0);
		fraction = 0.0;
		distance = 0.0;
		return this;
	}

	public function set(body:Body2D, shape:Shape2D, pointX:Float, pointY:Float, normalX:Float, normalY:Float, fraction:Float, distance:Float):RaycastHit2D
	{
		this.body = body;
		this.shape = shape;
		this.point.setTo(pointX, pointY);
		this.normal.setTo(normalX, normalY);
		this.fraction = fraction;
		this.distance = distance;
		return this;
	}
}
