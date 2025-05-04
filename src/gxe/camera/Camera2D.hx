package gxe.camera;

import gx.math.Point;
import gx.math.Rectangle;

/**
 * Explicit 2D camera state for world scrolling, zoom, and viewport math.
 *
 * This class intentionally stays lightweight: it owns camera state, not follow
 * rules, effects, or renderer-specific behavior.
 */
class Camera2D
{
	/** Default zoom applied when `zoom` is set to `0`. */
	public static var defaultZoom:Float = 1.0;

	/** Camera viewport position on the screen. */
	public var x:Float = 0.0;
	/** Camera viewport position on the screen. */
	public var y:Float = 0.0;
	/** Camera viewport width in pixels. */
	public var width(default, set):Float = 0.0;
	/** Camera viewport height in pixels. */
	public var height(default, set):Float = 0.0;
	/** World-space scroll origin. */
	public var scroll(default, null):Point;
	/** Convenience alias for `scroll.x`. */
	public var scrollX(get, set):Float;
	/** Convenience alias for `scroll.y`. */
	public var scrollY(get, set):Float;
	/** Camera zoom level where `1.0` is a 1:1 view. */
	public var zoom(default, set):Float = 1.0;
	/** Camera rotation in degrees. */
	public var angle:Float = 0.0;
	/** Optional lower clamp for `scroll.x`. */
	public var minScrollX:Null<Float>;
	/** Optional upper clamp for `scroll.x`. */
	public var maxScrollX:Null<Float>;
	/** Optional lower clamp for `scroll.y`. */
	public var minScrollY:Null<Float>;
	/** Optional upper clamp for `scroll.y`. */
	public var maxScrollY:Null<Float>;
	/** Horizontal margin introduced by zoom. */
	public var viewMarginX(get, never):Float;
	/** Vertical margin introduced by zoom. */
	public var viewMarginY(get, never):Float;
	/** Visible world-space width at the current zoom. */
	public var viewWidth(get, never):Float;
	/** Visible world-space height at the current zoom. */
	public var viewHeight(get, never):Float;
	/** Left edge of the visible world-space view. */
	public var viewX(get, never):Float;
	/** Top edge of the visible world-space view. */
	public var viewY(get, never):Float;
	/** Alias for `viewX`. */
	public var viewLeft(get, never):Float;
	/** Alias for `viewY`. */
	public var viewTop(get, never):Float;
	/** Right edge of the visible world-space view. */
	public var viewRight(get, never):Float;
	/** Bottom edge of the visible world-space view. */
	public var viewBottom(get, never):Float;

	/**
	 * Creates a lightweight 2D camera value object.
	 *
	 * @param x Screen-space viewport origin.
	 * @param y Screen-space viewport origin.
	 * @param width Viewport width in logical pixels.
	 * @param height Viewport height in logical pixels.
	 * @param zoom Initial zoom level where `1.0` is a 1:1 view.
	 */
	public function new(x:Float = 0.0, y:Float = 0.0, width:Float = 0.0, height:Float = 0.0, zoom:Float = 1.0)
	{
		scroll = new Point();
		this.x = x;
		this.y = y;
		this.width = width;
		this.height = height;
		this.zoom = zoom;
	}

	public function dispose():Void {}

	/**
	 * Sets the camera viewport position.
	 *
	 * @param x New screen-space X position.
	 * @param y New screen-space Y position.
	 * @return This camera for chaining.
	 */
	public function setPosition(x:Float, y:Float):Camera2D
	{
		this.x = x;
		this.y = y;
		return this;
	}

	/**
	 * Sets the camera viewport size.
	 *
	 * @param width New viewport width.
	 * @param height New viewport height.
	 * @return This camera for chaining.
	 */
	public function setSize(width:Float, height:Float):Camera2D
	{
		this.width = width;
		this.height = height;
		return this;
	}

	/**
	 * Sets the raw world-space scroll origin.
	 *
	 * Scroll bounds are applied immediately after the new position is assigned.
	 *
	 * @param x New world-space scroll X.
	 * @param y New world-space scroll Y.
	 * @return This camera for chaining.
	 */
	public function setScroll(x:Float, y:Float):Camera2D
	{
		scroll.setTo(x, y);
		return clampScroll();
	}

