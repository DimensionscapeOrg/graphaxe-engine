package gxe.physics.two;

import emitter.Emitter;
import emitter.Events;
import emitter.Signal1;
import gx.math.Point;
import gxe.physics.two._internal.ContactQueue2D;
import gxe.physics.two._internal.IPhysicsWorld2DBackend;
import gxe.physics.two._internal.PhysicsBackends2D;

/**
 * Shared 2D physics world with thin backend selection.
 *
 * Lengths are meters, speeds meters a second, masses kilograms, angles radians and times seconds. Y points whichever
 * way `gravity` says: `setGravity(0, 9.8)` for a screen's, where down is positive. A size in pixels has to be scaled:
 * Box2D works best with moving bodies of 0.1 to 10 meters, so a game might take 50 pixels for a meter, divide by it
 * on the way in, and multiply a body's `x` and `y` by it to draw.
 *
 * Bodies have a top speed, which a world made in pixels soon meets: 2 meters a step in the Haxe backend, so 120 meters
 * a second at 60 steps a second, and 400 meters a second in the native one. A turn has one too, of 90 degrees a step
 * and of 45.
 */
class World2D
{
	public static inline final BEGIN_CONTACT:Signal1<Contact2D> = "gxe.physics.two.beginContact";
	public static inline final END_CONTACT:Signal1<Contact2D> = "gxe.physics.two.endContact";

	public var destroyed(default, null):Bool = false;
	public var options(default, null):WorldOptions2D;
	public var gravity(default, null):Point;
	public var backendKind(default, null):PhysicsBackendKind2D;
	public var capabilities(default, null):PhysicsCapabilities2D;
	public var bodies(default, null):Array<Body2D>;
	/** The world's contact signals (`BEGIN_CONTACT`, `END_CONTACT`): listen with `events.on`. */
	public var events(default, null):Events;

	@:dox(hide) public var backend(default, null):IPhysicsWorld2DBackend;

	@:allow(gxe.physics.two)
	private var contacts:ContactQueue2D;

	private var appliedGravity(default, null):Point;

	public function new(?options:WorldOptions2D)
	{
		this.options = options != null ? options.clone() : new WorldOptions2D();
		gravity = this.options.gravity.clone();
		appliedGravity = gravity.clone();
		bodies = [];
		events = new Emitter().events;
		contacts = new ContactQueue2D(this);

		var backendFactory = PhysicsBackends2D.select(this.options.backend);
		backendKind = backendFactory.kind;
		capabilities = backendFactory.capabilities.clone();
		backend = backendFactory.createWorld(this, this.options);
	}

	public function destroy():Void
	{
		if (destroyed) return;
		destroyed = true;

		var copy = bodies.copy();
		bodies.resize(0);
		for (body in copy)
		{
			if (body != null)
			{
				if (body.backendHandle != null) body.keepState();
				body.detachFromWorld();
				body.destroy();
			}
		}

		if (backend != null)
		{
			backend.destroy();
			backend = null;
		}

		contacts.clear();
		events.clear();
	}

	public function setGravity(x:Float, y:Float):World2D
	{
		gravity.setTo(x, y);
		return this;
	}

	public function createBody(type:BodyType2D = BodyType2D.DYNAMIC):Body2D
	{
		return addBody(new Body2D(type));
	}

	public function addBody(body:Body2D):Body2D
	{
		if (body == null || destroyed || body.destroyed) return null;
		if (body.world == this) return body;
		if (body.world != null) body.world.removeBody(body);

		body.attachToWorld(this);
		bodies.push(body);
		backend.createBody(body);
		for (shape in body.shapes)
		{
			if (shape != null && !shape.destroyed) backend.createShape(body, shape);
		}
		return body;
	}

	public function removeBody(body:Body2D, destroyBody:Bool = false):Body2D
	{
		if (body == null || body.world != this) return body;

		if (body.backendHandle != null)
		{
			body.keepState();
			backend.destroyBody(body);
		}

		var index = bodies.indexOf(body);
		if (index != -1) bodies.splice(index, 1);
		body.detachFromWorld();
		contacts.tell();

		if (destroyBody) body.destroy();
		return body;
	}

	public function clearBodies(destroyBodies:Bool = false):Void
	{
		var copy = bodies.copy();
		for (body in copy)
		{
			removeBody(body, destroyBodies);
		}
	}

	/**
	 * Advances the simulation and then tells the listeners which contacts began and ended.
	 *
	 * The simulation is done by then, so a listener may add, move and destroy bodies, or the world itself. A contact
	 * whose shapes an earlier listener took out isn't told.
	 *
	 * @param delta Elapsed time in seconds.
	 */
	public function step(delta:Float):Void
	{
		if (destroyed || delta <= 0.0) return;
		syncGravity();
		backend.step(delta);
		contacts.tell();
	}

	public inline function update(delta:Float):Void
	{
		step(delta);
	}

	public function isSupported(feature:PhysicsFeature2D):Bool
	{
		return capabilities.supports(feature);
	}

	public function pickBodyAt(x:Float, y:Float):Body2D
	{
		return backend.pickBodyAt(x, y);
	}

	public function pickShapeAt(x:Float, y:Float):Shape2D
	{
		return backend.pickShapeAt(x, y);
	}

	public function queryAABB(x:Float, y:Float, width:Float, height:Float, ?out:Array<Shape2D>):Array<Shape2D>
	{
		return backend.queryAABB(x, y, width, height, out);
	}

	public function raycastClosest(x1:Float, y1:Float, x2:Float, y2:Float, ?out:RaycastHit2D):RaycastHit2D
	{
		return backend.raycastClosest(x1, y1, x2, y2, out);
	}

	public inline function onBeginContact(listener:Contact2D->Void):World2D
	{
		events.on(BEGIN_CONTACT, listener);
		return this;
	}

	public inline function onEndContact(listener:Contact2D->Void):World2D
	{
		events.on(END_CONTACT, listener);
		return this;
	}

	@:dox(hide)
	public inline function emitBeginContact(contact:Contact2D):Void
	{
		events.emit(BEGIN_CONTACT, contact);
	}

	@:dox(hide)
	public inline function emitEndContact(contact:Contact2D):Void
	{
		events.emit(END_CONTACT, contact);
	}

	private function syncGravity():Void
	{
		if (appliedGravity.x == gravity.x && appliedGravity.y == gravity.y) return;
		appliedGravity.copyFrom(gravity);
		backend.setGravity(gravity.x, gravity.y);
	}
}
