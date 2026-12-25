package gxe.physics.two.backends.box2dhaxe;

import box2D.collision.B2AABB;
import box2D.collision.shapes.B2CircleShape;
import box2D.collision.shapes.B2PolygonShape;
import box2D.common.math.B2Vec2;
import box2D.dynamics.B2Body;
import box2D.dynamics.B2BodyDef;
import box2D.dynamics.B2BodyType;
import box2D.dynamics.B2FilterData;
import box2D.dynamics.B2Fixture;
import box2D.dynamics.B2FixtureDef;
import box2D.dynamics.B2World;
import gxe.physics.two.Body2D;
import gxe.physics.two.BodyType2D;
import gxe.physics.two.PhysicsBackendKind2D;
import gxe.physics.two.PhysicsCapabilities2D;
import gxe.physics.two.RaycastHit2D;
import gxe.physics.two.Shape2D;
import gxe.physics.two.ShapeType2D;
import gxe.physics.two.World2D;
import gxe.physics.two.WorldOptions2D;
import gxe.physics.two._internal.IPhysicsWorld2DBackend;

class Box2DHaxeWorldBackend implements IPhysicsWorld2DBackend
{
	public var kind(default, null):PhysicsBackendKind2D;
	public var capabilities(default, null):PhysicsCapabilities2D;
	public var world(default, null):World2D;

	private var options:WorldOptions2D;
	private var nativeWorld:B2World;
	private var contactListener:Box2DHaxeContactListener;

	public function new(world:World2D, options:WorldOptions2D)
	{
		this.world = world;
		this.options = options.clone();
		kind = PhysicsBackendKind2D.BOX2DHAXE;
		capabilities = Box2DHaxeBackend.instance.capabilities.clone();
		nativeWorld = new B2World(new B2Vec2(options.gravity.x, options.gravity.y), options.allowSleep);
		nativeWorld.setContinuousPhysics(options.continuousCollision);
		contactListener = new Box2DHaxeContactListener(this);
		nativeWorld.setContactListener(contactListener);
	}

	public function destroy():Void
	{
		if (nativeWorld == null) return;

		for (body in world.bodies)
		{
			if (body == null || body.backendHandle == null) continue;
			for (shape in body.shapes)
			{
				if (shape != null) shape.backendHandle = null;
			}
			body.backendHandle = null;
		}

		nativeWorld = null;
		contactListener = null;
	}

	public function step(delta:Float):Void
	{
		if (nativeWorld == null || delta <= 0.0) return;

		var gravity = world.gravity;
		for (body in world.bodies)
		{
			if (body == null || body.backendHandle == null || body.type != BodyType2D.DYNAMIC) continue;
			var gravityScale = body.getCachedGravityScale();
			if (gravityScale == 1.0) continue;

			var nativeBody:B2Body = cast body.backendHandle;
			var mass = nativeBody.getMass();
			var extraScale = gravityScale - 1.0;
			if (extraScale == 0.0 || mass == 0.0) continue;
			var force = new B2Vec2(gravity.x * mass * extraScale, gravity.y * mass * extraScale);
			nativeBody.applyForce(force, nativeBody.getWorldCenter());
		}

		nativeWorld.step(delta, options.haxeVelocityIterations, options.haxePositionIterations);
		nativeWorld.clearForces();
	}

	public function setGravity(x:Float, y:Float):Void
	{
		if (nativeWorld != null) nativeWorld.setGravity(new B2Vec2(x, y));
	}

	public function createBody(body:Body2D):Void
	{
		var def = new B2BodyDef();
		def.type = toNativeBodyType(body.type);
		def.position.set(body.x, body.y);
		def.angle = body.angle;
		def.linearVelocity.set(body.velocityX, body.velocityY);
		def.angularVelocity = body.angularVelocity;
		def.linearDamping = body.linearDamping;
		def.angularDamping = body.angularDamping;
		def.allowSleep = body.sleepingAllowed;
		def.awake = body.awake;
		def.fixedRotation = body.fixedRotation;
		def.bullet = body.bullet;
		def.active = body.enabled;
		def.userData = body;

		var nativeBody = nativeWorld.createBody(def);
		nativeBody.setUserData(body);
		body.backendHandle = nativeBody;
	}

