package;

import gx.math.Point;
import gx.math.Rectangle;
import gx.math.Vector3D;
import gx.utils.Color;
import gxe.flags.Axes;
import gxe.flags.CollisionMask;
import gxe.flags.Direction;
import gxe.utils.ArrayUtil;
import gxe.utils.CollisionUtil;
import gxe.utils.ColorUtil;
import gxe.utils.MathUtil;
import gxe.utils.MotionUtil;
import gxe.utils.SortUtil;
import gxe.utils.StringUtil;
import gxe.utils.Vector3DUtil;

/**
	The helpers in `gxe.utils` and `gxe.flags`, at their limits as well as in the middle. Run with
	`-cp tests -lib graphaxe-engine -main UtilitiesSmoke` on Neko.
**/
class UtilitiesSmoke
{
	public static function main():Void
	{
		numbers();
		angles();
		arrays();
		strings();
		colors();
		segments();
		motion();
		vectors();
		flags();
		Sys.println("UtilitiesSmoke: passed");
	}

	static function numbers():Void
	{
		same(MathUtil.clamp(-1.0, 0.0, 10.0), 0.0, "clamp below");
		same(MathUtil.clamp(4.0, 0.0, 10.0), 4.0, "clamp within");
		same(MathUtil.clamp(11.0, 0.0, 10.0), 10.0, "clamp above");
		same(MathUtil.bound(-5.0, 0.0), 0.0, "bound without a maximum");
		same(MathUtil.bound(5.0, null, 3.0), 3.0, "bound without a minimum");
		same(MathUtil.bound(500.0, 0.0), 500.0, "nothing holds it above");
		same(MathUtil.bound(-500.0, null, 3.0), -500.0, "or below");
		same(MathUtil.lerp(10.0, 20.0, 0.25), 12.5, "lerp");
		check(MathUtil.inBounds(3.0, 3.0, 3.0) && MathUtil.inBounds(9.0, 3.0, null) && MathUtil.inBounds(-9.0, null, 3.0), "bounds are within");
		check(!MathUtil.inBounds(2.9, 3.0, null) && !MathUtil.inBounds(3.1, null, 3.0), "what is past them isn't");

		same(MathUtil.roundDecimal(1.2345, 2), 1.23, "round down");
		same(MathUtil.roundDecimal(1.2355, 3), 1.236, "round up");
		same(MathUtil.roundDecimal(-1.26, 1), -1.3, "round below zero");
		same(MathUtil.roundDecimal(7.8, 0), 8.0, "round to a whole number");
		same(MathUtil.roundDecimal(123456789.129, 2), 123456789.13, "round what is more than an Int can hold in hundredths");
		same(MathUtil.roundDecimal(5000000000.25, 1), 5000000000.3, "and what is more than an Int on its own");

		check(MathUtil.isOdd(-3.0) && !MathUtil.isOdd(4.0) && MathUtil.isEven(0.0) && !MathUtil.isEven(5.0), "odd and even");
		check(MathUtil.compare(1.0, 2.0) == -1 && MathUtil.compare(2.0, 1.0) == 1 && MathUtil.compare(2.0, 2.0) == 0, "compare");
		check(SortUtil.byValues(SortUtil.ASCENDING, 1.0, 2.0) < 0 && SortUtil.byValues(SortUtil.DESCENDING, 1.0, 2.0) > 0, "either order");
		check(MathUtil.maxAdd(8, 5, 10) == 10 && MathUtil.maxAdd(2, -5, 10) == 0 && MathUtil.maxAdd(2, 5, 10) == 7, "maxAdd");

		var wrapped = [for (value in -4...8) MathUtil.wrapInt(value, 1, 3)];
		check(wrapped.join(" ") == "2 3 1 2 3 1 2 3 1 2 3 1", "wrapInt: " + wrapped);
		check(MathUtil.wrapInt(4, 3, 1) == 1, "with the limits swapped");
		same(MathUtil.mod(-1.0, 3.0), 2.0, "mod of a negative number");
		same(MathUtil.mod(7.0, -3.0), 1.0, "by a negative one");
		same(MathUtil.mod(7.0, 0.0), 0.0, "by nothing");
		same(MathUtil.remapToRange(5.0, 0.0, 10.0, 100.0, 0.0), 50.0, "onto a range that falls");

		check(MathUtil.signOf(-2.0) == -1.0 && MathUtil.signOf(0.0) == 0.0 && MathUtil.signOf(2.0) == 1.0, "signOf");
		check(MathUtil.sameSign(-1.0, -5.0) && !MathUtil.sameSign(-1.0, 5.0) && !MathUtil.sameSign(0.0, 5.0), "sameSign");
		same(MathUtil.signedPow(-3.0, 2.0), -9.0, "signedPow");
		check(MathUtil.equal(1.0, 1.05, 0.1) && !MathUtil.equal(1.0, 1.2, 0.1), "equal");
		same(MathUtil.smoothStep01(-1.0), 0.0, "smoothStep01 below");
		same(MathUtil.smoothStep01(0.25), 0.15625, "smoothStep01 within");
		same(MathUtil.smoothStep01(2.0), 1.0, "smoothStep01 above");

		// However the time is cut up, as much of the way is left
		same(MathUtil.getElapsedLerp(0.1, 1.0 / 60.0), 0.1, "a frame at 60 is the lerp itself");
		var once = MathUtil.lerp(0.0, 1.0, MathUtil.getElapsedLerp(0.1, 1.0 / 30.0));
		var half = MathUtil.lerp(0.0, 1.0, MathUtil.getElapsedLerp(0.1, 1.0 / 60.0));
		same(MathUtil.lerp(half, 1.0, MathUtil.getElapsedLerp(0.1, 1.0 / 60.0)), once, "two frames are one of twice the time");
		var toward = MathUtil.smoothToward(MathUtil.smoothToward(0.0, 1.0, 4.0, 0.1), 1.0, 4.0, 0.1);
		same(toward, MathUtil.smoothToward(0.0, 1.0, 4.0, 0.2), "and so for smoothToward");
	}

