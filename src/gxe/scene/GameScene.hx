package gxe.scene;

import gx.display.Sprite;
import gxe.BaseObject;
import gxe.display3d.Sprite3D;
import gxe.state.GameState;
import gxe.state.GameStateContext;

/**
 * Top-level scene composition root hosted inside a {@link gxe.state.GameState}.
 *
 * A `GameScene` owns scene-local display roots and update/lifecycle work, while
 * its parent `GameState` remains responsible for navigation, stack semantics,
 * and state-machine orchestration.
 *
 * Scenes are intended to hold presenters, controllers, and visual subtrees for
 * a single authored scene such as a title screen, main menu, or gameplay view.
 */
class GameScene extends BaseObject
{
	/** Main 2D content root for this scene. */
	public var contentRoot(default, null):Sprite;
	/** Optional 2D underlay root drawn beneath the state content root. */
	public var underlayRoot(get, never):Sprite;
	/** Optional 2D overlay root drawn above the state content root. */
	public var overlayRoot(get, never):Sprite;
	/** Optional 2D HUD root drawn in the state HUD lane. */
	public var hudRoot(get, never):Sprite;
	/** Optional 3D root attached under the owning state's `scene3D`. */
	public var scene3D(get, never):Sprite3D;
	/** Owning state while attached, or `null`. */
	public var state(default, null):GameState;
	/** Convenience state context while attached, or `null`. */
	public var context(get, never):GameStateContext;
	/** `true` after `create()` has run at least once. */
	public var created(default, null):Bool = false;

	private var underlayBucket:Sprite;
	private var overlayBucket:Sprite;
	private var hudBucket:Sprite;
	private var scene3DRoot:Sprite3D;

	public function new()
	{
		super();
		contentRoot = new Sprite();
		contentRoot.name = "sceneContentRoot";
	}

	/** Runs once, lazily, the first time the scene is attached to a state. */
	public function create():Void {}

	/** Called after the scene becomes the active scene for a state. */
	public function enter(previous:GameScene):Void {}

	/** Called before the scene is replaced or cleared. */
	public function exit(next:GameScene):Void {}

	/** Called when the owning state host or stage size changes. */
	public function resize(width:Float, height:Float):Void {}

	override public function destroy():Void
	{
		if (destroyed) return;
		disposeRoot(contentRoot);
		disposeRoot(underlayBucket);
		disposeRoot(overlayBucket);
		disposeRoot(hudBucket);
		if (scene3DRoot != null)
		{
			scene3DRoot.removeFromParent();
			scene3DRoot.dispose();
		}
		contentRoot = null;
		underlayBucket = null;
		overlayBucket = null;
		hudBucket = null;
		scene3DRoot = null;
		state = null;
		super.destroy();
	}

	@:allow(gxe.state.GameState)
	private function __attachToState(state:GameState):Void
	{
		this.state = state;
	}

	@:allow(gxe.state.GameState)
	private function __detachFromState():Void
	{
		state = null;
	}

	@:allow(gxe.state.GameState)
	private function __ensureCreated():Void
	{
		if (created) return;
		created = true;
		create();
	}

	private inline function get_context():GameStateContext
	{
		return state != null ? state.context : null;
	}

	private function get_underlayRoot():Sprite
	{
		if (underlayBucket == null)
		{
			underlayBucket = new Sprite();
			underlayBucket.name = "sceneUnderlayRoot";
			// While the scene is active nobody else will: attaching it took the roots there were
			if (state != null) state.underlayRoot.addChild(underlayBucket);
		}
		return underlayBucket;
	}

	private function get_overlayRoot():Sprite
	{
		if (overlayBucket == null)
		{
			overlayBucket = new Sprite();
			overlayBucket.name = "sceneOverlayRoot";
			if (state != null) state.overlayRoot.addChild(overlayBucket);
		}
		return overlayBucket;
	}

	private function get_hudRoot():Sprite
	{
		if (hudBucket == null)
		{
			hudBucket = new Sprite();
			hudBucket.name = "sceneHudRoot";
			if (state != null) state.hudRoot.addChild(hudBucket);
		}
		return hudBucket;
	}

	private function get_scene3D():Sprite3D
	{
		if (scene3DRoot == null)
		{
			scene3DRoot = new Sprite3D();
			scene3DRoot.name = "scene3D";
			if (state != null) state.scene3D.addChild(scene3DRoot);
		}
		return scene3DRoot;
	}

	@:allow(gxe.state.GameState)
	private inline function __peekUnderlay():Sprite
	{
		return underlayBucket;
	}

	@:allow(gxe.state.GameState)
	private inline function __peekOverlay():Sprite
	{
		return overlayBucket;
	}

	@:allow(gxe.state.GameState)
	private inline function __peekHud():Sprite
	{
		return hudBucket;
	}

	@:allow(gxe.state.GameState)
	private inline function __peekScene3D():Sprite3D
	{
		return scene3DRoot;
	}

	private static function disposeRoot(root:Sprite):Void
	{
		if (root == null) return;
		root.removeFromParent();
		root.dispose();
	}
}
