package gxe.utils;

/**
 * Small seeded pseudorandom generator for gameplay-facing code.
 *
 * This mirrors the useful, architecture-agnostic parts of Flixel's random
 * toolbox without pulling in any object or renderer assumptions.
 */
class Random
{
	public static var shared(default, null):Random = new Random();

	public var initialSeed(default, set):Int = 1;
	public var currentSeed(get, set):Int;

	private static inline var MULTIPLIER:Float = 48271.0;
	private static inline var MODULUS:Int = MathUtil.MAX_VALUE_INT;

	private var hasFloatNormalSpare:Bool = false;
	private var floatNormalRand1:Float = 0.0;
	private var floatNormalRand2:Float = 0.0;
	private var floatNormalRho:Float = 0.0;
	private var internalSeed:Float = 1.0;

	/**
	 * Creates a seeded pseudorandom generator.
	 *
	 * @param initialSeed Optional starting seed. When omitted, a random valid seed is generated.
	 */
	public function new(?initialSeed:Int)
	{
		if (initialSeed != null)
		{
			this.initialSeed = initialSeed;
		}
		else
		{
			resetInitialSeed();
		}
	}

	/**
	 * Replaces the initial/current seed with a fresh random valid seed.
	 *
	 * @return The newly generated seed.
	 */
	public inline function resetInitialSeed():Int
	{
		return initialSeed = rangeBound(Std.int(Math.random() * MathUtil.MAX_VALUE_INT));
	}

	/**
	 * Generates an integer within an inclusive range.
	 *
	 * @param min Minimum allowed value.
	 * @param max Maximum allowed value.
	 * @param excludes Optional values that should be skipped.
	 * @return Random integer in the requested range.
	 */
	public function int(min:Int = 0, max:Int = MathUtil.MAX_VALUE_INT, ?excludes:Array<Int>):Int
	{
		if (min == 0 && max == MathUtil.MAX_VALUE_INT && excludes == null)
		{
			return Std.int(generate());
		}
		if (min == max)
		{
			return min;
		}
		if (min > max)
		{
			var swap = min;
			min = max;
			max = swap;
		}

		if (excludes == null)
		{
			return Math.floor(min + generate() / MODULUS * (max - min + 1));
		}

		var result:Int = 0;
		do
		{
			result = Math.floor(min + generate() / MODULUS * (max - min + 1));
		}
		while (excludes.indexOf(result) >= 0);

		return result;
	}

	/**
	 * Generates a floating-point value within a range.
	 *
	 * @param min Minimum allowed value.
	 * @param max Maximum allowed value.
	 * @param excludes Optional exact values that should be skipped.
	 * @return Random float in the requested range.
	 */
	public function float(min:Float = 0.0, max:Float = 1.0, ?excludes:Array<Float>):Float
	{
		if (min == 0.0 && max == 1.0 && excludes == null)
		{
			return generate() / MODULUS;
		}
		if (min == max)
		{
			return min;
		}
		if (min > max)
		{
			var swap = min;
			min = max;
			max = swap;
		}

		var result:Float = 0.0;
		if (excludes == null)
		{
			result = min + (generate() / MODULUS) * (max - min);
		}
		else
		{
			do
			{
				result = min + (generate() / MODULUS) * (max - min);
			}
			while (excludes.indexOf(result) >= 0);
		}

		return result;
	}

	/**
	 * Generates a normally distributed floating-point value.
	 *
	 * @param mean Distribution center.
	 * @param stdDev Standard deviation.
	 * @return Random sample from the configured normal distribution.
	 */
	public function floatNormal(mean:Float = 0.0, stdDev:Float = 1.0):Float
	{
		if (hasFloatNormalSpare)
		{
			hasFloatNormalSpare = false;
			return mean + stdDev * floatNormalRho * floatNormalRand2;
		}

		hasFloatNormalSpare = true;
		var theta = Math.PI * 2.0 * (generate() / MODULUS);
		floatNormalRho = Math.sqrt(-2.0 * Math.log(1.0 - (generate() / MODULUS)));
		floatNormalRand1 = Math.cos(theta);
		floatNormalRand2 = Math.sin(theta);
		return mean + stdDev * floatNormalRho * floatNormalRand1;
	}

