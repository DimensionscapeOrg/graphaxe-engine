package gxe.input;

import haxe.ds.IntMap;
import gx.display.Stage;
import gx.events.Event;
import gx.events.GamepadEvent;
import gx.events.JoystickEvent;
import gx.events.KeyboardEvent;
import gx.events.MouseEvent;
import gx.runtime.Window;
import gx.ui.VirtualButton;
import gx.ui.VirtualControl;
import gx.ui.VirtualDPad;
import gx.ui.VirtualDPadDirection;
import gx.ui.VirtualStick;
import gxe.BaseObject;
import gxe.game.GameApplication;
import gxe.input.InputAxisBinding;
import gxe.input.InputAxisBindingKind;
import gxe.input.InputButtonBinding;
import gxe.input.InputButtonBindingKind;
import gxe.input.InputHatDirection;
import gxe.input.InputMap;
import gxe.input.InputPressType;

/**
 * Engine-level gameplay input facade built on top of Graphaxe events.
 *
 * `InputManager` keeps Graphaxe as the source of truth for low-level input
 * dispatch, but captures a stable polling snapshot once per frame so gameplay
 * code can ask higher-level questions:
 *
 * - Which named actions are down or were tapped this frame?
 * - Which named axes should drive movement or look input?
 * - Which keyboard, mouse, gamepad, or joystick binding triggered an action?
 * - How long has a binding been held, and has it started repeating yet?
 *
 * Keyboard and mouse input are sourced from the active `Stage`, so normal
 * Graphaxe focus and event propagation rules still apply. Gamepad and joystick
 * input are sourced from the active host `Window`.
 *
 * Touch reaches actions through on-screen controls (`gx.ui.VirtualButton`,
 * `VirtualDPad`, `VirtualStick`) connected with `connectButton`, `connectDPad`
 * and `connectStick`: they press named virtual buttons and set named virtual
 * axes, which actions and axes bind with `InputButtonBinding.virtual` and
 * `InputAxisBinding.virtual`. Code can press the same virtual buttons
 * (`pressVirtual`) or an action itself (`pressAction`).
 *
 * @example
 * ```haxe
 * var input = engine.input;
 * input.bindKeyAction("jump", KeyCode.SPACE);
 * input.bindJoystickAction("jump", 0);
 * input.bindKeyAxis("moveX", KeyCode.A, KeyCode.D);
 *
 * if (input.wasActionTapped("jump"))
 * {
 * 	player.jump();
 * }
 *
 * player.moveX = input.getAxisClamped("moveX");
 * ```
 */
class InputManager extends BaseObject
{
	/** Attached application host used to discover the current stage and window. */
	public var application(default, null):GameApplication;

	/** Active Graphaxe stage currently being observed, or `null`. */
	public var stage(default, null):Stage;

	/** Active host window currently being observed for controller input, or `null`. */
	public var window(default, null):Window;

	/** Current stage-space mouse x-coordinate. */
	public var mouseX(default, null):Float = 0.0;

	/** Current stage-space mouse y-coordinate. */
	public var mouseY(default, null):Float = 0.0;

	/** Mouse movement accumulated since the previous `update()` call on the x-axis. */
	public var mouseDeltaX(default, null):Float = 0.0;

	/** Mouse movement accumulated since the previous `update()` call on the y-axis. */
	public var mouseDeltaY(default, null):Float = 0.0;

	/** Mouse wheel delta captured for the current frame on the x-axis. */
	public var mouseWheelX(default, null):Float = 0.0;

	/** Mouse wheel delta captured for the current frame on the y-axis. */
	public var mouseWheelY(default, null):Float = 0.0;

	/** Elapsed input-manager time in seconds. */
	public var elapsedTime(default, null):Float = 0.0;

	/** Maximum press duration that still counts as a tap. */
	public var tapMaxDuration:Float = 0.25;

	/** Maximum delay between taps for the second tap to count as a double-tap. */
	public var doubleTapMaxGap:Float = 0.30;

	/** Hold duration threshold used by `InputPressType.HELD` and `HOLD_STARTED`. */
	public var holdThreshold:Float = 0.45;

	/** Delay before a held binding begins reporting repeat events. */
	public var repeatDelay:Float = 0.45;

	/** Interval between repeat events once repeating has started. */
	public var repeatInterval:Float = 0.08;

	/** Default deadzone applied to gamepad-axis queries when a binding does not override it. */
	public var defaultGamepadDeadzone:Float = 0.25;

	/** Default deadzone applied to joystick-axis queries when a binding does not override it. */
	public var defaultJoystickDeadzone:Float = 0.25;

	/** Most recently active gamepad id, or `-1` when none has produced input yet. */
	public var lastActiveGamepadId(default, null):Int = -1;

	/** Most recently active joystick id, or `-1` when none has produced input yet. */
	public var lastActiveJoystickId(default, null):Int = -1;

	/** Default action/axis binding map used by the manager convenience APIs. */
	public var map(default, null):InputMap;

	private var attachedStage:Stage = null;
	private var attachedWindow:Window = null;
	private var keyStates:ButtonStateTracker;
	private var mouseButtonStates:ButtonStateTracker;
	private var edgeClock:InputEdgeClock;
	private var gamepads:IntMap<InputGamepadState>;
	/** Stick directions bound as buttons, each a virtual button code on every gamepad's `stickButtons`. */
	private var stickDirections:Array<InputStickDirection> = [];
	private var stickDirectionCodes:Map<String, Int> = new Map();
	private var joysticks:IntMap<InputJoystickState>;
	private var pendingMouseWheelX:Float = 0.0;
	private var pendingMouseWheelY:Float = 0.0;
	private var previousMouseX:Float = 0.0;
	private var previousMouseY:Float = 0.0;
	private var mousePositionInitialized:Bool = false;
	/** Virtual buttons by code; `virtualCodes` numbers their names. */
	private var virtualButtons:ButtonStateTracker;
	private var virtualCodes:Map<String, Int> = new Map();
	private var virtualAxes:Map<String, Float> = new Map();
	/** Actions pressed by code (`pressAction`), by code; `actionCodes` numbers the action names. */
	private var actionPresses:ButtonStateTracker;
	private var actionCodes:Map<String, Int> = new Map();
	private var connections:Array<VirtualConnection> = [];
	private var nextVirtualCode:Int = 0;
	private var nextActionCode:Int = 0;

	/**
	 * Creates an input manager with no bindings and no attached runtime host.
	 *
	 * @param application Optional application host to observe immediately.
	 */
	public function new(?application:GameApplication)
	{
		super();

		map = new InputMap();
		edgeClock = new InputEdgeClock();
		keyStates = new ButtonStateTracker();
		mouseButtonStates = new ButtonStateTracker();
		gamepads = new IntMap<InputGamepadState>();
		joysticks = new IntMap<InputJoystickState>();

		virtualButtons = new ButtonStateTracker();
		actionPresses = new ButtonStateTracker();
		configureTracker(keyStates);
		configureTracker(mouseButtonStates);
		configureTracker(virtualButtons);
		configureTracker(actionPresses);

		if (application != null)
		{
			attachTo(application);
		}
	}

	/**
	 * Attaches the manager to a `GameApplication`.
	 *
	 * Bindings are preserved across reattachment, but transient input state is
	 * cleared so stale presses cannot leak between hosts.
	 *
	 * @param application Application whose stage/window input should drive this manager.
	 */
	public function attachTo(application:GameApplication):Void
	{
		if (destroyed) return;
		attachedStage = null;
		attachedWindow = null;
		if (this.application == application)
		{
			syncRuntimeBindings();
			return;
		}

		if (this.application != null)
		{
			this.application.removeEventListener(Event.ADDED_TO_STAGE, onApplicationAddedToStage);
			this.application.removeEventListener(Event.REMOVED_FROM_STAGE, onApplicationRemovedFromStage);
		}

		detachRuntimeBindings();
		clearInputState();
		clearControllers();

		this.application = application;

		if (application != null)
		{
			application.addEventListener(Event.ADDED_TO_STAGE, onApplicationAddedToStage);
			application.addEventListener(Event.REMOVED_FROM_STAGE, onApplicationRemovedFromStage);
		}

		syncRuntimeBindings();
	}

	/**
	 * Attaches the manager directly to a stage/window pair without requiring a
	 * `GameApplication` host.
	 *
	 * This is useful for lightweight Graphaxe apps that poll input through
	 * `InputManager` but do not use `gxe.game.GameApplication`.
	 *
	 * @param stage Stage whose keyboard and mouse events should drive this manager.
	 * @param window Optional host window. When omitted, the manager uses `stage.window`.
	 */
	public function attachToStage(stage:Stage, ?window:Window):Void
	{
		if (destroyed) return;

		if (application != null)
		{
			application.removeEventListener(Event.ADDED_TO_STAGE, onApplicationAddedToStage);
			application.removeEventListener(Event.REMOVED_FROM_STAGE, onApplicationRemovedFromStage);
			application = null;
		}

		if (attachedStage == stage && attachedWindow == window)
		{
			syncRuntimeBindings();
			return;
		}

		detachRuntimeBindings();
		clearInputState();
		clearControllers();

		attachedStage = stage;
		attachedWindow = window;
		syncRuntimeBindings();
	}

	/**
	 * Detaches the manager from its current application host.
	 *
	 * Bindings remain intact so they can be reused after reattachment, but all
	 * runtime listeners and transient input state are removed immediately.
	 */
	public function detach():Void
	{
		if (application != null)
		{
			application.removeEventListener(Event.ADDED_TO_STAGE, onApplicationAddedToStage);
			application.removeEventListener(Event.REMOVED_FROM_STAGE, onApplicationRemovedFromStage);
		}

		application = null;
		attachedStage = null;
		attachedWindow = null;
		detachRuntimeBindings();
		clearInputState();
		clearControllers();
	}

	/**
	 * Replaces the full binding list for one logical action.
	 *
	 * @param action Logical action name such as `"jump"` or `"pause"`.
	 * @param bindings Complete replacement binding list. Pass `null` or an empty array to clear the action.
	 */
	public function setActionBindings(action:String, bindings:Array<InputButtonBinding>):Void
	{
		if (bindings != null) for (binding in bindings)
			if (binding != null && binding.kind == InputButtonBindingKind.GAMEPAD_STICK) stickDirectionCode(binding);
		map.setActionBindings(action, bindings);
	}

	/**
	 * Replaces the full binding list for one logical axis.
	 *
	 * @param axis Logical axis name such as `"moveX"` or `"lookY"`.
	 * @param bindings Complete replacement binding list. Pass `null` or an empty array to clear the axis.
	 */
	public function setAxisBindings(axis:String, bindings:Array<InputAxisBinding>):Void
	{
		map.setAxisBindings(axis, bindings);
	}

	/**
	 * Adds a named button/action binding.
	 *
	 * Multiple bindings can map to the same action name. An action is considered
	 * active when any of its bindings match the requested state.
	 *
	 * @param action Logical action name such as `"jump"` or `"pause"`.
	 * @param binding Concrete button binding to append.
	 * @return The same binding instance for chaining or local reuse.
	 */
	public function bindAction(action:String, binding:InputButtonBinding):InputButtonBinding
	{
		// Stick directions are followed from the moment they are bound, so the first flick has its edge
		if (binding != null && binding.kind == InputButtonBindingKind.GAMEPAD_STICK) stickDirectionCode(binding);
		return map.bindAction(action, binding);
	}

