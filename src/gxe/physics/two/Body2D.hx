package gxe.physics.two;

import gx.math.Point;

/**
 * Shared 2D rigid body wrapper.
 *
 * Its position is in meters, its angle in radians and its velocities are a second's: see `World2D` for how that goes
 * with pixels, and for the top speed.
 */
class Body2D
{
	public var destroyed(default, null):Bool = false;
	public var world(default, null):World2D = null;
	public var shapes(default, null):Array<Shape2D>;

	public var type(get, set):BodyType2D;
	public var x(get, set):Float;
	public var y(get, set):Float;
	public var angle(get, set):Float;
	public var velocityX(get, set):Float;
	public var velocityY(get, set):Float;
	public var angularVelocity(get, set):Float;
	public var gravityScale(get, set):Float;
	public var linearDamping(get, set):Float;
	public var angularDamping(get, set):Float;
	public var bullet(get, set):Bool;
	public var fixedRotation(get, set):Bool;
	public var sleepingAllowed(get, set):Bool;
	public var awake(get, set):Bool;
	public var enabled(get, set):Bool;
	public var mass(get, never):Float;

	@:dox(hide) public var backendHandle:Dynamic = null;

	private var _type:BodyType2D;
	private var _x:Float = 0.0;
	private var _y:Float = 0.0;
	private var _angle:Float = 0.0;
	private var _velocityX:Float = 0.0;
	private var _velocityY:Float = 0.0;
	private var _angularVelocity:Float = 0.0;
	private var _gravityScale:Float = 1.0;
	private var _linearDamping:Float = 0.0;
	private var _angularDamping:Float = 0.0;
	private var _bullet:Bool = false;
	private var _fixedRotation:Bool = false;
	private var _sleepingAllowed:Bool = true;
	private var _awake:Bool = true;
	private var _enabled:Bool = true;

	public function new(type:BodyType2D = BodyType2D.DYNAMIC)
	{
		_type = type;
		shapes = [];
	}

	public function setPosition(x:Float, y:Float):Body2D
	{
		_x = x;
		_y = y;
		if (world != null && backendHandle != null) world.backend.setBodyTransform(this, _x, _y, angle);
		return this;
	}

	public function getPosition(?out:Point):Point
	{
		if (out == null) out = new Point();
		return out.setTo(x, y);
	}

	/** Sets the speed of the body, which wakes it unless it is none. **/
	public function setLinearVelocity(x:Float, y:Float):Body2D
	{
		_velocityX = x;
		_velocityY = y;
		if (world != null && backendHandle != null) world.backend.setBodyLinearVelocity(this, _velocityX, _velocityY);
		return this;
	}

	public function getLinearVelocity(?out:Point):Point
	{
		if (out == null) out = new Point();
		return out.setTo(velocityX, velocityY);
	}

	public function addShape(shape:Shape2D):Shape2D
	{
		if (shape == null || destroyed || shape.destroyed) return null;
		if (shape.type == ShapeType2D.NONE) throw "gxe.physics.two: shape geometry must be configured before attachment.";
		if (shape.body == this) return shape;
		if (shape.body != null) shape.body.removeShape(shape);
		shapes.push(shape);
		shape.attachToBody(this);
		if (world != null) world.backend.createShape(this, shape);
		return shape;
	}

	public function addCircle(radius:Float, offsetX:Float = 0.0, offsetY:Float = 0.0, ?material:Material2D):Shape2D
	{
		return addShape(Shape2D.circle(radius, offsetX, offsetY, material));
	}

	public function addBox(width:Float, height:Float, offsetX:Float = 0.0, offsetY:Float = 0.0, rotation:Float = 0.0, ?material:Material2D):Shape2D
	{
		return addShape(Shape2D.box(width, height, offsetX, offsetY, rotation, material));
	}

	public function removeShape(shape:Shape2D, destroyShape:Bool = false):Shape2D
	{
		if (shape == null) return null;
		var index = shapes.indexOf(shape);
		if (index != -1)
		{
			if (world != null && shape.backendHandle != null) world.backend.destroyShape(shape);
			shapes.splice(index, 1);
			shape.detachFromBody();
			if (world != null) world.contacts.tell();
		}
		if (destroyShape && !shape.destroyed) shape.destroy();
		return shape;
	}

