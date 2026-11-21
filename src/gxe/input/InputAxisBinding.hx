package gxe.input;

/**
 * Concrete axis binding definition used by named axes.
 *
 * This supports digital button pairs, analog controller axes, joystick hats,
 * and mouse delta or wheel sources.
 */
class InputAxisBinding
{
	/** Axis source kind this binding reads from. */
	public var kind(default, null):InputAxisBindingKind;

	/** Axis index for gamepad and joystick axis bindings. */
	public var code(default, null):Int;

	/** Negative-direction button binding used by digital axes. */
	public var negative(default, null):InputButtonBinding;

	/** Positive-direction button binding used by digital axes. */
	public var positive(default, null):InputButtonBinding;

	/** Value multiplier applied after the source is read. */
	public var scale(default, null):Float;

	/** Deadzone override used by controller-axis bindings. */
	public var deadzone(default, null):Float;

	/** Optional specific gamepad id required by `GAMEPAD_AXIS` bindings. */
	public var gamepadId(default, null):Null<Int>;

	/** Optional specific joystick id required by joystick bindings. */
	public var joystickId(default, null):Null<Int>;

	/** Hat index used by joystick hat axis bindings. */
	public var hat(default, null):Int;

	/** Name of the virtual axis a `VIRTUAL` binding reads, or `null`. */
	public var name(default, null):String;

	/**
	 * Creates an axis binding.
	 *
	 * Prefer the named static constructors for clarity.
	 *
	 * @param kind Axis source kind.
	 * @param code Axis index for controller-axis bindings.
	 * @param negative Negative-direction binding for digital axes.
	 * @param positive Positive-direction binding for digital axes.
	 * @param scale Value multiplier applied after sampling.
	 * @param deadzone Deadzone override for controller-axis bindings.
	 * @param gamepadId Optional specific gamepad id.
	 * @param joystickId Optional specific joystick id.
	 * @param hat Optional hat index.
	 * @param name Virtual axis name for `VIRTUAL` bindings.
	 */
	public function new(kind:InputAxisBindingKind, code:Int = -1, ?negative:InputButtonBinding, ?positive:InputButtonBinding, scale:Float = 1.0, deadzone:Float = -1.0,
			?gamepadId:Int, ?joystickId:Int, hat:Int = -1, ?name:String)
	{
		this.name = name;
		this.kind = kind;
		this.code = code;
		this.negative = negative;
		this.positive = positive;
		this.scale = scale;
		this.deadzone = deadzone;
		this.gamepadId = gamepadId;
		this.joystickId = joystickId;
		this.hat = hat;
	}

	/**
	 * Creates a digital axis from two button bindings.
	 *
	 * @param negative Binding that should contribute the negative direction.
	 * @param positive Binding that should contribute the positive direction.
	 * @param scale Magnitude contributed by each direction.
	 * @return New digital axis binding.
	 */
	public static inline function buttons(negative:InputButtonBinding, positive:InputButtonBinding, scale:Float = 1.0):InputAxisBinding
	{
		return new InputAxisBinding(InputAxisBindingKind.BUTTONS, -1, negative, positive, scale);
	}

	/**
	 * Creates a digital axis from two keys.
	 *
	 * @param negativeKeyCode Key code that should drive the negative direction.
	 * @param positiveKeyCode Key code that should drive the positive direction.
	 * @param scale Magnitude contributed by each direction.
	 * @return New digital axis binding.
	 */
	public static inline function keys(negativeKeyCode:Int, positiveKeyCode:Int, scale:Float = 1.0):InputAxisBinding
	{
		return buttons(InputButtonBinding.key(negativeKeyCode), InputButtonBinding.key(positiveKeyCode), scale);
	}

	/**
	 * Creates an analog gamepad-axis binding.
	 *
	 * @param axis Gamepad axis index to watch.
	 * @param scale Value multiplier applied after deadzone filtering.
	 * @param deadzone Deadzone override, or a negative value to use the manager default.
	 * @param gamepadId Optional specific gamepad id to require.
	 * @return New gamepad-axis binding.
	 */
	public static inline function gamepad(axis:Int, scale:Float = 1.0, deadzone:Float = -1.0, ?gamepadId:Int):InputAxisBinding
	{
		return new InputAxisBinding(InputAxisBindingKind.GAMEPAD_AXIS, axis, null, null, scale, deadzone, gamepadId);
	}

