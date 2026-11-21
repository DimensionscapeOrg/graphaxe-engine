package gxe.input;

/**
 * Concrete button binding definition used by actions and digital axes.
 *
 * Use the static constructors such as `InputButtonBinding.key()` or
 * `InputButtonBinding.joystickHat()` to make intent obvious at the call site.
 */
class InputButtonBinding
{
	/** Device kind this binding reads from. */
	public var kind(default, null):InputButtonBindingKind;

	/** Key code, mouse button, gamepad button, or joystick button index. */
	public var code(default, null):Int;

	/** Optional specific gamepad id required by `GAMEPAD_BUTTON` bindings. */
	public var gamepadId(default, null):Null<Int>;

	/** Optional specific joystick id required by joystick bindings. */
	public var joystickId(default, null):Null<Int>;

	/** Hat index used by `JOYSTICK_HAT` bindings. */
	public var hat(default, null):Int;

	/** Required hat direction used by `JOYSTICK_HAT` bindings, or stick direction used by `GAMEPAD_STICK` ones. */
	public var direction(default, null):Int;
	/** How far a `GAMEPAD_STICK` binding's stick must be pushed its way to press it, from 0 to 1. */
	public var pressThreshold(default, null):Float;
	/** How far back a `GAMEPAD_STICK` binding's stick must come to release it: below `pressThreshold`, so it does not chatter. */
	public var releaseThreshold(default, null):Float;
	/** Name of the virtual button a `VIRTUAL` binding reads, or `null`. */
	public var name(default, null):String;

	/**
	 * Creates a button binding.
	 *
	 * Prefer the named static constructors for clarity.
	 *
	 * @param kind Device kind this binding should read from.
	 * @param code Key code, mouse button, or controller button index.
	 * @param gamepadId Optional specific gamepad id.
	 * @param joystickId Optional specific joystick id.
	 * @param hat Optional hat index.
	 * @param direction Optional hat or stick direction.
	 * @param pressThreshold Stick press threshold for `GAMEPAD_STICK` bindings.
	 * @param releaseThreshold Stick release threshold for `GAMEPAD_STICK` bindings.
	 * @param name Virtual button name for `VIRTUAL` bindings.
	 */
	public function new(kind:InputButtonBindingKind, code:Int, ?gamepadId:Int, ?joystickId:Int, hat:Int = -1, direction:Int = InputHatDirection.CENTER,
			pressThreshold:Float = 0.0, releaseThreshold:Float = 0.0, ?name:String)
	{
		this.name = name;
		this.kind = kind;
		this.code = code;
		this.gamepadId = gamepadId;
		this.joystickId = joystickId;
		this.hat = hat;
		this.direction = direction;
		this.pressThreshold = pressThreshold;
		this.releaseThreshold = releaseThreshold < pressThreshold ? releaseThreshold : pressThreshold;
	}

	/**
	 * Creates a keyboard binding.
	 *
	 * @param keyCode Host key code to watch.
	 * @return New keyboard button binding.
	 */
	public static inline function key(keyCode:Int):InputButtonBinding
	{
		return new InputButtonBinding(InputButtonBindingKind.KEY, keyCode);
	}

	/**
	 * Creates a mouse-button binding.
	 *
	 * @param button Mouse button index to watch.
	 * @return New mouse button binding.
	 */
	public static inline function mouse(button:Int):InputButtonBinding
	{
		return new InputButtonBinding(InputButtonBindingKind.MOUSE_BUTTON, button);
	}

	/**
	 * Creates a gamepad-button binding.
	 *
	 * @param button Gamepad button index to watch.
	 * @param gamepadId Optional specific gamepad id to require.
	 * @return New gamepad button binding.
	 */
	public static inline function gamepad(button:Int, ?gamepadId:Int):InputButtonBinding
	{
		return new InputButtonBinding(InputButtonBindingKind.GAMEPAD_BUTTON, button, gamepadId);
	}

	/**
	 * Creates a joystick-button binding.
	 *
	 * @param button Joystick button index to watch.
	 * @param joystickId Optional specific joystick id to require.
	 * @return New joystick button binding.
	 */
	public static inline function joystick(button:Int, ?joystickId:Int):InputButtonBinding
	{
		return new InputButtonBinding(InputButtonBindingKind.JOYSTICK_BUTTON, button, null, joystickId);
	}

	/**
	 * Creates a joystick-hat binding.
	 *
	 * @param hat Hat index to watch.
	 * @param direction Required direction or diagonal.
	 * @param joystickId Optional specific joystick id to require.
	 * @return New joystick hat binding.
	 */
	public static inline function joystickHat(hat:Int = 0, direction:InputHatDirection = InputHatDirection.UP, ?joystickId:Int):InputButtonBinding
	{
		return new InputButtonBinding(InputButtonBindingKind.JOYSTICK_HAT, -1, null, joystickId, hat, direction);
	}

	/**
	 * Creates a binding for a gamepad stick pushed one way, as a button: like `LEFT_STICK_DIGITAL_UP`. It is
	 * pressed when the stick's push that way reaches `pressThreshold` and released when it falls back below
	 * `releaseThreshold`, with the time of the axis event, so actions see press and release edges, taps and hold times
	 * from a flick as they do from a button. A diagonal direction needs both of its components past the thresholds.
	 *
	 * @param stick Which stick.
	 * @param direction `UP`, `DOWN`, `LEFT`, `RIGHT` or a diagonal.
	 * @param pressThreshold Push, from 0 to 1, that presses it.
	 * @param releaseThreshold Push below which it releases; kept at or below `pressThreshold`.
	 * @param gamepadId Optional specific gamepad id to require.
	 * @return New gamepad stick binding.
	 */
	public static inline function gamepadStick(stick:InputGamepadStick, direction:InputHatDirection, pressThreshold:Float = 0.5,
			releaseThreshold:Float = 0.35, ?gamepadId:Int):InputButtonBinding
	{
		return new InputButtonBinding(InputButtonBindingKind.GAMEPAD_STICK, stick, gamepadId, null, -1, direction, pressThreshold, releaseThreshold);
	}

	/**
	 * Creates a binding for a named virtual button. Code presses and releases it with `InputManager.pressVirtual`
	 * and `releaseVirtual`, and on-screen controls connected to the manager press theirs: a `VirtualButton`
	 * connected as `"attack"` presses `"attack"`, a `VirtualDPad` or `VirtualStick` connected as `"pad"` presses
	 * `"pad.up"`, `"pad.down"`, `"pad.left"` and `"pad.right"`. Like a key, it has press and release edges, taps,
	 * double taps, holds and repeats.
	 *
	 * @param name Virtual button name.
	 * @return New virtual button binding.
	 */
	public static inline function virtual(name:String):InputButtonBinding
	{
		return new InputButtonBinding(InputButtonBindingKind.VIRTUAL, -1, null, null, -1, InputHatDirection.CENTER, 0.0, 0.0, name);
	}

	/**
	 * Checks whether another binding has the same value semantics.
	 *
	 * @param other Binding to compare against.
	 * @return `true` when both bindings represent the same lookup.
	 */
	public function matches(other:InputButtonBinding):Bool
	{
		return other != null
			&& kind == other.kind
			&& code == other.code
			&& gamepadId == other.gamepadId
			&& joystickId == other.joystickId
			&& hat == other.hat
			&& direction == other.direction
			&& pressThreshold == other.pressThreshold
			&& releaseThreshold == other.releaseThreshold
			&& name == other.name;
	}
}
