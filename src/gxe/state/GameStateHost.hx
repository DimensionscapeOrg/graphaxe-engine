package gxe.state;

import gx.display.Sprite;
import gx.events.EnterFrameEvent;
import gx.events.Event;
import gx.events.ResizeEvent;
import gxe.display3d.Sprite3D;
import gxe.display3d.View3D;
import gxe.state.transitions.GameStateTransition;

/**
 * Display-list host and stack manager for `GameState`.
 *
 * The host owns stack semantics and stack visibility/update rules. States
 * themselves stay lightweight composition roots with typed 2D roots plus one
 * shared 3D scene root.
 *
 * Stack changes are queued while updates are running, which keeps enter/exit
 * behavior deterministic even when states mutate the stack from inside
 * `update()`.
 *
 * @event `gx.events.Event.ADDED_TO_STAGE` Enables automatic resize/update wiring when configured.
 * @event `gx.events.Event.REMOVED_FROM_STAGE` Removes listeners managed by the host.
 * @event `gx.events.Event.ENTER_FRAME` Advances the state stack when `autoUpdate` is enabled.
 * @event `gx.events.ResizeEvent.RESIZE` Propagates logical size changes to states and transitions.
 */
class GameStateHost extends Sprite
{
	/** Whether the host should advance states from enter-frame events automatically. */
	public var autoUpdate:Bool = true;
	/**
	 * Whether the host follows the stage's size. When `false`, its owner sets the logical size
	 * with `resize()` (as `GameApplication` does with its game size).
	 */
	public var autoResize:Bool = true;
	/**
	 * Logical width given to states, scenes and transitions: the last `resize()`, or `-1` before
	 * one. Until then the stage's width is used.
	 */
	public var logicalWidth(default, null):Float = -1.0;
	/** Logical height; see `logicalWidth`. */
	public var logicalHeight(default, null):Float = -1.0;
	/** Top state on the stack, or `null`. */
	public var currentState(get, never):GameState;
	/** Number of states currently attached. */
	public var numStates(get, never):Int;
	/** Lazily created display container that owns visible state underlay roots. */
	public var underlayRoot(get, never):Sprite;
	/** Display container that owns visible state content roots. */
	public var contentRoot(default, null):Sprite;
	/** Lazily created display container that owns visible state overlay roots. */
	public var overlayRoot(get, never):Sprite;
	/** Lazily created display container that owns visible state HUD roots. */
	public var hudRoot(get, never):Sprite;
	/** Display container that owns active transition overlays above state content. */
	public var transitionRoot(default, null):Sprite;
	/** Active transition overlay, or `null`. */
	public var transition(default, null):GameStateTransition;
	/** Shared 3D view that hosts per-state `scene3D` roots. */
	public var view3D(default, null):View3D;

	private var applyingChanges:Bool = false;
	private var stateStack:Array<GameState>;
	private var updating:Bool = false;
	private var queuedChanges:Array<GameStateHostChange>;
	private var underlayRootValue:Sprite;
	/** Runtime of the stage this host was last added to. */
	private var lastRuntime:gx.runtime.GraphaxeRuntime;
	/**
	 * While `dispose()` runs: the runtime this host was last on. A parent disposing its children (as the runtime does
	 * on window close) takes each off the stage first, and the states destroyed here still release into that runtime.
	 */
	@:allow(gxe.state.GameStateContext)
	private var disposingRuntime(default, null):gx.runtime.GraphaxeRuntime;
	private var overlayRootValue:Sprite;
	private var hudRootValue:Sprite;

	/**
	 * Creates an empty stack host with an eager content root, a transition root,
	 * and lazily created optional 2D layer roots.
	 */
	public function new()
	{
		super();

		stateStack = [];
		queuedChanges = [];
		contentRoot = new Sprite();
		contentRoot.name = "gameStateHostContentRoot";
		transitionRoot = new Sprite();
		transitionRoot.name = "gameStateHostTransitionRoot";
		addChild(contentRoot);
		addChild(transitionRoot);

		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		addEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
	}

