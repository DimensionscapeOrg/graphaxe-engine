package gxe.state.transitions;

import gx.display.Sprite;
import gxe.BaseObject;
import gxe.state.GameState;
import gxe.state.GameStateHost;

/**
 * Overlay transition played by a `GameStateHost`.
 *
 * Transitions are intentionally lightweight: they sit above the state stack as
 * scene-graph overlays instead of introducing a separate sub-state model.
 */
class GameStateTransition extends BaseObject
{
	/** Display root owned by this transition. */
	public var root(default, null):Sprite;
	/** Owning host while the transition is active, or `null`. */
	public var host(default, null):GameStateHost;
	/** State that was active before the transition started, or `null`. */
	public var fromState(default, null):GameState;
	/** State active after the transition started, or `null`. */
	public var toState(default, null):GameState;
	/** `true` after `create()` has run at least once. */
	public var created(default, null):Bool = false;
	/** `true` once the transition has completed. */
	public var finished(default, null):Bool = false;

	/**
	 * Creates the overlay root used to display the transition.
	 */
	public function new()
	{
		super();
		root = new Sprite();
		root.name = "stateTransitionRoot";
		root.interactive = false;
	}

	/** Runs once, lazily, the first time the transition is played. */
	public function create():Void {}

	/**
	 * Called when the host starts playing the transition.
	 *
	 * Override to reset animation state, timers, or visuals before the first
	 * frame of the transition.
	 *
	 * @param fromState State that was active before the transition began.
	 * @param toState State that is active beneath the transition.
	 */
	public function start(fromState:GameState, toState:GameState):Void
	{
		this.fromState = fromState;
		this.toState = toState;
		finished = false;
		root.visible = true;
	}

	/**
	 * Called when the host size changes while the transition is active.
	 *
	 * @param width New logical width in Graphaxe units.
	 * @param height New logical height in Graphaxe units.
	 */
	public function resize(width:Float, height:Float):Void {}

	/**
	 * Marks the transition finished and hides its root.
	 *
	 * The host will remove and destroy the transition after the frame completes.
	 */
	public function complete():Void
	{
		if (finished) return;
		finished = true;
		root.visible = false;
	}

	/**
	 * Removes the overlay root and clears host/state references.
	 */
	override public function destroy():Void
	{
		if (destroyed) return;
		root.removeFromParent();
		root.dispose();
		root = null;
		host = null;
		fromState = null;
		toState = null;
		super.destroy();
	}

	@:allow(gxe.state.GameStateHost)
	private function __attachToHost(host:GameStateHost, fromState:GameState, toState:GameState):Void
	{
		this.host = host;
		this.fromState = fromState;
		this.toState = toState;
		finished = false;
	}

	@:allow(gxe.state.GameStateHost)
	private function __detachFromHost():Void
	{
		host = null;
		fromState = null;
		toState = null;
	}

	@:allow(gxe.state.GameStateHost)
	private function __ensureCreated():Void
	{
		if (created) return;
		created = true;
		create();
	}
}
