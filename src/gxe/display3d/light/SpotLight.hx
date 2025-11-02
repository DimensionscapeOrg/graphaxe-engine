package gxe.display3d.light;

import gxe.utils.MathUtil;

/**
 * Cone-shaped light emitted from a world-space position along local negative `Z`.
 */
class SpotLight extends PointLight
{
	private static inline var DEFAULT_INNER_ANGLE:Float = 0.39269908169872414;
	private static inline var DEFAULT_OUTER_ANGLE:Float = 0.6283185307179586;

	/** Full-bright cone angle in radians. */
	public var innerAngle(get, set):Float;
	/** Outer cone angle in radians where light reaches zero contribution. */
	public var outerAngle(get, set):Float;

	private var _innerAngle:Float = DEFAULT_INNER_ANGLE;
	private var _outerAngle:Float = DEFAULT_OUTER_ANGLE;

	/**
	 * Creates a cone-shaped spotlight.
	 *
	 * @param color RGB light color.
	 * @param intensity Brightness multiplier.
	 * @param range Maximum effective range.
	 * @param innerAngle Fully lit cone angle in radians.
	 * @param outerAngle Outer cone angle in radians where contribution reaches zero.
	 * @param falloff Falloff exponent applied inside the range.
	 */
	public function new(color:Int = 0xFFFFFF, intensity:Float = 1.0, range:Float = 1000.0, innerAngle:Float = DEFAULT_INNER_ANGLE, outerAngle:Float = DEFAULT_OUTER_ANGLE,
			falloff:Float = 2.0)
	{
		super(color, intensity, range, falloff);
		_outerAngle = sanitizeAngle(outerAngle);
		_innerAngle = innerAngle >= 0.0 ? MathUtil.clamp(innerAngle, 0.0, _outerAngle) : 0.0;
	}

	private inline function get_innerAngle():Float
	{
		return _innerAngle;
	}

	private function set_innerAngle(value:Float):Float
	{
		var resolved = value >= 0.0 ? MathUtil.clamp(value, 0.0, _outerAngle) : 0.0;
		if (_innerAngle == resolved) return resolved;
		_innerAngle = resolved;
		invalidate();
		return resolved;
	}

	private inline function get_outerAngle():Float
	{
		return _outerAngle;
	}

	private function set_outerAngle(value:Float):Float
	{
		var resolved = sanitizeAngle(value);
		if (_outerAngle == resolved) return resolved;
		_outerAngle = resolved;
		if (_innerAngle > _outerAngle) _innerAngle = _outerAngle;
		invalidate();
		return resolved;
	}

	private static inline function sanitizeAngle(value:Float):Float
	{
		return MathUtil.clamp(value, 0.0, Math.PI);
	}
}
