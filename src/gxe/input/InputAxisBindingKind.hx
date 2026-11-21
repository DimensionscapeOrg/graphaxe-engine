package gxe.input;

/**
 * Axis source kind used by an `InputAxisBinding`.
 */
enum abstract InputAxisBindingKind(String) from String to String
{
	/** Digital two-button axis binding. */
	var BUTTONS = "buttons";

	/** Analog gamepad axis binding. */
	var GAMEPAD_AXIS = "gamepadAxis";

	/** Analog joystick axis binding. */
	var JOYSTICK_AXIS = "joystickAxis";

	/** Horizontal joystick hat binding. */
	var JOYSTICK_HAT_X = "joystickHatX";

	/** Vertical joystick hat binding. */
	var JOYSTICK_HAT_Y = "joystickHatY";

	/** Horizontal mouse-motion binding. */
	var MOUSE_DELTA_X = "mouseDeltaX";

	/** Vertical mouse-motion binding. */
	var MOUSE_DELTA_Y = "mouseDeltaY";

	/** Horizontal mouse-wheel binding. */
	var MOUSE_WHEEL_X = "mouseWheelX";

	/** Vertical mouse-wheel binding. */
	var MOUSE_WHEEL_Y = "mouseWheelY";

	/** A named virtual axis that code sets (`InputManager.setVirtualAxis`), or a connected on-screen stick or pad. */
	var VIRTUAL = "virtual";
}