	/**
	 * Replaces the full stack with a single state.
	 *
	 * @param next State that should become active. Pass `null` to clear the stack.
	 */
	public function switchState(next:GameState):Void
	{
		enqueueChange(new GameStateHostChange(SWITCH, next));
	}

	/**
	 * Switches to a state while scheduling a transition overlay.
	 *
	 * @param next State that should become active after the switch.
	 * @param transition Transition overlay to play above the stack.
	 */
	public function transitionTo(next:GameState, transition:GameStateTransition):Void
	{
		if (transition == null)
		{
			switchState(next);
			return;
		}

		enqueueChange(new GameStateHostChange(TRANSITION_TO, next, transition));
	}

	/**
	 * Pushes a state above the current top state.
	 *
	 * @param next State to push.
	 */
	public function pushState(next:GameState):Void
	{
		if (next == null) return;
		enqueueChange(new GameStateHostChange(PUSH, next));
	}

	/**
	 * Pops the current top state from the stack.
	 *
	 * @return The state that was on top when the pop was queued, or `null` when the stack was empty.
	 */
	public function popState():GameState
	{
		var previousTop = currentState;
		enqueueChange(new GameStateHostChange(POP, null));
		return previousTop;
	}

	/**
	 * Removes every state from the stack and stops any active transition.
	 */
	public function clearStates():Void
	{
		enqueueChange(new GameStateHostChange(CLEAR, null));
	}

	/**
	 * Plays a transition overlay without mutating the state stack.
	 *
	 * The host destroys a transition when it ends or another takes its place, so make a new one for
	 * each time. Playing the one that is playing starts it over.
	 *
	 * @param transition Transition instance to play.
	 * @param fromState Optional source-state context.
	 * @param toState Optional destination-state context.
	 */
	public function playTransition(transition:GameStateTransition, ?fromState:GameState, ?toState:GameState):Void
	{
		if (transition == null) return;
		playTransitionInternal(transition, fromState, toState);
	}

	/**
	 * Re-evaluates which stacked states should currently be visible.
	 *
	 * Use this after changing a live state's stack-visibility flags such as
	 * `obscuresBelow`.
	 */
	public function refreshVisibility():Void
	{
		refreshStateVisibility();
		syncActive3DCamera();
	}

	/**
	 * Binds the shared 3D view used to host each state's `scene3D` root.
	 *
	 * @param view Shared `View3D` supplied by the owning game application.
	 */
	public function bindView3D(view:View3D):Void
	{
		if (view3D == view) return;

		if (view3D != null)
		{
			view3D.removeFromParent();
			for (state in stateStack)
			{
				var scene3D = state != null ? state.__peekScene3D() : null;
				if (scene3D != null)
				{
					scene3D.removeFromParent();
				}
			}
		}

		view3D = view;

		if (view3D != null)
		{
			addChildAt(view3D, getView3DInsertIndex());
			for (state in stateStack)
			{
				var scene3D = state != null ? state.__peekScene3D() : null;
				if (scene3D != null)
				{
					view3D.stage3D.addChild(scene3D);
				}
			}
		}

		refreshStateVisibility();
		syncActive3DCamera();
	}

	/**
	 * Stops and destroys the active transition overlay, if one is running.
	 */
	public function stopTransition():Void
	{
		if (transition == null) return;

		var outgoing = transition;
		transition = null;
		outgoing.root.removeFromParent();
		// Destroyed while still attached, so its destroy() can reach the context it is releasing from
		outgoing.destroy();
		outgoing.__detachFromHost();
	}

	/**
	 * Checks whether a state instance is currently attached to the stack.
	 *
	 * @param state State instance to look for.
	 * @return `true` when the exact instance is present in the stack.
	 */
	public function containsState(state:GameState):Bool
	{
		return state != null && stateStack.indexOf(state) >= 0;
	}

	/**
	 * Returns a snapshot copy of the current stack order.
	 *
	 * The bottom-most state is first and the top-most state is last.
	 *
	 * @return New array containing the current stack contents.
	 */
	public function getStates():Array<GameState>
	{
		return stateStack.copy();
	}

