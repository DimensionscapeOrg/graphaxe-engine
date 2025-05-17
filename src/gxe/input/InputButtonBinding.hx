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

	/** Required hat direction used by `JOYSTICK_HAT` bindings. */
	public var direction(default, null):Int;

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
	 * @param direction Optional hat direction.
	 */
	public function new(kind:InputButtonBindingKind, code:Int, ?gamepadId:Int, ?joystickId:Int, hat:Int = -1, direction:Int = InputHatDirection.CENTER)
	{
		this.kind = kind;
		this.code = code;
		this.gamepadId = gamepadId;
		this.joystickId = joystickId;
		this.hat = hat;
		this.direction = direction;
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
			&& direction == other.direction;
	}
}
