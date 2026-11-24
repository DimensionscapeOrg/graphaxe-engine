package gxe.particles;

import gx.errors.ArgumentError;
import gx.motion.tween.Ease;
import haxe.ds.Vector;

/**
 * How a number changes over a particle's life: values at moments from 0 (born) to 1 (its end), eased between. It is
 * worked out once into a table, so reading it costs the same however it is shaped.
 */
class ParticleCurve
{
	private static inline var STEPS:Int = 128;

	private var table:Vector<Float>;

	/**
	 * Creates a curve.
	 *
	 * @param values Its values, at least one.
	 * @param times When each is reached, 0 to 1, rising; left out, they are evenly spread.
	 * @param ease How it goes from each value to the next; straight when left out.
	 */
	public function new(values:Array<Float>, ?times:Array<Float>, ease:Ease = Ease.LINEAR)
	{
		if (values == null || values.length == 0) throw new ArgumentError("A particle curve needs at least one value.");
		if (times != null && times.length != values.length) throw new ArgumentError("A particle curve needs a time for each of its values.");
		if (times != null)
		{
			for (index in 1...times.length)
			{
				if (times[index] < times[index - 1]) throw new ArgumentError("A particle curve's times must rise.");
			}
		}

		table = new Vector<Float>(STEPS + 2);
		var last = values.length - 1;
		for (step in 0...STEPS + 1)
		{
			var time = step / STEPS;
			var key = 0;
			while (key < last && timeOf(times, key + 1, last) <= time) key++;
			var from = timeOf(times, key, last);
			if (key == last || time <= from)
			{
				table[step] = values[key];
				continue;
			}
			var to = timeOf(times, key + 1, last);
			table[step] = values[key] + (values[key + 1] - values[key]) * Ease.apply(ease, (time - from) / (to - from));
		}
		// Reading the very end looks one entry past it
		table[STEPS + 1] = table[STEPS];
	}

	/** Its value `time` (0 to 1) through a life. */
	public inline function at(time:Float):Float
	{
		var place = time * STEPS;
		var step = Std.int(place);
		var value = table[step];
		return value + (table[step + 1] - value) * (place - step);
	}

	private static inline function timeOf(times:Array<Float>, key:Int, last:Int):Float
	{
		return times != null ? times[key] : (last == 0 ? 0.0 : key / last);
	}
}
