package gxe.state;

import haxe.ds.StringMap;
import gx.display.Sprite;
import gx.errors.StateError;
import gxe.camera.Camera2D;
import gxe.camera.Camera3D;
import gxe.display3d.Sprite3D;
import gxe.BaseObject;
import gxe.scene.GameScene;
import gxe.utils.CleanupUtil;

/**
 * Composition-root state object.
 *
 * A `GameState` is intentionally not a display-object subclass. It owns typed
 * 2D layer roots, one 3D scene root, state-scoped services, and lifecycle
 * hooks, while the display tree stays in Graphaxe containers.
 *
 * A state sees the pressed, released and tap edges of `context.input` only for
 * presses made after it entered or was last resumed: the Enter that switched
 * to it does not also confirm something in it. Keys still held stay down.
 *
 * States are intended to act as orchestration boundaries. They should wire and
 * coordinate explicit collaborators such as world controllers, HUD helpers,
 * flows, and cameras, rather than serving as another compile-time member host.
 *
 * @example
 * ```haxe
 * class PlayState extends GameState
 * {
 * 	override public function create():Void
 * 	{
 * 		hudRoot.addChild(new PlayerHud());
 * 	}
 * }
 * ```
 */
class GameState extends BaseObject
{
	/** Whether this state blocks update work for states below it on the stack. */
	public var blocksBelowUpdate:Bool = true;
	/** Whether this state hides presentation for states below it on the stack. */
	public var obscuresBelow:Bool = true;
	/** Whether the state should be destroyed when removed from the host stack. */
	public var destroyOnExit:Bool = true;
	/** Main 2D content root driven by `camera2D`. */
	public var contentRoot(default, null):Sprite;
	/** Optional screen-space 2D root drawn beneath the 3D view. */
	public var underlayRoot(get, never):Sprite;
	/** Optional screen-space 2D root drawn above gameplay/3D content. */
	public var overlayRoot(get, never):Sprite;
	/** Optional screen-space UI root. */
	public var hudRoot(get, never):Sprite;
	/** Single 3D scene root for this state. */
	public var scene3D(get, never):Sprite3D;
	/** Main 2D content camera for this state. */
	public var camera2D(default, null):Camera2D;
	/** Main 3D content camera for this state. */
	public var camera3D(default, null):Camera3D;
	/** Owning host while attached, or `null`. */
	public var host(default, null):GameStateHost;
	/** Convenience context bound to the current host attachment. */
	public var context(default, null):GameStateContext;
	/** `true` after `create()` has run at least once. */
	public var created(default, null):Bool = false;

	/** The first press this state sees edges of: the input's next press number when it entered or was resumed. */
	@:allow(gxe.state.GameStateHost)
	private var __pressFloor:Int = 0;
	/** Active top-level scene hosted inside this state, or `null`. */
	public var scene(default, null):GameScene;

	private var services:StringMap<Dynamic>;
	private var layersByType:StringMap<Array<Sprite>>;
	private var underlayBucket:Sprite;
	private var overlayBucket:Sprite;
	private var hudBucket:Sprite;
	private var scene3DRoot:Sprite3D;
	private var updatingScene:Bool = false;
	/** A change of scene asked for while the scene updates: the next one, and whether the one before it is destroyed. */
	private var sceneChangeQueued:Bool = false;
	private var queuedScene:GameScene;
	private var destroyQueuedOver:Bool = true;

	/**
	 * Creates the default 2D content root plus default 2D/3D cameras.
	 *
	 * Optional roots such as `underlayRoot`, `overlayRoot`, `hudRoot`, and
	 * `scene3D`
	 * are created lazily on first use so states only pay for the compositor
	 * lanes they actually use.
	 */
	public function new()
	{
		super();

		contentRoot = new Sprite();
		contentRoot.name = "contentRoot";
		camera2D = new Camera2D();
		camera3D = new Camera3D();
		services = new StringMap<Dynamic>();
		layersByType = new StringMap<Array<Sprite>>();
	}

	/** Runs once, lazily, the first time the state enters a host. */
	public function create():Void {}

	/** Called when the state becomes the active top state. */
	public function enter(previous:GameState):Void {}

	/** Called before the state leaves the stack. */
	public function exit(next:GameState):Void {}

	/** Called when another state is pushed above this one. */
	public function pause(coveredBy:GameState):Void {}

	/** Called when this state becomes the top state again. */
	public function resume(uncoveredBy:GameState):Void {}