	public function destroyBody(body:Body2D):Void
	{
		if (nativeWorld == null || body == null || body.backendHandle == null) return;
		var nativeBody:B2Body = cast body.backendHandle;
		nativeWorld.destroyBody(nativeBody);
		body.backendHandle = null;
		for (shape in body.shapes)
		{
			if (shape != null) shape.backendHandle = null;
		}
	}

	public function createShape(body:Body2D, shape:Shape2D):Void
	{
		if (body == null || shape == null || shape.destroyed || body.backendHandle == null) return;

		var fixtureDef = new B2FixtureDef();
		fixtureDef.density = shape.material.density;
		fixtureDef.friction = shape.material.friction;
		fixtureDef.restitution = shape.material.restitution;
		fixtureDef.isSensor = shape.sensor;
		var filter = new B2FilterData();
		filter.categoryBits = shape.categoryBits;
		filter.maskBits = shape.maskBits;
		filter.groupIndex = shape.groupIndex;
		fixtureDef.filter = filter;

		switch (shape.type)
		{
			case ShapeType2D.CIRCLE:
				var circle = new B2CircleShape(shape.radius);
				circle.setLocalPosition(new B2Vec2(shape.offsetX, shape.offsetY));
				fixtureDef.shape = circle;
			case ShapeType2D.BOX:
				var polygon = new B2PolygonShape();
				if (shape.rotation == 0.0 && shape.offsetX == 0.0 && shape.offsetY == 0.0)
				{
					polygon.setAsBox(shape.width * 0.5, shape.height * 0.5);
				}
				else
				{
					polygon.setAsOrientedBox(shape.width * 0.5, shape.height * 0.5, new B2Vec2(shape.offsetX, shape.offsetY), shape.rotation);
				}
				fixtureDef.shape = polygon;
			case ShapeType2D.NONE:
				throw "gxe.physics.two: cannot create a shape without configured geometry.";
		}

		var nativeBody:B2Body = cast body.backendHandle;
		var fixture = nativeBody.createFixture(fixtureDef);
		fixture.SetUserData(shape);
		shape.backendHandle = fixture;
	}

	public function recreateShape(shape:Shape2D):Void
	{
		if (shape == null || shape.body == null || shape.body.backendHandle == null) return;
		var body = shape.body;
		if (shape.backendHandle != null)
		{
			var nativeBody:B2Body = cast body.backendHandle;
			nativeBody.DestroyFixture(cast shape.backendHandle);
			shape.backendHandle = null;
		}
		createShape(body, shape);
	}

	public function destroyShape(shape:Shape2D):Void
	{
		if (shape == null || shape.backendHandle == null || shape.body == null || shape.body.backendHandle == null) return;
		var nativeBody:B2Body = cast shape.body.backendHandle;
		nativeBody.DestroyFixture(cast shape.backendHandle);
		shape.backendHandle = null;
	}

	public function getBodyType(body:Body2D):BodyType2D
	{
		return fromNativeBodyType(cast (cast body.backendHandle : B2Body).getType());
	}

