package gxe.utils;

import gx.math.Vector3D;

/**
 * Small mutable-vector helper set for 3D gameplay and display math.
 */
class Vector3DUtil
{
	/**
	 * Returns the squared magnitude of a vector.
	 *
	 * @param value Vector to measure.
	 * @return Squared length, or `0` when the vector is `null`.
	 */
	public static inline function lengthSquared(value:Vector3D):Float
	{
		return value != null ? value.x * value.x + value.y * value.y + value.z * value.z : 0.0;
	}

	/**
	 * Returns the magnitude of a vector.
	 *
	 * @param value Vector to measure.
	 * @return Length, or `0` when the vector is `null`.
	 */
	public static inline function length(value:Vector3D):Float
	{
		return Math.sqrt(lengthSquared(value));
	}

	public static inline function distanceSquared(a:Vector3D, b:Vector3D):Float
	{
		if (a == null || b == null) return 0.0;
		var dx = b.x - a.x;
		var dy = b.y - a.y;
		var dz = b.z - a.z;
		return dx * dx + dy * dy + dz * dz;
	}

	public static inline function distance(a:Vector3D, b:Vector3D):Float
	{
		return Math.sqrt(distanceSquared(a, b));
	}

	public static inline function dot(a:Vector3D, b:Vector3D):Float
	{
		return (a != null && b != null) ? a.x * b.x + a.y * b.y + a.z * b.z : 0.0;
	}

	/**
	 * Adds two vectors, optionally reusing an output vector.
	 *
	 * @param a First vector.
	 * @param b Second vector.
	 * @param out Optional vector to reuse.
	 * @return Sum vector.
	 */
	public static function add(a:Vector3D, b:Vector3D, ?out:Vector3D):Vector3D
	{
		if (out == null) out = new Vector3D();
		if (a == null && b == null) return out.setTo(0.0, 0.0, 0.0);
		if (a == null) return out.copyFrom(b);
		if (b == null) return out.copyFrom(a);
		return out.setTo(a.x + b.x, a.y + b.y, a.z + b.z);
	}

	/**
	 * Subtracts one vector from another, optionally reusing an output vector.
	 *
	 * @param a Minuend vector.
	 * @param b Subtrahend vector.
	 * @param out Optional vector to reuse.
	 * @return Difference vector.
	 */
	public static function subtract(a:Vector3D, b:Vector3D, ?out:Vector3D):Vector3D
	{
		if (out == null) out = new Vector3D();
		if (a == null && b == null) return out.setTo(0.0, 0.0, 0.0);
		if (a == null) return out.setTo(-b.x, -b.y, -b.z);
		if (b == null) return out.copyFrom(a);
		return out.setTo(a.x - b.x, a.y - b.y, a.z - b.z);
	}

	/**
	 * Normalizes a vector to a target length.
	 *
	 * @param value Vector to normalize.
	 * @param thickness Desired output length.
	 * @param out Optional vector to reuse.
	 * @return Normalized vector, or zero vector when the input has negligible length.
	 */
	public static function normalize(value:Vector3D, thickness:Float = 1.0, ?out:Vector3D):Vector3D
	{
		if (out == null) out = new Vector3D();
		if (value == null) return out.setTo(0.0, 0.0, 0.0);

		var currentLength = length(value);
		if (currentLength <= MathUtil.EPSILON)
		{
			return out.setTo(0.0, 0.0, 0.0);
		}

		var scale = thickness / currentLength;
		return out.setTo(value.x * scale, value.y * scale, value.z * scale);
	}

	/**
	 * Computes a normalized direction vector from one point to another.
	 *
	 * @param from Source point.
	 * @param to Destination point.
	 * @param out Optional vector to reuse.
	 * @return Unit direction vector.
	 */
	public static function direction(from:Vector3D, to:Vector3D, ?out:Vector3D):Vector3D
	{
		return normalize(subtract(to, from, out), 1.0, out);
	}

	public static inline function equals(a:Vector3D, b:Vector3D, diff:Float = MathUtil.EPSILON):Bool
	{
		if (a == b) return true;
		if (a == null || b == null) return false;
		return MathUtil.equal(a.x, b.x, diff) && MathUtil.equal(a.y, b.y, diff) && MathUtil.equal(a.z, b.z, diff) && MathUtil.equal(a.w, b.w, diff);
	}
}
