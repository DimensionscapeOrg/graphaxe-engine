package gxe.game;

import gxe.camera.Camera2D;
import gxe.camera.Camera3D;
import gx.display.Sprite;
import gx.events.EnterFrameEvent;
import gx.events.Event;
import gx.events.ResizeEvent;
import gxe.display3d.Stage3D;
import gxe.display3d.View3D;
import gxe.input.InputManager;
import gxe.state.GameState;
import gxe.state.GameStateHost;
import gxe.state.transitions.GameStateTransition;

/**
 * Display-facing `gxe` entry point.
 *
 * `GameApplication` owns the regular 2D game root, the state host, and a 3D
 * view, while delegating gameplay orchestration to an attached `Engine`.
 *
 * @event `gx.events.Event.ADDED_TO_STAGE` Binds automatic enter-frame and resize wiring when enabled.
 * @event `gx.events.Event.REMOVED_FROM_STAGE` Unbinds listeners managed by the application.
 * @event `gx.events.Event.ENTER_FRAME` Advances the attached engine when `autoUpdateEngine` is enabled.
 * @event `gx.events.ResizeEvent.RESIZE` Updates the logical game size when `autoResizeToStage` is enabled.
 *
 * @example
 * ```haxe
 * var app = new GameApplication();
 * app.switchState(new PlayState());
 * addChild(app);
 * ```
 */
class GameApplication extends Sprite
{
	/** Whether the application should tick the engine from enter-frame automatically. */
	public var autoUpdateEngine:Bool = true;
	/** Whether the application should resize itself to the Graphaxe stage automatically. */
	public var autoResizeToStage:Bool = true;
	/** Whether disposing the application should also destroy its attached engine. */
	public var destroyEngineOnDispose:Bool = true;
	/** Attached engine coordinator. */
	public var engine(default, null):Engine;
	/** Current top state, or `null`. */
	public var currentState(get, never):GameState;
	/** Active 2D camera from the current state, or `null`. */
	public var camera2D(get, never):Camera2D;
	/** Active 3D camera from the current state, or the shared 3D view when no state is active. */
	public var camera3D(get, never):Camera3D;
	/** Main 2D game root. */
	public var gameStage(default, null):Sprite;
	/** Stack-based state host mounted inside `gameStage`. */
	public var stateHost(default, null):GameStateHost;
	/** Gameplay-facing polling facade owned by the attached engine. */
	public var input(get, never):InputManager;
	/** Main 3D view. */
	public var view3D(default, null):View3D;
	/** 3D stage owned by `view3D`. */
	public var stage3D(get, never):Stage3D;
	/** Current logical game width. */
	public var gameWidth(default, null):Float;
	/** Current logical game height. */
	public var gameHeight(default, null):Float;

	/**
	 * Creates a display-facing application root with paired 2D and 3D hosts.
	 *
	 * @param engine Optional engine coordinator. When omitted, a new `Engine` is created and attached automatically.
	 * @param viewWidth Initial logical width used by `view3D`, `camera2D`, and resize propagation.
	 * @param viewHeight Initial logical height used by `view3D`, `camera2D`, and resize propagation.
	 */
	public function new(?engine:Engine, viewWidth:Float = 64.0, viewHeight:Float = 64.0)
	{
		super();

		gameWidth = viewWidth > 0.0 ? viewWidth : 64.0;
		gameHeight = viewHeight > 0.0 ? viewHeight : 64.0;

		view3D = new View3D(gameWidth, gameHeight);
		view3D.name = "view3D";

		gameStage = new Sprite();
		gameStage.name = "gameStage";

		stateHost = new GameStateHost();
		stateHost.name = "stateHost";
		stateHost.autoUpdate = false;
		stateHost.autoResize = false;
		stateHost.bindView3D(view3D);
		// The states' size is the game's, on a stage or not
		stateHost.resize(gameWidth, gameHeight);

		gameStage.addChild(stateHost);
		addChild(gameStage);

		this.engine = engine != null ? engine : new Engine();
		this.engine.attachTo(this);

		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		addEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
	}

	/**
	 * Updates the logical game size and propagates it to the 3D view and state host.
	 *
	 * Width and height are clamped to `0` or greater before being stored.
	 *
	 * @param width New logical width.
	 * @param height New logical height.
	 */
	public function setGameSize(width:Float, height:Float):Void
	{
		var nextWidth = width > 0.0 ? width : 0.0;
		var nextHeight = height > 0.0 ? height : 0.0;
		if (gameWidth == nextWidth && gameHeight == nextHeight) return;

		gameWidth = nextWidth;
		gameHeight = nextHeight;

		if (view3D != null)
		{
			view3D.viewWidth = gameWidth;
			view3D.viewHeight = gameHeight;
		}

		if (engine != null)
		{
			engine.resize(gameWidth, gameHeight);
		}
	}

