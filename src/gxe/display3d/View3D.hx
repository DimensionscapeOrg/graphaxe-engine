package gxe.display3d;

import gx.display.RenderView;
import gx.gpu.GPUContext;
import gxe.camera.Camera3D;
import gxe.rendering.Basic3DRenderer;
import gxe.rendering.IView3DRenderer;
import gxe.rendering.IView3DRendererLifecycle;
import gx.runtime.GraphaxeRuntime;

/**
 * Leaf display-list host for a 3D stage.
 *
 * `View3D` specializes {@link RenderView} and owns an internal {@link Stage3D}.
 * Regular 2D Graphaxe content should layer around it as siblings in the main
 * display list, while 2D content that needs to appear inside 3D should use
 * {@link Surface}. Set {@link RenderView.hitTestPassthrough} when the view is
 * acting as a purely visual layer and UI underneath should remain clickable.
 *
 * @example
 * ```haxe
 * var view = new View3D(320, 180);
 * view.add3DChild(new Cube(64));
 * addChild(view);
 * ```
 */
class View3D extends RenderView
{
	/** Active camera for the view. */
	public var camera(default, null):Camera3D;
	/** Internal renderer that draws the 3D stage into the render surface. */
	public var renderer(get, set):IView3DRenderer;
	/** Root 3D display-list container. */
	public var stage3D(default, null):Stage3D;

	private var _renderer:IView3DRenderer;
	private var ownsRenderer:Bool=false;

	/**
	 * Creates a 3D render host with its own stage, camera, and renderer.
	 *
	 * @param viewWidth Logical render width.
	 * @param viewHeight Logical render height.
	 * @param renderer Optional renderer override. Defaults to `Basic3DRenderer`.
	 */
	public function new(viewWidth:Float = 256.0, viewHeight:Float = 256.0, ?renderer:IView3DRenderer)
	{
		super(viewWidth, viewHeight);
		clear = false;
		stage3D = new Stage3D();
		stage3D.__setView(this);
		camera = new Camera3D();
		_renderer = renderer != null ? renderer : new Basic3DRenderer();
		ownsRenderer=renderer==null;
		renderCallback = renderSceneToSurface;
		managedRenderState = true;
	}

	/**
	 * Disposes the owned stage and camera, then releases the render host.
	 */
	public override function dispose():Void
	{
		releaseRenderer();
		if (stage3D != null)
		{
			stage3D.__setView(null);
			stage3D.dispose();
			stage3D = null;
		}
		if (camera != null)
		{
			camera.dispose();
			camera = null;
		}
		super.dispose();
	}

	/**
	 * Adds a 3D node to the root stage and marks the view dirty.
	 *
	 * @param child Node to add to `stage3D`.
	 * @return The child instance for chaining.
	 */
	public function add3DChild(child:DisplayObject3D):DisplayObject3D
	{
		var result = stage3D.addChild(child);
		invalidateScene();
		return result;
	}

	/**
	 * Removes a 3D node from the root stage and marks the view dirty.
	 *
	 * @param child Node to remove from `stage3D`.
	 * @return The removed child, or `null` when it was not attached.
	 */
	public function remove3DChild(child:DisplayObject3D):DisplayObject3D
	{
		var result = stage3D.removeChild(child);
		if (result != null) invalidateScene();
		return result;
	}

	/**
	 * Marks the 3D stage dirty so the internal surface redraws on the next frame.
	 */
	public inline function invalidateScene():Void
	{
		invalidate();
	}

	/**
	 * Forces an immediate redraw through the current render path.
	 */
	public inline function syncScene():Void
	{
		sync();
	}

	private function renderSceneToSurface(context:GPUContext):Void
	{
		updateDisplaySurfaceTextures(stage3D, context != null ? context.runtime : null);
		if (_renderer != null) _renderer.render(this, context);
	}
	/** Only the unmodified built-in renderer/callback participates automatically.
	 * Subclasses and replacement callbacks retain the external-renderer boundary.
	 */
	@:dox(hide)
	public override function __usesManagedRenderState():Bool {
		return super.__usesManagedRenderState() && _renderer != null && Type.getClass(_renderer) == Basic3DRenderer
			&& Reflect.compareMethods(renderCallback,renderSceneToSurface);
	}

	private function updateDisplaySurfaceTextures(node:DisplayObject3D, runtime:GraphaxeRuntime):Void
	{
		if (node == null || runtime == null) return;

		var surface:Surface = Std.downcast(node, Surface);
		if (surface != null) surface.__prepareSurfaceTexture(runtime);

		var container:DisplayObjectContainer3D = Std.downcast(node, DisplayObjectContainer3D);
		if (container == null) return;

		for (child in container.getChildren())
		{
			updateDisplaySurfaceTextures(child, runtime);
		}
	}

	private inline function get_renderer():IView3DRenderer
	{
		return _renderer;
	}

	private function set_renderer(value:IView3DRenderer):IView3DRenderer
	{
		return setRenderer(value);
	}

	/** Custom renderers remain caller-owned unless ownership is explicitly transferred.
	 * Sharing a caller-owned renderer between views never makes one view dispose it.
	 */
	public function setRenderer(value:IView3DRenderer,takeOwnership:Bool=false):IView3DRenderer {
		if(takeOwnership && value!=null && !Std.isOfType(value,IView3DRendererLifecycle))
			throw new gx.errors.ArgumentError("Owned 3D renderers must implement IView3DRendererLifecycle.");
		if(stage3D==null)throw new gx.errors.StateError("Cannot replace a disposed view's renderer.");
		if(_renderer==value && value!=null) {if(takeOwnership)ownsRenderer=true;return value;}
		releaseRenderer();
		_renderer=value!=null ? value : new Basic3DRenderer();ownsRenderer=value==null || takeOwnership;
		invalidateScene();
		return _renderer;
	}
	private function releaseRenderer():Void {
		if(ownsRenderer && Std.isOfType(_renderer,IView3DRendererLifecycle))
			(cast _renderer:IView3DRendererLifecycle).dispose();
		_renderer=null;ownsRenderer=false;
	}
}