	/**
	 * Convenience helper that binds a keyboard key to an action.
	 *
	 * @param action Logical action name.
	 * @param keyCode Host key code, often from `lime.ui.KeyCode`.
	 * @return Newly created binding.
	 */
	public function bindKeyAction(action:String, keyCode:Int):InputButtonBinding
	{
		return bindAction(action, InputButtonBinding.key(keyCode));
	}

	/**
	 * Convenience helper that binds a mouse button to an action.
	 *
	 * @param action Logical action name.
	 * @param button Mouse button index, typically `0` left, `1` middle, `2` right.
	 * @return Newly created binding.
	 */
	public function bindMouseAction(action:String, button:Int = 0):InputButtonBinding
	{
		return bindAction(action, InputButtonBinding.mouse(button));
	}

	/**
	 * Convenience helper that binds a gamepad button to an action.
	 *
	 * When `gamepadId` is omitted, the binding matches any connected gamepad.
	 *
	 * @param action Logical action name.
	 * @param button Gamepad button index.
	 * @param gamepadId Optional specific gamepad id to require.
	 * @return Newly created binding.
	 */
	public function bindGamepadAction(action:String, button:Int, ?gamepadId:Int):InputButtonBinding
	{
		return bindAction(action, InputButtonBinding.gamepad(button, gamepadId));
	}

	/**
	 * Convenience helper that binds a gamepad stick pushed one way to an action, as `InputButtonBinding.gamepadStick`.
	 *
	 * @param action Logical action name.
	 * @param stick Which stick.
	 * @param direction Direction the stick is pushed.
	 * @param pressThreshold Push, from 0 to 1, that presses it.
	 * @param releaseThreshold Push below which it releases.
	 * @param gamepadId Optional specific gamepad id to require.
	 * @return Newly created binding.
	 */
	public function bindGamepadStickAction(action:String, stick:InputGamepadStick, direction:InputHatDirection, pressThreshold:Float = 0.5,
			releaseThreshold:Float = 0.35, ?gamepadId:Int):InputButtonBinding
	{
		return bindAction(action, InputButtonBinding.gamepadStick(stick, direction, pressThreshold, releaseThreshold, gamepadId));
	}

	/**
	 * Convenience helper that binds a joystick button to an action.
	 *
	 * When `joystickId` is omitted, the binding matches any connected joystick.
	 *
	 * @param action Logical action name.
	 * @param button Joystick button index.
	 * @param joystickId Optional specific joystick id to require.
	 * @return Newly created binding.
	 */
	public function bindJoystickAction(action:String, button:Int, ?joystickId:Int):InputButtonBinding
	{
		return bindAction(action, InputButtonBinding.joystick(button, joystickId));
	}

	/**
	 * Convenience helper that binds one joystick hat direction to an action.
	 *
	 * This supports cardinal and diagonal directions through `InputHatDirection`.
	 *
	 * @param action Logical action name.
	 * @param hat Hat index to watch.
	 * @param direction Required hat direction.
	 * @param joystickId Optional specific joystick id to require.
	 * @return Newly created binding.
	 */
	public function bindJoystickHatAction(action:String, hat:Int = 0, direction:InputHatDirection = InputHatDirection.UP, ?joystickId:Int):InputButtonBinding
	{
		return bindAction(action, InputButtonBinding.joystickHat(hat, direction, joystickId));
	}

	/**
	 * Adds a named axis binding.
	 *
	 * Axis values from multiple bindings are summed in insertion order. Use
	 * `getAxisClamped()` when a caller needs the combined value normalized into
	 * `[-1, 1]`.
	 *
	 * @param axis Logical axis name such as `"moveX"` or `"lookY"`.
	 * @param binding Concrete axis binding to append.
	 * @return The same binding instance for chaining or local reuse.
	 */
	public function bindAxis(axis:String, binding:InputAxisBinding):InputAxisBinding
	{
		return map.bindAxis(axis, binding);
	}

	/**
	 * Convenience helper that binds two keys as a digital axis.
	 *
	 * The negative key contributes `-scale` and the positive key contributes
	 * `+scale`.
	 *
	 * @param axis Logical axis name.
	 * @param negativeKeyCode Key code that should drive the negative direction.
	 * @param positiveKeyCode Key code that should drive the positive direction.
	 * @param scale Magnitude contributed by each matching direction.
	 * @return Newly created axis binding.
	 */
	public function bindKeyAxis(axis:String, negativeKeyCode:Int, positiveKeyCode:Int, scale:Float = 1.0):InputAxisBinding
	{
		return bindAxis(axis, InputAxisBinding.keys(negativeKeyCode, positiveKeyCode, scale));
	}

	/**
	 * Convenience helper that binds a gamepad axis.
	 *
	 * @param axis Logical axis name.
	 * @param gamepadAxisIndex Host gamepad axis index.
	 * @param scale Scale multiplier applied after deadzone filtering.
	 * @param deadzone Deadzone override, or a negative value to use `defaultGamepadDeadzone`.
	 * @param gamepadId Optional specific gamepad id to require.
	 * @return Newly created axis binding.
	 */
	public function bindGamepadAxis(axis:String, gamepadAxisIndex:Int, scale:Float = 1.0, deadzone:Float = -1.0, ?gamepadId:Int):InputAxisBinding
	{
		return bindAxis(axis, InputAxisBinding.gamepad(gamepadAxisIndex, scale, deadzone, gamepadId));
	}

	/**
	 * Convenience helper that binds a joystick axis.
	 *
	 * @param axis Logical axis name.
	 * @param joystickAxisIndex Host joystick axis index.
	 * @param scale Scale multiplier applied after deadzone filtering.
	 * @param deadzone Deadzone override, or a negative value to use `defaultJoystickDeadzone`.
	 * @param joystickId Optional specific joystick id to require.
	 * @return Newly created axis binding.
	 */
	public function bindJoystickAxis(axis:String, joystickAxisIndex:Int, scale:Float = 1.0, deadzone:Float = -1.0, ?joystickId:Int):InputAxisBinding
	{
		return bindAxis(axis, InputAxisBinding.joystick(joystickAxisIndex, scale, deadzone, joystickId));
	}

	/**
	 * Convenience helper that binds joystick hat left/right state to a logical axis.
	 *
	 * @param axis Logical axis name.
	 * @param hat Hat index to sample.
	 * @param scale Value multiplier applied to the sampled digital axis.
	 * @param joystickId Optional specific joystick id to require.
	 * @return Newly created axis binding.
	 */
	public function bindJoystickHatXAxis(axis:String, hat:Int = 0, scale:Float = 1.0, ?joystickId:Int):InputAxisBinding
	{
		return bindAxis(axis, InputAxisBinding.joystickHatX(hat, scale, joystickId));
	}

	/**
	 * Convenience helper that binds joystick hat up/down state to a logical axis.
	 *
	 * Up contributes `-scale` and down contributes `+scale`.
	 *
	 * @param axis Logical axis name.
	 * @param hat Hat index to sample.
	 * @param scale Value multiplier applied to the sampled digital axis.
	 * @param joystickId Optional specific joystick id to require.
	 * @return Newly created axis binding.
	 */
	public function bindJoystickHatYAxis(axis:String, hat:Int = 0, scale:Float = 1.0, ?joystickId:Int):InputAxisBinding
	{
		return bindAxis(axis, InputAxisBinding.joystickHatY(hat, scale, joystickId));
	}

	/**
	 * Convenience helper that binds horizontal mouse motion to an axis.
	 *
	 * @param axis Logical axis name.
	 * @param scale Scale multiplier applied to `mouseDeltaX`.
	 * @return Newly created axis binding.
	 */
	public function bindMouseDeltaXAxis(axis:String, scale:Float = 1.0):InputAxisBinding
	{
		return bindAxis(axis, InputAxisBinding.mouseDeltaX(scale));
	}

	/**
	 * Convenience helper that binds vertical mouse motion to an axis.
	 *
	 * @param axis Logical axis name.
	 * @param scale Scale multiplier applied to `mouseDeltaY`.
	 * @return Newly created axis binding.
	 */
	public function bindMouseDeltaYAxis(axis:String, scale:Float = 1.0):InputAxisBinding
	{
		return bindAxis(axis, InputAxisBinding.mouseDeltaY(scale));
	}

	/**
	 * Convenience helper that binds horizontal mouse-wheel input to an axis.
	 *
	 * @param axis Logical axis name.
	 * @param scale Scale multiplier applied to `mouseWheelX`.
	 * @return Newly created axis binding.
	 */
	public function bindMouseWheelXAxis(axis:String, scale:Float = 1.0):InputAxisBinding
	{
		return bindAxis(axis, InputAxisBinding.mouseWheelX(scale));
	}

	/**
	 * Convenience helper that binds vertical mouse-wheel input to an axis.
	 *
	 * @param axis Logical axis name.
	 * @param scale Scale multiplier applied to `mouseWheelY`.
	 * @return Newly created axis binding.
	 */
	public function bindMouseWheelYAxis(axis:String, scale:Float = 1.0):InputAxisBinding
	{
		return bindAxis(axis, InputAxisBinding.mouseWheelY(scale));
	}

	/**
	 * Removes one action binding that matches the supplied value.
	 *
	 * @param action Logical action name.
	 * @param binding Binding value to remove.
	 * @return `true` when a matching binding was removed.
	 */
	public function removeActionBinding(action:String, binding:InputButtonBinding):Bool
	{
		return map.removeActionBinding(action, binding);
	}

	/**
	 * Removes one axis binding that matches the supplied value.
	 *
	 * @param axis Logical axis name.
	 * @param binding Binding value to remove.
	 * @return `true` when a matching binding was removed.
	 */
	public function removeAxisBinding(axis:String, binding:InputAxisBinding):Bool
	{
		return map.removeAxisBinding(axis, binding);
	}

	/**
	 * Removes every binding registered under one action name.
	 *
	 * @param action Logical action name to clear.
	 */
	public inline function clearActionBindings(action:String):Void
	{
		map.clearActionBindings(action);
	}

	/**
	 * Removes every binding registered under one axis name.
	 *
	 * @param axis Logical axis name to clear.
	 */
	public inline function clearAxisBindings(axis:String):Void
	{
		map.clearAxisBindings(axis);
	}

	/**
	 * Removes every action and axis binding currently registered.
	 */
	public function clearBindings():Void
	{
		map.clear();
	}

	/**
	 * Returns a copy of the bindings currently mapped to one action name.
	 *
	 * @param action Logical action name to inspect.
	 * @return Snapshot array of bindings, which may be empty.
	 */
	public function getActionBindings(action:String):Array<InputButtonBinding>
	{
		return map.getActionBindings(action);
	}

	/**
	 * Returns a copy of the bindings currently mapped to one axis name.
	 *
	 * @param axis Logical axis name to inspect.
	 * @return Snapshot array of bindings, which may be empty.
	 */
	public function getAxisBindings(axis:String):Array<InputAxisBinding>
	{
		return map.getAxisBindings(axis);
	}

	/**
	 * Checks whether a raw key is currently held down.
	 *
	 * @param keyCode Host key code to query.
	 * @return `true` when the key is currently held.
	 */
	public inline function isKeyDown(keyCode:Int):Bool
	{
		return keyStates.isDown(keyCode);
	}

	/**
	 * Checks whether a raw key became pressed during the current frame.
	 *
	 * @param keyCode Host key code to query.
	 * @return `true` when the key transitioned to down this frame.
	 */
	public inline function wasKeyPressed(keyCode:Int):Bool
	{
		return keyStates.wasPressed(keyCode);
	}

