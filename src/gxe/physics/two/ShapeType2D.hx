package gxe.physics.two;

/**
 * Supported 2D collision shape kinds for the shared API.
 */
enum abstract ShapeType2D(Int) from Int to Int
{
	public var NONE = 0;
	public var CIRCLE = 1;
	public var BOX = 2;
}