	public function clearShapes(destroyShapes:Bool = false):Void
	{
		var copy = shapes.copy();
		for (shape in copy)
		{
			removeShape(shape, destroyShapes);
		}
	}

	/**
	 * Pushes the body for the length of the next step.
	 *
	 * @param pointX Where in the world it is pushed, by default at its position.
	 * @param wake Whether a body that sleeps wakes up. If not, it isn't pushed.
	 */
	public function applyForce(forceX:Float, forceY:Float, ?pointX:Float, ?pointY:Float, wake:Bool = true):Body2D
	{
		if (world != null && backendHandle != null) world.backend.applyForce(this, forceX, forceY, pointX != null ? pointX : x, pointY != null ? pointY : y, wake);
		return this;
	}

	/** Pushes the body at its centre of mass, which doesn't turn it. See `applyForce()`. **/
	public function applyForceToCenter(forceX:Float, forceY:Float, wake:Bool = true):Body2D
	{
		if (world != null && backendHandle != null) world.backend.applyForceToCenter(this, forceX, forceY, wake);
		return this;
	}

	/** Changes the speed of the body at once, by the impulse over its mass, and how fast it turns. See `applyForce()`. **/
	public function applyImpulse(impulseX:Float, impulseY:Float, ?pointX:Float, ?pointY:Float, wake:Bool = true):Body2D
	{
		if (world != null && backendHandle != null) world.backend.applyImpulse(this, impulseX, impulseY, pointX != null ? pointX : x, pointY != null ? pointY : y, wake);
		return this;
	}

	/** Changes the speed of the body at once, by the impulse over its mass. See `applyForce()`. **/
	public function applyImpulseToCenter(impulseX:Float, impulseY:Float, wake:Bool = true):Body2D
	{
		if (world != null && backendHandle != null) world.backend.applyImpulseToCenter(this, impulseX, impulseY, wake);
		return this;
	}

	/** Turns the body for the length of the next step. See `applyForce()`. **/
	public function applyTorque(value:Float, wake:Bool = true):Body2D
	{
		if (world != null && backendHandle != null) world.backend.applyTorque(this, value, wake);
		return this;
	}

	public function destroy():Void
	{
		if (destroyed) return;
		destroyed = true;
		if (world != null) world.removeBody(this);
		clearShapes(true);
	}

	private inline function get_type():BodyType2D
	{
		return world != null && backendHandle != null ? world.backend.getBodyType(this) : _type;
	}

	private function set_type(value:BodyType2D):BodyType2D
	{
		_type = value;
		if (world != null && backendHandle != null) world.backend.setBodyType(this, value);
		return _type;
	}

	private inline function get_x():Float
	{
		return world != null && backendHandle != null ? world.backend.getBodyX(this) : _x;
	}

	private function set_x(value:Float):Float
	{
		setPosition(value, y);
		return _x;
	}

	private inline function get_y():Float
	{
		return world != null && backendHandle != null ? world.backend.getBodyY(this) : _y;
	}

	private function set_y(value:Float):Float
	{
		setPosition(x, value);
		return _y;
	}

	private inline function get_angle():Float
	{
		return world != null && backendHandle != null ? world.backend.getBodyAngle(this) : _angle;
	}

	private function set_angle(value:Float):Float
	{
		_angle = value;
		if (world != null && backendHandle != null) world.backend.setBodyTransform(this, x, y, _angle);
		return _angle;
	}

	private inline function get_velocityX():Float
	{
		return world != null && backendHandle != null ? world.backend.getBodyVelocityX(this) : _velocityX;
	}

	private function set_velocityX(value:Float):Float
	{
		setLinearVelocity(value, velocityY);
		return _velocityX;
	}

	private inline function get_velocityY():Float
	{
		return world != null && backendHandle != null ? world.backend.getBodyVelocityY(this) : _velocityY;
	}

	private function set_velocityY(value:Float):Float
	{
		setLinearVelocity(velocityX, value);
		return _velocityY;
	}

	private inline function get_angularVelocity():Float
	{
		return world != null && backendHandle != null ? world.backend.getBodyAngularVelocity(this) : _angularVelocity;
	}

	private function set_angularVelocity(value:Float):Float
	{
		_angularVelocity = value;
		if (world != null && backendHandle != null) world.backend.setBodyAngularVelocity(this, value);
		return _angularVelocity;
	}