	static function angles():Void
	{
		for (turns in [-40, -3, -1, 0, 1, 3, 40])
		{
			for (angle in [-179.0, -90.0, 0.0, 45.0, 180.0])
			{
				same(MathUtil.wrapDegrees(angle + turns * 360.0), angle, '$angle and $turns turns');
				same(MathUtil.normalizeAngle((angle == 180.0 ? 179.0 : angle) * Math.PI / 180.0 + turns * Math.PI * 2.0),
					(angle == 180.0 ? 179.0 : angle) * Math.PI / 180.0, '$angle and $turns turns, in radians');
			}
		}
		same(MathUtil.wrapDegrees(-180.0), 180.0, "half a turn back is half a turn");
		same(MathUtil.normalizeAngle(-Math.PI), Math.PI, "in radians too");

		// These went round and round for ever, as taking a turn from them doesn't change them
		var far = MathUtil.wrapDegrees(1e20);
		check(far > -180.0 && far <= 180.0, "a very large angle: " + far);
		far = MathUtil.normalizeAngle(-1e20);
		check(far > -Math.PI && far <= Math.PI, "in radians: " + far);
		check(Math.isNaN(MathUtil.wrapDegrees(Math.POSITIVE_INFINITY)) && Math.isNaN(MathUtil.normalizeAngle(Math.NEGATIVE_INFINITY)), "no angle at all");
		check(Math.isNaN(MathUtil.wrapDegrees(Math.NaN)), "nor this");

		same(MathUtil.toDegrees(MathUtil.toRadians(33.0)), 33.0, "there and back");
		same(MathUtil.degreesFromOrigin(-1.0, 0.0), 180.0, "to the left");
		same(MathUtil.radiansFromOrigin(0.0, -2.0), -Math.PI / 2.0, "up");
	}

