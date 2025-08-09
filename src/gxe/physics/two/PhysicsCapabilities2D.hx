package gxe.physics.two;

/**
 * Describes which 2D physics features a backend supports.
 */
class PhysicsCapabilities2D
{
	public var backendKind(default, null):PhysicsBackendKind2D;
	public var nativeBackend:Bool;
	public var circleShapes:Bool;
	public var boxShapes:Bool;
	public var kinematicBodies:Bool;
	public var sensors:Bool;
	public var collisionFiltering:Bool;
	public var raycastClosest:Bool;
	public var pointPick:Bool;
	public var overlapQuery:Bool;
	public var contactEvents:Bool;

	public function new(
		backendKind:PhysicsBackendKind2D,
		nativeBackend:Bool = false,
		circleShapes:Bool = true,
		boxShapes:Bool = true,
		kinematicBodies:Bool = true,
		sensors:Bool = true,
		collisionFiltering:Bool = true,
		raycastClosest:Bool = true,
		pointPick:Bool = true,
		overlapQuery:Bool = true,
		contactEvents:Bool = true
	)
	{
		this.backendKind = backendKind;
		this.nativeBackend = nativeBackend;
		this.circleShapes = circleShapes;
		this.boxShapes = boxShapes;
		this.kinematicBodies = kinematicBodies;
		this.sensors = sensors;
		this.collisionFiltering = collisionFiltering;
		this.raycastClosest = raycastClosest;
		this.pointPick = pointPick;
		this.overlapQuery = overlapQuery;
		this.contactEvents = contactEvents;
	}

	public function clone():PhysicsCapabilities2D
	{
		return new PhysicsCapabilities2D(
			backendKind,
			nativeBackend,
			circleShapes,
			boxShapes,
			kinematicBodies,
			sensors,
			collisionFiltering,
			raycastClosest,
			pointPick,
			overlapQuery,
			contactEvents
		);
	}

	public function supports(feature:PhysicsFeature2D):Bool
	{
		return switch (feature)
		{
			case CIRCLE_SHAPES: circleShapes;
			case BOX_SHAPES: boxShapes;
			case KINEMATIC_BODIES: kinematicBodies;
			case SENSORS: sensors;
			case COLLISION_FILTERING: collisionFiltering;
			case RAYCAST_CLOSEST: raycastClosest;
			case POINT_PICK: pointPick;
			case OVERLAP_QUERY: overlapQuery;
			case CONTACT_EVENTS: contactEvents;
			case NATIVE_BACKEND: nativeBackend;
			default: false;
		}
	}
}