	public function setBodyType(body:Body2D, value:BodyType2D):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		if (nativeBody != null) nativeBody.setType(toNativeBodyType(value));
	}

	public function getBodyX(body:Body2D):Float
	{
		return (cast body.backendHandle : B2Body).getPosition().x;
	}

	public function getBodyY(body:Body2D):Float
	{
		return (cast body.backendHandle : B2Body).getPosition().y;
	}

	public function getBodyAngle(body:Body2D):Float
	{
		return (cast body.backendHandle : B2Body).getAngle();
	}

	public function setBodyTransform(body:Body2D, x:Float, y:Float, angle:Float):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		if (nativeBody != null) nativeBody.setPositionAndAngle(new B2Vec2(x, y), angle);
	}

	public function getBodyVelocityX(body:Body2D):Float
	{
		return (cast body.backendHandle : B2Body).getLinearVelocity().x;
	}

	public function getBodyVelocityY(body:Body2D):Float
	{
		return (cast body.backendHandle : B2Body).getLinearVelocity().y;
	}

	public function setBodyLinearVelocity(body:Body2D, x:Float, y:Float):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		if (nativeBody == null) return;
		// A body that sleeps would keep the speed, and stay where it is
		if ((x != 0.0 || y != 0.0) && body.type != BodyType2D.STATIC && !nativeBody.isAwake()) nativeBody.setAwake(true);
		nativeBody.setLinearVelocity(new B2Vec2(x, y));
	}

	public function getBodyAngularVelocity(body:Body2D):Float
	{
		return (cast body.backendHandle : B2Body).getAngularVelocity();
	}

	public function setBodyAngularVelocity(body:Body2D, value:Float):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		if (nativeBody == null) return;
		if (value != 0.0 && body.type != BodyType2D.STATIC && !nativeBody.isAwake()) nativeBody.setAwake(true);
		nativeBody.setAngularVelocity(value);
	}

	public function getBodyGravityScale(body:Body2D):Float
	{
		return body.getCachedGravityScale();
	}

	public function setBodyGravityScale(body:Body2D, value:Float):Void {}

	public function getBodyLinearDamping(body:Body2D):Float
	{
		return (cast body.backendHandle : B2Body).getLinearDamping();
	}

	public function setBodyLinearDamping(body:Body2D, value:Float):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		if (nativeBody != null) nativeBody.setLinearDamping(value);
	}

	public function getBodyAngularDamping(body:Body2D):Float
	{
		return (cast body.backendHandle : B2Body).getAngularDamping();
	}

	public function setBodyAngularDamping(body:Body2D, value:Float):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		if (nativeBody != null) nativeBody.setAngularDamping(value);
	}

	public function getBodyBullet(body:Body2D):Bool
	{
		return (cast body.backendHandle : B2Body).isBullet();
	}

	public function setBodyBullet(body:Body2D, value:Bool):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		if (nativeBody != null) nativeBody.setBullet(value);
	}

	public function getBodyFixedRotation(body:Body2D):Bool
	{
		return (cast body.backendHandle : B2Body).isFixedRotation();
	}

	public function setBodyFixedRotation(body:Body2D, value:Bool):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		if (nativeBody != null) nativeBody.setFixedRotation(value);
	}

	public function getBodySleepingAllowed(body:Body2D):Bool
	{
		return (cast body.backendHandle : B2Body).isSleepingAllowed();
	}

	public function setBodySleepingAllowed(body:Body2D, value:Bool):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		if (nativeBody != null) nativeBody.setSleepingAllowed(value);
	}

	public function getBodyAwake(body:Body2D):Bool
	{
		return (cast body.backendHandle : B2Body).isAwake();
	}

	public function setBodyAwake(body:Body2D, value:Bool):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		if (nativeBody != null) nativeBody.setAwake(value);
	}

	public function getBodyEnabled(body:Body2D):Bool
	{
		return (cast body.backendHandle : B2Body).isActive();
	}

	public function setBodyEnabled(body:Body2D, value:Bool):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		if (nativeBody != null) nativeBody.setActive(value);
	}

	public function getBodyMass(body:Body2D):Float
	{
		return (cast body.backendHandle : B2Body).getMass();
	}

	public function setShapeMaterial(shape:Shape2D):Void
	{
		var fixture:B2Fixture = cast shape.backendHandle;
		if (fixture == null) return;
		fixture.setDensity(shape.material.density);
		fixture.setFriction(shape.material.friction);
		fixture.setRestitution(shape.material.restitution);
		var nativeBody = fixture.getBody();
		if (nativeBody != null) nativeBody.resetMassData();
	}

	public function setShapeSensor(shape:Shape2D, sensor:Bool):Void
	{
		var fixture:B2Fixture = cast shape.backendHandle;
		if (fixture != null) fixture.setSensor(sensor);
	}

	public function setShapeFilter(shape:Shape2D, categoryBits:Int, maskBits:Int, groupIndex:Int):Void
	{
		var fixture:B2Fixture = cast shape.backendHandle;
		if (fixture == null) return;
		var filter = new B2FilterData();
		filter.categoryBits = categoryBits;
		filter.maskBits = maskBits;
		filter.groupIndex = groupIndex;
		fixture.setFilterData(filter);
		// Contacts of bodies that sleep aren't looked at
		fixture.getBody().setAwake(true);
	}

	public function applyForce(body:Body2D, forceX:Float, forceY:Float, pointX:Float, pointY:Float, wake:Bool):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		// Box2D wakes whatever is pushed
		if (nativeBody == null || (!wake && !nativeBody.isAwake())) return;
		nativeBody.applyForce(new B2Vec2(forceX, forceY), new B2Vec2(pointX, pointY));
	}

	public function applyForceToCenter(body:Body2D, forceX:Float, forceY:Float, wake:Bool):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		// Box2D wakes whatever is pushed
		if (nativeBody == null || (!wake && !nativeBody.isAwake())) return;
		nativeBody.applyForce(new B2Vec2(forceX, forceY), nativeBody.getWorldCenter());
	}

	public function applyImpulse(body:Body2D, impulseX:Float, impulseY:Float, pointX:Float, pointY:Float, wake:Bool):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		// Box2D wakes whatever is pushed
		if (nativeBody == null || (!wake && !nativeBody.isAwake())) return;
		nativeBody.applyImpulse(new B2Vec2(impulseX, impulseY), new B2Vec2(pointX, pointY));
	}

	public function applyImpulseToCenter(body:Body2D, impulseX:Float, impulseY:Float, wake:Bool):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		// Box2D wakes whatever is pushed
		if (nativeBody == null || (!wake && !nativeBody.isAwake())) return;
		nativeBody.applyImpulse(new B2Vec2(impulseX, impulseY), nativeBody.getWorldCenter());
	}

	public function applyTorque(body:Body2D, value:Float, wake:Bool):Void
	{
		var nativeBody:B2Body = cast body.backendHandle;
		// Box2D wakes whatever is pushed
		if (nativeBody == null || (!wake && !nativeBody.isAwake())) return;
		nativeBody.applyTorque(value);
	}

	public function pickBodyAt(x:Float, y:Float):Body2D
	{
		var shape = pickShapeAt(x, y);
		return shape != null ? shape.body : null;
	}

	public function pickShapeAt(x:Float, y:Float):Shape2D
	{
		var point = new B2Vec2(x, y);
		var found:Shape2D = null;
		nativeWorld.queryPoint(function(fixture:B2Fixture):Dynamic
		{
			found = cast fixture.getUserData();
			return false;
		}, point);
		return found;
	}

	public function queryAABB(x:Float, y:Float, width:Float, height:Float, ?out:Array<Shape2D>):Array<Shape2D>
	{
		if (out == null) out = [];
		else out.resize(0);

		var aabb = new B2AABB();
		aabb.lowerBound.set(x, y);
		aabb.upperBound.set(x + width, y + height);
		nativeWorld.queryAABB(function(fixture:B2Fixture):Dynamic
		{
			var shape:Shape2D = cast fixture.getUserData();
			if (shape != null && out.indexOf(shape) == -1) out.push(shape);
			return true;
		}, aabb);
		return out;
	}

	public function raycastClosest(x1:Float, y1:Float, x2:Float, y2:Float, ?out:RaycastHit2D):RaycastHit2D
	{
		if (out == null) out = new RaycastHit2D();
		out.clear();

		var dx = x2 - x1;
		var dy = y2 - y1;
		var length = Math.sqrt(dx * dx + dy * dy);
		if (length <= 0.0) return null;

		var bestFraction = Math.POSITIVE_INFINITY;
		nativeWorld.rayCast(function(fixture:B2Fixture, point:B2Vec2, normal:B2Vec2, fraction:Float):Dynamic
		{
			if (fraction < bestFraction)
			{
				bestFraction = fraction;
				var shape:Shape2D = cast fixture.getUserData();
				var body = shape != null ? shape.body : null;
				out.set(body, shape, point.x, point.y, normal.x, normal.y, fraction, length * fraction);
			}
			return fraction;
		}, new B2Vec2(x1, y1), new B2Vec2(x2, y2));

		return out.shape != null ? out : null;
	}

	private static inline function toNativeBodyType(type:BodyType2D):B2BodyType
	{
		return switch (type)
		{
			case BodyType2D.STATIC: STATIC_BODY;
			case BodyType2D.KINEMATIC: KINEMATIC_BODY;
			case BodyType2D.DYNAMIC: DYNAMIC_BODY;
			default: DYNAMIC_BODY;
		}
	}

	private static inline function fromNativeBodyType(type:B2BodyType):BodyType2D
	{
		return switch (type)
		{
			case STATIC_BODY: BodyType2D.STATIC;
			case KINEMATIC_BODY: BodyType2D.KINEMATIC;
			case DYNAMIC_BODY: BodyType2D.DYNAMIC;
			default: BodyType2D.DYNAMIC;
		}
	}
}