	/** Called when the host or stage size changes. */
	public function resize(width:Float, height:Float):Void {}

	/** Advances the active hosted scene, if one exists. */
	override public function update(delta:Float):Void
	{
		if (scene != null && scene.exists && scene.active && !scene.destroyed)
		{
			updatingScene = true;
			try
			{
				scene.update(delta);
			}
			catch (error:Dynamic)
			{
				updatingScene = false;
				throw error;
			}
			updatingScene = false;
		}

		if (sceneChangeQueued) changeScene(queuedScene, destroyQueuedOver);
	}

	/**
	 * Replaces the active scene hosted by this state.
	 *
	 * From inside the scene's own update, the change waits until that is over: the scene is
	 * destroyed by it. The last change asked for is the one that is made.
	 *
	 * @param next Scene that should become active. Pass `null` to clear the current scene.
	 * @return The new active scene, or `null` when the scene was cleared.
	 */
	public function setScene(next:GameScene):Null<GameScene>
	{
		if (!queueSceneChange(next, true)) changeScene(next, true);
		return next;
	}

	/**
	 * Clears the current scene, or, from inside its own update, does so when that is over.
	 *
	 * @param destroyScene When `true`, destroys the removed scene after detaching it.
	 * @return The scene that was cleared, or `null` when there was none.
	 */
	public function clearScene(destroyScene:Bool = true):Null<GameScene>
	{
		var previous = scene;
		if (!queueSceneChange(null, destroyScene)) changeScene(null, destroyScene);
		return previous;
	}

	/** Leaves a change for the end of the scene's update, if it is in one. **/
	private function queueSceneChange(next:GameScene, destroyPrevious:Bool):Bool
	{
		if (!updatingScene) return false;
		sceneChangeQueued = true;
		queuedScene = next;
		destroyQueuedOver = destroyPrevious;
		return true;
	}

	private function changeScene(next:GameScene, destroyPrevious:Bool):Void
	{
		// One left by an update that threw is out of date too
		sceneChangeQueued = false;
		queuedScene = null;
		if (scene == next) return;

		var previous = scene;
		if (previous != null)
		{
			previous.exit(next);
			detachScene(previous, destroyPrevious);
		}

		scene = next;
		if (next != null)
		{
			attachScene(next);
			next.enter(previous);
		}
	}

	/**
	 * Creates an additional 2D layer inside one of the built-in layer roots.
	 *
	 * Layers inherit the root's camera semantics:
	 * - `CONTENT` moves with `camera2D`
	 * - `UNDERLAY`, `OVERLAY`, and `HUD` stay screen-space
	 *
	 * @param type Built-in bucket type that should own the layer.
	 * @param name Optional display-object name for debugging/lookup.
	 * @param index Optional insertion index inside the bucket. Appends by default.
	 * @return The newly created layer.
	 * @throws gx.errors.StateError If `type` is invalid.
	 */
	public function createLayer(type:GameStateLayerType, ?name:String, ?index:Int):Sprite
	{
		var resolved = resolveLayerType(type);
		var root = getLayerRoot(resolved);
		var layer = new Sprite();
		layer.name = name != null ? name : cast resolved;

		var layers = getOrCreateLayers(resolved);
		var targetIndex = index != null ? index : layers.length;
		if (targetIndex < 0) targetIndex = 0;
		if (targetIndex > layers.length) targetIndex = layers.length;

		layers.insert(targetIndex, layer);
		root.addChildAt(layer, targetIndex);
		return layer;
	}

	/**
	 * Returns a snapshot copy of the layers currently registered inside a root.
	 *
	 * @param type Built-in root type to query.
	 * @return New array containing the root's child layers in draw order.
	 * @throws gx.errors.StateError If `type` is invalid.
	 */
	public function getLayers(type:GameStateLayerType):Array<Sprite>
	{
		var resolved = resolveLayerType(type);
		var layers = layersByType.get(resolved);
		return layers != null ? layers.copy() : [];
	}

	/**
	 * Returns the root display object for a given built-in layer type.
	 *
	 * @param type Built-in root type to resolve.
	 * @return Root display container that owns layers of the requested type.
	 * @throws gx.errors.StateError If `type` is invalid.
	 */
	public function getLayerRoot(type:GameStateLayerType):Sprite
	{
		return switch (resolveLayerType(type))
		{
			case GameStateLayerType.UNDERLAY: get_underlayRoot();
			case GameStateLayerType.CONTENT: contentRoot;
			case GameStateLayerType.OVERLAY: get_overlayRoot();
			case GameStateLayerType.HUD: get_hudRoot();
			default: throw new StateError("Unsupported GameState layer type: " + type);
		}
	}

