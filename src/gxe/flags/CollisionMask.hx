package gxe.flags;

/**
 * Simple collision-direction flags for engine-side gameplay objects.
 */
abstract CollisionMask(Int) from Int to Int
{
	public static inline var NONE:CollisionMask = cast 0;
	public static inline var LEFT:CollisionMask = cast 1;
	public static inline var RIGHT:CollisionMask = cast 2;
	public static inline var UP:CollisionMask = cast 4;
	public static inline var DOWN:CollisionMask = cast 8;
	public static inline var CEILING:CollisionMask = UP;
	public static inline var FLOOR:CollisionMask = DOWN;
	public static inline var WALL:CollisionMask = cast (LEFT | RIGHT);
	public static inline var ANY:CollisionMask = cast (LEFT | RIGHT | UP | DOWN);

	public var left(get, never):Bool;
	public var right(get, never):Bool;
	public var up(get, never):Bool;
	public var down(get, never):Bool;
	public var degrees(get, never):Float;
	public var radians(get, never):Float;

	/**
	 * Checks whether all bits in another mask are present.
	 *
	 * @param flag Mask bits to test.
	 * @return `true` when all requested bits are present.
	 */
	public inline function has(flag:CollisionMask):Bool
	{
		return (this & flag) == flag;
	}

	/**
	 * Checks whether any bits in another mask are present.
	 *
	 * @param flag Mask bits to test.
	 * @return `true` when at least one requested bit is present.
	 */
	public inline function hasAny(flag:CollisionMask):Bool
	{
		return (this & flag) != 0;
	}

	/**
	 * Returns a new mask with additional bits enabled.
	 *
	 * @param flag Bits to add.
	 * @return Combined collision mask.
	 */
	public inline function with(flag:CollisionMask):CollisionMask
	{
		return cast (this | flag);
	}

	/**
	 * Returns a new mask with bits removed.
	 *
	 * @param flag Bits to clear.
	 * @return Reduced collision mask.
	 */
	public inline function without(flag:CollisionMask):CollisionMask
	{
		return cast (this & ~flag);
	}

	/**
	 * Returns the inverse of this mask within `ANY`.
	 *
	 * @return Inverted collision mask.
	 */
	public inline function not():CollisionMask
	{
		return cast (~this & ANY);
	}

	public inline function toInt():Int
	{
		return this;
	}

	public static inline function fromInt(value:Int):CollisionMask
	{
		return cast value;
	}

	/**
	 * Builds a mask from four directional booleans.
	 *
	 * @param left Whether `LEFT` should be set.
	 * @param right Whether `RIGHT` should be set.
	 * @param up Whether `UP` should be set.
	 * @param down Whether `DOWN` should be set.
	 * @return Combined collision mask.
	 */
	public static function fromBools(left:Bool, right:Bool, up:Bool, down:Bool):CollisionMask
	{
		var result:CollisionMask = NONE;
		if (left) result = result.with(LEFT);
		if (right) result = result.with(RIGHT);
		if (up) result = result.with(UP);
		if (down) result = result.with(DOWN);
		return result;
	}

	public function toString():String
	{
		if (this == NONE) return "NONE";

		var parts:Array<String> = [];
		if (has(LEFT)) parts.push("L");
		if (has(RIGHT)) parts.push("R");
		if (has(UP)) parts.push("U");
		if (has(DOWN)) parts.push("D");
		return parts.join(" | ");
	}

	private inline function get_left():Bool
	{
		return has(LEFT);
	}

	private inline function get_right():Bool
	{
		return has(RIGHT);
	}

	private inline function get_up():Bool
	{
		return has(UP);
	}

	private inline function get_down():Bool
	{
		return has(DOWN);
	}

	private function get_degrees():Float
	{
		return switch (this:CollisionMask)
		{
			case RIGHT: 0.0;
			case DOWN: 90.0;
			case UP: -90.0;
			case LEFT: 180.0;
			case f if (f == DOWN.with(RIGHT)): 45.0;
			case f if (f == DOWN.with(LEFT)): 135.0;
			case f if (f == UP.with(RIGHT)): -45.0;
			case f if (f == UP.with(LEFT)): -135.0;
			default: 0.0;
		}
	}

	private inline function get_radians():Float
	{
		return degrees * (Math.PI / 180.0);
	}
}