	/**
	 * Checks whether a raw key became released during the current frame.
	 *
	 * @param keyCode Host key code to query.
	 * @return `true` when the key transitioned to up this frame.
	 */
	public inline function wasKeyReleased(keyCode:Int):Bool
	{
		return keyStates.wasReleased(keyCode);
	}

	/**
	 * Evaluates one key against a richer press semantic.
	 *
	 * @param keyCode Host key code to query.
	 * @param pressType Press semantic to evaluate.
	 * @param holdDuration Optional hold threshold override for `HELD`.
	 * @return `true` when the key matches the requested press semantic.
	 */
	public function matchesKeyPress(keyCode:Int, pressType:InputPressType, holdDuration:Float = -1.0):Bool
	{
		return keyStates.matches(keyCode, pressType, holdDuration);
	}

	/**
	 * Returns the current hold duration for one key.
	 *
	 * @param keyCode Host key code to query.
	 * @return Current hold duration in seconds, or `0.0` when the key is up.
	 */
	public function getKeyHoldDuration(keyCode:Int):Float
	{
		return keyStates.getHoldDuration(keyCode);
	}

	/**
	 * Checks whether a raw mouse button is currently held down.
	 *
	 * @param button Mouse button index to query.
	 * @return `true` when the button is currently held.
	 */
	public inline function isMouseButtonDown(button:Int):Bool
	{
		return mouseButtonStates.isDown(button);
	}

	/**
	 * Checks whether a raw mouse button became pressed during the current frame.
	 *
	 * @param button Mouse button index to query.
	 * @return `true` when the button transitioned to down this frame.
	 */
	public inline function wasMouseButtonPressed(button:Int):Bool
	{
		return mouseButtonStates.wasPressed(button);
	}

	/**
	 * Checks whether a raw mouse button became released during the current frame.
	 *
	 * @param button Mouse button index to query.
	 * @return `true` when the button transitioned to up this frame.
	 */
	public inline function wasMouseButtonReleased(button:Int):Bool
	{
		return mouseButtonStates.wasReleased(button);
	}

	/**
	 * Evaluates one mouse button against a richer press semantic.
	 *
	 * @param button Mouse button index to query.
	 * @param pressType Press semantic to evaluate.
	 * @param holdDuration Optional hold threshold override for `HELD`.
	 * @return `true` when the button matches the requested press semantic.
	 */
	public function matchesMouseButtonPress(button:Int, pressType:InputPressType, holdDuration:Float = -1.0):Bool
	{
		return mouseButtonStates.matches(button, pressType, holdDuration);
	}

	/**
	 * Returns the current hold duration for one mouse button.
	 *
	 * @param button Mouse button index to query.
	 * @return Current hold duration in seconds, or `0.0` when the button is up.
	 */
	public function getMouseButtonHoldDuration(button:Int):Float
	{
		return mouseButtonStates.getHoldDuration(button);
	}

	/**
	 * Checks whether a raw gamepad button is currently held down.
	 *
	 * When `gamepadId` is omitted, the query matches any connected gamepad.
	 *
	 * @param button Gamepad button index to query.
	 * @param gamepadId Optional specific gamepad id to require.
	 * @return `true` when a matching gamepad button is currently held.
	 */
	public function isGamepadButtonDown(button:Int, ?gamepadId:Int):Bool
	{
		return gamepadButtonQuery(button, gamepadId, function(state:InputGamepadState):Bool
		{
			return state.buttons.isDown(button);
		});
	}

	/**
	 * Checks whether a raw gamepad button became pressed during the current frame.
	 *
	 * @param button Gamepad button index to query.
	 * @param gamepadId Optional specific gamepad id to require.
	 * @return `true` when a matching gamepad button transitioned to down this frame.
	 */
	public function wasGamepadButtonPressed(button:Int, ?gamepadId:Int):Bool
	{
		return gamepadButtonQuery(button, gamepadId, function(state:InputGamepadState):Bool
		{
			return state.buttons.wasPressed(button);
		});
	}

	/**
	 * Checks whether a raw gamepad button became released during the current frame.
	 *
	 * @param button Gamepad button index to query.
	 * @param gamepadId Optional specific gamepad id to require.
	 * @return `true` when a matching gamepad button transitioned to up this frame.
	 */
	public function wasGamepadButtonReleased(button:Int, ?gamepadId:Int):Bool
	{
		return gamepadButtonQuery(button, gamepadId, function(state:InputGamepadState):Bool
		{
			return state.buttons.wasReleased(button);
		});
	}

	/**
	 * Evaluates one gamepad button against a richer press semantic.
	 *
	 * @param button Gamepad button index to query.
	 * @param pressType Press semantic to evaluate.
	 * @param gamepadId Optional specific gamepad id to require.
	 * @param holdDuration Optional hold threshold override for `HELD`.
	 * @return `true` when a matching gamepad button satisfies the requested semantic.
	 */
	public function matchesGamepadButtonPress(button:Int, pressType:InputPressType, ?gamepadId:Int, holdDuration:Float = -1.0):Bool
	{
		return gamepadButtonQuery(button, gamepadId, function(state:InputGamepadState):Bool
		{
			return state.buttons.matches(button, pressType, holdDuration);
		});
	}

	/**
	 * Returns the strongest current hold duration among matching gamepad buttons.
	 *
	 * @param button Gamepad button index to query.
	 * @param gamepadId Optional specific gamepad id to require.
	 * @return Hold duration in seconds, or `0.0` when no matching button is down.
	 */
	public function getGamepadButtonHoldDuration(button:Int, ?gamepadId:Int):Float
	{
		if (gamepadId != null)
		{
			var state = gamepads.get(gamepadId);
			return state != null ? state.buttons.getHoldDuration(button) : 0.0;
		}

		var strongest = 0.0;
		for (state in gamepads)
		{
			var duration = state.buttons.getHoldDuration(button);
			if (duration > strongest) strongest = duration;
		}
		return strongest;
	}

	/**
	 * Returns a filtered gamepad axis value.
	 *
	 * When `gamepadId` is omitted, the value with the greatest absolute
	 * magnitude across all connected pads is returned.
	 *
	 * @param axis Gamepad axis index to query.
	 * @param gamepadId Optional specific gamepad id to require.
	 * @param deadzone Deadzone override, or a negative value to use `defaultGamepadDeadzone`.
	 * @return Deadzone-filtered axis value, or `0.0` when no matching input exists.
	 */
	public function getGamepadAxis(axis:Int, ?gamepadId:Int, deadzone:Float = -1.0):Float
	{
		var resolvedDeadzone = resolveDeadzone(deadzone, defaultGamepadDeadzone);

		if (gamepadId != null)
		{
			var state = gamepads.get(gamepadId);
			return normalizeAxis(state != null ? state.getAxis(axis) : 0.0, resolvedDeadzone);
		}

		var strongest = 0.0;
		for (state in gamepads)
		{
			var value = normalizeAxis(state.getAxis(axis), resolvedDeadzone);
			if (Math.abs(value) > Math.abs(strongest)) strongest = value;
		}
		return strongest;
	}

	/**
	 * Checks whether a raw joystick button is currently held down.
	 *
	 * When `joystickId` is omitted, the query matches any connected joystick.
	 *
	 * @param button Joystick button index to query.
	 * @param joystickId Optional specific joystick id to require.
	 * @return `true` when a matching joystick button is currently held.
	 */
	public function isJoystickButtonDown(button:Int, ?joystickId:Int):Bool
	{
		return joystickButtonQuery(button, joystickId, function(state:InputJoystickState):Bool
		{
			return state.buttons.isDown(button);
		});
	}

	/**
	 * Checks whether a raw joystick button became pressed during the current frame.
	 *
	 * @param button Joystick button index to query.
	 * @param joystickId Optional specific joystick id to require.
	 * @return `true` when a matching joystick button transitioned to down this frame.
	 */
	public function wasJoystickButtonPressed(button:Int, ?joystickId:Int):Bool
	{
		return joystickButtonQuery(button, joystickId, function(state:InputJoystickState):Bool
		{
			return state.buttons.wasPressed(button);
		});
	}

	/**
	 * Checks whether a raw joystick button became released during the current frame.
	 *
	 * @param button Joystick button index to query.
	 * @param joystickId Optional specific joystick id to require.
	 * @return `true` when a matching joystick button transitioned to up this frame.
	 */
	public function wasJoystickButtonReleased(button:Int, ?joystickId:Int):Bool
	{
		return joystickButtonQuery(button, joystickId, function(state:InputJoystickState):Bool
		{
			return state.buttons.wasReleased(button);
		});
	}

	/**
	 * Evaluates one joystick button against a richer press semantic.
	 *
	 * @param button Joystick button index to query.
	 * @param pressType Press semantic to evaluate.
	 * @param joystickId Optional specific joystick id to require.
	 * @param holdDuration Optional hold threshold override for `HELD`.
	 * @return `true` when a matching joystick button satisfies the requested semantic.
	 */
	public function matchesJoystickButtonPress(button:Int, pressType:InputPressType, ?joystickId:Int, holdDuration:Float = -1.0):Bool
	{
		return joystickButtonQuery(button, joystickId, function(state:InputJoystickState):Bool
		{
			return state.buttons.matches(button, pressType, holdDuration);
		});
	}

	/**
	 * Returns the strongest current hold duration among matching joystick buttons.
	 *
	 * @param button Joystick button index to query.
	 * @param joystickId Optional specific joystick id to require.
	 * @return Hold duration in seconds, or `0.0` when no matching button is down.
	 */
	public function getJoystickButtonHoldDuration(button:Int, ?joystickId:Int):Float
	{
		if (joystickId != null)
		{
			var state = joysticks.get(joystickId);
			return state != null ? state.buttons.getHoldDuration(button) : 0.0;
		}

		var strongest = 0.0;
		for (state in joysticks)
		{
			var duration = state.buttons.getHoldDuration(button);
			if (duration > strongest) strongest = duration;
		}
		return strongest;
	}

	/**
	 * Evaluates one joystick hat direction against a richer press semantic.
	 *
	 * @param hat Hat index to query.
	 * @param direction Direction to test.
	 * @param pressType Press semantic to evaluate.
	 * @param joystickId Optional specific joystick id to require.
	 * @param holdDuration Optional hold threshold override for `HELD`.
	 * @return `true` when a matching hat direction satisfies the requested semantic.
	 */
	public function matchesJoystickHatPress(hat:Int, direction:InputHatDirection, pressType:InputPressType, ?joystickId:Int, holdDuration:Float = -1.0):Bool
	{
		var code = InputJoystickState.makeHatButtonCode(hat, direction);

		if (joystickId != null)
		{
			var state = joysticks.get(joystickId);
			return state != null ? state.hatButtons.matches(code, pressType, holdDuration) : false;
		}

		for (state in joysticks)
		{
			if (state.hatButtons.matches(code, pressType, holdDuration)) return true;
		}
		return false;
	}

	/**
	 * Checks whether a joystick hat currently includes one direction.
	 *
	 * @param hat Hat index to query.
	 * @param direction Direction to test.
	 * @param joystickId Optional specific joystick id to require.
	 * @return `true` when the current hat position includes the requested direction.
	 */
	public function isJoystickHatDirectionDown(hat:Int, direction:InputHatDirection, ?joystickId:Int):Bool
	{
		return matchesJoystickHatPress(hat, direction, InputPressType.DOWN, joystickId);
	}

