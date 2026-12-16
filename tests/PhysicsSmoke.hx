package;

import gxe.physics.two.Body2D;
import gxe.physics.two.BodyType2D;
import gxe.physics.two.Material2D;
import gxe.physics.two.PhysicsBackendKind2D;
import gxe.physics.two.PhysicsFeature2D;
import gxe.physics.two.World2D;
import gxe.physics.two.WorldOptions2D;

@:access(gxe.physics.two.Material2D)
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

		for (kind in compiledBackends())
		{
			contactListenersMayChangeTheWorld(kind);
			contactListenerMayThrow(kind);
			removedBodyKeepsWhereItWas(kind);
			if (kind == PhysicsBackendKind2D.BOX2DHAXE) filterActsOnShapesThatTouch(kind);
			materialIsShared(kind);
			queriesFindEveryShape(kind);
		}
	}

	/** What a listener does to the world is done, though Box2D itself refuses changes in the middle of its step. **/
	static function contactListenersMayChangeTheWorld(kind:PhysicsBackendKind2D):Void
	{
		var world = createWorld(kind);
		var coin = addCircle(world, 0.0, 0.0);
		var player = addCircle(world, 1.5, 0.0);
		var sparkle:Body2D = null;
		world.onBeginContact(function(_)
		{
			coin.destroy();
			sparkle = addCircle(world, 50.0, 0.0);
		});
		world.step(STEP);
		check(kind, world.bodies.length == 2 && world.bodies.indexOf(coin) < 0, "a listener takes a body out");
		check(kind, world.pickShapeAt(-0.5, 0.0) == null, "and nothing of it stays behind to collide");
		check(kind, world.pickBodyAt(1.5, 0.0) == player, "the other one stays");
		check(kind, sparkle != null && world.pickBodyAt(50.0, 0.0) == sparkle, "a listener adds a body with a shape");
		world.destroy();

		// One body touches two others, and the first of its contacts ends it
		world = createWorld(kind);
		var bullet = addCircle(world, 0.0, 0.0);
		addCircle(world, -1.5, 0.0, BodyType2D.STATIC);
		addCircle(world, 1.5, 0.0, BodyType2D.STATIC);
		var hits = 0;
		var ends = 0;
		world.onBeginContact(function(_)
		{
			hits++;
			bullet.destroy();
		});
		world.onEndContact(function(contact)
		{
			ends++;
			check(kind, contact.bodyA == bullet || contact.bodyB == bullet, "an end still names the body that is gone");
		});
		world.step(STEP);
		check(kind, hits == 1, "a body that is gone has no more contacts to tell of: " + hits);
		if (kind == PhysicsBackendKind2D.BOX2DHAXE) check(kind, ends == 1, "and only what began ends: " + ends);
		world.destroy();

		world = createWorld(kind);
		addCircle(world, 0.0, 0.0);
		addCircle(world, 1.5, 0.0);
		world.onBeginContact(function(_) world.destroy());
		world.step(STEP);
		check(kind, world.destroyed, "a listener destroys the world itself");
	}

	/** A listener's error reaches the caller of `step`, and the world goes on after it. **/
	static function contactListenerMayThrow(kind:PhysicsBackendKind2D):Void
	{
		var world = createWorld(kind);
		addCircle(world, 0.0, 0.0);
		addCircle(world, 1.5, 0.0);
		addCircle(world, 20.0, 0.0);
		addCircle(world, 21.5, 0.0);
		var begins = 0;
		world.onBeginContact(function(_)
		{
			begins++;
			if (begins == 1) throw "listener";
		});
		var error:Dynamic = null;
		try world.step(STEP) catch (caught:Dynamic) error = caught;
		check(kind, error == "listener", "the error comes out of step: " + error);
		var late = addCircle(world, 50.0, 0.0);
		check(kind, world.pickBodyAt(50.0, 0.0) == late, "a body can still be added");
		world.step(STEP);
		check(kind, begins == 2, "the contact after the one that threw is still told: " + begins);
		world.destroy();
	}

	/** A body out of a world is as the simulation left it, and goes on from there in the next one. **/
	static function removedBodyKeepsWhereItWas(kind:PhysicsBackendKind2D):Void
	{
		var world = createWorld(kind, 10.0);
		var body = addCircle(world, 3.0, 0.0);
		body.angularVelocity = 2.0;
		for (_ in 0...30) world.step(STEP);
		var y = body.y;
		var angle = body.angle;
		var speed = body.velocityY;
		check(kind, y > 0.5 && angle > 0.5 && speed > 4.0, "it fell and turned: " + y + ", " + angle + ", " + speed);

		world.removeBody(body);
		check(kind, body.x == 3.0 && body.y == y && body.angle == angle, "taken out, it is where it fell to: " + body.y);
		check(kind, body.velocityY == speed && body.angularVelocity > 1.9, "at the speed it had: " + body.velocityY);

		var other = createWorld(kind, 10.0);
		other.addBody(body);
		check(kind, Math.abs(body.y - y) < 0.0001 && Math.abs(body.velocityY - speed) < 0.0001, "and in another world it goes on from there");

		other.createBody(BodyType2D.STATIC).setPosition(3.0, 12.0).addBox(10.0, 2.0);
		body.angularVelocity = 0.0;
		for (_ in 0...600) other.step(STEP);
		y = body.y;
		check(kind, !body.awake && Math.abs(y - 10.0) < 0.1, "it came to rest and sleeps: " + y);
		other.removeBody(body);
		world.addBody(body);
		world.step(STEP);
		check(kind, body.awake && body.y > y, "where nothing holds it up it falls again");

		y = body.y;
		world.destroy();
		other.destroy();
		check(kind, Math.abs(body.y - y) < 0.0001, "a world that is destroyed leaves its bodies where they were too: " + body.y);
	}

	/** What may touch what can change at any time: a player drops through the platform it stands on. **/
	static function filterActsOnShapesThatTouch(kind:PhysicsBackendKind2D):Void
	{
		var world = createWorld(kind, 10.0);
		var platform = world.createBody(BodyType2D.STATIC).setPosition(0.0, 12.0).addBox(20.0, 2.0);
		var player = addCircle(world, 0.0, 9.5);
		var touching = 0;
		world.onBeginContact(function(_) touching++);
		world.onEndContact(function(_) touching--);
		for (_ in 0...200) world.step(STEP);
		check(kind, touching == 1 && !player.awake && Math.abs(player.y - 10.0) < 0.1, "the player rests on the platform: " + player.y);

		player.shapes[0].maskBits = 0;
		for (_ in 0...20) world.step(STEP);
		check(kind, touching == 0, "the platform doesn't hold what may not touch it");
		check(kind, player.y > 10.2, "and the player drops into it: " + player.y);

		player.awake = false;
		player.shapes[0].maskBits = 0;
		check(kind, !player.awake, "a filter set to what it is wakes nobody");
		player.awake = true;

		// Still inside the platform, it may touch it again
		check(kind, player.y < 13.0, "the player is still inside: " + player.y);
		player.shapes[0].maskBits = -1;
		world.step(STEP);
		world.step(STEP);
		check(kind, touching == 1, "shapes that overlap touch as soon as they may");

		platform.categoryBits = 0x0002;
		player.shapes[0].maskBits = 0x0001;
		world.step(STEP);
		world.step(STEP);
		check(kind, touching == 0, "the platform's side of the filter counts too");
		world.destroy();

		// Under a player that sleeps
		world = createWorld(kind, 10.0);
		platform = world.createBody(BodyType2D.STATIC).setPosition(0.0, 12.0).addBox(20.0, 2.0);
		player = addCircle(world, 0.0, 9.5);
		for (_ in 0...200) world.step(STEP);
		check(kind, !player.awake, "the player sleeps");
		platform.maskBits = 0;
		platform.groupIndex = 0;
		for (_ in 0...20) world.step(STEP);
		check(kind, player.y > 10.2, "a platform that lets go wakes who rests on it: " + player.y);

		// The filter of a shape that goes before the next step
		platform.maskBits = -1;
		platform.body.destroy();
		world.step(STEP);
		check(kind, world.bodies.length == 1, "a shape can go right after its filter changed");
		world.destroy();
	}

	/** A change to a material reaches every shape that has it. **/
	static function materialIsShared(kind:PhysicsBackendKind2D):Void
	{
		var world = createWorld(kind);
		var steel = new Material2D(1.0);
		var bodies = [for (index in 0...3) world.createBody(BodyType2D.DYNAMIC).setPosition(index * 10.0, 0.0)];
		for (body in bodies) body.addCircle(1.0, 0.0, 0.0, steel);
		var mass = bodies[0].mass;
		steel.density = 2.0;
		for (body in bodies) check(kind, Math.abs(body.mass - mass * 2.0) < 0.001, "each body is as heavy as its material says: " + body.mass);

		bodies[2].destroy();
		steel.density = 3.0;
		check(kind, Math.abs(bodies[0].mass - mass * 3.0) < 0.001, "also after one of them is gone: " + bodies[0].mass);

		// Out of the world and back in, with a change between
		world.removeBody(bodies[1]);
		steel.density = 4.0;
		world.addBody(bodies[1]);
		check(kind, Math.abs(bodies[1].mass - mass * 4.0) < 0.001, "a change out of the world counts when it is back: " + bodies[1].mass);
		steel.density = 5.0;
		check(kind, Math.abs(bodies[1].mass - mass * 5.0) < 0.001, "and so do those that follow: " + bodies[1].mass);

		// A material that outlives its shapes, as a static one does, mustn't keep them
		check(kind, steel.shapes.length == 2, "it knows the shapes in the world: " + steel.shapes.length);
		bodies[1].removeShape(bodies[1].shapes[0]);
		world.removeBody(bodies[0]);
		check(kind, steel.shapes.length == 0, "and lets go of those that leave: " + steel.shapes.length);
		world.destroy();
	}

	/** Queries have no category of their own: whatever a shape may touch, they find it. **/
	static function queriesFindEveryShape(kind:PhysicsBackendKind2D):Void
	{
		var world = createWorld(kind);
		var masks = [-1, 0x0001, 0x0002, 1 << 31, 0];
		var bodies = [for (index in 0...masks.length) addCircle(world, index * 10.0, 0.0, BodyType2D.STATIC)];
		for (index in 0...masks.length) bodies[index].shapes[0].maskBits = masks[index];
		world.step(STEP);
		for (index in 0...masks.length)
		{
			var shape = bodies[index].shapes[0];
			var x = index * 10.0;
			var label = "a shape with the mask " + masks[index];
			check(kind, world.pickShapeAt(x, 0.0) == shape, label + " is picked");
			check(kind, world.pickBodyAt(x, 0.0) == bodies[index], label + " has its body picked");
			check(kind, world.queryAABB(x - 2.0, -2.0, 4.0, 4.0).indexOf(shape) == 0, label + " is found in a rectangle");
			var hit = world.raycastClosest(x, -5.0, x, 5.0);
			check(kind, hit != null && hit.shape == shape && Math.abs(hit.distance - 4.0) < 0.01, label + " stops a ray");
		}
		bodies[0].shapes[0].categoryBits = 0;
		check(kind, world.pickBodyAt(0.0, 0.0) == bodies[0], "a shape with no category is found too");

		// Among themselves the shapes still go by their masks: each of these is on the one with the same number
		var begins = 0;
		world.onBeginContact(function(_) begins++);
		for (index in 0...masks.length) addCircle(world, index * 10.0 + 1.0, 0.0);
		world.step(STEP);
		check(kind, begins == 1, "only the shape whose mask has the others' category is touched: " + begins);
		world.destroy();
	}

	static inline var STEP:Float = 1.0 / 60.0;

	static function compiledBackends():Array<PhysicsBackendKind2D>
	{
		var kinds = [PhysicsBackendKind2D.BOX2DHAXE];
		#if (cpp && gxe_box2d_native)
		kinds.push(PhysicsBackendKind2D.BOX2DNATIVE);
		#end
		return kinds;
	}

	static function createWorld(kind:PhysicsBackendKind2D, gravityY:Float = 0.0):World2D
	{
		var options = new WorldOptions2D();
		options.backend = kind;
		options.setGravity(0.0, gravityY);
		return new World2D(options);
	}

	/** A circle of radius 1. **/
	static function addCircle(world:World2D, x:Float, y:Float, type:BodyType2D = BodyType2D.DYNAMIC):Body2D
	{
		var body = world.createBody(type).setPosition(x, y);
		body.addCircle(1.0);
		return body;
	}

	static function check(kind:PhysicsBackendKind2D, condition:Bool, label:String):Void
	{
		if (!condition) throw kind + ": " + label;
	}
}