	static function arrays():Void
	{
		var values = [1, 2, 3, 4];
		check(ArrayUtil.removeSwap(values, 2) == values && values.join("") == "143", "removeSwap: " + values);
		ArrayUtil.removeSwap(values, 9);
		check(values.join("") == "143", "of what isn't in it: " + values);
		ArrayUtil.swapRemove(values, 2);
		check(values.join("") == "14", "swapRemove of the last: " + values);
		ArrayUtil.swapRemove(values, 2);
		ArrayUtil.swapRemove(values, -1);
		check(values.join("") == "14" && ArrayUtil.swapRemove(null, 0) == null, "past the ends: " + values);

		ArrayUtil.safeSwapAt(values, 0, 2);
		ArrayUtil.safeSwapAt(values, -1, 1);
		ArrayUtil.safeSwap(values, 1, 9);
		check(values.join("") == "14", "a safe swap leaves out what isn't there: " + values);
		ArrayUtil.safeSwapAt(values, 0, 1);
		check(values.join("") == "41", "and swaps what is: " + values);
		ArrayUtil.swap(values, 4, 1);
		check(values.join("") == "14", "by value: " + values);

		check(ArrayUtil.flatten2D([[1], [], [2, 3]]).join("") == "123", "flatten2D");
		check(ArrayUtil.equals([1, 2], [1, 2]) && ArrayUtil.equals(null, null), "equal arrays");
		check(!ArrayUtil.equals([1, 2], [1, 3]) && !ArrayUtil.equals([1, 2], [1]) && !ArrayUtil.equals([1], null) && !ArrayUtil.equals(null, [1]), "others");
		check(ArrayUtil.last([1, 2]) == 2 && ArrayUtil.last([]) == null && ArrayUtil.last(null) == null, "last");
		check(ArrayUtil.pushOrCreate(null, 5).join("") == "5", "pushOrCreate");
		check(ArrayUtil.safeContains([5], 5) && !ArrayUtil.safeContains([5], 6) && !ArrayUtil.safeContains(null, 5), "safeContains");
	}

	static function strings():Void
	{
		same(StringUtil.formatTime(5.0), "0:05", "seconds");
		same(StringUtil.formatTime(60.0), "1:00", "a minute");
		same(StringUtil.formatTime(754.0), "12:34", "minutes");
		same(StringUtil.formatTime(1.0625, true), "0:01.06", "hundredths");
		same(StringUtil.formatTime(1.5, true), "0:01.50", "half a second");

		same(StringUtil.formatBytes(1023.0), "1023Bytes", "bytes");
		same(StringUtil.formatBytes(1024.0), "1kB", "a kilobyte");
		same(StringUtil.formatBytes(1536.0 * 1024.0), "1.5MB", "megabytes");
		same(StringUtil.formatBytes(1024.0 * 1024.0 * 1024.0 * 2.25, 1), "2.3GB", "gigabytes, to one place");
		// More than there are units for
		same(StringUtil.formatBytes(Math.pow(1024.0, 5.0) * 50000000.0), "50000000PB", "petabytes");

		same(StringUtil.filterDigits("a1/2:3"), "123", "digits");
		check(StringUtil.contains("engine", "gin") && !StringUtil.contains("engine", "x") && !StringUtil.contains(null, "x") && !StringUtil.contains("x", null), "contains");
		same(StringUtil.remove("a-b-c", "-"), "abc", "remove");
		same(StringUtil.insert("ad", 1, "bc"), "abcd", "insert");
		same(StringUtil.insert("ab", 9, "c"), "abc", "insert past the end");
		same(StringUtil.insert("bc", -9, "a"), "abc", "insert before the start");
		same(StringUtil.sortCaseInsensitive(["b", "C", "A", "a2"]).join(" "), "A a2 b C", "sort");
		check(StringUtil.isNullOrEmpty(null) && StringUtil.isNullOrEmpty("") && !StringUtil.isNullOrEmpty(" "), "isNullOrEmpty");
		same(StringUtil.toSnakeCase("Big  Red-Ship"), "big_red_ship", "snake case");
		same(StringUtil.toTitleCase("the return OF the king part iv"), "The Return of the King Part IV", "title case");
		same(StringUtil.capitalizeFirstLetters("one two\tthree\n4four Five"), "One Two\tThree\n4four Five", "first letters");
		check(StringUtil.isRomanNumeral("XIV") && StringUtil.isRomanNumeral("mcmxciv") && !StringUtil.isRomanNumeral("IIX") && !StringUtil.isRomanNumeral("")
			&& !StringUtil.isRomanNumeral(null), "roman numerals");
	}

