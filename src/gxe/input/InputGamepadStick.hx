package gxe.input;

/**
 * A gamepad's analog stick, for `InputButtonBinding.gamepadStick`: which of the standard gamepad axes it moves.
 */
enum abstract InputGamepadStick(Int) from Int to Int
{
	/** The left stick: axes 0 (x) and 1 (y). */
	var LEFT = 0;
	/** The right stick: axes 2 (x) and 3 (y). */
	var RIGHT = 1;

	/** The gamepad axis this stick moves left and right; positive is right. */
	public var xAxis(get, never):Int;
	/** The gamepad axis this stick moves up and down; positive is down. */
	public var yAxis(get, never):Int;

	private inline function get_xAxis():Int
	{
		return this * 2;
	}

	private inline function get_yAxis():Int
	{
		return this * 2 + 1;
	}
}
