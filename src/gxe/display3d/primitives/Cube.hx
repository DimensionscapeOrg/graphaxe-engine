package gxe.display3d.primitives;

/**
 * Centered cube convenience primitive.
 */
class Cube extends Box
{
	public var size(get, set):Float;

	/**
	 * Creates a centered cube primitive.
	 *
	 * @param size Edge length applied to every axis.
	 */
	public function new(size:Float = 0.0)
	{
		super(size, size, size);
	}

	private inline function get_size():Float
	{
		return width;
	}

	private function set_size(value:Float):Float
	{
		width = value;
		height = value;
		depth = value;
		return width;
	}
}
