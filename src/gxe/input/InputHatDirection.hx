package gxe.input;

/**
 * Joystick hat direction bitmask and convenience helpers.
 */
enum abstract InputHatDirection(Int) from Int to Int
{
	/** Hat is centered. */
	var CENTER = 0x00;

	/** Hat points up. */
	var UP = 0x01;

	/** Hat points right. */
	var RIGHT = 0x02;

	/** Hat points down. */
	var DOWN = 0x04;

	/** Hat points left. */
	var LEFT = 0x08;

	/** Hat points up-right. */
	var UP_RIGHT = 0x03;

	/** Hat points down-right. */
	var DOWN_RIGHT = 0x06;

	/** Hat points down-left. */
	var DOWN_LEFT = 0x0C;

	/** Hat points up-left. */
	var UP_LEFT = 0x09;

	/**
	 * Checks whether a hat position includes one direction.
	 *
	 * @param position Raw hat position value.
	 * @param direction Direction or diagonal to test.
	 * @return `true` when the position includes the requested direction.
	 */
	public static inline function includes(position:Int, direction:InputHatDirection):Bool
	{
		var requested:Int = direction;
		if (requested == CENTER) return position == CENTER;
		return (position & requested) == requested;
	}

	/**
	 * Converts a hat position into a horizontal axis component.
	 *
	 * @param position Raw hat position value.
	 * @return `-1` for left, `+1` for right, otherwise `0`.
	 */
	public static inline function horizontal(position:Int):Float
	{
		return (includes(position, RIGHT) ? 1.0 : 0.0) - (includes(position, LEFT) ? 1.0 : 0.0);
	}

	/**
	 * Converts a hat position into a vertical axis component.
	 *
	 * @param position Raw hat position value.
	 * @return `-1` for up, `+1` for down, otherwise `0`.
	 */
	public static inline function vertical(position:Int):Float
	{
		return (includes(position, DOWN) ? 1.0 : 0.0) - (includes(position, UP) ? 1.0 : 0.0);
	}
}