	/**
	 * Stores a state-scoped service by concrete class.
	 *
	 * @param cls Concrete class used as the lookup key.
	 * @param value Service instance to store.
	 * @return The stored service value.
	 * @throws gx.errors.StateError If `cls` is `null`.
	 */
	public function setService<T>(cls:Class<T>, value:T):T
	{
		if (cls == null) throw new StateError("GameState.setService() requires a concrete service class.");
		var key = Type.getClassName(cls);
		services.set(key, value);
		return value;
	}

	/**
	 * Looks up a previously stored state-scoped service.
	 *
	 * @param cls Concrete service class used when the service was registered.
	 * @return The stored service, or `null` when it is not present.
	 */
	public function getService<T>(cls:Class<T>):Null<T>
	{
		if (cls == null) return null;
		return cast services.get(Type.getClassName(cls));
	}

	/**
	 * Looks up a required state-scoped service.
	 *
	 * @param cls Concrete service class used when the service was registered.
	 * @return The stored service instance.
	 * @throws gx.errors.StateError If no matching service exists.
	 */
	public function requireService<T>(cls:Class<T>):T
	{
		var service = getService(cls);
		if (service == null)
		{
			throw new StateError("Missing required state service: " + Type.getClassName(cls));
		}
		return service;
	}

	/**
	 * Checks whether a service of the given class is registered on the state.
	 *
	 * @param cls Concrete service class to check.
	 * @return `true` when a service is registered under that class key.
	 */
	public function hasService<T>(cls:Class<T>):Bool
	{
		if (cls == null) return false;
		return services.exists(Type.getClassName(cls));
	}

	/**
	 * Removes a service from the state.
	 *
	 * @param cls Concrete service class to remove.
	 * @param destroyService When `true`, calls `destroy()` on the removed value when available.
	 * @return The removed service instance, or `null` when none was stored.
	 */
	public function removeService<T>(cls:Class<T>, destroyService:Bool = false):Null<T>
	{
		if (cls == null) return null;
		var key = Type.getClassName(cls);
		var service:Null<T> = cast services.get(key);
		services.remove(key);
		if (destroyService) CleanupUtil.destroy(cast service);
		return service;
	}

	/**
	 * Removes every registered service from the state.
	 *
	 * @param destroyServices When `true`, attempts to call `destroy()` on each stored service first.
	 */
	public function clearServices(destroyServices:Bool = false):Void
	{
		if (destroyServices)
		{
			for (service in services)
			{
				destroyServiceValue(service);
			}
		}
		services = new StringMap<Dynamic>();
	}

	/**
	 * Destroys services, disposes the layer buckets, and clears host/context links.
	 */
	override public function destroy():Void
	{
		if (destroyed) return;
		// Now, also from inside the scene's update: there is no later
		changeScene(null, true);
		clearServices(true);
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
		camera2D = null;
		camera3D = null;
		layersByType = null;
		host = null;
		context = null;
		super.destroy();
	}

	@:allow(gxe.state.GameStateHost)
	private function __attachToHost(host:GameStateHost):Void
	{
		this.host = host;
		context = host != null ? new GameStateContext(host, this) : null;
	}

	@:allow(gxe.state.GameStateHost)
	private function __detachFromHost():Void
	{
		host = null;
		context = null;
	}

	@:allow(gxe.state.GameStateHost)
	private function __ensureCreated():Void
	{
		if (created) return;
		created = true;
		create();
	}

	@:allow(gxe.state.GameStateHost)
	private function __syncCameraSize(width:Float, height:Float):Void
	{
		if (camera2D != null)
		{
			camera2D.setSize(width, height);
		}
	}

	@:allow(gxe.state.GameStateHost)
	private function __applyContentCamera2D():Void
	{
		if (camera2D == null) return;
		applyCameraToLayer(contentRoot);
	}

	private static function destroyServiceValue(service:Dynamic):Void
	{
		if (service == null) return;

		var destroy = Reflect.field(service, "destroy");
		if (Reflect.isFunction(destroy))
		{
			Reflect.callMethod(service, destroy, []);
		}
	}

	private static function disposeRoot(root:Sprite):Void
	{
		if (root == null) return;
		root.removeFromParent();
		root.dispose();
	}

