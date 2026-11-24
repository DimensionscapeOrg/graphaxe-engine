package gxe.particles;

import gxe.utils.Random;

/**
 * A number, or anything between two: each particle takes its own. Written in code as a number or a pair.
 *
 * ```haxe
 * emitter.start.life = 0.5;
 * emitter.start.speed = [120, 260];
 * ```
 */
abstract ParticleRange(ParticleRangeLimits) from ParticleRangeLimits
{
	/** The least it is. */
	public var min(get, never):Float;
	/** The most it is. */
	public var max(get, never):Float;

	/**
	 * Creates a range.
	 *
	 * @param min The least it is.
	 * @param max The most it is.
	 */
	public inline function new(min:Float, max:Float)
	{
		this = new ParticleRangeLimits(min, max);
	}

	/** The range as a single number. */
	@:from
	public static inline function ofNumber(value:Float):ParticleRange
	{
		return new ParticleRange(value, value);
	}

	/** The range between the first number and the last. */
	@:from
	public static function ofNumbers(values:Array<Float>):ParticleRange
	{
		return new ParticleRange(values[0], values[values.length - 1]);
	}

	/** A number from the range. */
	public inline function pick(random:Random):Float
	{
		return this.min == this.max ? this.min : this.min + (this.max - this.min) * random.float();
	}

	private inline function get_min():Float
	{
		return this.min;
	}

	private inline function get_max():Float
	{
		return this.max;
	}
}

private class ParticleRangeLimits
{
	public final min:Float;
	public final max:Float;

	public function new(min:Float, max:Float)
	{
		this.min = min;
		this.max = max;
	}
}
