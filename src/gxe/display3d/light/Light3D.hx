package gxe.display3d.light;

import gxe.display3d.DisplayObject3D;

/**
 * Shared base class for lights in the 3D display tree.
 */
class Light3D extends DisplayObject3D
{
	/** RGB light color. */
	public var color(get, set):Int;
	/** Intensity multiplier. */
	public var intensity(get, set):Float;

	private var _color:Int = 0xFFFFFF;
	private var _intensity:Float = 1.0;

	/**
	 * Creates a light node with color and intensity.
	 *
	 * @param color RGB light color.
	 * @param intensity Brightness multiplier. Negative values are clamped to `0`.
	 */
	public function new(color:Int = 0xFFFFFF, intensity:Float = 1.0)
	{
		super();
		_color = color;
		_intensity = intensity >= 0.0 ? intensity : 0.0;
	}

	private inline function get_color():Int
	{
		return _color;
	}

	private function set_color(value:Int):Int
	{
		if (_color == value) return value;
		_color = value;
		invalidate();
		return value;
	}

	private inline function get_intensity():Float
	{
		return _intensity;
	}

	private function set_intensity(value:Float):Float
	{
		var resolved = value >= 0.0 ? value : 0.0;
		if (_intensity == resolved) return resolved;
		_intensity = resolved;
		invalidate();
		return resolved;
	}
}
