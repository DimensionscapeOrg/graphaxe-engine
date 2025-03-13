package gxe.flags;

import gx.errors.ArgumentError;

/**
 * Axis flags for common game/UI utility APIs.
 */
enum abstract Axes(Int)
{
	var NONE = 0x00;
	var X = 0x01;
	var Y = 0x10;
	var XY = 0x11;

	public var x(get, never):Bool;
	public var y(get, never):Bool;

	/**
	 * Checks whether all bits in another axes value are present.
	 *
	 * @param value Flags to test.
	 * @return `true` when all requested flags are present.
	 */
	public inline function has(value:Axes):Bool
	{
		return (this & value.toInt()) == value.toInt();
	}

	/**
	 * Checks whether any bits in another axes value are present.
	 *
	 * @param value Flags to test.
	 * @return `true` when at least one requested flag is present.
	 */
	public inline function hasAny(value:Axes):Bool
	{
		return (this & value.toInt()) != 0;
	}

	/**
	 * Returns a new axes value with additional flags enabled.
	 *
	 * @param value Flags to add.
	 * @return Combined axes flags.
	 */
	public inline function with(value:Axes):Axes
	{
		return fromInt(this | value.toInt());
	}

	/**
	 * Returns a new axes value with flags removed.
	 *
	 * @param value Flags to clear.
	 * @return Reduced axes flags.
	 */
	public inline function without(value:Axes):Axes
	{
		return fromInt(this & ~value.toInt());
	}

	public inline function toInt():Int
	{
		return this;
	}

	public function toString():String
	{
		return switch (cast this : Axes)
		{
			case X: "x";
			case Y: "y";
			case XY: "xy";
			case NONE: "none";
		}
	}

	public static inline function fromInt(value:Int):Axes
	{
		return cast value;
	}

	public static function fromBools(x:Bool, y:Bool):Axes
	{
		return cast ((x ? (cast X : Int) : 0) | (y ? (cast Y : Int) : 0));
	}

	/**
	 * Parses a string into an axes value.
	 *
	 * @param value String such as `"x"`, `"y"`, `"xy"`, or `"none"`.
	 * @return Parsed axes flags.
	 * @throws gx.errors.ArgumentError If the string does not describe a supported axes value.
	 */
	public static function fromString(value:String):Axes
	{
		return switch (value == null ? "" : value.toLowerCase())
		{
			case "x": X;
			case "y": Y;
			case "xy", "yx", "both": XY;
			case "", "none": NONE;
			default:
				throw new ArgumentError('Invalid axes value: $value');
		}
	}

	private inline function get_x():Bool
	{
		return has(X);
	}

	private inline function get_y():Bool
	{
		return has(Y);
	}
}