	/**
	 * Resizes every attached state camera/layer set and the active transition.
	 *
	 * @param width New logical width in Graphaxe units.
	 * @param height New logical height in Graphaxe units.
	 */
	public function resize(width:Float, height:Float):Void
	{
		logicalWidth = width;
		logicalHeight = height;
		for (state in stateStack)
		{
			if (state != null && !state.destroyed)
			{
				state.__syncCameraSize(width, height);
				state.resize(width, height);
				if (state.scene != null) state.scene.resize(width, height);
				state.__applyContentCamera2D();
			}
		}

		if (transition != null && !transition.destroyed)
		{
			transition.resize(width, height);
		}
	}

	/**
	 * Advances all states that are allowed to update this frame and then updates
	 * the active transition overlay.
	 *
	 * @param delta Elapsed frame time in seconds.
	 */
	public function update(delta:Float):Void
	{
		if (updating) return;
		updating = true;
		try
		{
			updateStates(delta);
		}
		catch (error:Dynamic)
		{
			// The error is the caller's, but the next frame is still one to update in
			updating = false;
			throw error;
		}
		updating = false;

		if (transition != null && transition.finished)
		{
			stopTransition();
		}

		flushQueuedChanges();
	}

	private function updateStates(delta:Float):Void
	{
		syncActive3DCamera();

		var lowestUpdatedIndex = getLowestUpdatedIndex();
		for (index in lowestUpdatedIndex...stateStack.length)
		{
			var state = stateStack[index];
			if (state != null && state.exists && state.active && !state.destroyed)
			{
				var input = inputOf(state);
				if (input != null) input.__setPressFloor(state.__pressFloor);
				try
				{
					state.__applyContentCamera2D();
					state.update(delta);
					state.__applyContentCamera2D();
				}
				catch (error:Dynamic)
				{
					if (input != null) input.__setPressFloor(0);
					throw error;
				}
				if (input != null) input.__setPressFloor(0);
			}
		}

		if (transition != null && transition.exists && transition.active && !transition.destroyed)
		{
			transition.update(delta);
		}
	}

