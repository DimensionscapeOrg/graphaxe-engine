package gxe.physics.two;

/**
 * Shared 2D physics features that may vary by backend.
 */
enum abstract PhysicsFeature2D(String) from String to String
{
	public var CIRCLE_SHAPES = "circleShapes";
	public var BOX_SHAPES = "boxShapes";
	public var KINEMATIC_BODIES = "kinematicBodies";
	public var SENSORS = "sensors";
	public var COLLISION_FILTERING = "collisionFiltering";
	public var RAYCAST_CLOSEST = "raycastClosest";
	public var POINT_PICK = "pointPick";
	public var OVERLAP_QUERY = "overlapQuery";
	public var CONTACT_EVENTS = "contactEvents";
	public var NATIVE_BACKEND = "nativeBackend";
}
