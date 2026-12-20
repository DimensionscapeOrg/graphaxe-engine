package;

import gxe.utils.Random;

/** The same seed gives the same numbers. Run with `-cp tests -lib graphaxe-engine -main RandomSmoke` on Neko. **/
class RandomSmoke
{
	public static function main():Void
	{
		// Normal numbers are made two at a time: the second is kept, and is of the seed before
		var expected = new Random(42);
		var first = expected.floatNormal();
		var second = expected.floatNormal();

		var random = new Random(7);
		random.floatNormal();
		random.currentSeed = 42;
		check(random.floatNormal() == first && random.floatNormal() == second, "a new current seed begins anew");

		random.floatNormal();
		random.initialSeed = 42;
		check(random.floatNormal() == first && random.floatNormal() == second, "a new initial seed too");

		random.floatNormal();
		random.resetInitialSeed();
		var reset = random.initialSeed;
		check(random.floatNormal() == new Random(reset).floatNormal(), "and one that it picks itself");
		Sys.println("RandomSmoke: passed");
	}

	static function check(condition:Bool, label:String):Void
	{
		if (!condition) throw label;
	}
}
