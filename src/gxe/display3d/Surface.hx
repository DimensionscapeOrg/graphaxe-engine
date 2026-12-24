package gxe.display3d;

import gx.display.DisplayObject;
import gx.math.Matrix;
import gx.runtime.GraphaxeRuntime;
import gx.textures.RenderTexture;
import gxe.rendering._internal.SeeThrough;

/**
 * 3D plane that captures a Graphaxe `DisplayObject` subtree into a shared `RenderTexture`.
 *
 * This is the bridge for "2D inside 3D" content. The backing texture is
 * recreated automatically when the runtime, logical size, or resolution changes.
 */
class Surface extends Image3D
{
	/** Whether the capture target should be cleared before each redraw. */
	public var clear:Bool = true;
	/** Clear alpha used when `clear` is enabled. Below 1, what is behind the surface shows where the source leaves it. */
	public var clearAlpha:Float = 0.0;
	/** Clear color used when `clear` is enabled. */
	public var clearColor:Int = 0x000000;
	/** Logical capture height. */
	public var captureHeight(get, set):Float;
	/** Additional alpha multiplier applied during capture. */
	public var captureAlpha:Float = 1.0;
	/** Optional transform applied to the captured source. */
	public var captureTransform(default, null):Matrix;
	/** Logical capture width. */
	public var captureWidth(get, set):Float;
	/** Whether the source should be recaptured every frame. */
	public var continuous:Bool = false;
	/** Resolution override used for the backing `RenderTexture`. */
	public var resolution:Float = -1.0;
	/** Backing render texture containing the latest capture. */
	public var renderTexture(get, never):RenderTexture;
	/** Source 2D subtree captured into the render texture. */
	public var source(get, set):DisplayObject;

	private var dirty:Bool = true;
	private var surfaceTexture:RenderTexture;
	private var _captureHeight:Float = 0.0;
	private var _captureWidth:Float = 0.0;
	private var _source:DisplayObject;

	/**
	 * Creates a bridge surface for a 2D display subtree.
	 *
	 * @param source 2D display root to capture into the backing texture.
	 * @param captureWidth Logical capture width. Defaults to the mesh width when `0`.
	 * @param captureHeight Logical capture height. Defaults to the mesh height when `0`.
	 */
	public function new(?source:DisplayObject, captureWidth:Float = 0.0, captureHeight:Float = 0.0)
	{
		super(null, captureWidth, captureHeight);
		captureTransform = new Matrix();
		_captureWidth = captureWidth > 0.0 ? captureWidth : 0.0;
		_captureHeight = captureHeight > 0.0 ? captureHeight : 0.0;
		this.source = source;
	}

	/**
	 * Disposes the backing render texture and then releases the base image node.
	 */
	public override function dispose():Void
	{
		disposeTexture();
		super.dispose();
	}

	/**
	 * Marks the bridge surface dirty so it will recapture on the next `View3D` draw.
	 */
	public function invalidateSurface():Void
	{
		dirty = true;
		invalidate();
	}

	@:allow(gxe.display3d.View3D)
	private function __prepareSurfaceTexture(runtime:GraphaxeRuntime):Void
	{
		if (runtime == null || _source == null)
		{
			texture = null;
			return;
		}

		var logicalWidth = _captureWidth > 0.0 ? _captureWidth : width;
		var logicalHeight = _captureHeight > 0.0 ? _captureHeight : height;
		if (logicalWidth <= 0.0 || logicalHeight <= 0.0)
		{
			disposeTexture();
			texture = null;
			dirty = false;
			return;
		}

		var pixelScale = resolution > 0.0
			? resolution
			: (runtime.config != null && runtime.config.contentScaleFactor > 0.0 ? runtime.config.contentScaleFactor : 1.0);
		var nextTexture = reuseOrCreateTexture(runtime, logicalWidth, logicalHeight, pixelScale);
		if (dirty || continuous)
		{
			nextTexture.draw(_source, captureTransform, captureAlpha, clear, clearColor, clearAlpha);
			dirty = false;
		}

		surfaceTexture = nextTexture;
		texture = surfaceTexture;
	}

	/** As much as what its source is drawn on. */
	override private function __isTextureSeeThrough(known:SeeThrough):Bool
	{
		return !clear || clearAlpha < 1.0;
	}

	private function disposeTexture():Void
	{
		if (surfaceTexture != null)
		{
			surfaceTexture.dispose();
			surfaceTexture = null;
		}
	}

	private inline function get_captureHeight():Float
	{
		return _captureHeight;
	}

	private function set_captureHeight(value:Float):Float
	{
		var resolved = value > 0.0 ? value : 0.0;
		if (_captureHeight == resolved) return resolved;
		_captureHeight = resolved;
		if (height <= 0.0) height = resolved;
		invalidateSurface();
		return resolved;
	}

	private inline function get_captureWidth():Float
	{
		return _captureWidth;
	}

	private function set_captureWidth(value:Float):Float
	{
		var resolved = value > 0.0 ? value : 0.0;
		if (_captureWidth == resolved) return resolved;
		_captureWidth = resolved;
		if (width <= 0.0) width = resolved;
		invalidateSurface();
		return resolved;
	}

	private inline function get_renderTexture():RenderTexture
	{
		return surfaceTexture;
	}

	private inline function get_source():DisplayObject
	{
		return _source;
	}

	private function set_source(value:DisplayObject):DisplayObject
	{
		if (_source == value) return value;
		_source = value;
		if (_source == null)
		{
			disposeTexture();
			texture = null;
		}
		invalidateSurface();
		return value;
	}

	private function reuseOrCreateTexture(runtime:GraphaxeRuntime, logicalWidth:Float, logicalHeight:Float, pixelScale:Float):RenderTexture
	{
		if (surfaceTexture != null
			&& surfaceTexture.runtime == runtime
			&& surfaceTexture.width == logicalWidth
			&& surfaceTexture.height == logicalHeight
			&& surfaceTexture.scale == pixelScale)
		{
			return surfaceTexture;
		}

		disposeTexture();
		return runtime.createRenderTexture(logicalWidth, logicalHeight, true, true, pixelScale);
	}
}