	/**
	 * Returns the current raw joystick hat position.
	 *
	 * When `joystickId` is omitted, the first non-centered matching hat position
	 * is returned. If every matching hat is centered, `CENTER` is returned.
	 *
	 * @param hat Hat index to query.
	 * @param joystickId Optional specific joystick id to require.
	 * @return Current hat position value.
	 */
	public function getJoystickHatPosition(hat:Int = 0, ?joystickId:Int):InputHatDirection
	{
		if (joystickId != null)
		{
			var state = joysticks.get(joystickId);
			return cast (state != null ? state.getHatPosition(hat) : InputHatDirection.CENTER);
		}

		for (state in joysticks)
		{
			var position = state.getHatPosition(hat);
			if (position != InputHatDirection.CENTER) return cast position;
		}

		return InputHatDirection.CENTER;
	}

	/**
	 * Returns the current horizontal joystick hat axis value.
	 *
	 * Left contributes `-1` and right contributes `+1`.
	 *
	 * @param hat Hat index to query.
	 * @param joystickId Optional specific joystick id to require.
	 * @return Current horizontal hat axis value.
	 */
	public function getJoystickHatXAxis(hat:Int = 0, ?joystickId:Int):Float
	{
		if (joystickId != null)
		{
			var state = joysticks.get(joystickId);
			return state != null ? InputHatDirection.horizontal(state.getHatPosition(hat)) : 0.0;
		}

		var strongest = 0.0;
		for (state in joysticks)
		{
			var value = InputHatDirection.horizontal(state.getHatPosition(hat));
			if (Math.abs(value) > Math.abs(strongest)) strongest = value;
		}
		return strongest;
	}

	/**
	 * Returns the current vertical joystick hat axis value.
	 *
	 * Up contributes `-1` and down contributes `+1`.
	 *
	 * @param hat Hat index to query.
	 * @param joystickId Optional specific joystick id to require.
	 * @return Current vertical hat axis value.
	 */
	public function getJoystickHatYAxis(hat:Int = 0, ?joystickId:Int):Float
	{
		if (joystickId != null)
		{
			var state = joysticks.get(joystickId);
			return state != null ? InputHatDirection.vertical(state.getHatPosition(hat)) : 0.0;
		}

		var strongest = 0.0;
		for (state in joysticks)
		{
			var value = InputHatDirection.vertical(state.getHatPosition(hat));
			if (Math.abs(value) > Math.abs(strongest)) strongest = value;
		}
		return strongest;
	}

	/**
	 * Returns a filtered joystick axis value.
	 *
	 * When `joystickId` is omitted, the value with the greatest absolute
	 * magnitude across all connected joysticks is returned.
	 *
	 * @param axis Joystick axis index to query.
	 * @param joystickId Optional specific joystick id to require.
	 * @param deadzone Deadzone override, or a negative value to use `defaultJoystickDeadzone`.
	 * @return Deadzone-filtered axis value, or `0.0` when no matching input exists.
	 */
	public function getJoystickAxis(axis:Int, ?joystickId:Int, deadzone:Float = -1.0):Float
	{
		var resolvedDeadzone = resolveDeadzone(deadzone, defaultJoystickDeadzone);

		if (joystickId != null)
		{
			var state = joysticks.get(joystickId);
			return normalizeAxis(state != null ? state.getAxis(axis) : 0.0, resolvedDeadzone);
		}

		var strongest = 0.0;
		for (state in joysticks)
		{
			var value = normalizeAxis(state.getAxis(axis), resolvedDeadzone);
			if (Math.abs(value) > Math.abs(strongest)) strongest = value;
		}
		return strongest;
	}

	/**
	 * Binds a named virtual button to an action: `bindAction(action, InputButtonBinding.virtual(name))`.
	 *
	 * @param action Logical action name.
	 * @param name Virtual button name, such as `"attack"` or `"pad.up"`.
	 * @return Newly created binding.
	 */
	public function bindVirtualAction(action:String, name:String):InputButtonBinding
	{
		return bindAction(action, InputButtonBinding.virtual(name));
	}

	/**
	 * Binds a named virtual axis to an axis: `bindAxis(axis, InputAxisBinding.virtual(name, scale))`.
	 *
	 * @param axis Logical axis name.
	 * @param name Virtual axis name, such as `"pad.x"`.
	 * @param scale Value multiplier.
	 * @return Newly created binding.
	 */
	public function bindVirtualAxis(axis:String, name:String, scale:Float = 1.0):InputAxisBinding
	{
		return bindAxis(axis, InputAxisBinding.virtual(name, scale));
	}

	/**
	 * Presses a named virtual button, now. Actions bound to it with `InputButtonBinding.virtual(name)` see the press
	 * on the next `update()`, with the same edges, taps, holds and repeats a key has. Pressing it again while it is
	 * down does nothing.
	 *
	 * @param name Virtual button name.
	 */
	public function pressVirtual(name:String):Void
	{
		if (destroyed || name == null) return;
		configureTracker(virtualButtons);
		virtualButtons.markDown(virtualCode(name), elapsedTime);
	}

	/**
	 * Releases a named virtual button, now.
	 *
	 * @param name Virtual button name.
	 */
	public function releaseVirtual(name:String):Void
	{
		if (destroyed || name == null) return;
		var code = virtualCodes.get(name);
		if (code == null) return;
		configureTracker(virtualButtons);
		virtualButtons.markUp(code, elapsedTime);
	}

	/**
	 * Whether a named virtual button is down.
	 *
	 * @param name Virtual button name.
	 * @return `true` while it is pressed.
	 */
	public function isVirtualDown(name:String):Bool
	{
		var code = name != null ? virtualCodes.get(name) : null;
		return code != null && virtualButtons.isDown(code);
	}

	/**
	 * Sets a named virtual axis. Axes bound to it with `InputAxisBinding.virtual(name)` read this value, times their
	 * scale, until it is set again; it is not cleared each frame.
	 *
	 * @param name Virtual axis name.
	 * @param value The value, usually from -1 to 1.
	 */
	public function setVirtualAxis(name:String, value:Float):Void
	{
		if (destroyed || name == null) return;
		if (value == 0.0) virtualAxes.remove(name);
		else virtualAxes.set(name, value);
	}

	/**
	 * The value of a named virtual axis.
	 *
	 * @param name Virtual axis name.
	 * @return Its value, or `0.0` when it was never set.
	 */
	public function getVirtualAxis(name:String):Float
	{
		var value = name != null ? virtualAxes.get(name) : null;
		return value != null ? value : 0.0;
	}

	/**
	 * Presses an action from code, with no binding: the action is down, as if one of its bindings were, until
	 * `releaseAction`. It has the same edges, taps, holds and repeats, seen on the next `update()`.
	 *
	 * @param action Logical action name.
	 */
	public function pressAction(action:String):Void
	{
		if (destroyed || action == null) return;
		var code = actionCodes.get(action);
		if (code == null)
		{
			code = nextActionCode++;
			actionCodes.set(action, code);
		}
		configureTracker(actionPresses);
		actionPresses.markDown(code, elapsedTime);
	}

	/**
	 * Releases an action pressed with `pressAction`. Its bindings are not affected.
	 *
	 * @param action Logical action name.
	 */
	public function releaseAction(action:String):Void
	{
		if (destroyed || action == null) return;
		var code = actionCodes.get(action);
		if (code == null) return;
		configureTracker(actionPresses);
		actionPresses.markUp(code, elapsedTime);
	}

	/**
	 * Connects an on-screen button: while it is down, the virtual button `name` is.
	 *
	 * ```haxe
	 * input.connectButton(attackButton, "attack");
	 * input.bindVirtualAction("attack", "attack");
	 * ```
	 *
	 * @param button The button.
	 * @param name Virtual button name it presses.
	 */
	public function connectButton(button:VirtualButton, name:String):Void
	{
		if (button == null || name == null || destroyed) return;
		addConnection(new VirtualConnection(this, button, name, VirtualConnection.BUTTON, 0.0, 0.0));
	}

	/**
	 * Connects an on-screen D-pad. While it points up, the virtual button `name + ".up"` is down, and likewise
	 * `".down"`, `".left"` and `".right"` (two of them for a diagonal). It also sets the virtual axes `name + ".x"`
	 * and `name + ".y"` to -1, 0 or 1, down positive.
	 *
	 * ```haxe
	 * input.connectDPad(dpad, "pad");
	 * input.bindVirtualAction("moveUp", "pad.up");
	 * input.bindVirtualAxis("moveX", "pad.x");
	 * ```
	 *
	 * @param dpad The D-pad.
	 * @param name Prefix of the virtual buttons and axes it sets.
	 */
	public function connectDPad(dpad:VirtualDPad, name:String):Void
	{
		if (dpad == null || name == null || destroyed) return;
		addConnection(new VirtualConnection(this, dpad, name, VirtualConnection.DPAD, 0.0, 0.0));
	}

	/**
	 * Connects an on-screen stick. It sets the virtual axes `name + ".x"` and `name + ".y"` to its value, and presses
	 * the virtual buttons `name + ".up"`, `".down"`, `".left"` and `".right"` while it is pushed that way at least
	 * `pressThreshold`, releasing each when it comes back below `releaseThreshold`, so it can move a character
	 * bound to buttons too.
	 *
	 * @param stick The stick.
	 * @param name Prefix of the virtual axes and buttons it sets.
	 * @param pressThreshold Push, from 0 to 1, that presses a direction's button.
	 * @param releaseThreshold Push below which it releases; kept at or below `pressThreshold`.
	 */
	public function connectStick(stick:VirtualStick, name:String, pressThreshold:Float = 0.5, releaseThreshold:Float = 0.35):Void
	{
		if (stick == null || name == null || destroyed) return;
		addConnection(new VirtualConnection(this, stick, name, VirtualConnection.STICK, pressThreshold,
			releaseThreshold < pressThreshold ? releaseThreshold : pressThreshold));
	}

	/**
	 * Disconnects an on-screen control connected with `connectButton`, `connectDPad` or `connectStick`, releasing
	 * the virtual buttons it held and zeroing its axes.
	 *
	 * @param control The control.
	 * @return `true` when it was connected.
	 */
	public function disconnect(control:VirtualControl):Bool
	{
		for (index in 0...connections.length)
		{
			var connection = connections[index];
			if (connection.control != control) continue;
			connections.splice(index, 1);
			connection.dispose();
			return true;
		}
		return false;
	}

	/** Disconnects every connected on-screen control. */
	public function disconnectAll():Void
	{
		var all = connections;
		connections = [];
		for (connection in all) connection.dispose();
	}

	private function addConnection(connection:VirtualConnection):Void
	{
		disconnect(connection.control);
		connections.push(connection);
		connection.sync();
	}

	private function virtualCode(name:String):Int
	{
		var code = virtualCodes.get(name);
		if (code == null)
		{
			code = nextVirtualCode++;
			virtualCodes.set(name, code);
		}
		return code;
	}

	/**
	 * Hides the pressed, released, tapped and double-tapped edges of every press made so far. Keys and buttons still
	 * held stay down, and holds and repeats go on. Call it after acting on input in a way that changes screens outside
	 * a `GameStateHost`, so the next screen does not act on the same press again; the host already hides earlier
	 * presses from each state it enters or resumes.
	 */
	public function consumePresses():Void
	{
		edgeClock.consumedBefore = edgeClock.next;
	}

	/** The number the next press will get; a state entered now sees only presses from this one on. */
	@:allow(gxe.state.GameStateHost)
	private function __nextPressSequence():Int
	{
		return edgeClock.next;
	}

	/** While a state updates, presses numbered below `floor` (made before it entered) show no edges. */
	@:allow(gxe.state.GameStateHost)
	private function __setPressFloor(floor:Int):Void
	{
		edgeClock.floor = floor;
	}

