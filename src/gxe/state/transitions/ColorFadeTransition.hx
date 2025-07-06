package gxe.state.transitions;

import gx.display.Quad;
import gx.utils.Color;

/**
 * Simple overlay fade that starts opaque and reveals the new state underneath.
 */
class ColorFadeTransition extends GameStateTransition
{
	/** Fade duration in seconds. */
	public var duration:Float;
	/** Overlay color. */
	public var color(get, set):Int;
	/** Overlay quad owned by the transition. */
	public var overlay(default, null):Quad;

	private var elapsed:Float = 0.0;
	private var _color:Int;

	/**
	 * Creates a full-screen fade overlay transition.
	 *
	 * @param duration Duration in seconds from fully opaque to fully transparent.
	 * @param color Fill color used by the overlay quad.
	 */
	public function new(duration:Float = 0.35, color:Int = Color.BLACK)
	{
		super();
		this.duration = duration;
		_color = color;
	}

	/**
	 * Creates the full-screen overlay quad the first time the transition is used.
	 */
	override public function create():Void
	{
		overlay = new Quad(1.0, 1.0, _color);
		overlay.name = "stateTransitionOverlay";
		overlay.interactive = false;
		overlay.alpha = 0.0;
		root.addChild(overlay);
	}

	/**
	 * Resets the fade timer and starts the overlay at full opacity.
	 *
	 * @param fromState State that was active before the transition began.
	 * @param toState State that is active beneath the transition.
	 */
	override public function start(fromState:gxe.state.GameState, toState:gxe.state.GameState):Void
	{
		super.start(fromState, toState);
		elapsed = 0.0;

		if (duration <= 0.0)
		{
			overlay.alpha = 0.0;
			complete();
			return;
		}

		overlay.alpha = 1.0;
	}

	/**
	 * Resizes the overlay quad to cover the full logical host area.
	 *
	 * @param width New logical width in Graphaxe units.
	 * @param height New logical height in Graphaxe units.
	 */
	override public function resize(width:Float, height:Float):Void
	{
		if (overlay == null) return;
		overlay.width = width;
		overlay.height = height;
	}

	/**
	 * Advances the fade animation toward completion.
	 *
	 * @param delta Elapsed frame time in seconds.
	 */
	override public function update(delta:Float):Void
	{
		if (finished || overlay == null) return;

		elapsed += delta;
		var progress = elapsed / duration;
		if (progress >= 1.0)
		{
			overlay.alpha = 0.0;
			complete();
			return;
		}

		overlay.alpha = 1.0 - progress;
	}

	/**
	 * Clears the overlay reference before the base transition disposes the root.
	 */
	override public function destroy():Void
	{
		overlay = null;
		super.destroy();
	}

	private function get_color():Int
	{
		return _color;
	}

	private function set_color(value:Int):Int
	{
		_color = value;
		if (overlay != null) overlay.color = value;
		return value;
	}
}
