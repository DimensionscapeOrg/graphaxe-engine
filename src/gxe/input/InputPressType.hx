package gxe.input;

/**
 * Rich press semantic understood by `InputManager`.
 */
enum abstract InputPressType(String) from String to String
{
	/** Binding is currently down. */
	var DOWN = "down";

	/** Binding transitioned to down this frame. */
	var PRESSED = "pressed";

	/** Binding transitioned to up this frame. */
	var RELEASED = "released";

	/** Binding completed a short tap this frame. */
	var TAPPED = "tapped";

	/** Binding completed the second tap of a double-tap this frame. */
	var DOUBLE_TAPPED = "doubleTapped";

	/** Binding crossed the hold threshold this frame. */
	var HOLD_STARTED = "holdStarted";

	/** Binding is currently held beyond a threshold. */
	var HELD = "held";

	/** Binding emitted a repeat pulse this frame. */
	var REPEATED = "repeated";
}