	/**
	 * Checks whether a named action is currently held.
	 *
	 * @param action Logical action name to query.
	 * @return `true` when any binding mapped to the action is down.
	 */
	public function isActionDown(action:String):Bool
	{
		return matchesActionPress(action, InputPressType.DOWN);
	}

	/**
	 * Checks whether a named action became pressed during the current frame.
	 *
	 * @param action Logical action name to query.
	 * @return `true` when any binding mapped to the action was pressed this frame.
	 */
	public function wasActionPressed(action:String):Bool
	{
		return matchesActionPress(action, InputPressType.PRESSED);
	}

	/**
	 * Checks whether a named action became released during the current frame.
	 *
	 * @param action Logical action name to query.
	 * @return `true` when any binding mapped to the action was released this frame.
	 */
	public function wasActionReleased(action:String):Bool
	{
		return matchesActionPress(action, InputPressType.RELEASED);
	}

	/**
	 * Checks whether a named action produced a tap this frame.
	 *
	 * @param action Logical action name to query.
	 * @return `true` when any binding mapped to the action was tapped this frame.
	 */
	public function wasActionTapped(action:String):Bool
	{
		return matchesActionPress(action, InputPressType.TAPPED);
	}

	/**
	 * Checks whether a named action produced a double-tap this frame.
	 *
	 * @param action Logical action name to query.
	 * @return `true` when any binding mapped to the action was double-tapped this frame.
	 */
	public function wasActionDoubleTapped(action:String):Bool
	{
		return matchesActionPress(action, InputPressType.DOUBLE_TAPPED);
	}

	/**
	 * Checks whether a named action crossed the hold threshold this frame.
	 *
	 * @param action Logical action name to query.
	 * @return `true` when any binding mapped to the action started holding this frame.
	 */
	public function wasActionHoldStarted(action:String):Bool
	{
		return matchesActionPress(action, InputPressType.HOLD_STARTED);
	}

	/**
	 * Checks whether a named action is currently held beyond a threshold.
	 *
	 * @param action Logical action name to query.
	 * @param holdDuration Optional threshold override. Pass a negative value to use `holdThreshold`.
	 * @return `true` when any binding mapped to the action is currently held long enough.
	 */
	public function isActionHeld(action:String, holdDuration:Float = -1.0):Bool
	{
		return matchesActionPress(action, InputPressType.HELD, holdDuration);
	}

	/**
	 * Checks whether a named action emitted a repeat pulse this frame.
	 *
	 * @param action Logical action name to query.
	 * @return `true` when any binding mapped to the action repeated this frame.
	 */
	public function wasActionRepeated(action:String):Bool
	{
		return matchesActionPress(action, InputPressType.REPEATED);
	}

	/**
	 * Evaluates one named action against a richer press semantic.
	 *
	 * @param action Logical action name to query.
	 * @param pressType Press semantic to evaluate.
	 * @param holdDuration Optional hold threshold override for `HELD`.
	 * @return `true` when any binding mapped to the action matches.
	 */
	public function matchesActionPress(action:String, pressType:InputPressType, holdDuration:Float = -1.0):Bool
	{
		if (map.matchesActionPress(this, action, pressType, holdDuration)) return true;
		var code = action != null ? actionCodes.get(action) : null;
		return code != null && actionPresses.matches(code, pressType, holdDuration);
	}

	/**
	 * Returns the longest current hold duration among bindings mapped to one action.
	 *
	 * @param action Logical action name to query.
	 * @return Longest current hold duration in seconds, or `0.0` when no matching binding is down.
	 */
	public function getActionHoldDuration(action:String):Float
	{
		var duration = map.getActionHoldDuration(this, action);
		var code = action != null ? actionCodes.get(action) : null;
		if (code != null)
		{
			var pressed = actionPresses.getHoldDuration(code);
			if (pressed > duration) duration = pressed;
		}
		return duration;
	}

	/**
	 * Checks whether one concrete button binding is currently held.
	 *
	 * @param binding Binding to evaluate.
	 * @return `true` when the binding currently matches active input.
	 */
	public function isBindingDown(binding:InputButtonBinding):Bool
	{
		return matchesBindingPress(binding, InputPressType.DOWN);
	}

	/**
	 * Checks whether one concrete button binding became pressed during the current frame.
	 *
	 * @param binding Binding to evaluate.
	 * @return `true` when the binding matched a press this frame.
	 */
	public function wasBindingPressed(binding:InputButtonBinding):Bool
	{
		return matchesBindingPress(binding, InputPressType.PRESSED);
	}

	/**
	 * Checks whether one concrete button binding became released during the current frame.
	 *
	 * @param binding Binding to evaluate.
	 * @return `true` when the binding matched a release this frame.
	 */
	public function wasBindingReleased(binding:InputButtonBinding):Bool
	{
		return matchesBindingPress(binding, InputPressType.RELEASED);
	}

	/**
	 * Evaluates one concrete button binding against a richer press semantic.
	 *
	 * @param binding Binding to evaluate.
	 * @param pressType Press semantic to evaluate.
	 * @param holdDuration Optional hold threshold override for `HELD`.
	 * @return `true` when the binding matches the requested press semantic.
	 */
	public function matchesBindingPress(binding:InputButtonBinding, pressType:InputPressType, holdDuration:Float = -1.0):Bool
	{
		if (binding == null) return false;

		return switch (binding.kind)
		{
			case InputButtonBindingKind.KEY:
				keyStates.matches(binding.code, pressType, holdDuration);
			case InputButtonBindingKind.MOUSE_BUTTON:
				mouseButtonStates.matches(binding.code, pressType, holdDuration);
			case InputButtonBindingKind.GAMEPAD_BUTTON:
				matchesGamepadButtonPress(binding.code, pressType, binding.gamepadId, holdDuration);
			case InputButtonBindingKind.JOYSTICK_BUTTON:
				matchesJoystickButtonPress(binding.code, pressType, binding.joystickId, holdDuration);
			case InputButtonBindingKind.JOYSTICK_HAT:
				matchesJoystickHatPress(binding.hat, cast binding.direction, pressType, binding.joystickId, holdDuration);
			case InputButtonBindingKind.GAMEPAD_STICK:
				var code = stickDirectionCode(binding);
				gamepadButtonQuery(code, binding.gamepadId, state -> state.stickButtons.matches(code, pressType, holdDuration));
			case InputButtonBindingKind.VIRTUAL:
				var code = binding.name != null ? virtualCodes.get(binding.name) : null;
				code != null && virtualButtons.matches(code, pressType, holdDuration);
		};
	}

	/**
	 * Returns the current hold duration for one concrete button binding.
	 *
	 * @param binding Binding to evaluate.
	 * @return Current hold duration in seconds, or `0.0` when the binding is not held.
	 */
	public function getBindingHoldDuration(binding:InputButtonBinding):Float
	{
		if (binding == null) return 0.0;

		return switch (binding.kind)
		{
			case InputButtonBindingKind.KEY:
				keyStates.getHoldDuration(binding.code);
			case InputButtonBindingKind.MOUSE_BUTTON:
				mouseButtonStates.getHoldDuration(binding.code);
			case InputButtonBindingKind.GAMEPAD_BUTTON:
				getGamepadButtonHoldDuration(binding.code, binding.gamepadId);
			case InputButtonBindingKind.JOYSTICK_BUTTON:
				getJoystickButtonHoldDuration(binding.code, binding.joystickId);
			case InputButtonBindingKind.JOYSTICK_HAT:
				getJoystickHatHoldDuration(binding.hat, cast binding.direction, binding.joystickId);
			case InputButtonBindingKind.GAMEPAD_STICK:
				getStickDirectionHoldDuration(stickDirectionCode(binding), binding.gamepadId);
			case InputButtonBindingKind.VIRTUAL:
				var code = binding.name != null ? virtualCodes.get(binding.name) : null;
				code != null ? virtualButtons.getHoldDuration(code) : 0.0;
		};
	}

	/**
	 * Returns the summed raw value of one named axis.
	 *
	 * Digital bindings typically contribute values in `[-1, 1]`, while mouse
	 * delta and wheel bindings may contribute larger magnitudes.
	 *
	 * @param axis Logical axis name to query.
	 * @return Summed axis value, or `0.0` when no bindings are registered.
	 */
	public function getAxis(axis:String):Float
	{
		return map.getAxis(this, axis);
	}

	/**
	 * Returns a named axis value clamped into `[-1, 1]`.
	 *
	 * @param axis Logical axis name to query.
	 * @return Clamped axis value.
	 */
	public inline function getAxisClamped(axis:String):Float
	{
		return map.getAxisClamped(this, axis);
	}

	/**
	 * Returns the current value for one concrete axis binding.
	 *
	 * @param binding Axis binding to evaluate.
	 * @return Current binding value.
	 */
	public function getBindingAxisValue(binding:InputAxisBinding):Float
	{
		if (binding == null) return 0.0;

		return switch (binding.kind)
		{
			case InputAxisBindingKind.BUTTONS:
				var negative = binding.negative != null && isBindingDown(binding.negative) ? 1.0 : 0.0;
				var positive = binding.positive != null && isBindingDown(binding.positive) ? 1.0 : 0.0;
				(positive - negative) * binding.scale;
			case InputAxisBindingKind.GAMEPAD_AXIS:
				getGamepadAxis(binding.code, binding.gamepadId, binding.deadzone) * binding.scale;
			case InputAxisBindingKind.JOYSTICK_AXIS:
				getJoystickAxis(binding.code, binding.joystickId, binding.deadzone) * binding.scale;
			case InputAxisBindingKind.JOYSTICK_HAT_X:
				getJoystickHatXAxis(binding.hat, binding.joystickId) * binding.scale;
			case InputAxisBindingKind.JOYSTICK_HAT_Y:
				getJoystickHatYAxis(binding.hat, binding.joystickId) * binding.scale;
			case InputAxisBindingKind.MOUSE_DELTA_X:
				mouseDeltaX * binding.scale;
			case InputAxisBindingKind.MOUSE_DELTA_Y:
				mouseDeltaY * binding.scale;
			case InputAxisBindingKind.MOUSE_WHEEL_X:
				mouseWheelX * binding.scale;
			case InputAxisBindingKind.MOUSE_WHEEL_Y:
				mouseWheelY * binding.scale;
			case InputAxisBindingKind.VIRTUAL:
				getVirtualAxis(binding.name) * binding.scale;
		};
	}

	/**
	 * Checks whether a gamepad id is currently known to the manager.
	 *
	 * @param gamepadId Host gamepad id to inspect.
	 * @return `true` when a connected gamepad state is being tracked.
	 */
	public inline function hasGamepad(gamepadId:Int):Bool
	{
		return gamepads.exists(gamepadId);
	}

	/**
	 * Checks whether a joystick id is currently known to the manager.
	 *
	 * @param joystickId Host joystick id to inspect.
	 * @return `true` when a connected joystick state is being tracked.
	 */
	public inline function hasJoystick(joystickId:Int):Bool
	{
		return joysticks.exists(joystickId);
	}

	/**
	 * Returns the ids of all currently connected gamepads.
	 *
	 * @return Sorted array of connected gamepad ids.
	 */
	public function getConnectedGamepadIds():Array<Int>
	{
		var ids:Array<Int> = [];
		for (gamepadId in gamepads.keys())
		{
			ids.push(gamepadId);
		}
		ids.sort(compareInts);
		return ids;
	}

	/**
	 * Returns the ids of all currently connected joysticks.
	 *
	 * @return Sorted array of connected joystick ids.
	 */
	public function getConnectedJoystickIds():Array<Int>
	{
		var ids:Array<Int> = [];
		for (joystickId in joysticks.keys())
		{
			ids.push(joystickId);
		}
		ids.sort(compareInts);
		return ids;
	}