	/**
	 * Removes managed listeners, stops transitions, clears states, and disposes the host.
	 */
	public override function dispose():Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		removeEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
		if (stage != null)
		{
			stage.removeEventListener(ResizeEvent.RESIZE, onStageResize);
			removeEventListener(Event.ENTER_FRAME, onEnterFrame);
		}
		disposingRuntime = stage != null ? stage.graphaxeRuntime : lastRuntime;
		stopTransition();
		clearStates();
		flushQueuedChanges();
		disposingRuntime = null;
		lastRuntime = null;
		underlayRootValue = null;
		overlayRootValue = null;
		hudRootValue = null;
		view3D = null;
		super.dispose();
	}

	private function get_currentState():GameState
	{
		return stateStack.length > 0 ? stateStack[stateStack.length - 1] : null;
	}

	private function get_numStates():Int
	{
		return stateStack.length;
	}

	private function get_underlayRoot():Sprite
	{
		return underlayRootValue;
	}

	private function get_overlayRoot():Sprite
	{
		return overlayRootValue;
	}

	private function get_hudRoot():Sprite
	{
		return hudRootValue;
	}

	private function enqueueChange(change:GameStateHostChange):Void
	{
		queuedChanges.push(change);
		if (!updating && !applyingChanges)
		{
			flushQueuedChanges();
		}
	}

	private function flushQueuedChanges():Void
	{
		if (applyingChanges) return;
		applyingChanges = true;
		try
		{
			applyQueuedChanges();
		}
		catch (error:Dynamic)
		{
			// What is still queued waits for the next change or update
			applyingChanges = false;
			throw error;
		}
		applyingChanges = false;
	}

	private function applyQueuedChanges():Void
	{
		var stackChanged = queuedChanges.length > 0;

		while (queuedChanges.length > 0)
		{
			var change = queuedChanges.shift();
			switch (change.kind)
			{
				case SWITCH:
					applySwitch(change.state);
				case TRANSITION_TO:
					applyTransitionTo(change.state, change.transition);
				case PUSH:
					applyPush(change.state);
				case POP:
					applyPop();
				case CLEAR:
					applyClear();
			}
		}

		refreshStateVisibility(stackChanged);
		syncActive3DCamera();
	}

	private function applySwitch(next:GameState):Void
	{
		if (next == null)
		{
			applyClear();
			return;
		}

		if (currentState == next && stateStack.length == 1)
		{
			return;
		}

		stopTransition();

		var previous = currentState;
		applyClearInternal(next);
		attachState(next);
		next.enter(previous);
	}

	private function applyTransitionTo(next:GameState, transition:GameStateTransition):Void
	{
		var previous = currentState;

		if (next != null)
		{
			if (!(currentState == next && stateStack.length == 1))
			{
				applyClearInternal(next);
				attachState(next);
				next.enter(previous);
			}
		}
		else
		{
			applyClearInternal(null);
		}

		playTransitionInternal(transition, previous, next);
	}

	private function applyPush(next:GameState):Void
	{
		if (next == null) return;
		if (containsState(next)) return;

		var previous = currentState;
		if (previous != null)
		{
			previous.pause(next);
		}

		attachState(next);
		next.enter(previous);
	}

	private function applyPop():Void
	{
		if (stateStack.length == 0) return;

		stopTransition();

		var outgoing = currentState;
		var next = stateStack.length > 1 ? stateStack[stateStack.length - 2] : null;
		detachState(outgoing, next, true);
		if (next != null)
		{
			// The press that closed the state above must not act again in the one below.
			next.__pressFloor = nextPressSequence(next);
			next.resume(outgoing);
		}
	}

	private function applyClear():Void
	{
		stopTransition();
		applyClearInternal(null);
	}

	private function applyClearInternal(next:GameState):Void
	{
		while (stateStack.length > 0)
		{
			var outgoing = stateStack[stateStack.length - 1];
			detachState(outgoing, next, outgoing != next);
		}
	}

	private static inline function inputOf(state:GameState):gxe.input.InputManager
	{
		return state.context != null ? state.context.input : null;
	}

	private static function nextPressSequence(state:GameState):Int
	{
		var input = inputOf(state);
		return input != null ? input.__nextPressSequence() : 0;
	}

	private function attachState(state:GameState):Void
	{
		if (state == null) return;

		state.__attachToHost(this);
		// Presses made before it entered, the one that switched to it among them, show it no edges.
		state.__pressFloor = nextPressSequence(state);
		// Before create(), which lays things out by the camera, or gives it to a CameraFollow2D
		if (__knowsSize()) state.__syncCameraSize(__knownWidth(), __knownHeight());
		// One that create() sets hears of the size as it is set
		var earlierScene = state.scene;
		state.__ensureCreated();
		stateStack.push(state);
		contentRoot.addChild(state.contentRoot);
		attachOptionalLayerIfPresent(state, GameStateLayerType.UNDERLAY, state.__peekUnderlay());
		attachOptionalLayerIfPresent(state, GameStateLayerType.OVERLAY, state.__peekOverlay());
		attachOptionalLayerIfPresent(state, GameStateLayerType.HUD, state.__peekHud());
		if (view3D != null)
		{
			var scene3D = state.__peekScene3D();
			if (scene3D != null)
			{
				view3D.stage3D.addChild(scene3D);
			}
		}
		if (__knowsSize())
		{
			state.__syncCameraSize(__knownWidth(), __knownHeight());
			state.resize(__knownWidth(), __knownHeight());
			if (earlierScene != null && earlierScene == state.scene) earlierScene.resize(__knownWidth(), __knownHeight());
		}
		state.__applyContentCamera2D();
	}

	private function detachState(state:GameState, next:GameState, allowDestroy:Bool):Void
	{
		if (state == null) return;

		var index = stateStack.lastIndexOf(state);
		if (index >= 0) stateStack.splice(index, 1);

		state.exit(next);
		state.contentRoot.removeFromParent();
		var underlay = state.__peekUnderlay();
		if (underlay != null) underlay.removeFromParent();
		var overlay = state.__peekOverlay();
		if (overlay != null) overlay.removeFromParent();
		var hud = state.__peekHud();
		if (hud != null) hud.removeFromParent();
		var scene3D = state.__peekScene3D();
		if (scene3D != null)
		{
			scene3D.removeFromParent();
		}
		// Destroyed while still attached, so an override's destroy() can reach the context it is releasing from
		if (allowDestroy && state.destroyOnExit)
		{
			state.destroy();
		}
		state.__detachFromHost();
	}

	private function playTransitionInternal(nextTransition:GameStateTransition, fromState:GameState, toState:GameState):Void
	{
		if (nextTransition == null || nextTransition.destroyed) return;

		// Stopping destroys: the one that is playing starts over instead
		if (nextTransition != transition) stopTransition();

		transition = nextTransition;
		transition.__attachToHost(this, fromState, toState);
		transition.__ensureCreated();
		transitionRoot.addChild(transition.root);
		if (__knowsSize())
		{
			transition.resize(__knownWidth(), __knownHeight());
		}
		transition.start(fromState, toState);
	}

	/**
		Shows the states from the lowest visible one up and hides the rest. With `stackChanged` false (after a frame's
		update with no state changes) the 3D view is invalidated only when a 3D scene's visibility changed, as an
		invalidation every frame means no frame is ever skipped (GraphaxeRuntime.skipUnchangedFrames).
	**/
	private function refreshStateVisibility(stackChanged:Bool = true):Void
	{
		var lowestVisibleIndex = getLowestVisibleIndex();
		var scene3DChanged = stackChanged;
		for (index in 0...stateStack.length)
		{
			var state = stateStack[index];
			if (state != null)
			{
				var visible = index >= lowestVisibleIndex;
				var underlay = state.__peekUnderlay();
				var overlay = state.__peekOverlay();
				var hud = state.__peekHud();
				var scene3D = state.__peekScene3D();
				if (underlay != null) underlay.visible = visible;
				if (state.contentRoot != null) state.contentRoot.visible = visible;
				if (overlay != null) overlay.visible = visible;
				if (hud != null) hud.visible = visible;
				if (scene3D != null && scene3D.visible != visible)
				{
					scene3D.visible = visible;
					scene3DChanged = true;
				}
			}
		}
		if (view3D != null && scene3DChanged) view3D.invalidateScene();
	}

	private function syncActive3DCamera():Void
	{
		if (view3D == null || view3D.camera == null) return;
		var activeState = currentState;
		if (activeState == null || activeState.camera3D == null) return;
		// Runs every frame: a camera that hasn't moved mustn't mark the stage changed, or no frame is ever skipped
		// (GraphaxeRuntime.skipUnchangedFrames)
		if (view3D.camera.equals(activeState.camera3D)) return;
		view3D.camera.copyFrom(activeState.camera3D);
		view3D.invalidateScene();
	}

	private function getLowestVisibleIndex():Int
	{
		if (stateStack.length == 0) return 0;

		var lowestVisibleIndex = 0;
		var index = stateStack.length - 1;
		while (index >= 0)
		{
			lowestVisibleIndex = index;
			if (stateStack[index].obscuresBelow)
			{
				break;
			}
			index--;
		}
		return lowestVisibleIndex;
	}

	private function getLowestUpdatedIndex():Int
	{
		if (stateStack.length == 0) return 0;

		var lowestUpdatedIndex = 0;
		var index = stateStack.length - 1;
		while (index >= 0)
		{
			lowestUpdatedIndex = index;
			if (stateStack[index].blocksBelowUpdate)
			{
				break;
			}
			index--;
		}
		return lowestUpdatedIndex;
	}

	private function onAddedToStage(_:Event):Void
	{
		lastRuntime = stage != null ? stage.graphaxeRuntime : null;
		if (autoUpdate) addEventListener(Event.ENTER_FRAME, onEnterFrame);
		if (autoResize && stage != null) stage.addEventListener(ResizeEvent.RESIZE, onStageResize);
		// Without autoResize the owner sets the size; the stage's is only a fallback until it does
		if (stage != null && (autoResize || logicalWidth < 0.0)) resize(stage.stageWidth, stage.stageHeight);
	}

	/** Whether there is a logical size yet, or a stage's before one is set. **/
	@:allow(gxe.state)
	private inline function __knowsSize():Bool
	{
		return logicalWidth >= 0.0 || stage != null;
	}

	@:allow(gxe.state)
	private inline function __knownWidth():Float
	{
		return logicalWidth >= 0.0 ? logicalWidth : stage != null ? stage.stageWidth : 0.0;
	}

	@:allow(gxe.state)
	private inline function __knownHeight():Float
	{
		return logicalHeight >= 0.0 ? logicalHeight : stage != null ? stage.stageHeight : 0.0;
	}

	private function onRemovedFromStage(_:Event):Void
	{
		removeEventListener(Event.ENTER_FRAME, onEnterFrame);
		if (stage != null) stage.removeEventListener(ResizeEvent.RESIZE, onStageResize);
	}

	private function onEnterFrame(event:Event):Void
	{
		if (!autoUpdate) return;
		var enterFrame:EnterFrameEvent = cast event;
		update(enterFrame.passedTime);
	}

	private function onStageResize(event:ResizeEvent):Void
	{
		// The event has the view's size in the window, which in a scaled mode isn't the stage's
		if (autoResize && stage != null) resize(stage.stageWidth, stage.stageHeight);
	}

	@:allow(gxe.state.GameState)
	private function __attachOptionalLayer(state:GameState, type:GameStateLayerType, layer:Sprite):Void
	{
		if (state == null || layer == null || !containsState(state)) return;
		attachOptionalLayerIfPresent(state, type, layer);
		refreshStateVisibility();
	}

	@:allow(gxe.state.GameState)
	private function __attachScene3D(state:GameState, root:Sprite3D):Void
	{
		if (state == null || root == null || view3D == null || !containsState(state)) return;
		if (root.parent != view3D.stage3D)
		{
			view3D.stage3D.addChild(root);
		}
		refreshStateVisibility();
		syncActive3DCamera();
	}

	private function attachOptionalLayerIfPresent(state:GameState, type:GameStateLayerType, layer:Sprite):Void
	{
		if (state == null || layer == null) return;

		var root = switch (GameStateLayerType.resolve(type))
		{
			case GameStateLayerType.UNDERLAY: ensureUnderlayRoot();
			case GameStateLayerType.CONTENT: contentRoot;
			case GameStateLayerType.OVERLAY: ensureOverlayRoot();
			case GameStateLayerType.HUD: ensureHudRoot();
			default: null;
		}

		if (root != null && layer.parent != root)
		{
			root.addChild(layer);
		}
	}

	private function ensureUnderlayRoot():Sprite
	{
		if (underlayRootValue == null)
		{
			underlayRootValue = new Sprite();
			underlayRootValue.name = "gameStateHostUnderlayRoot";
			addChildAt(underlayRootValue, getChildIndex(contentRoot));
		}
		return underlayRootValue;
	}

	private function ensureOverlayRoot():Sprite
	{
		if (overlayRootValue == null)
		{
			overlayRootValue = new Sprite();
			overlayRootValue.name = "gameStateHostOverlayRoot";
			addChildAt(overlayRootValue, getOverlayInsertIndex());
		}
		return overlayRootValue;
	}

	private function ensureHudRoot():Sprite
	{
		if (hudRootValue == null)
		{
			hudRootValue = new Sprite();
			hudRootValue.name = "gameStateHostHudRoot";
			addChildAt(hudRootValue, getChildIndex(transitionRoot));
		}
		return hudRootValue;
	}

	private inline function getView3DInsertIndex():Int
	{
		return getChildIndex(contentRoot) + 1;
	}

	private inline function getOverlayInsertIndex():Int
	{
		return view3D != null && view3D.parent == this ? getChildIndex(view3D) + 1 : getChildIndex(contentRoot) + 1;
	}
}

private enum GameStateHostChangeKind
{
	SWITCH;
	TRANSITION_TO;
	PUSH;
	POP;
	CLEAR;
}

private class GameStateHostChange
{
	public var kind(default, null):GameStateHostChangeKind;
	public var state(default, null):GameState;
	public var transition(default, null):GameStateTransition;

	public function new(kind:GameStateHostChangeKind, state:GameState, ?transition:GameStateTransition)
	{
		this.kind = kind;
		this.state = state;
		this.transition = transition;
	}
}
