package;

import gxe.physics.two.BodyType2D;
import gxe.physics.two.Material2D;
import gxe.physics.two.PhysicsBackendKind2D;
import gxe.physics.two.PhysicsFeature2D;
import gxe.physics.two.World2D;
import gxe.physics.two.WorldOptions2D;

class PhysicsSmoke
{
	public static function main():Void
	{
		var nativeBackendCompiled = false;
		#if (cpp && gxe_box2d_native)
		nativeBackendCompiled = true;
		#end

		var fallbackOptions = new WorldOptions2D();
		fallbackOptions.backend = PhysicsBackendKind2D.BOX2DHAXE;
		var fallbackWorld = new World2D(fallbackOptions);
		if (fallbackWorld.backendKind != PhysicsBackendKind2D.BOX2DHAXE || !fallbackWorld.isSupported(PhysicsFeature2D.CONTACT_EVENTS)
			|| !fallbackWorld.isSupported(PhysicsFeature2D.RAYCAST_CLOSEST) || !fallbackWorld.isSupported(PhysicsFeature2D.POINT_PICK)
			|| !fallbackWorld.isSupported(PhysicsFeature2D.OVERLAP_QUERY) || fallbackWorld.isSupported(PhysicsFeature2D.NATIVE_BACKEND))
		{
			throw "Physics fallback backend smoke failure.";
		}
		fallbackWorld.destroy();

		var autoOptions = new WorldOptions2D();
		autoOptions.backend = PhysicsBackendKind2D.AUTO;
		autoOptions.setGravity(0.0, 0.0);
		var physicsWorld = new World2D(autoOptions);
		var expectedAutoBackend = nativeBackendCompiled ? PhysicsBackendKind2D.BOX2DNATIVE : PhysicsBackendKind2D.BOX2DHAXE;
		if (physicsWorld.backendKind != expectedAutoBackend)
		{
			throw "Physics auto backend selection smoke failure.";
		}

		var explicitNativeSucceeded = true;
		var explicitNativeBackend:World2D = null;
		try
		{
			var nativeOptions = new WorldOptions2D();
			nativeOptions.backend = PhysicsBackendKind2D.BOX2DNATIVE;
			explicitNativeBackend = new World2D(nativeOptions);
		}
		catch (_:Dynamic)
		{
			explicitNativeSucceeded = false;
		}
		if ((nativeBackendCompiled && !explicitNativeSucceeded) || (!nativeBackendCompiled && explicitNativeSucceeded))
		{
			throw "Physics explicit native backend selection smoke failure.";
		}
		if (explicitNativeBackend != null) explicitNativeBackend.destroy();

		var beginContacts = 0;
		var endContacts = 0;
		var hadContactPayload = false;
		physicsWorld.onBeginContact(function(contact)
		{
			beginContacts++;
			hadContactPayload = contact.world == physicsWorld && contact.shapeA != null && contact.shapeB != null;
		});
		physicsWorld.onEndContact(function(_)
		{
			endContacts++;
		});

		var sensorBody = physicsWorld.createBody(BodyType2D.STATIC).setPosition(0.0, 0.0);
		var sensorShape = sensorBody.addBox(10.0, 10.0);
		sensorShape.sensor = true;
		sensorShape.categoryBits = 0x0002;
		sensorShape.maskBits = 0xFFFF;

		var dynamicMaterial = new Material2D(1.0, 0.2, 0.0);
		var dynamicBody = physicsWorld.createBody(BodyType2D.DYNAMIC).setPosition(0.0, 0.0);
		dynamicBody.gravityScale = 1.5;
		dynamicBody.linearDamping = 0.1;
		dynamicBody.angularDamping = 0.05;
		dynamicBody.angularVelocity = 0.25;
		dynamicBody.bullet = true;
		dynamicBody.fixedRotation = false;
		dynamicBody.sleepingAllowed = true;
		dynamicBody.awake = true;
		dynamicBody.enabled = true;
		var dynamicShape = dynamicBody.addCircle(1.0, 0.0, 0.0, dynamicMaterial);
		dynamicShape.categoryBits = 0x0004;
		dynamicShape.maskBits = 0xFFFF;
		dynamicShape.groupIndex = 0;

		var pickedBody = physicsWorld.pickBodyAt(0.0, 0.0);
		var pickedShape = physicsWorld.pickShapeAt(0.0, 0.0);
		var overlappingShapes = physicsWorld.queryAABB(-6.0, -6.0, 12.0, 12.0);
		var raycastHit = physicsWorld.raycastClosest(-20.0, 0.0, 20.0, 0.0);
		var initialMass = dynamicBody.mass;
		dynamicMaterial.density = 2.0;
		var updatedMass = dynamicBody.mass;
		dynamicBody.applyImpulseToCenter(1.0, 0.0);
		dynamicBody.applyForceToCenter(0.5, 0.0);
		dynamicBody.applyTorque(0.1);
		physicsWorld.step(1.0 / 60.0);
		dynamicBody.setPosition(20.0, 0.0);
		physicsWorld.step(1.0 / 60.0);
		var originShapesAfterMove = physicsWorld.queryAABB(-6.0, -6.0, 12.0, 12.0);
		var movedBodyPosition = dynamicBody.getPosition();
		var movedBodyVelocity = dynamicBody.getLinearVelocity();

		if (!physicsWorld.capabilities.circleShapes || !physicsWorld.capabilities.boxShapes
			|| !physicsWorld.isSupported(PhysicsFeature2D.CIRCLE_SHAPES)
			|| !physicsWorld.isSupported(PhysicsFeature2D.BOX_SHAPES)
			|| pickedBody == null || pickedShape == null
			|| overlappingShapes.length < 2 || raycastHit == null || raycastHit.shape == null
			|| beginContacts <= 0 || endContacts <= 0
			|| !hadContactPayload
			|| updatedMass <= initialMass || Math.abs(dynamicBody.gravityScale - 1.5) > 0.0001
			|| Math.abs(dynamicBody.linearDamping - 0.1) > 0.0001 || Math.abs(dynamicBody.angularDamping - 0.05) > 0.0001 || dynamicBody.angularVelocity == 0.0
			|| !dynamicBody.bullet || dynamicBody.fixedRotation || !dynamicBody.sleepingAllowed || !dynamicBody.awake || !dynamicBody.enabled
			|| dynamicBody.velocityX <= 0.0 || Math.abs(movedBodyPosition.x - 20.0) > 0.1 || movedBodyVelocity.x <= 0.0
			|| originShapesAfterMove.length != 1 || originShapesAfterMove[0] != sensorShape
			|| sensorShape.body != sensorBody || dynamicShape.body != dynamicBody)
		{
			throw "Physics shared API smoke failure.";
		}

		physicsWorld.destroy();
	}
}