	/**
	 * Sets raw scroll clamps and applies them immediately.
	 *
	 * Bounds are interpreted in the same unzoomed scroll space as `scroll`.
	 *
	 * @param minX Optional minimum allowed `scroll.x`.
	 * @param maxX Optional maximum allowed `scroll.x`.
	 * @param minY Optional minimum allowed `scroll.y`.
	 * @param maxY Optional maximum allowed `scroll.y`.
	 * @return This camera for chaining.
	 */
	public function setScrollBounds(minX:Null<Float>, maxX:Null<Float>, minY:Null<Float>, maxY:Null<Float>):Camera2D
	{
		minScrollX = minX;
		maxScrollX = maxX;
		minScrollY = minY;
		maxScrollY = maxY;
		return clampScroll();
	}

	/**
	 * Clears all raw scroll clamps.
	 *
	 * @return This camera for chaining.
	 */
	public function clearScrollBounds():Camera2D
	{
		minScrollX = null;
		maxScrollX = null;
		minScrollY = null;
		maxScrollY = null;
		return this;
	}

	/**
	 * Moves the camera so the visible view is centered on the world point.
	 *
	 * @param x World-space target X.
	 * @param y World-space target Y.
	 * @return This camera for chaining.
	 */
	public function focusOn(x:Float, y:Float):Camera2D
	{
		return setScroll(x - width * 0.5, y - height * 0.5);
	}

	/**
	 * Moves the camera so the visible view is centered on the world point.
	 *
	 * @param point World-space point to center on.
	 * @return This camera for chaining.
	 */
	public function focusOnPoint(point:Point):Camera2D
	{
		if (point == null) return this;
		return focusOn(point.x, point.y);
	}

	/**
	 * Copies camera state from another camera.
	 *
	 * @param other Source camera to copy from.
	 * @return This camera for chaining.
	 */
	public function copyFrom(other:Camera2D):Camera2D
	{
		if (other == null) return this;
		x = other.x;
		y = other.y;
		width = other.width;
		height = other.height;
		scroll.copyFrom(other.scroll);
		zoom = other.zoom;
		angle = other.angle;
		minScrollX = other.minScrollX;
		maxScrollX = other.maxScrollX;
		minScrollY = other.minScrollY;
		maxScrollY = other.maxScrollY;
		return this;
	}

	/**
	 * Returns the current visible world-space rectangle.
	 *
	 * @param out Optional rectangle to reuse.
	 * @return Rectangle describing the current visible world-space view.
	 */
	public function getViewRect(?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		return out.setTo(viewX, viewY, viewWidth, viewHeight);
	}

	/**
	 * Applies the current raw scroll clamps to the camera.
	 *
	 * @return This camera for chaining.
	 */
	public function clampScroll():Camera2D
	{
		if (minScrollX != null && scroll.x < minScrollX) scroll.x = minScrollX;
		if (maxScrollX != null && scroll.x > maxScrollX) scroll.x = maxScrollX;
		if (minScrollY != null && scroll.y < minScrollY) scroll.y = minScrollY;
		if (maxScrollY != null && scroll.y > maxScrollY) scroll.y = maxScrollY;
		return this;
	}

	private inline function get_scrollX():Float
	{
		return scroll.x;
	}

	private function set_scrollX(value:Float):Float
	{
		scroll.x = value;
		clampScroll();
		return scroll.x;
	}

	private inline function get_scrollY():Float
	{
		return scroll.y;
	}

	private function set_scrollY(value:Float):Float
	{
		scroll.y = value;
		clampScroll();
		return scroll.y;
	}

	private function set_width(value:Float):Float
	{
		width = value < 0.0 ? 0.0 : value;
		return width;
	}

	private function set_height(value:Float):Float
	{
		height = value < 0.0 ? 0.0 : value;
		return height;
	}

	private function set_zoom(value:Float):Float
	{
		zoom = value == 0.0 ? defaultZoom : (value < 0.0 ? -value : value);
		return zoom;
	}

	private inline function get_viewMarginX():Float
	{
		return (width - viewWidth) * 0.5;
	}

	private inline function get_viewMarginY():Float
	{
		return (height - viewHeight) * 0.5;
	}

	private inline function get_viewWidth():Float
	{
		return zoom == 0.0 ? width : width / zoom;
	}

	private inline function get_viewHeight():Float
	{
		return zoom == 0.0 ? height : height / zoom;
	}

	private inline function get_viewX():Float
	{
		return scroll.x + viewMarginX;
	}

	private inline function get_viewY():Float
	{
		return scroll.y + viewMarginY;
	}

	private inline function get_viewLeft():Float
	{
		return viewX;
	}

	private inline function get_viewTop():Float
	{
		return viewY;
	}

	private inline function get_viewRight():Float
	{
		return viewX + viewWidth;
	}

	private inline function get_viewBottom():Float
	{
		return viewY + viewHeight;
	}
}
