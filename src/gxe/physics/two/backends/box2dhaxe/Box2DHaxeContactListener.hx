package gxe.physics.two.backends.box2dhaxe;

import box2D.collision.B2WorldManifold;
import box2D.dynamics.B2ContactListener;
import box2D.dynamics.contacts.B2Contact;
import box2D.dynamics.B2Fixture;
import gxe.physics.two.Contact2D;

class Box2DHaxeContactListener extends B2ContactListener
{
	private var backend:Box2DHaxeWorldBackend;
	private var worldManifold:B2WorldManifold;

	public function new(backend:Box2DHaxeWorldBackend)
	{
		super();
		this.backend = backend;
		worldManifold = new B2WorldManifold();
	}

	override public function beginContact(contact:B2Contact):Void
	{
		dispatch(contact, true);
	}

	override public function endContact(contact:B2Contact):Void
	{
		dispatch(contact, false);
	}

	private function dispatch(contact:B2Contact, isBegin:Bool):Void
	{
		var fixtureA = contact.getFixtureA();
		var fixtureB = contact.getFixtureB();
		if (fixtureA == null || fixtureB == null) return;

		var shapeA = cast fixtureA.getUserData();
		if (shapeA == null && Reflect.hasField(fixtureA, "m_userData")) shapeA = cast Reflect.field(fixtureA, "m_userData");
		var shapeB = cast fixtureB.getUserData();
		if (shapeB == null && Reflect.hasField(fixtureB, "m_userData")) shapeB = cast Reflect.field(fixtureB, "m_userData");
		if (shapeA == null || shapeB == null) return;

		var bodyA = shapeA.body;
		var bodyB = shapeB.body;
		var pointX = 0.0;
		var pointY = 0.0;
		var normalX = 0.0;
		var normalY = 0.0;
		var pointCount = 0;

		if (isBegin)
		{
			contact.getWorldManifold(worldManifold);
			normalX = worldManifold.m_normal.x;
			normalY = worldManifold.m_normal.y;
			var manifold = contact.getManifold();
			pointCount = manifold != null ? manifold.m_pointCount : 0;
			if (pointCount > 0)
			{
				pointX = worldManifold.m_points[0].x;
				pointY = worldManifold.m_points[0].y;
			}
		}

		var payload = new Contact2D().set(backend.world, bodyA, bodyB, shapeA, shapeB, pointX, pointY, normalX, normalY, pointCount);
		if (isBegin) backend.world.emitBeginContact(payload);
		else backend.world.emitEndContact(payload);
	}
}
