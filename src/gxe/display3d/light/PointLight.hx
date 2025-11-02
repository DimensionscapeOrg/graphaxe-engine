package gxe.display3d.light;

/**
 * Omnidirectional point light emitted from a world-space position.
 */
class PointLight extends Light3D
{
	/**
	 * Maximum light range. A value of `0` disables range cut-off and behaves as
	 * an unbounded point light.
	 */
	public var range(get, set):Float;
	/**
	 * Falloff exponent applied inside the light range. Higher values concentrate
	 * brightness closer to the source.
	 */
	public var falloff(get, set):Float;

	private var _falloff:Float = 2.0;
	private var _range:Float = 1000.0;

	/**
	 * Creates a point light.
	 *
	 * @param color RGB light color.
	 * @param intensity Brightness multiplier.
	 * @param range Maximum effective range. `0` behaves as unbounded.
	 * @param falloff Falloff exponent applied inside the range.
	 */
	public function new(color:Int = 0xFFFFFF, intensity:Float = 1.0, range:Float = 1000.0, falloff:Float = 2.0)
	{
		super(color, intensity);
		_range = range >= 0.0 ? range : 0.0;
		_falloff = falloff >= 0.0 ? falloff : 0.0;
	}

	private inline function get_range():Float
	{
		return _range;
	}

	private function set_range(value:Float):Float
	{
		var resolved = value >= 0.0 ? value : 0.0;
		if (_range == resolved) return resolved;
		_range = resolved;
		invalidate();
		return resolved;
	}

	private inline function get_falloff():Float
	{
		return _falloff;
	}

	private function set_falloff(value:Float):Float
	{
		var resolved = value >= 0.0 ? value : 0.0;
		if (_falloff == resolved) return resolved;
		_falloff = resolved;
		invalidate();
		return resolved;
	}
}