	static function colors():Void
	{
		// Every sixth of the wheel, at its start and in its middle
		var wheel = ["#FF0000", "#FF8000", "#FFFF00", "#80FF00", "#00FF00", "#00FF80", "#00FFFF", "#0080FF", "#0000FF", "#8000FF", "#FF00FF", "#FF0080"];
		for (index in 0...wheel.length)
		{
			same(ColorUtil.toWebString(ColorUtil.fromHSB(index * 30.0, 1.0, 1.0)), wheel[index], "HSB " + index * 30);
			same(ColorUtil.toWebString(ColorUtil.fromHSL(index * 30.0 - 360.0, 1.0, 0.5)), wheel[index], "HSL a turn before " + index * 30);
		}
		same(ColorUtil.toHexString(ColorUtil.fromHSB(120.0, 0.0, 0.5, 0.2)), "0x33808080", "a grey");
		same(ColorUtil.toHexString(ColorUtil.fromHSL(120.0, 0.5, 0.25), false), "0x206020", "a dark green");
		same(ColorUtil.toHexString(ColorUtil.fromRGBFloat(2.0, -1.0, 0.2)), "0xFFFF0033", "channels stay what a byte holds");

		check(ColorUtil.gradient(Color.BLACK, Color.WHITE, 0).length == 0, "a gradient of no steps");
		var one = ColorUtil.gradient(Color.RED, Color.WHITE, 1);
		check(one.length == 1 && one[0] == Color.RED, "of one");
		var three = [for (color in ColorUtil.gradient(Color.argb(255, 0, 0, 0), Color.argb(255, 200, 100, 50), 3)) ColorUtil.toWebString(color)];
		same(three.join(" "), "#000000 #643219 #C86432", "of three");

		var left = Color.argb(200, 200, 100, 10);
		var right = Color.argb(100, 100, 100, 20);
		same(ColorUtil.toHexString(ColorUtil.add(left, right)), "0xFFFFC81E", "add");
		same(ColorUtil.toHexString(ColorUtil.subtract(left, right)), "0x64640000", "subtract");
		same(ColorUtil.toHexString(ColorUtil.multiply(left, Color.argb(255, 255, 0, 255))), "0xC8C8000A", "multiply");
		same(ColorUtil.toHexString(ColorUtil.invert(left)), "0xC8379BF5", "invert");
		same(ColorUtil.toHexString(ColorUtil.darken(left, 0.5)), "0xC8643205", "darken");
		same(ColorUtil.toHexString(ColorUtil.darken(left, 5.0)), "0xC8000000", "as dark as it gets");
		same(ColorUtil.toHexString(ColorUtil.lighten(left, 5.0)), "0xC8FFFFFF", "and as light");
	}

