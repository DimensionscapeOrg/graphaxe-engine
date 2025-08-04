package gxe.physics.two;

/**
 * Shared 2D rigid body type.
 */
enum abstract BodyType2D(Int) from Int to Int
{
	public var STATIC = 0;
	public var KINEMATIC = 1;
	public var DYNAMIC = 2;
}