	/**
	 * Captures frame-local input state from pending events.
	 *
	 * Call this exactly once per gameplay frame before systems query
	 * transient state such as taps, double-taps, hold starts, repeats, or
	 * mouse deltas. The engine does this automatically for `engine.input`.
	 *
	 * @param delta Elapsed frame time in seconds.
	 */
	override public function update(delta:Float):Void
	{
		if (destroyed || !active || !exists) return;

		elapsedTime += delta;
		syncRuntimeBindings();

		configureTracker(keyStates);
		configureTracker(mouseButtonStates);
		configureTracker(virtualButtons);
		configureTracker(actionPresses);
		keyStates.advanceFrame(elapsedTime);
		mouseButtonStates.advanceFrame(elapsedTime);
		virtualButtons.advanceFrame(elapsedTime);
		actionPresses.advanceFrame(elapsedTime);

		for (gamepad in gamepads)
		{
			configureTracker(gamepad.buttons);
			configureTracker(gamepad.stickButtons);
			gamepad.advanceFrame(elapsedTime);
		}

		for (joystick in joysticks)
		{
			configureTracker(joystick.buttons);
			configureTracker(joystick.hatButtons);
			joystick.advanceFrame(elapsedTime);
		}

		var nextMouseX = stage != null ? stage.mouseX : mouseX;
		var nextMouseY = stage != null ? stage.mouseY : mouseY;
		if (!mousePositionInitialized)
		{
			previousMouseX = nextMouseX;
			previousMouseY = nextMouseY;
			mousePositionInitialized = true;
		}

		mouseDeltaX = nextMouseX - previousMouseX;
		mouseDeltaY = nextMouseY - previousMouseY;
		mouseX = nextMouseX;
		mouseY = nextMouseY;
		previousMouseX = nextMouseX;
		previousMouseY = nextMouseY;

		mouseWheelX = pendingMouseWheelX;
		mouseWheelY = pendingMouseWheelY;
		pendingMouseWheelX = 0.0;
		pendingMouseWheelY = 0.0;
	}

	/**
	 * Removes listeners, clears bindings and state, and finalizes the manager.
	 */
	override public function destroy():Void
	{
		if (destroyed) return;

		disconnectAll();
		detach();
		clearBindings();
		map = null;
		keyStates = null;
		mouseButtonStates = null;
		gamepads = null;
		joysticks = null;
		super.destroy();
	}

	private function matchesJoystickHatBinding(hat:Int, direction:InputHatDirection, pressType:InputPressType, joystickId:Null<Int>, holdDuration:Float):Bool
	{
		return matchesJoystickHatPress(hat, direction, pressType, joystickId, holdDuration);
	}

	private function getJoystickHatHoldDuration(hat:Int, direction:InputHatDirection, joystickId:Null<Int>):Float
	{
		var code = InputJoystickState.makeHatButtonCode(hat, direction);

		if (joystickId != null)
		{
			var state = joysticks.get(joystickId);
			return state != null ? state.hatButtons.getHoldDuration(code) : 0.0;
		}

		var strongest = 0.0;
		for (state in joysticks)
		{
			var duration = state.hatButtons.getHoldDuration(code);
			if (duration > strongest) strongest = duration;
		}
		return strongest;
	}

	/**
	 * The virtual button that follows `binding`'s stick direction, one per distinct stick, direction and thresholds,
	 * set up the first time it is seen. Its state starts from where the stick already is.
	 */
	private function stickDirectionCode(binding:InputButtonBinding):Int
	{
		var key = binding.code + ":" + binding.direction + ":" + binding.pressThreshold + ":" + binding.releaseThreshold;
		var code = stickDirectionCodes.get(key);
		if (code != null) return code;
		var direction = new InputStickDirection(stickDirections.length, cast binding.code, cast binding.direction, binding.pressThreshold,
			binding.releaseThreshold);
		stickDirections.push(direction);
		stickDirectionCodes.set(key, direction.code);
		for (state in gamepads) followStick(state, direction);
		return direction.code;
	}

	/** Presses or releases `direction`'s virtual button on `state` for where its stick is now, at the current time. */
	private function followStick(state:InputGamepadState, direction:InputStickDirection):Void
	{
		var push = direction.push(state.getAxis(direction.stick.xAxis), state.getAxis(direction.stick.yAxis));
		var held = state.stickHeld.get(direction.code) == true;
		if (!held && push >= direction.pressThreshold && push > 0.0)
		{
			configureTracker(state.stickButtons);
			state.stickButtons.markDown(direction.code, elapsedTime);
			state.stickHeld.set(direction.code, true);
		}
		else if (held && push < direction.releaseThreshold)
		{
			configureTracker(state.stickButtons);
			state.stickButtons.markUp(direction.code, elapsedTime);
			state.stickHeld.set(direction.code, false);
		}
	}

	private function getStickDirectionHoldDuration(code:Int, gamepadId:Null<Int>):Float
	{
		if (gamepadId != null)
		{
			var state = gamepads.get(gamepadId);
			return state != null ? state.stickButtons.getHoldDuration(code) : 0.0;
		}
		var strongest = 0.0;
		for (state in gamepads)
		{
			var duration = state.stickButtons.getHoldDuration(code);
			if (duration > strongest) strongest = duration;
		}
		return strongest;
	}

	private function gamepadButtonQuery(button:Int, gamepadId:Null<Int>, predicate:InputGamepadState->Bool):Bool
	{
		if (predicate == null) return false;

		if (gamepadId != null)
		{
			var state = gamepads.get(gamepadId);
			return state != null ? predicate(state) : false;
		}

		for (state in gamepads)
		{
			if (predicate(state)) return true;
		}
		return false;
	}

	private function joystickButtonQuery(button:Int, joystickId:Null<Int>, predicate:InputJoystickState->Bool):Bool
	{
		if (predicate == null) return false;

		if (joystickId != null)
		{
			var state = joysticks.get(joystickId);
			return state != null ? predicate(state) : false;
		}

		for (state in joysticks)
		{
			if (predicate(state)) return true;
		}
		return false;
	}

	private function syncRuntimeBindings():Void
	{
		var nextStage = attachedStage != null ? attachedStage : (application != null ? application.stage : null);
		if (nextStage != stage)
		{
			detachStageBindings();
			stage = nextStage;

			if (stage != null)
			{
				stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
				stage.addEventListener(KeyboardEvent.KEY_UP, onKeyUp);
				stage.addEventListener(MouseEvent.MOUSE_DOWN, onMouseDown);
				stage.addEventListener(MouseEvent.MOUSE_UP, onMouseUp);
				stage.addEventListener(MouseEvent.MIDDLE_MOUSE_DOWN, onMouseDown);
				stage.addEventListener(MouseEvent.MIDDLE_MOUSE_UP, onMouseUp);
				stage.addEventListener(MouseEvent.RIGHT_MOUSE_DOWN, onMouseDown);
				stage.addEventListener(MouseEvent.RIGHT_MOUSE_UP, onMouseUp);
				stage.addEventListener(MouseEvent.MOUSE_MOVE, onMouseMove);
				stage.addEventListener(MouseEvent.MOUSE_WHEEL, onMouseWheel);
				resetMousePosition(stage.mouseX, stage.mouseY);
			}
			else
			{
				resetMousePosition(mouseX, mouseY);
			}
		}

		var nextWindow = attachedWindow != null ? attachedWindow : (stage != null ? stage.window : null);
		if (nextWindow != window)
		{
			detachWindowBindings();
			window = nextWindow;

			if (window != null)
			{
				window.addEventListener(GamepadEvent.CONNECT, onGamepadConnect);
				window.addEventListener(GamepadEvent.AXIS_MOVE, onGamepadAxisMove);
				window.addEventListener(GamepadEvent.BUTTON_DOWN, onGamepadButtonDown);
				window.addEventListener(GamepadEvent.BUTTON_UP, onGamepadButtonUp);
				window.addEventListener(GamepadEvent.DISCONNECT, onGamepadDisconnect);
				window.addEventListener(JoystickEvent.CONNECT, onJoystickConnect);
				window.addEventListener(JoystickEvent.AXIS_MOVE, onJoystickAxisMove);
				window.addEventListener(JoystickEvent.BUTTON_DOWN, onJoystickButtonDown);
				window.addEventListener(JoystickEvent.BUTTON_UP, onJoystickButtonUp);
				window.addEventListener(JoystickEvent.HAT_MOVE, onJoystickHatMove);
				window.addEventListener(JoystickEvent.DISCONNECT, onJoystickDisconnect);
				window.addEventListener(Event.DEACTIVATE, onWindowFocusLost);
				window.addEventListener(Event.FOCUS_OUT, onWindowFocusLost);
			}
		}
	}

	private function detachRuntimeBindings():Void
	{
		detachWindowBindings();
		detachStageBindings();
		stage = null;
		window = null;
	}

	private function detachStageBindings():Void
	{
		if (stage == null) return;

		stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
		stage.removeEventListener(KeyboardEvent.KEY_UP, onKeyUp);
		stage.removeEventListener(MouseEvent.MOUSE_DOWN, onMouseDown);
		stage.removeEventListener(MouseEvent.MOUSE_UP, onMouseUp);
		stage.removeEventListener(MouseEvent.MIDDLE_MOUSE_DOWN, onMouseDown);
		stage.removeEventListener(MouseEvent.MIDDLE_MOUSE_UP, onMouseUp);
		stage.removeEventListener(MouseEvent.RIGHT_MOUSE_DOWN, onMouseDown);
		stage.removeEventListener(MouseEvent.RIGHT_MOUSE_UP, onMouseUp);
		stage.removeEventListener(MouseEvent.MOUSE_MOVE, onMouseMove);
		stage.removeEventListener(MouseEvent.MOUSE_WHEEL, onMouseWheel);
	}

	private function detachWindowBindings():Void
	{
		if (window == null) return;

		window.removeEventListener(GamepadEvent.CONNECT, onGamepadConnect);
		window.removeEventListener(GamepadEvent.AXIS_MOVE, onGamepadAxisMove);
		window.removeEventListener(GamepadEvent.BUTTON_DOWN, onGamepadButtonDown);
		window.removeEventListener(GamepadEvent.BUTTON_UP, onGamepadButtonUp);
		window.removeEventListener(GamepadEvent.DISCONNECT, onGamepadDisconnect);
		window.removeEventListener(JoystickEvent.CONNECT, onJoystickConnect);
		window.removeEventListener(JoystickEvent.AXIS_MOVE, onJoystickAxisMove);
		window.removeEventListener(JoystickEvent.BUTTON_DOWN, onJoystickButtonDown);
		window.removeEventListener(JoystickEvent.BUTTON_UP, onJoystickButtonUp);
		window.removeEventListener(JoystickEvent.HAT_MOVE, onJoystickHatMove);
		window.removeEventListener(JoystickEvent.DISCONNECT, onJoystickDisconnect);
		window.removeEventListener(Event.DEACTIVATE, onWindowFocusLost);
		window.removeEventListener(Event.FOCUS_OUT, onWindowFocusLost);
	}