	/**
	 * Creates an analog joystick-axis binding.
	 *
	 * @param axis Joystick axis index to watch.
	 * @param scale Value multiplier applied after deadzone filtering.
	 * @param deadzone Deadzone override, or a negative value to use the manager default.
	 * @param joystickId Optional specific joystick id to require.
	 * @return New joystick-axis binding.
	 */
	public static inline function joystick(axis:Int, scale:Float = 1.0, deadzone:Float = -1.0, ?joystickId:Int):InputAxisBinding
	{
		return new InputAxisBinding(InputAxisBindingKind.JOYSTICK_AXIS, axis, null, null, scale, deadzone, null, joystickId);
	}

	/**
	 * Creates a horizontal joystick hat binding.
	 *
	 * @param hat Hat index to watch.
	 * @param scale Value multiplier applied to the sampled digital axis.
	 * @param joystickId Optional specific joystick id to require.
	 * @return New joystick hat x-axis binding.
	 */
	public static inline function joystickHatX(hat:Int = 0, scale:Float = 1.0, ?joystickId:Int):InputAxisBinding
	{
		return new InputAxisBinding(InputAxisBindingKind.JOYSTICK_HAT_X, -1, null, null, scale, -1.0, null, joystickId, hat);
	}

	/**
	 * Creates a vertical joystick hat binding.
	 *
	 * @param hat Hat index to watch.
	 * @param scale Value multiplier applied to the sampled digital axis.
	 * @param joystickId Optional specific joystick id to require.
	 * @return New joystick hat y-axis binding.
	 */
	public static inline function joystickHatY(hat:Int = 0, scale:Float = 1.0, ?joystickId:Int):InputAxisBinding
	{
		return new InputAxisBinding(InputAxisBindingKind.JOYSTICK_HAT_Y, -1, null, null, scale, -1.0, null, joystickId, hat);
	}

	/**
	 * Creates a horizontal mouse-motion binding.
	 *
	 * @param scale Value multiplier applied to `mouseDeltaX`.
	 * @return New mouse-delta binding.
	 */
	public static inline function mouseDeltaX(scale:Float = 1.0):InputAxisBinding
	{
		return new InputAxisBinding(InputAxisBindingKind.MOUSE_DELTA_X, -1, null, null, scale);
	}

	/**
	 * Creates a vertical mouse-motion binding.
	 *
	 * @param scale Value multiplier applied to `mouseDeltaY`.
	 * @return New mouse-delta binding.
	 */
	public static inline function mouseDeltaY(scale:Float = 1.0):InputAxisBinding
	{
		return new InputAxisBinding(InputAxisBindingKind.MOUSE_DELTA_Y, -1, null, null, scale);
	}

	/**
	 * Creates a horizontal mouse-wheel binding.
	 *
	 * @param scale Value multiplier applied to `mouseWheelX`.
	 * @return New mouse-wheel binding.
	 */
	public static inline function mouseWheelX(scale:Float = 1.0):InputAxisBinding
	{
		return new InputAxisBinding(InputAxisBindingKind.MOUSE_WHEEL_X, -1, null, null, scale);
	}

	/**
	 * Creates a vertical mouse-wheel binding.
	 *
	 * @param scale Value multiplier applied to `mouseWheelY`.
	 * @return New mouse-wheel binding.
	 */
	public static inline function mouseWheelY(scale:Float = 1.0):InputAxisBinding
	{
		return new InputAxisBinding(InputAxisBindingKind.MOUSE_WHEEL_Y, -1, null, null, scale);
	}

	/**
	 * Creates a binding for a named virtual axis. Code sets it with `InputManager.setVirtualAxis`, and on-screen
	 * controls connected to the manager set theirs: a `VirtualStick` or `VirtualDPad` connected as `"pad"` sets
	 * `"pad.x"` and `"pad.y"`, from -1 to 1, down positive.
	 *
	 * @param name Virtual axis name.
	 * @param scale Value multiplier.
	 * @return New virtual axis binding.
	 */
	public static inline function virtual(name:String, scale:Float = 1.0):InputAxisBinding
	{
		return new InputAxisBinding(InputAxisBindingKind.VIRTUAL, -1, null, null, scale, -1.0, null, null, -1, name);
	}

	/**
	 * Checks whether another binding has the same value semantics.
	 *
	 * @param other Binding to compare against.
	 * @return `true` when both bindings represent the same lookup.
	 */
	public function matches(other:InputAxisBinding):Bool
	{
		if (other == null
			|| kind != other.kind
			|| code != other.code
			|| scale != other.scale
			|| deadzone != other.deadzone
			|| gamepadId != other.gamepadId
			|| joystickId != other.joystickId
			|| hat != other.hat
			|| name != other.name)
		{
			return false;
		}

		var negativeMatches = negative == null ? other.negative == null : negative.matches(other.negative);
		var positiveMatches = positive == null ? other.positive == null : positive.matches(other.positive);
		return negativeMatches && positiveMatches;
	}
}
