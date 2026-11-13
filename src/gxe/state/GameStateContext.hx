package gxe.state;

import gx.display.DisplayObject;
import gx.display.Stage;
import gx.runtime.GraphaxeRuntime;
import gxe.game.GameApplication;
import gxe.input.InputManager;

/**
 * Lightweight per-state context object.
 *
 * This replaces the need for a global state singleton while still giving states
 * a convenient way to access the host, runtime, and stack operations.
 */
class GameStateContext
{
	/** Owning host for this context. */
	public var host(default, null):GameStateHost;
	/** State using this context. */
	public var state(default, null):GameState;
	/** Current active top state on the host. */
	public var currentState(get, never):GameState;
	/** Stage width in logical Graphaxe units, or `0` when unavailable. */
	public var width(get, never):Float;
	/** Stage height in logical Graphaxe units, or `0` when unavailable. */
	public var height(get, never):Float;
	/** Current runtime, or `null` when the host is detached (except while the host is disposed: the runtime it was on). */
	public var runtime(get, never):GraphaxeRuntime;
	/** Current stage, or `null` when the host is detached. */
	public var stage(get, never):Stage;
	/** Engine-owned gameplay input facade when the host lives inside a `GameApplication`, or `null`. */
	public var input(get, never):InputManager;
	/** Owning engine when hosted by a GameApplication, or null. */
	public var engine(get, never):gxe.game.Engine;

	/**
	 * Creates a context wrapper for one state/host attachment.
	 *
	 * @param host Host currently owning the state.
	 * @param state State that will use this context helper.
	 */
	public function new(host:GameStateHost, state:GameState)
	{
		this.host = host;
		this.state = state;
	}

	/**
	 * Replaces the active state stack with a single state.
	 *
	 * @param next State that should become active.
	 */
	public inline function switchState(next:GameState):Void
	{
		if (host != null) host.switchState(next);
	}

	/**
	 * Pushes a state above the current one.
	 *
	 * @param next State to push.
	 */
	public inline function pushState(next:GameState):Void
	{
		if (host != null) host.pushState(next);
	}

	/**
	 * Pops the current top state from the stack.
	 *
	 * @return The state that was on top when the pop was requested, or `null`
	 *         when the context is detached.
	 */
	public inline function popState():GameState
	{
		return host != null ? host.popState() : null;
	}

	/**
	 * Clears the full state stack.
	 */
	public inline function clearStates():Void
	{
		if (host != null) host.clearStates();
	}

	/**
	 * Switches to a state while playing a transition overlay.
	 *
	 * @param next State that should become active.
	 * @param transition Transition overlay to play.
	 */
	public inline function transitionTo(next:GameState, transition:gxe.state.transitions.GameStateTransition):Void
	{
		if (host != null) host.transitionTo(next, transition);
	}

	/**
	 * Plays a transition overlay without mutating the stack.
	 *
	 * @param transition Transition to play.
	 * @param fromState Optional source-state context.
	 * @param toState Optional destination-state context.
	 */
	public inline function playTransition(transition:gxe.state.transitions.GameStateTransition, ?fromState:GameState, ?toState:GameState):Void
	{
		if (host != null) host.playTransition(transition, fromState, toState);
	}

	/**
	 * Stops the active transition overlay, if any.
	 */
	public inline function stopTransition():Void
	{
		if (host != null) host.stopTransition();
	}

	/**
	 * Re-evaluates stacked-state visibility after changing live stack flags
	 * such as `obscuresBelow`.
	 */
	public inline function refreshVisibility():Void
	{
		if (host != null) host.refreshVisibility();
	}

	/**
	 * Stores a state-scoped service on the owning state.
	 *
	 * @param cls Concrete service class used as the lookup key.
	 * @param value Service instance to store.
	 * @return The stored value.
	 */
	public inline function setService<T>(cls:Class<T>, value:T):T
	{
		return state != null ? state.setService(cls, value) : value;
	}

	/**
	 * Looks up a service stored on the owning state.
	 *
	 * @param cls Concrete service class used as the lookup key.
	 * @return The stored service, or `null` when it is absent.
	 */
	public inline function getService<T>(cls:Class<T>):Null<T>
	{
		return state != null ? state.getService(cls) : null;
	}

	/**
	 * Looks up a required service on the owning state.
	 *
	 * @param cls Concrete service class used as the lookup key.
	 * @return The stored service instance.
	 */
	public inline function requireService<T>(cls:Class<T>):T
	{
		return state != null ? state.requireService(cls) : null;
	}

	/**
	 * Checks whether the owning state currently exposes a service under a class key.
	 *
	 * @param cls Concrete service class to check.
	 * @return `true` when a matching service is registered.
	 */
	public inline function hasService<T>(cls:Class<T>):Bool
	{
		return state != null && state.hasService(cls);
	}

	/**
	 * Removes a service from the owning state.
	 *
	 * @param cls Concrete service class to remove.
	 * @param destroyService When `true`, calls `destroy()` on the removed value when available.
	 * @return The removed service, or `null` when nothing matched.
	 */
	public inline function removeService<T>(cls:Class<T>, destroyService:Bool = false):Null<T>
	{
		return state != null ? state.removeService(cls, destroyService) : null;
	}

	/**
	 * Removes every service registered on the owning state.
	 *
	 * @param destroyServices When `true`, attempts to destroy each service first.
	 */
	public inline function clearServices(destroyServices:Bool = false):Void
	{
		if (state != null) state.clearServices(destroyServices);
	}

	private inline function get_currentState():GameState
	{
		return host != null ? host.currentState : null;
	}

	private inline function get_runtime():GraphaxeRuntime
	{
		return stage != null ? stage.graphaxeRuntime : host != null ? host.disposingRuntime : null;
	}

	private inline function get_stage():Stage
	{
		return host != null ? host.stage : null;
	}

	private inline function get_width():Float
	{
		return stage != null ? stage.stageWidth : 0.0;
	}

	private inline function get_height():Float
	{
		return stage != null ? stage.stageHeight : 0.0;
	}

	private function get_input():InputManager { return engine != null ? engine.input : null; }

	private function get_engine():gxe.game.Engine
	{
		var current:DisplayObject = host;
		while (current != null)
		{
			if (Std.isOfType(current, GameApplication))
			{
				return (cast current : GameApplication).engine;
			}

			current = current.parent;
		}

		return null;
	}
}
