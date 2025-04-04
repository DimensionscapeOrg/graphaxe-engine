package gxe.utils;

import gx.math.Point;

/**
 * Small object-agnostic motion helpers for gameplay code.
 */
class MotionUtil
{
	/**
	 * Computes the next per-axis velocity using acceleration, drag, and max speed.
	 *
	 * @param velocity Current axis velocity.
	 * @param acceleration Current axis acceleration.
	 * @param drag Current drag value.
	 * @param maxVelocity Maximum allowed speed magnitude.
	 * @param elapsed Elapsed frame time in seconds.
	 * @return Updated axis velocity.
	 */
	public static function computeAxisVelocity(
		velocity:Float,
		acceleration:Float,
		drag:Float,
		maxVelocity:Float,
		elapsed:Float
	):Float
	{
		if (acceleration != 0.0)
		{
			velocity += acceleration * elapsed;
		}
		else if (drag != 0.0)
		{
			var dragDelta = drag * elapsed;
			if (velocity > dragDelta)
			{
				velocity -= dragDelta;
			}
			else if (velocity < -dragDelta)
			{
				velocity += dragDelta;
			}
			else
			{
				velocity = 0.0;
			}
		}

		if (maxVelocity > 0.0)
		{
			if (velocity > maxVelocity) velocity = maxVelocity;
			else if (velocity < -maxVelocity) velocity = -maxVelocity;
		}

		return velocity;
	}

	/**
	 * Converts a heading in radians and speed into a 2D velocity vector.
	 *
	 * @param radians Heading angle in radians.
	 * @param speed Velocity magnitude.
	 * @param out Optional point to reuse.
	 * @return Velocity vector.
	 */
	public static inline function velocityFromRadians(radians:Float, speed:Float, ?out:Point):Point
	{
		if (out == null) out = new Point();
		return out.setTo(Math.cos(radians) * speed, Math.sin(radians) * speed);
	}

	/**
	 * Converts a heading in degrees and speed into a 2D velocity vector.
	 *
	 * @param degrees Heading angle in degrees.
	 * @param speed Velocity magnitude.
	 * @param out Optional point to reuse.
	 * @return Velocity vector.
	 */
	public static inline function velocityFromDegrees(degrees:Float, speed:Float, ?out:Point):Point
	{
		return velocityFromRadians(MathUtil.toRadians(degrees), speed, out);
	}
}
