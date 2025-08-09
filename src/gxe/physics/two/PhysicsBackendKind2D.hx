package gxe.physics.two;

/**
 * Selects the 2D physics backend.
 */
enum abstract PhysicsBackendKind2D(String) from String to String
{
	public var AUTO = "auto";
	public var BOX2DHAXE = "box2dhaxe";
	public var BOX2DNATIVE = "box2dnative";
}