	private function clearInputState():Void
	{
		if (keyStates != null) keyStates.clear();
		if (mouseButtonStates != null) mouseButtonStates.clear();
		if (virtualButtons != null) virtualButtons.clear();
		if (actionPresses != null) actionPresses.clear();
		if (virtualAxes != null) virtualAxes.clear();
		// Connected controls start again from nothing held, as keys do; they press again when they next change.
		if (connections != null) for (connection in connections) connection.forget();

		if (gamepads != null)
		{
			for (gamepad in gamepads)
			{
				gamepad.clearInputState();
			}
		}

		if (joysticks != null)
		{
			for (joystick in joysticks)
			{
				joystick.clearInputState();
			}
		}

		mouseDeltaX = 0.0;
		mouseDeltaY = 0.0;
		mouseWheelX = 0.0;
		mouseWheelY = 0.0;
		pendingMouseWheelX = 0.0;
		pendingMouseWheelY = 0.0;
		lastActiveGamepadId = -1;
		lastActiveJoystickId = -1;
		resetMousePosition(stage != null ? stage.mouseX : mouseX, stage != null ? stage.mouseY : mouseY);
	}

	private function clearControllers():Void
	{
		gamepads = new IntMap<InputGamepadState>();
		joysticks = new IntMap<InputJoystickState>();
		lastActiveGamepadId = -1;
		lastActiveJoystickId = -1;
	}

	private function resetMousePosition(nextMouseX:Float, nextMouseY:Float):Void
	{
		mouseX = nextMouseX;
		mouseY = nextMouseY;
		previousMouseX = nextMouseX;
		previousMouseY = nextMouseY;
		mouseDeltaX = 0.0;
		mouseDeltaY = 0.0;
		mousePositionInitialized = true;
	}

	private inline function resolveDeadzone(deadzone:Float, fallback:Float):Float
	{
		return deadzone >= 0.0 ? deadzone : fallback;
	}

	private inline function normalizeAxis(value:Float, deadzone:Float):Float
	{
		return Math.abs(value) < deadzone ? 0.0 : value;
	}

	private inline function configureTracker(tracker:ButtonStateTracker):Void
	{
		if (tracker == null) return;
		tracker.clock = edgeClock;
		tracker.tapMaxDuration = tapMaxDuration;
		tracker.doubleTapMaxGap = doubleTapMaxGap;
		tracker.holdThreshold = holdThreshold;
		tracker.repeatDelay = repeatDelay;
		tracker.repeatInterval = repeatInterval;
	}

	private static inline function clampUnit(value:Float):Float
	{
		return value < -1.0 ? -1.0 : (value > 1.0 ? 1.0 : value);
	}

	private static inline function compareInts(a:Int, b:Int):Int
	{
		return a - b;
	}

	private function ensureGamepadState(gamepadId:Int, ?guid:String, ?name:String):InputGamepadState
	{
		var state = gamepads.get(gamepadId);
		if (state == null)
		{
			state = new InputGamepadState(gamepadId, guid, name);
			configureTracker(state.buttons);
			configureTracker(state.stickButtons);
			gamepads.set(gamepadId, state);
		}
		else
		{
			state.guid = guid;
			state.name = name;
		}
		return state;
	}

	private function ensureJoystickState(joystickId:Int, ?guid:String, ?name:String):InputJoystickState
	{
		var state = joysticks.get(joystickId);
		if (state == null)
		{
			state = new InputJoystickState(joystickId, guid, name);
			configureTracker(state.buttons);
			configureTracker(state.hatButtons);
			joysticks.set(joystickId, state);
		}
		else
		{
			state.guid = guid;
			state.name = name;
		}
		return state;
	}

	private function onApplicationAddedToStage(_:Event):Void
	{
		syncRuntimeBindings();
	}

	private function onApplicationRemovedFromStage(_:Event):Void
	{
		detachRuntimeBindings();
		clearInputState();
	}

	private function onWindowFocusLost(_:Event):Void
	{
		clearInputState();
	}

	private function onKeyDown(event:Event):Void
	{
		configureTracker(keyStates);
		var keyboardEvent:KeyboardEvent = cast event;
		keyStates.markDown(keyboardEvent.keyCode, elapsedTime);
	}

	private function onKeyUp(event:Event):Void
	{
		configureTracker(keyStates);
		var keyboardEvent:KeyboardEvent = cast event;
		keyStates.markUp(keyboardEvent.keyCode, elapsedTime);
	}

	private function onMouseDown(event:Event):Void
	{
		configureTracker(mouseButtonStates);
		var mouseEvent:MouseEvent = cast event;
		mouseButtonStates.markDown(mouseEvent.button, elapsedTime);
		mouseX = mouseEvent.globalX;
		mouseY = mouseEvent.globalY;
	}

	private function onMouseUp(event:Event):Void
	{
		configureTracker(mouseButtonStates);
		var mouseEvent:MouseEvent = cast event;
		mouseButtonStates.markUp(mouseEvent.button, elapsedTime);
		mouseX = mouseEvent.globalX;
		mouseY = mouseEvent.globalY;
	}

	private function onMouseMove(event:Event):Void
	{
		var mouseEvent:MouseEvent = cast event;
		mouseX = mouseEvent.globalX;
		mouseY = mouseEvent.globalY;

		if (!mousePositionInitialized)
		{
			resetMousePosition(mouseX, mouseY);
		}
	}

	private function onMouseWheel(event:Event):Void
	{
		var mouseEvent:MouseEvent = cast event;
		pendingMouseWheelX += mouseEvent.deltaX;
		pendingMouseWheelY += mouseEvent.deltaY;
	}

	private function onGamepadConnect(event:Event):Void
	{
		var gamepadEvent:GamepadEvent = cast event;
		ensureGamepadState(gamepadEvent.gamepadId, gamepadEvent.guid, gamepadEvent.gamepadName);
	}

	private function onGamepadAxisMove(event:Event):Void
	{
		var gamepadEvent:GamepadEvent = cast event;
		var state = ensureGamepadState(gamepadEvent.gamepadId, gamepadEvent.guid, gamepadEvent.gamepadName);
		state.setAxis(gamepadEvent.axis, gamepadEvent.value);
		for (direction in stickDirections)
			if (gamepadEvent.axis == direction.stick.xAxis || gamepadEvent.axis == direction.stick.yAxis) followStick(state, direction);
		lastActiveGamepadId = gamepadEvent.gamepadId;
	}

	private function onGamepadButtonDown(event:Event):Void
	{
		var gamepadEvent:GamepadEvent = cast event;
		var state = ensureGamepadState(gamepadEvent.gamepadId, gamepadEvent.guid, gamepadEvent.gamepadName);
		configureTracker(state.buttons);
		state.buttons.markDown(gamepadEvent.button, elapsedTime);
		lastActiveGamepadId = gamepadEvent.gamepadId;
	}

	private function onGamepadButtonUp(event:Event):Void
	{
		var gamepadEvent:GamepadEvent = cast event;
		var state = ensureGamepadState(gamepadEvent.gamepadId, gamepadEvent.guid, gamepadEvent.gamepadName);
		configureTracker(state.buttons);
		state.buttons.markUp(gamepadEvent.button, elapsedTime);
		lastActiveGamepadId = gamepadEvent.gamepadId;
	}

	private function onGamepadDisconnect(event:Event):Void
	{
		var gamepadEvent:GamepadEvent = cast event;
		gamepads.remove(gamepadEvent.gamepadId);
		if (lastActiveGamepadId == gamepadEvent.gamepadId) lastActiveGamepadId = -1;
	}

	private function onJoystickConnect(event:Event):Void
	{
		var joystickEvent:JoystickEvent = cast event;
		ensureJoystickState(joystickEvent.joystickId, joystickEvent.guid, joystickEvent.joystickName);
	}

	private function onJoystickAxisMove(event:Event):Void
	{
		var joystickEvent:JoystickEvent = cast event;
		var state = ensureJoystickState(joystickEvent.joystickId, joystickEvent.guid, joystickEvent.joystickName);
		state.setAxis(joystickEvent.axis, joystickEvent.value);
		lastActiveJoystickId = joystickEvent.joystickId;
	}

	private function onJoystickButtonDown(event:Event):Void
	{
		var joystickEvent:JoystickEvent = cast event;
		var state = ensureJoystickState(joystickEvent.joystickId, joystickEvent.guid, joystickEvent.joystickName);
		configureTracker(state.buttons);
		state.buttons.markDown(joystickEvent.button, elapsedTime);
		lastActiveJoystickId = joystickEvent.joystickId;
	}

	private function onJoystickButtonUp(event:Event):Void
	{
		var joystickEvent:JoystickEvent = cast event;
		var state = ensureJoystickState(joystickEvent.joystickId, joystickEvent.guid, joystickEvent.joystickName);
		configureTracker(state.buttons);
		state.buttons.markUp(joystickEvent.button, elapsedTime);
		lastActiveJoystickId = joystickEvent.joystickId;
	}

	private function onJoystickHatMove(event:Event):Void
	{
		var joystickEvent:JoystickEvent = cast event;
		var state = ensureJoystickState(joystickEvent.joystickId, joystickEvent.guid, joystickEvent.joystickName);
		configureTracker(state.hatButtons);
		state.setHatPosition(joystickEvent.hat, joystickEvent.position, elapsedTime);
		lastActiveJoystickId = joystickEvent.joystickId;
	}

	private function onJoystickDisconnect(event:Event):Void
	{
		var joystickEvent:JoystickEvent = cast event;
		joysticks.remove(joystickEvent.joystickId);
		if (lastActiveJoystickId == joystickEvent.joystickId) lastActiveJoystickId = -1;
	}
}

/**
 * One on-screen control connected to an `InputManager`: on each `Event.CHANGE` it presses and releases the virtual
 * buttons and sets the virtual axes named after it.
 */
private class VirtualConnection
{
	public static inline var BUTTON = 0;
	public static inline var DPAD = 1;
	public static inline var STICK = 2;

	private static final SUFFIXES:Array<String> = [".up", ".down", ".left", ".right"];

	public var control(default, null):VirtualControl;

	private var input:InputManager;
	private var name:String;
	private var kind:Int;
	private var pressThreshold:Float;
	private var releaseThreshold:Float;
	/** Which of up, down, left, right (or, for a button, index 0) this connection holds down. */
	private var held:Array<Bool> = [false, false, false, false];

	public function new(input:InputManager, control:VirtualControl, name:String, kind:Int, pressThreshold:Float, releaseThreshold:Float)
	{
		this.input = input;
		this.control = control;
		this.name = name;
		this.kind = kind;
		this.pressThreshold = pressThreshold;
		this.releaseThreshold = releaseThreshold;
		control.addEventListener(Event.CHANGE, onChange);
	}

	public function dispose():Void
	{
		control.removeEventListener(Event.CHANGE, onChange);
		for (index in 0...held.length) setHeld(index, false);
		if (kind != BUTTON)
		{
			input.setVirtualAxis(name + ".x", 0.0);
			input.setVirtualAxis(name + ".y", 0.0);
		}
	}

	/** Forgets what it held, after the manager cleared its input state. */
	public function forget():Void
	{
		for (index in 0...held.length) held[index] = false;
	}

	public function sync():Void
	{
		switch (kind)
		{
			case BUTTON:
				var button:VirtualButton = cast control;
				setHeld(0, button.isDown);
			case DPAD:
				var direction = (cast control : VirtualDPad).direction;
				setHeld(0, direction.has(VirtualDPadDirection.UP));
				setHeld(1, direction.has(VirtualDPadDirection.DOWN));
				setHeld(2, direction.has(VirtualDPadDirection.LEFT));
				setHeld(3, direction.has(VirtualDPadDirection.RIGHT));
				input.setVirtualAxis(name + ".x", direction.getX());
				input.setVirtualAxis(name + ".y", direction.getY());
			default:
				var stick:VirtualStick = cast control;
				var x = stick.axisX;
				var y = stick.axisY;
				input.setVirtualAxis(name + ".x", x);
				input.setVirtualAxis(name + ".y", y);
				follow(0, -y);
				follow(1, y);
				follow(2, -x);
				follow(3, x);
		}
	}