	/**
	 * Copies the current Graphaxe stage size into the logical game size.
	 *
	 * This is mainly useful when `autoResizeToStage` is disabled and sizing is
	 * being managed manually.
	 */
	public function syncToStageSize():Void
	{
		if (stage == null) return;
		setGameSize(stage.stageWidth, stage.stageHeight);
	}

	/**
	 * Replaces the active state stack with a single state.
	 *
	 * @param next State that should become active.
	 */
	public inline function switchState(next:GameState):Void
	{
		if (engine != null) engine.switchState(next);
	}

	/**
	 * Switches to a new state while playing a transition overlay.
	 *
	 * @param next State that should become active.
	 * @param transition Transition overlay to play above the state stack.
	 */
	public inline function transitionTo(next:GameState, transition:GameStateTransition):Void
	{
		if (engine != null) engine.transitionTo(next, transition);
	}

	/**
	 * Pushes a state above the current top state.
	 *
	 * @param next State to push.
	 */
	public inline function pushState(next:GameState):Void
	{
		if (engine != null) engine.pushState(next);
	}

	/**
	 * Pops the current top state from the stack.
	 *
	 * @return The state that was on top when the pop was requested, or `null`
	 *         when no engine is attached.
	 */
	public inline function popState():GameState
	{
		return engine != null ? engine.popState() : null;
	}

	/**
	 * Clears every state from the stack.
	 */
	public inline function clearStates():Void
	{
		if (engine != null) engine.clearStates();
	}

	/**
	 * Plays a transition overlay without altering the current state stack.
	 *
	 * @param transition Transition overlay to play.
	 * @param fromState Optional source-state context exposed to the transition.
	 * @param toState Optional destination-state context exposed to the transition.
	 */
	public inline function playTransition(transition:GameStateTransition, ?fromState:GameState, ?toState:GameState):Void
	{
		if (engine != null) engine.playTransition(transition, fromState, toState);
	}

	/**
	 * Stops the active transition overlay, if one is running.
	 */
	public inline function stopTransition():Void
	{
		if (engine != null) engine.stopTransition();
	}

	/**
	 * Removes managed listeners and optionally destroys the attached engine.
	 */
	override public function dispose():Void
	{
		removeManagedListeners();
		if (engine != null)
		{
			if (destroyEngineOnDispose) engine.destroy();
			else engine.detach();
		}
		engine = null;
		super.dispose();
	}

	private function get_stage3D():Stage3D
	{
		return view3D != null ? view3D.stage3D : null;
	}

	private inline function get_currentState():GameState
	{
		return engine != null ? engine.currentState : null;
	}

	private inline function get_camera2D():Camera2D
	{
		return engine != null ? engine.camera2D : null;
	}

	private inline function get_camera3D():Camera3D
	{
		return engine != null ? engine.camera3D : (view3D != null ? view3D.camera : null);
	}

	private inline function get_input():InputManager
	{
		return engine != null ? engine.input : null;
	}

	private function onAddedToStage(_:Event):Void
	{
		if (engine != null) engine.assets.attach(runtime);
		if (stage != null)
		{
			stage.addEventListener(ResizeEvent.RESIZE, onStageResize);
		}
		if (autoResizeToStage) syncToStageSize();
		if (autoUpdateEngine) addEventListener(Event.ENTER_FRAME, onEnterFrame);
	}

	private function onRemovedFromStage(_:Event):Void
	{
		if (engine != null) engine.assets.detach();
		removeManagedListeners();
	}

	private function onEnterFrame(event:Event):Void
	{
		if (!autoUpdateEngine || engine == null || engine.destroyed) return;
		var enterFrame:EnterFrameEvent = cast event;
		engine.update(enterFrame.passedTime);
	}

	private function onStageResize(event:ResizeEvent):Void
	{
		// The event has the view's size in the window, which in a scaled mode isn't the stage's
		if (autoResizeToStage) syncToStageSize();
	}

	private function removeManagedListeners():Void
	{
		removeEventListener(Event.ENTER_FRAME, onEnterFrame);
		if (stage != null)
		{
			stage.removeEventListener(ResizeEvent.RESIZE, onStageResize);
		}
	}
}