	private inline function get_gravityScale():Float
	{
		return world != null && backendHandle != null ? world.backend.getBodyGravityScale(this) : _gravityScale;
	}

	private function set_gravityScale(value:Float):Float
	{
		_gravityScale = value;
		if (world != null && backendHandle != null) world.backend.setBodyGravityScale(this, value);
		return _gravityScale;
	}

	private inline function get_linearDamping():Float
	{
		return world != null && backendHandle != null ? world.backend.getBodyLinearDamping(this) : _linearDamping;
	}

	private function set_linearDamping(value:Float):Float
	{
		_linearDamping = value >= 0.0 ? value : 0.0;
		if (world != null && backendHandle != null) world.backend.setBodyLinearDamping(this, _linearDamping);
		return _linearDamping;
	}

	private inline function get_angularDamping():Float
	{
		return world != null && backendHandle != null ? world.backend.getBodyAngularDamping(this) : _angularDamping;
	}

	private function set_angularDamping(value:Float):Float
	{
		_angularDamping = value >= 0.0 ? value : 0.0;
		if (world != null && backendHandle != null) world.backend.setBodyAngularDamping(this, _angularDamping);
		return _angularDamping;
	}

	private inline function get_bullet():Bool
	{
		return world != null && backendHandle != null ? world.backend.getBodyBullet(this) : _bullet;
	}

	private function set_bullet(value:Bool):Bool
	{
		_bullet = value;
		if (world != null && backendHandle != null) world.backend.setBodyBullet(this, value);
		return _bullet;
	}

	private inline function get_fixedRotation():Bool
	{
		return world != null && backendHandle != null ? world.backend.getBodyFixedRotation(this) : _fixedRotation;
	}

	private function set_fixedRotation(value:Bool):Bool
	{
		_fixedRotation = value;
		if (world != null && backendHandle != null) world.backend.setBodyFixedRotation(this, value);
		return _fixedRotation;
	}

	private inline function get_sleepingAllowed():Bool
	{
		return world != null && backendHandle != null ? world.backend.getBodySleepingAllowed(this) : _sleepingAllowed;
	}

	private function set_sleepingAllowed(value:Bool):Bool
	{
		_sleepingAllowed = value;
		if (world != null && backendHandle != null) world.backend.setBodySleepingAllowed(this, value);
		return _sleepingAllowed;
	}

	private inline function get_awake():Bool
	{
		return world != null && backendHandle != null ? world.backend.getBodyAwake(this) : _awake;
	}

	private function set_awake(value:Bool):Bool
	{
		_awake = value;
		if (world != null && backendHandle != null) world.backend.setBodyAwake(this, value);
		return _awake;
	}

	private inline function get_enabled():Bool
	{
		return world != null && backendHandle != null ? world.backend.getBodyEnabled(this) : _enabled;
	}

	private function set_enabled(value:Bool):Bool
	{
		_enabled = value;
		if (world != null && backendHandle != null)
		{
			world.backend.setBodyEnabled(this, value);
			world.contacts.tell();
		}
		return _enabled;
	}

	private inline function get_mass():Float
	{
		return world != null && backendHandle != null ? world.backend.getBodyMass(this) : 0.0;
	}

	@:dox(hide)
	public inline function getCachedGravityScale():Float
	{
		return _gravityScale;
	}

	/**
	 * Takes over from the simulation where the body is and how it moves, for when its world is about to let go of it.
	 * Not that it sleeps, as what it rests on may not be where it goes next.
	 */
	@:allow(gxe.physics.two.World2D)
	private function keepState():Void
	{
		_x = x;
		_y = y;
		_angle = angle;
		_velocityX = velocityX;
		_velocityY = velocityY;
		_angularVelocity = angularVelocity;
	}

	@:dox(hide)
	public function attachToWorld(world:World2D):Void
	{
		this.world = world;
		for (shape in shapes)
		{
			if (shape != null) shape.followMaterial();
		}
	}

	@:dox(hide)
	public function detachFromWorld():Void
	{
		world = null;
		backendHandle = null;
		for (shape in shapes)
		{
			if (shape != null)
			{
				shape.backendHandle = null;
				shape.followMaterial();
			}
		}
	}
}