	private function onChange(_:Event):Void
	{
		sync();
	}

	/** Presses or releases a stick direction from how far it is pushed that way, with hysteresis. */
	private function follow(index:Int, push:Float):Void
	{
		if (!held[index] && push >= pressThreshold && push > 0.0) setHeld(index, true);
		else if (held[index] && push < releaseThreshold) setHeld(index, false);
	}

	private function setHeld(index:Int, value:Bool):Void
	{
		if (held[index] == value) return;
		held[index] = value;
		var target = kind == BUTTON ? name : name + SUFFIXES[index];
		if (value) input.pressVirtual(target);
		else input.releaseVirtual(target);
	}
}

private class ButtonStateTracker
{
	public var tapMaxDuration:Float = 0.25;
	public var doubleTapMaxGap:Float = 0.30;
	public var holdThreshold:Float = 0.45;
	public var repeatDelay:Float = 0.45;
	public var repeatInterval:Float = 0.08;
	/** Numbers presses and decides which presses' edges are visible; shared by every tracker of one manager. */
	public var clock:InputEdgeClock;

	private var states:IntMap<TrackedButtonState>;

	public function new()
	{
		states = new IntMap<TrackedButtonState>();
	}

	public function markDown(code:Int, time:Float):Void
	{
		var state = ensureState(code);
		if (state.down) return;

		state.down = true;
		state.downSince = time;
		state.pendingPressed = true;
		state.pendingSequence = clock != null ? clock.next++ : 0;
		state.holdTriggered = false;
		state.repeatNextTime = time + repeatDelay;
	}

	public function markUp(code:Int, time:Float):Void
	{
		var state = ensureState(code);
		if (!state.down) return;

		state.down = false;
		state.pendingReleased = true;
		state.holdDuration = 0.0;

		var pressDuration = time - state.downSince;
		if (pressDuration <= tapMaxDuration)
		{
			state.pendingTapped = true;
			if (state.lastTapTime >= 0.0 && time - state.lastTapTime <= doubleTapMaxGap)
			{
				state.pendingDoubleTapped = true;
			}
			state.lastTapTime = time;
		}

		state.repeatNextTime = -1.0;
	}

	public function advanceFrame(time:Float):Void
	{
		for (state in states)
		{
			if (state.pendingPressed) state.sequence = state.pendingSequence;
			state.pressed = state.pendingPressed;
			state.released = state.pendingReleased;
			state.tapped = state.pendingTapped;
			state.doubleTapped = state.pendingDoubleTapped;
			state.pendingPressed = false;
			state.pendingReleased = false;
			state.pendingTapped = false;
			state.pendingDoubleTapped = false;
			state.holdStarted = false;
			state.repeated = false;

			if (state.down)
			{
				state.holdDuration = time - state.downSince;

				if (!state.holdTriggered && state.holdDuration >= holdThreshold)
				{
					state.holdTriggered = true;
					state.holdStarted = true;
				}

				if (repeatInterval > 0.0 && state.repeatNextTime >= 0.0 && time >= state.repeatNextTime)
				{
					state.repeated = true;
					do
					{
						state.repeatNextTime += repeatInterval;
					}
					while (time >= state.repeatNextTime);
				}
			}
			else
			{
				state.holdDuration = 0.0;
			}
		}
	}

	public inline function isDown(code:Int):Bool
	{
		var state = states.get(code);
		return state != null && state.down;
	}

	public inline function wasPressed(code:Int):Bool
	{
		var state = states.get(code);
		return state != null && edge(state, state.pressed);
	}

	public inline function wasReleased(code:Int):Bool
	{
		var state = states.get(code);
		return state != null && edge(state, state.released);
	}

	/** An edge of a press the clock hides (made before the updating state entered, or consumed) reads as false. */
	private inline function edge(state:TrackedButtonState, value:Bool):Bool
	{
		return value && (clock == null || clock.visible(state.sequence));
	}

	public function matches(code:Int, pressType:InputPressType, holdDuration:Float = -1.0):Bool
	{
		var state = states.get(code);
		if (state == null) return false;

		var resolvedHoldThreshold = holdDuration >= 0.0 ? holdDuration : this.holdThreshold;
		return switch (pressType)
		{
			case InputPressType.DOWN:
				state.down;
			case InputPressType.PRESSED:
				edge(state, state.pressed);
			case InputPressType.RELEASED:
				edge(state, state.released);
			case InputPressType.TAPPED:
				edge(state, state.tapped);
			case InputPressType.DOUBLE_TAPPED:
				edge(state, state.doubleTapped);
			case InputPressType.HOLD_STARTED:
				state.holdStarted;
			case InputPressType.HELD:
				state.down && state.holdDuration >= resolvedHoldThreshold;
			case InputPressType.REPEATED:
				state.repeated;
		};
	}

	public function getHoldDuration(code:Int):Float
	{
		var state = states.get(code);
		return state != null && state.down ? state.holdDuration : 0.0;
	}

	public function clear():Void
	{
		states = new IntMap<TrackedButtonState>();
	}

	private function ensureState(code:Int):TrackedButtonState
	{
		var state = states.get(code);
		if (state == null)
		{
			state = new TrackedButtonState();
			states.set(code, state);
		}
		return state;
	}
}

private class TrackedButtonState
{
	public var down:Bool = false;
	public var pressed:Bool = false;
	public var released:Bool = false;
	public var tapped:Bool = false;
	public var doubleTapped:Bool = false;
	public var holdStarted:Bool = false;
	public var repeated:Bool = false;
	public var pendingPressed:Bool = false;
	public var pendingReleased:Bool = false;
	public var pendingTapped:Bool = false;
	public var pendingDoubleTapped:Bool = false;
	public var holdTriggered:Bool = false;
	public var downSince:Float = 0.0;
	public var holdDuration:Float = 0.0;
	public var repeatNextTime:Float = -1.0;
	public var lastTapTime:Float = -1.0;
	/** The number of the press whose edges are latched, and of the press not latched yet. */
	public var sequence:Int = 0;
	public var pendingSequence:Int = 0;

	public function new() {}
}

/** Numbers presses as they happen; edges of a press numbered below `floor` or `consumedBefore` are hidden. */
private class InputEdgeClock
{
	public var next:Int = 1;
	public var floor:Int = 0;
	public var consumedBefore:Int = 0;

	public function new() {}

	public inline function visible(sequence:Int):Bool
	{
		return sequence >= floor && sequence >= consumedBefore;
	}
}

private class InputGamepadState
{
	public var id(default, null):Int;
	public var guid:String;
	public var name:String;
	public var buttons(default, null):ButtonStateTracker;
	/** Virtual buttons for stick directions, by `InputStickDirection.code`. */
	public var stickButtons(default, null):ButtonStateTracker;
	/** Which stick directions are held, with their thresholds' hysteresis. */
	public var stickHeld(default, null):IntMap<Bool>;

	private var axes:IntMap<Float>;

	public function new(id:Int, ?guid:String, ?name:String)
	{
		this.id = id;
		this.guid = guid;
		this.name = name;
		buttons = new ButtonStateTracker();
		stickButtons = new ButtonStateTracker();
		stickHeld = new IntMap<Bool>();
		axes = new IntMap<Float>();
	}

	public function advanceFrame(time:Float):Void
	{
		buttons.advanceFrame(time);
		stickButtons.advanceFrame(time);
	}

	public function setAxis(axis:Int, value:Float):Void
	{
		axes.set(axis, value);
	}

	public function getAxis(axis:Int):Float
	{
		return axes.exists(axis) ? axes.get(axis) : 0.0;
	}

	public function clearInputState():Void
	{
		buttons.clear();
		stickButtons.clear();
		stickHeld = new IntMap<Bool>();
		axes = new IntMap<Float>();
	}
}

/** One stick direction bound as a button, with its thresholds. */
private class InputStickDirection
{
	public var code(default, null):Int;
	public var stick(default, null):InputGamepadStick;
	public var direction(default, null):InputHatDirection;
	public var pressThreshold(default, null):Float;
	public var releaseThreshold(default, null):Float;

	public function new(code:Int, stick:InputGamepadStick, direction:InputHatDirection, pressThreshold:Float, releaseThreshold:Float)
	{
		this.code = code;
		this.stick = stick;
		this.direction = direction;
		this.pressThreshold = pressThreshold;
		this.releaseThreshold = releaseThreshold;
	}

	/** How far the stick at `x`, `y` is pushed this way: for a diagonal, the lesser of its two components. */
	public function push(x:Float, y:Float):Float
	{
		var horizontal = InputHatDirection.includes(direction, RIGHT) ? x : (InputHatDirection.includes(direction, LEFT) ? -x : Math.POSITIVE_INFINITY);
		var vertical = InputHatDirection.includes(direction, DOWN) ? y : (InputHatDirection.includes(direction, UP) ? -y : Math.POSITIVE_INFINITY);
		var push = Math.min(horizontal, vertical);
		return push == Math.POSITIVE_INFINITY ? 0.0 : push;
	}
}

private class InputJoystickState
{
	private static var trackedHatDirections(default, null):Array<Int> = [
		InputHatDirection.CENTER,
		InputHatDirection.UP,
		InputHatDirection.RIGHT,
		InputHatDirection.DOWN,
		InputHatDirection.LEFT,
		InputHatDirection.UP_RIGHT,
		InputHatDirection.DOWN_RIGHT,
		InputHatDirection.DOWN_LEFT,
		InputHatDirection.UP_LEFT
	];

	public var id(default, null):Int;
	public var guid:String;
	public var name:String;
	public var buttons(default, null):ButtonStateTracker;
	public var hatButtons(default, null):ButtonStateTracker;

	private var axes:IntMap<Float>;
	private var hats:IntMap<Int>;

	public function new(id:Int, ?guid:String, ?name:String)
	{
		this.id = id;
		this.guid = guid;
		this.name = name;
		buttons = new ButtonStateTracker();
		hatButtons = new ButtonStateTracker();
		axes = new IntMap<Float>();
		hats = new IntMap<Int>();
	}

	public static inline function makeHatButtonCode(hat:Int, direction:InputHatDirection):Int
	{
		return hat * 32 + direction;
	}

	public function advanceFrame(time:Float):Void
	{
		buttons.advanceFrame(time);
		hatButtons.advanceFrame(time);
	}

	public function setAxis(axis:Int, value:Float):Void
	{
		axes.set(axis, value);
	}

	public function getAxis(axis:Int):Float
	{
		return axes.exists(axis) ? axes.get(axis) : 0.0;
	}

	public function setHatPosition(hat:Int, position:Int, time:Float):Void
	{
		var previous = getHatPosition(hat);
		if (previous == position) return;

		for (direction in trackedHatDirections)
		{
			var wasActive = InputHatDirection.includes(previous, direction);
			var isActive = InputHatDirection.includes(position, direction);
			var code = makeHatButtonCode(hat, direction);

			if (isActive && !wasActive) hatButtons.markDown(code, time);
			else if (!isActive && wasActive) hatButtons.markUp(code, time);
		}

		hats.set(hat, position);
	}

	public function getHatPosition(hat:Int):Int
	{
		return hats.exists(hat) ? hats.get(hat) : InputHatDirection.CENTER;
	}

	public function clearInputState():Void
	{
		buttons.clear();
		hatButtons.clear();
		axes = new IntMap<Float>();
		hats = new IntMap<Int>();
	}
}