	/**
	 * Generates a boolean outcome using a percentage chance.
	 *
	 * @param chance Percentage chance that the result is `true`.
	 * @return Random boolean.
	 */
	public inline function bool(chance:Float = 50.0):Bool
	{
		return float(0.0, 100.0) < chance;
	}

	/**
	 * Generates either `1` or `-1` using a percentage chance.
	 *
	 * @param chance Percentage chance that the result is `1`.
	 * @return `1` or `-1`.
	 */
	public inline function sign(chance:Float = 50.0):Int
	{
		return bool(chance) ? 1 : -1;
	}

	/**
	 * Chooses an index from a weight array.
	 *
	 * @param weights Per-item weights.
	 * @return Selected index, or `-1` when the array is empty.
	 */
	public function weightedPick(weights:Array<Float>):Int
	{
		if (weights == null || weights.length == 0) return -1;

		var totalWeight = 0.0;
		for (weight in weights)
		{
			totalWeight += weight;
		}

		totalWeight = float(0.0, totalWeight);
		for (i in 0...weights.length)
		{
			if (totalWeight < weights[i]) return i;
			totalWeight -= weights[i];
		}

		return weights.length - 1;
	}

	/**
	 * Picks an object from an array, optionally using weights and index bounds.
	 *
	 * This is an alias for `pick()`.
	 *
	 * @param objects Source array.
	 * @param weights Optional weight array aligned to `objects`.
	 * @param startIndex Inclusive lower bound.
	 * @param endIndex Inclusive upper bound.
	 * @return Selected object, or `null` when the array is empty.
	 */
	public function getObject<T>(objects:Array<T>, ?weights:Array<Float>, startIndex:Int = 0, ?endIndex:Null<Int>):Null<T>
	{
		return pick(objects, weights, startIndex, endIndex);
	}

	/**
	 * Picks an object from an array, optionally using weights and index bounds.
	 *
	 * @param objects Source array.
	 * @param weights Optional weight array aligned to `objects`.
	 * @param startIndex Inclusive lower bound.
	 * @param endIndex Inclusive upper bound.
	 * @return Selected object, or `null` when the array is empty.
	 */
	public function pick<T>(objects:Array<T>, ?weights:Array<Float>, startIndex:Int = 0, ?endIndex:Null<Int>):Null<T>
	{
		if (objects == null || objects.length == 0) return null;

		if (weights == null)
		{
			weights = [for (_ in 0...objects.length) 1.0];
		}

		if (endIndex == null)
		{
			endIndex = objects.length - 1;
		}

		startIndex = Std.int(MathUtil.bound(startIndex, 0, objects.length - 1));
		endIndex = Std.int(MathUtil.bound(endIndex, 0, objects.length - 1));
		if (endIndex < startIndex)
		{
			var swap = startIndex;
			startIndex = endIndex;
			endIndex = swap;
		}
		if (endIndex > weights.length - 1)
		{
			endIndex = weights.length - 1;
		}

		var slice = [for (i in startIndex...endIndex + 1) weights[i]];
		return objects[startIndex + weightedPick(slice)];
	}

	/**
	 * Shuffles an array in place.
	 *
	 * @param array Array to shuffle.
	 */
	public function shuffle<T>(array:Array<T>):Void
	{
		var maxValidIndex = array.length - 1;
		for (i in 0...maxValidIndex)
		{
			var j = int(i, maxValidIndex);
			var temp = array[i];
			array[i] = array[j];
			array[j] = temp;
		}
	}

	private inline function generate():Float
	{
		return internalSeed = (internalSeed * MULTIPLIER) % MODULUS;
	}

	private inline function set_initialSeed(value:Int):Int
	{
		return initialSeed = currentSeed = rangeBound(value);
	}

	private inline function get_currentSeed():Int
	{
		return Std.int(internalSeed);
	}

	private inline function set_currentSeed(value:Int):Int
	{
		// The second of a pair of normal numbers, if one is kept, is of the seed before
		hasFloatNormalSpare = false;
		return Std.int(internalSeed = rangeBound(value));
	}

	private static inline function rangeBound(value:Int):Int
	{
		return Std.int(MathUtil.bound(value, 1, MODULUS - 1));
	}
}
