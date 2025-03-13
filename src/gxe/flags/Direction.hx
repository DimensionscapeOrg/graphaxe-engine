package gxe.flags;

import gx.errors.ArgumentError;
import gx.math.Point;
import gxe.utils.MathUtil;

/**
 * Single orthogonal direction value.
 */
enum abstract Direction(Int)
{
	var LEFT = 0x0001;
	var RIGHT = 0x0010;
	var UP = 0x0100;
	var DOWN = 0x1000;

	public var degrees(get, never):Float;
	public var radians(get, never):Float;
	public var horizontal(get, never):Bool;
	public var vertical(get, never):Bool;

	/**
	 * Converts the direction value to its underlying integer representation.
	 *
	 * @return Integer bit value for this direction.
	 */
	public inline function toInt():Int
	{
		return this;
	}

	/**
	 * Returns the opposite orthogonal direction.
	 *
	 * @return Opposite direction value.
	 */
	public function opposite():Direction
	{
		return switch (cast this : Direction)
		{
			case LEFT: RIGHT;
			case RIGHT: LEFT;
			case UP: DOWN;
			case DOWN: UP;
		}
	}

	/**
	 * Converts a direction into a unit vector or scaled offset.
	 *
	 * @param length Output vector length.
	 * @param out Optional point to reuse.
	 * @return Direction vector.
	 */
	public inline function toPoint(length:Float = 1.0, ?out:Point):Point
	{
		if (out == null) out = new Point();
		return switch (cast this : Direction)
		{
			case LEFT: out.setTo(-length, 0.0);
			case RIGHT: out.setTo(length, 0.0);
			case UP: out.setTo(0.0, -length);
			case DOWN: out.setTo(0.0, length);
		}
	}

	public function toString():String
	{
		return switch (cast this : Direction)
		{
			case LEFT: "left";
			case RIGHT: "right";
			case UP: "up";
			case DOWN: "down";
		}
	}

	public static inline function fromInt(value:Int):Direction
	{
		return cast value;
	}

	/**
	 * Parses a string into a direction value.
	 *
	 * @param value String such as `"left"`, `"right"`, `"up"`, or `"down"`.
	 * @return Parsed direction value.
	 * @throws gx.errors.ArgumentError If the string does not describe a supported direction.
	 */
	public static function fromString(value:String):Direction
	{
		return switch (value == null ? "" : value.toLowerCase())
		{
			case "left", "l": LEFT;
			case "right", "r": RIGHT;
			case "up", "u": UP;
			case "down", "d": DOWN;
			default:
				throw new ArgumentError('Invalid direction value: $value');
		}
	}

	private inline function get_degrees():Float
	{
		return switch (cast this : Direction)
		{
			case RIGHT: 0.0;
			case DOWN: 90.0;
			case UP: -90.0;
			case LEFT: 180.0;
		}
	}

	private inline function get_radians():Float
	{
		return MathUtil.toRadians(degrees);
	}

	private inline function get_horizontal():Bool
	{
		var value:Int = this;
		return value == (cast LEFT : Int) || value == (cast RIGHT : Int);
	}

	private inline function get_vertical():Bool
	{
		var value:Int = this;
		return value == (cast UP : Int) || value == (cast DOWN : Int);
	}
}
