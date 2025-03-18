package gxe.utils;

/**
 * Small math helper set for common gameplay/controller shaping.
 *
 * This intentionally stays narrow and only holds helpers that are broadly
 * useful across engine-side members and samples.
 */
class MathUtil
{
	public static inline var MAX_VALUE_INT:Int = 0x7FFFFFFF;
	public static inline var MIN_VALUE_INT:Int = -0x80000000;
	public static inline var EPSILON:Float = 0.0000001;

	/**
	 * Clamps a value between a minimum and maximum.
	 *
	 * @param value Value to clamp.
	 * @param min Lower bound.
	 * @param max Upper bound.
	 * @return Clamped value.
	 */
	public static inline function clamp(value:Float, min:Float, max:Float):Float
	{
		return value < min ? min : (value > max ? max : value);
	}

	/**
	 * Clamps a value between optional bounds.
	 *
	 * @param value Value to clamp.
	 * @param min Optional lower bound.
	 * @param max Optional upper bound.
	 * @return Clamped value.
	 */
	public static inline function bound(value:Float, ?min:Float, ?max:Float):Float
	{
		var lowerBound:Float = (min != null && value < min) ? min : value;
		return (max != null && lowerBound > max) ? max : lowerBound;
	}

	/**
	 * Linearly interpolates between two values.
	 *
	 * @param a Start value.
	 * @param b End value.
	 * @param t Interpolation factor in the range `0..1`.
	 * @return Interpolated value.
	 */
	public static inline function lerp(a:Float, b:Float, t:Float):Float
	{
		return a + (b - a) * t;
	}

	public static function roundDecimal(value:Float, precision:Int):Float
	{
		var multiplier = 1.0;
		for (_ in 0...precision)
		{
			multiplier *= 10.0;
		}

		return Math.round(value * multiplier) / multiplier;
	}

	/**
	 * Converts a frame-based lerp value into a time-corrected elapsed-step blend.
	 *
	 * @param lerp Base per-frame interpolation amount.
	 * @param elapsed Elapsed frame time in seconds.
	 * @return Elapsed-corrected interpolation amount.
	 */
	public static function getElapsedLerp(lerp:Float, elapsed:Float):Float
	{
		return 1.0 - Math.pow(1.0 - lerp, elapsed * 60.0);
	}

	public static inline function inBounds(value:Float, min:Null<Float>, max:Null<Float>):Bool
	{
		return (min == null || value >= min) && (max == null || value <= max);
	}

	public static inline function isOdd(value:Float):Bool
	{
		return (Std.int(value) & 1) != 0;
	}

	public static inline function isEven(value:Float):Bool
	{
		return (Std.int(value) & 1) == 0;
	}

	public static function compare(a:Float, b:Float):Int
	{
		if (b > a) return -1;
		if (a > b) return 1;
		return 0;
	}

	public static inline function numericComparison(a:Float, b:Float):Int
	{
		return compare(a, b);
	}

	public static inline function maxAdd(value:Int, amount:Int, max:Int, min:Int = 0):Int
	{
		return Std.int(bound(value + amount, min, max));
	}

	/**
	 * Wraps an integer into an inclusive range.
	 *
	 * @param value Value to wrap.
	 * @param min Inclusive minimum.
	 * @param max Inclusive maximum.
	 * @return Wrapped value.
	 */
	public static function wrapInt(value:Int, min:Int, max:Int):Int
	{
		if (min > max)
		{
			var swap = min;
			min = max;
			max = swap;
		}

		var range = max - min + 1;
		if (range <= 0) return min;
		if (value < min) return max - Std.int(mod(min - value - 1, range));
		if (value > max) return min + Std.int(mod(value - max - 1, range));
		return value;
	}

	/**
	 * Remaps a value from one range into another.
	 *
	 * @param value Input value.
	 * @param start1 Input-range start.
	 * @param stop1 Input-range end.
	 * @param start2 Output-range start.
	 * @param stop2 Output-range end.
	 * @return Remapped value.
	 */
	public static function remapToRange(value:Float, start1:Float, stop1:Float, start2:Float, stop2:Float):Float
	{
		return start2 + (value - start1) * ((stop2 - start2) / (stop1 - start1));
	}