	/** Where a segment gets into a rectangle, against walking along it in small steps. **/
	static function segments():Void
	{
		var rect = new Rectangle(0.0, 0.0, 10.0, 6.0);
		var hits = 0;
		for (startX in [-7.0, -1.0, 5.0, 11.0, 18.0]) for (startY in [-7.0, -1.0, 3.0, 7.0, 15.0])
		{
			for (endX in [-6.0, -2.0, 4.0, 12.0, 17.0]) for (endY in [-6.0, -2.0, 2.0, 8.0, 14.0])
			{
				var start = new Point(startX, startY);
				var end = new Point(endX, endY);
				var entry = CollisionUtil.segmentRectEntry(rect, start, end);
				var walked:Point = null;
				for (step in 0...2001)
				{
					var x = MathUtil.lerp(startX, endX, step / 2000);
					var y = MathUtil.lerp(startY, endY, step / 2000);
					if (x < 0.0 || x > 10.0 || y < 0.0 || y > 6.0) continue;
					walked = new Point(x, y);
					break;
				}
				var path = '($startX, $startY) to ($endX, $endY)';
				// One that only cuts a corner off may be too short a way in for a step to meet
				if (walked == null) check(entry == null || nearCorner(entry), path + " misses, not " + entry);
				else check(entry != null && Math.abs(entry.x - walked.x) < 0.05 && Math.abs(entry.y - walked.y) < 0.05, path + " enters at " + walked + ", not " + entry);
				if (entry == null) continue;
				hits++;
				var exit = CollisionUtil.segmentRectExit(rect, end, start);
				check(exit.x == entry.x && exit.y == entry.y, "and going back leaves there");
			}
		}
		check(hits > 100, "enough of them hit: " + hits);

		var given = new Point();
		check(CollisionUtil.segmentRectEntry(rect, new Point(5.0, -5.0), new Point(5.0, 5.0), given) == given && given.y == 0.0, "into the point it is given");
		check(CollisionUtil.segmentRectEntry(null, given, given) == null && CollisionUtil.segmentRectEntry(rect, null, given) == null, "nothing to look at");
		check(CollisionUtil.containsPointXY(10.0, 6.0, 0.0, 0.0, 10.0, 6.0) && !CollisionUtil.containsPointXY(10.1, 6.0, 0.0, 0.0, 10.0, 6.0), "a point on the edge");
		check(CollisionUtil.pointInRect(new Point(1.0, 1.0), rect) && !CollisionUtil.pointInRect(null, rect) && !CollisionUtil.pointInRect(given, null), "or none");
	}

	static function nearCorner(point:Point):Bool
	{
		return (point.x < 0.05 || point.x > 9.95) && (point.y < 0.05 || point.y > 5.95);
	}

	static function motion():Void
	{
		same(MotionUtil.computeAxisVelocity(10.0, 20.0, 99.0, 0.0, 0.5), 20.0, "acceleration, without drag");
		same(MotionUtil.computeAxisVelocity(10.0, 0.0, 4.0, 0.0, 0.5), 8.0, "drag");
		same(MotionUtil.computeAxisVelocity(-10.0, 0.0, 4.0, 0.0, 0.5), -8.0, "drag the other way");
		same(MotionUtil.computeAxisVelocity(1.0, 0.0, 4.0, 0.0, 0.5), 0.0, "drag stops, and doesn't turn it round");
		same(MotionUtil.computeAxisVelocity(-1.0, 0.0, 4.0, 0.0, 0.5), 0.0, "from either side");
		same(MotionUtil.computeAxisVelocity(10.0, 20.0, 0.0, 15.0, 0.5), 15.0, "no faster than the maximum");
		same(MotionUtil.computeAxisVelocity(-10.0, -20.0, 0.0, 15.0, 0.5), -15.0, "in either direction");
		var down = MotionUtil.velocityFromDegrees(90.0, 5.0);
		check(Math.abs(down.x) < 1e-9 && down.y == 5.0, "90 degrees is down: " + down);
	}

	static function vectors():Void
	{
		var a = new Vector3D(1.0, 2.0, 2.0);
		var b = new Vector3D(4.0, 6.0, 14.0);
		same(Vector3DUtil.length(a), 3.0, "length");
		same(Vector3DUtil.distance(a, b), 13.0, "distance");
		same(Vector3DUtil.dot(a, b), 44.0, "dot");
		check(Vector3DUtil.length(null) == 0.0 && Vector3DUtil.distance(a, null) == 0.0 && Vector3DUtil.dot(null, b) == 0.0, "without one");
		check(Vector3DUtil.equals(Vector3DUtil.add(a, b), new Vector3D(5.0, 8.0, 16.0)), "add");
		check(Vector3DUtil.equals(Vector3DUtil.subtract(b, a), new Vector3D(3.0, 4.0, 12.0)), "subtract");
		check(Vector3DUtil.equals(Vector3DUtil.subtract(null, a), new Vector3D(-1.0, -2.0, -2.0)), "from nothing");
		check(Vector3DUtil.equals(Vector3DUtil.normalize(a, 6.0), new Vector3D(2.0, 4.0, 4.0)), "normalize");
		check(Vector3DUtil.length(Vector3DUtil.normalize(new Vector3D())) == 0.0, "what has no direction");
		var out = new Vector3D();
		check(Vector3DUtil.direction(new Vector3D(1.0, 1.0, 1.0), new Vector3D(1.0, 5.0, 1.0), out) == out && out.y == 1.0 && out.x == 0.0, "direction");
		check(!Vector3DUtil.equals(a, null) && !Vector3DUtil.equals(null, a) && Vector3DUtil.equals(null, null), "equals nothing");
		for (other in [new Vector3D(1.5, 2.0, 2.0), new Vector3D(1.0, 2.5, 2.0), new Vector3D(1.0, 2.0, 2.5)]) check(!Vector3DUtil.equals(a, other), "or " + other);
	}

