package gxe.game;

import gx.display.Sprite;
import gx.display.Stage;
import gx.runtime.GraphaxeRuntime;
import gxe.camera.Camera2D;
import gxe.camera.Camera3D;
import gxe.display3d.Stage3D;
import gxe.display3d.View3D;
import gxe.input.InputManager;
import gxe.BaseObject;
import gxe.state.GameState;
import gxe.state.GameStateHost;
import gxe.state.transitions.GameStateTransition;

/**
 * Non-display engine coordinator for a `GameApplication`.
 *
 * `Engine` owns gameplay-facing orchestration such as state-stack control and
 * runtime references, while `GameApplication` owns the display roots and host
 * event wiring.
 */
class Engine extends BaseObject
{
	/** Owning application while attached, or `null`. */
	public var application(default, null):GameApplication;
	/** Top state on the application's state stack, or `null`. */
	public var currentState(get, never):GameState;
	/** Active 2D camera from the current state, or `null`. */
	public var camera2D(get, never):Camera2D;
	/** Active 3D camera from the current state, or the shared 3D view when no state is active. */
	public var camera3D(get, never):Camera3D;
	/** Main 2D game root hosted by the application. */
	public var gameStage(get, never):Sprite;
	/** Main 3D view hosted by the application. */
	public var view3D(get, never):View3D;
	/** 3D stage hosted inside the application's view. */
	public var stage3D(get, never):Stage3D;
	/** Gameplay-facing polling facade for keyboard, mouse, and gamepad state. */
	public var input(default, null):InputManager;
	/** Default-on automatic residency, owned by the engine. */
	public var assets(default, null):gxe.assets.AssetResidency;
	/** State host owned by the application. */
	public var stateHost(get, never):GameStateHost;
	/** Graphaxe stage while the application is mounted, or `null`. */
	public var stage(get, never):Stage;
	/** Active Graphaxe runtime while the application is mounted, or `null`. */
	public var runtime(get, never):GraphaxeRuntime;

	public function new()
	{
		super();
		input = new InputManager();
		assets = new gxe.assets.AssetResidency();
	}

	/**
	 * Attaches this engine to a display-facing application host.
	 *
	 * Reattaching to the same application is a no-op. Attaching after
	 * `destroy()` has run is also ignored.
	 *
	 * @param application `GameApplication` that will provide runtime, stage, and state-host access.
	 */
	public function attachTo(application:GameApplication):Void
	{
		if (destroyed || this.application == application) return;
		this.application = application;
		if (input != null) input.attachTo(application);
		assets.attach(runtime);
	}

	/**
	 * Detaches the engine from its current application host.
	 *
	 * This does not destroy either side; it only clears the runtime/display
	 * relationship.
	 */
	public function detach():Void
	{
		if (input != null) input.detach();
		assets.detach();
		application = null;
	}

	/**
	 * Replaces the current state stack with a single state.
	 *
	 * @param next State to make active. Pass `null` to clear the stack.
	 */
	public function switchState(next:GameState):Void
	{
		if (stateHost != null) stateHost.switchState(next);
	}

	/**
	 * Switches to a state while playing a transition overlay.
	 *
	 * @param next State that should become active after the switch.
	 * @param transition Overlay transition to play above the stack.
	 */
	public function transitionTo(next:GameState, transition:GameStateTransition):Void
	{
		if (stateHost != null) stateHost.transitionTo(next, transition);
	}

	/**
	 * Pushes a state above the current top state.
	 *
	 * @param next State to place on top of the stack.
	 */
	public function pushState(next:GameState):Void
	{
		if (stateHost != null) stateHost.pushState(next);
	}

	/**
	 * Pops the current top state from the stack.
	 *
	 * @return The state that was on top when the pop was requested, or `null`
	 *         when the engine is detached or the stack was empty.
	 */
	public function popState():GameState
	{
		return stateHost != null ? stateHost.popState() : null;
	}

	/**
	 * Removes every state from the attached state host.
	 */
	public function clearStates():Void
	{
		if (stateHost != null) stateHost.clearStates();
	}

	/**
	 * Plays a transition overlay without changing the state stack.
	 *
	 * @param transition Transition instance to play.
	 * @param fromState Optional source-state context exposed to the transition.
	 * @param toState Optional destination-state context exposed to the transition.
	 */
	public function playTransition(transition:GameStateTransition, ?fromState:GameState, ?toState:GameState):Void
	{
		if (stateHost != null) stateHost.playTransition(transition, fromState, toState);
	}

	/**
	 * Stops and disposes the active transition overlay, if any.
	 */
	public function stopTransition():Void
	{
		if (stateHost != null) stateHost.stopTransition();
	}

	/**
	 * Forwards a logical game-size change to the attached state host.
	 *
	 * @param width New logical width in Graphaxe units.
	 * @param height New logical height in Graphaxe units.
	 */
	public function resize(width:Float, height:Float):Void
	{
		if (stateHost != null) stateHost.resize(width, height);
	}

	/**
	 * Advances the state stack by one frame.
	 *
	 * @param delta Elapsed frame time in seconds.
	 */
	override public function update(delta:Float):Void
	{
		if (destroyed || !active || !exists) return;
		assets.attach(runtime);
		if (input != null) input.update(delta);
		if (stateHost != null) stateHost.update(delta);
	}

	/**
	 * Detaches the engine from its host and marks the lifecycle as finished.
	 */
	override public function destroy():Void
	{
		if (destroyed) return;
		assets.detach();
		if (input != null)
		{
			input.destroy();
			input = null;
		}
		application = null;
		super.destroy();
	}

	private inline function get_currentState():GameState
	{
		return stateHost != null ? stateHost.currentState : null;
	}

	private inline function get_gameStage():Sprite
	{
		return application != null ? application.gameStage : null;
	}

	private inline function get_camera2D():Camera2D
	{
		return currentState != null ? currentState.camera2D : null;
	}

	private inline function get_camera3D():Camera3D
	{
		return currentState != null ? currentState.camera3D : (view3D != null ? view3D.camera : null);
	}

	private inline function get_view3D():View3D
	{
		return application != null ? application.view3D : null;
	}

	private inline function get_stage3D():Stage3D
	{
		return application != null ? application.stage3D : null;
	}

	private inline function get_stateHost():GameStateHost
	{
		return application != null ? application.stateHost : null;
	}

	private inline function get_stage():Stage
	{
		return application != null ? application.stage : null;
	}

	private inline function get_runtime():GraphaxeRuntime
	{
		return application != null ? application.runtime : null;
	}
}
