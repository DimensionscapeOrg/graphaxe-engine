package gxe.input;

/**
 * Device kind used by an `InputButtonBinding`.
 */
enum abstract InputButtonBindingKind(String) from String to String
{
	/** Keyboard key binding. */
	var KEY = "key";

	/** Mouse button binding. */
	var MOUSE_BUTTON = "mouseButton";

	/** Gamepad button binding. */
	var GAMEPAD_BUTTON = "gamepadButton";

	/** Joystick button binding. */
	var JOYSTICK_BUTTON = "joystickButton";

	/** Joystick hat direction binding. */
	var JOYSTICK_HAT = "joystickHat";
	/** A gamepad stick pushed one way, past a threshold: see `InputButtonBinding.gamepadStick`. */
	var GAMEPAD_STICK = "gamepadStick";
	/**
	 * A named virtual button that code presses and releases (`InputManager.pressVirtual`), or an on-screen control
	 * connected to the manager presses: see `InputButtonBinding.virtual`.
	 */
	var VIRTUAL = "virtual";
}