	private function attachScene(scene:GameScene):Void
	{
		if (scene == null) return;
		scene.__attachToState(this);
		scene.__ensureCreated();
		contentRoot.addChild(scene.contentRoot);

		var underlay = scene.__peekUnderlay();
		if (underlay != null) get_underlayRoot().addChild(underlay);
		var overlay = scene.__peekOverlay();
		if (overlay != null) get_overlayRoot().addChild(overlay);
		var hud = scene.__peekHud();
		if (hud != null) get_hudRoot().addChild(hud);
		var root3D = scene.__peekScene3D();
		if (root3D != null) get_scene3D().addChild(root3D);

		if (host != null && host.__knowsSize())
		{
			scene.resize(host.__knownWidth(), host.__knownHeight());
		}
	}

	private function detachScene(scene:GameScene, destroyScene:Bool):Void
	{
		if (scene == null) return;
		scene.contentRoot.removeFromParent();
		var underlay = scene.__peekUnderlay();
		if (underlay != null) underlay.removeFromParent();
		var overlay = scene.__peekOverlay();
		if (overlay != null) overlay.removeFromParent();
		var hud = scene.__peekHud();
		if (hud != null) hud.removeFromParent();
		var root3D = scene.__peekScene3D();
		if (root3D != null) root3D.removeFromParent();
		scene.__detachFromState();
		if (destroyScene) scene.destroy();
	}

	private inline function applyCameraToLayer(root:Sprite):Void
	{
		if (root == null || camera2D == null) return;

		var centerX = camera2D.viewX + camera2D.viewWidth * 0.5;
		var centerY = camera2D.viewY + camera2D.viewHeight * 0.5;

		root.pivotX = centerX;
		root.pivotY = centerY;
		root.x = camera2D.x + camera2D.width * 0.5;
		root.y = camera2D.y + camera2D.height * 0.5;
		root.scaleX = camera2D.zoom;
		root.scaleY = camera2D.zoom;
		root.rotation = -camera2D.angle * (Math.PI / 180.0);
	}

	private function getOrCreateLayers(type:GameStateLayerType):Array<Sprite>
	{
		var key = cast type;
		var layers = layersByType.get(key);
		if (layers == null)
		{
			layers = [];
			layersByType.set(key, layers);
		}
		return layers;
	}

	private static function resolveLayerType(type:GameStateLayerType):GameStateLayerType
	{
		if (!GameStateLayerType.isValid(type))
		{
			throw new StateError("GameState requires a valid layer type.");
		}
		return GameStateLayerType.resolve(type);
	}

	private function get_underlayRoot():Sprite
	{
		if (underlayBucket == null)
		{
			underlayBucket = new Sprite();
			underlayBucket.name = "underlayRoot";
			if (host != null)
			{
				host.__attachOptionalLayer(this, GameStateLayerType.UNDERLAY, underlayBucket);
			}
		}
		return underlayBucket;
	}

	private function get_overlayRoot():Sprite
	{
		if (overlayBucket == null)
		{
			overlayBucket = new Sprite();
			overlayBucket.name = "overlayRoot";
			if (host != null)
			{
				host.__attachOptionalLayer(this, GameStateLayerType.OVERLAY, overlayBucket);
			}
		}
		return overlayBucket;
	}

	private function get_hudRoot():Sprite
	{
		if (hudBucket == null)
		{
			hudBucket = new Sprite();
			hudBucket.name = "hudRoot";
			if (host != null)
			{
				host.__attachOptionalLayer(this, GameStateLayerType.HUD, hudBucket);
			}
		}
		return hudBucket;
	}

	private function get_scene3D():Sprite3D
	{
		if (scene3DRoot == null)
		{
			scene3DRoot = new Sprite3D();
			scene3DRoot.name = "scene3D";
			if (host != null)
			{
				host.__attachScene3D(this, scene3DRoot);
			}
		}
		return scene3DRoot;
	}

	@:allow(gxe.state.GameStateHost)
	private inline function __peekUnderlay():Sprite
	{
		return underlayBucket;
	}

	@:allow(gxe.state.GameStateHost)
	private inline function __peekOverlay():Sprite
	{
		return overlayBucket;
	}

	@:allow(gxe.state.GameStateHost)
	private inline function __peekHud():Sprite
	{
		return hudBucket;
	}

	@:allow(gxe.state.GameStateHost)
	private inline function __peekScene3D():Sprite3D
	{
		return scene3DRoot;
	}
}