	public static inline function dotProduct(ax:Float, ay:Float, bx:Float, by:Float):Float
	{
		return ax * bx + ay * by;
	}

	public static inline function vectorLength(dx:Float, dy:Float):Float
	{
		return Math.sqrt(dx * dx + dy * dy);
	}

	/**
	 * Wraps a radian angle into the range `(-PI, PI]`.
	 *
	 * @param value Angle in radians.
	 * @return Wrapped angle in radians.
	 */
	public static function normalizeAngle(value:Float):Float
	{
		while (value <= -Math.PI) value += Math.PI * 2.0;
		while (value > Math.PI) value -= Math.PI * 2.0;
		return value;
	}

	/**
	 * Wraps a degree angle into the range `(-180, 180]`.
	 *
	 * @param value Angle in degrees.
	 * @return Wrapped angle in degrees.
	 */
	public static function wrapDegrees(value:Float):Float
	{
		while (value <= -180.0) value += 360.0;
		while (value > 180.0) value -= 360.0;
		return value;
	}

	public static inline function shortestAngle(value:Float):Float
	{
		return normalizeAngle(value);
	}

	public static inline function radiansFromOrigin(x:Float, y:Float):Float
	{
		return angleFromOrigin(x, y, false);
	}

	public static inline function degreesFromOrigin(x:Float, y:Float):Float
	{
		return angleFromOrigin(x, y, true);
	}

	public static inline function angleFromOrigin(x:Float, y:Float, asDegrees:Bool = false):Float
	{
		var angle = Math.atan2(y, x);
		return asDegrees ? toDegrees(angle) : angle;
	}

	/**
	 * Converts radians to degrees.
	 *
	 * @param radians Angle in radians.
	 * @return Angle in degrees.
	 */
	public static inline function toDegrees(radians:Float):Float
	{
		return radians * (180.0 / Math.PI);
	}

	/**
	 * Converts degrees to radians.
	 *
	 * @param degrees Angle in degrees.
	 * @return Angle in radians.
	 */
	public static inline function toRadians(degrees:Float):Float
	{
		return degrees * (Math.PI / 180.0);
	}

	public static inline function asDegreesValue(radians:Float):Float
	{
		return toDegrees(radians);
	}

	public static inline function asRadians(degrees:Float):Float
	{
		return toRadians(degrees);
	}

	public static inline function signOf(value:Float):Float
	{
		return value < 0.0 ? -1.0 : (value > 0.0 ? 1.0 : 0.0);
	}

	public static inline function equal(a:Float, b:Float, diff:Float = EPSILON):Bool
	{
		return Math.abs(a - b) <= diff;
	}

	public static inline function sameSign(a:Float, b:Float):Bool
	{
		return signOf(a) == signOf(b);
	}

	public static inline function signedPow(value:Float, exponent:Float):Float
	{
		return value < 0.0 ? -Math.pow(-value, exponent) : Math.pow(value, exponent);
	}

	public static inline function mod(a:Float, b:Float):Float
	{
		if (b == 0.0) return 0.0;
		var divisor = Math.abs(b);
		return a - divisor * Math.floor(a / divisor);
	}

	public static inline function smoothStep01(value:Float):Float
	{
		var clamped = clamp(value, 0.0, 1.0);
		return clamped * clamped * (3.0 - 2.0 * clamped);
	}

	/**
	 * Smoothly moves a value toward a target using exponential response.
	 *
	 * @param current Current value.
	 * @param target Target value.
	 * @param response Response rate where larger values converge faster.
	 * @param elapsed Elapsed frame time in seconds.
	 * @return Smoothed value.
	 */
	public static function smoothToward(current:Float, target:Float, response:Float, elapsed:Float):Float
	{
		var blend = 1.0 - Math.exp(-response * elapsed);
		return current + (target - current) * blend;
	}
}