	static function flags():Void
	{
		for (x in [false, true]) for (y in [false, true])
		{
			var axes = Axes.fromBools(x, y);
			check(axes.x == x && axes.y == y, "axes of " + x + ", " + y);
			check(Axes.fromString(axes.toString()) == axes, "and by name: " + axes.toString());
			check(axes.has(Axes.XY) == (x && y) && axes.hasAny(Axes.XY) == (x || y), "all or any of them");
			check(axes.without(Axes.X).x == false && axes.with(Axes.Y).y, "with and without");
		}
		check(errorOf(() -> Axes.fromString("z")) != null, "no such axis");

		var unit = new Point();
		for (direction in [Direction.LEFT, Direction.RIGHT, Direction.UP, Direction.DOWN])
		{
			var name = direction.toString();
			direction.toPoint(2.0, unit);
			same(MathUtil.wrapDegrees(MathUtil.degreesFromOrigin(unit.x, unit.y)), direction.degrees, name + " is where its angle points");
			check(Math.abs(unit.x) + Math.abs(unit.y) == 2.0, name + " is as long as asked");
			check(direction.horizontal == (unit.x != 0.0) && direction.vertical == (unit.y != 0.0), name + "'s axis");
			var back = direction.opposite().toPoint(2.0);
			check(back.x == -unit.x && back.y == -unit.y, name + " and its opposite");
			check(Direction.fromString(name) == direction && Direction.fromString(name.charAt(0).toUpperCase()) == direction, name + " by name");
		}
		check(errorOf(() -> Direction.fromString("in")) != null, "no such direction");

		for (bits in 0...16)
		{
			var mask = CollisionMask.fromBools(bits & 1 != 0, bits & 2 != 0, bits & 4 != 0, bits & 8 != 0);
			check(mask.toInt() == bits && mask.left == (bits & 1 != 0) && mask.right == (bits & 2 != 0) && mask.up == (bits & 4 != 0) && mask.down == (bits & 8 != 0),
				"mask " + bits);
			check(mask.not().toInt() == 15 - bits, "the other sides of " + mask.toString());
			check(mask.hasAny(CollisionMask.WALL) == (mask.left || mask.right) && mask.has(CollisionMask.WALL) == (mask.left && mask.right), "walls of " + mask.toString());
		}
		same(CollisionMask.NONE.toString(), "NONE", "no side");
		same(CollisionMask.ANY.toString(), "L | R | U | D", "every side");
		for (sides in [[CollisionMask.RIGHT, CollisionMask.DOWN], [CollisionMask.LEFT, CollisionMask.DOWN], [CollisionMask.LEFT, CollisionMask.UP], [CollisionMask.RIGHT, CollisionMask.UP]])
		{
			var corner = sides[0].with(sides[1]);
			unit.setTo(Math.cos(sides[0].radians) + Math.cos(sides[1].radians), Math.sin(sides[0].radians) + Math.sin(sides[1].radians));
			same(corner.degrees, MathUtil.degreesFromOrigin(unit.x, unit.y), corner.toString() + " is between its sides");
		}
	}

	static function errorOf(run:Void->Void):Dynamic
	{
		try run() catch (error:Dynamic) return error;
		return null;
	}

	static function same(value:Dynamic, expected:Dynamic, what:String):Void
	{
		if (Std.isOfType(expected, Float) ? Math.abs(value - expected) > 1e-6 : value != expected) throw 'Expected $what: $expected, not $value';
	}

	static function check(condition:Bool, message:String):Void
	{
		if (!condition) throw "Expected: " + message;
	}
}
