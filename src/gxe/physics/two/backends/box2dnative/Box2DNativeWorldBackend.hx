package gxe.physics.two.backends.box2dnative;

import gx.math.Point;
import gxe.physics.two.Body2D;
import gxe.physics.two.BodyType2D;
import gxe.physics.two.Contact2D;
import gxe.physics.two.PhysicsBackendKind2D;
import gxe.physics.two.PhysicsCapabilities2D;
import gxe.physics.two.RaycastHit2D;
import gxe.physics.two.Shape2D;
import gxe.physics.two.ShapeType2D;
import gxe.physics.two.World2D;
import gxe.physics.two.WorldOptions2D;
import gxe.physics.two._internal.IPhysicsWorld2DBackend;
import gxe.physics.two._internal.TouchingShapes2D;
import gxe.physics.two.backends.box2dnative._internal.NativeBox2DBridge;

class Box2DNativeWorldBackend implements IPhysicsWorld2DBackend
{
	public var kind(default, null):PhysicsBackendKind2D;
	public var capabilities(default, null):PhysicsCapabilities2D;
	public var world(default, null):World2D;

	private var handle:Int = 0;
	private var touching:TouchingShapes2D;

	public function new(world:World2D, options:WorldOptions2D)
	{
		this.world = world;
		kind = PhysicsBackendKind2D.BOX2DNATIVE;
		capabilities = Box2DNativeBackend.instance.capabilities.clone();
		touching = new TouchingShapes2D(world.contacts);

		#if (cpp && gxe_box2d_native)
		handle = NativeBox2DBridge.worldCreate(options.gravity.x, options.gravity.y, options.allowSleep, options.continuousCollision, options.nativeSubSteps);
		if (handle <= 0) throw "gxe.physics.two: failed to create native Box2D world.";
		#else
		throw "gxe.physics.two: native Box2D backend is unavailable on this target.";
		#end
	}

	public function destroy():Void
	{
		#if (cpp && gxe_box2d_native)
		if (handle > 0)
		{
			NativeBox2DBridge.worldDestroy(handle);
			handle = 0;
		}
		#end
	}

	public function step(delta:Float):Void
	{
		#if (cpp && gxe_box2d_native)
		if (handle <= 0 || delta <= 0.0) return;
		NativeBox2DBridge.worldStep(handle, delta);
		queueContacts();
		#end
	}

	public function setGravity(x:Float, y:Float):Void
	{
		#if (cpp && gxe_box2d_native)
		if (handle > 0) NativeBox2DBridge.worldSetGravity(handle, x, y);
		#end
	}

	public function createBody(body:Body2D):Void
	{
		#if (cpp && gxe_box2d_native)
		body.backendHandle = NativeBox2DBridge.bodyCreate(
			handle,
			body.type,
			body.x,
			body.y,
			body.angle,
			body.velocityX,
			body.velocityY,
			body.angularVelocity,
			body.gravityScale,
			body.linearDamping,
			body.angularDamping,
			body.bullet,
			body.fixedRotation,
			body.sleepingAllowed,
			body.awake,
			body.enabled
		);
		#end
	}

	public function destroyBody(body:Body2D):Void
	{
		#if (cpp && gxe_box2d_native)
		if (body.backendHandle != null)
		{
			for (shape in body.shapes)
			{
				if (shape != null) touching.endAll(shape);
			}
			NativeBox2DBridge.bodyDestroy(handle, cast body.backendHandle);
			body.backendHandle = null;
		}
		#end
	}

	public function createShape(body:Body2D, shape:Shape2D):Void
	{
		#if (cpp && gxe_box2d_native)
		var bodyHandle:Int = cast body.backendHandle;
		shape.backendHandle = switch (shape.type)
		{
			case ShapeType2D.CIRCLE:
				NativeBox2DBridge.shapeCreateCircle(
					handle,
					bodyHandle,
					shape.radius,
					shape.offsetX,
					shape.offsetY,
					shape.material.density,
					shape.material.friction,
					shape.material.restitution,
					shape.sensor,
					shape.categoryBits,
					shape.maskBits,
					shape.groupIndex
				);
			case ShapeType2D.BOX:
				NativeBox2DBridge.shapeCreateBox(
					handle,
					bodyHandle,
					shape.width,
					shape.height,
					shape.offsetX,
					shape.offsetY,
					shape.rotation,
					shape.material.density,
					shape.material.friction,
					shape.material.restitution,
					shape.sensor,
					shape.categoryBits,
					shape.maskBits,
					shape.groupIndex
				);
			case ShapeType2D.NONE:
				throw "gxe.physics.two: cannot create a shape without configured geometry.";
		}
		#end
	}

	public function recreateShape(shape:Shape2D):Void
	{
		#if (cpp && gxe_box2d_native)
		if (shape.backendHandle != null) destroyShape(shape);
		if (shape.body != null) createShape(shape.body, shape);
		#end
	}

	public function destroyShape(shape:Shape2D):Void
	{
		#if (cpp && gxe_box2d_native)
		if (shape.backendHandle != null)
		{
			touching.endAll(shape);
			NativeBox2DBridge.shapeDestroy(handle, cast shape.backendHandle);
			shape.backendHandle = null;
		}
		#end
	}

	public function getBodyType(body:Body2D):BodyType2D
	{
		#if (cpp && gxe_box2d_native)
		return cast NativeBox2DBridge.bodyGetType(handle, cast body.backendHandle);
		#else
		return BodyType2D.DYNAMIC;
		#end
	}

	public function setBodyType(body:Body2D, value:BodyType2D):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodySetType(handle, cast body.backendHandle, value);
		#end
	}

	public function getBodyX(body:Body2D):Float
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyGetX(handle, cast body.backendHandle);
		#else
		return 0.0;
		#end
	}

	public function getBodyY(body:Body2D):Float
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyGetY(handle, cast body.backendHandle);
		#else
		return 0.0;
		#end
	}

	public function getBodyAngle(body:Body2D):Float
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyGetAngle(handle, cast body.backendHandle);
		#else
		return 0.0;
		#end
	}

	public function setBodyTransform(body:Body2D, x:Float, y:Float, angle:Float):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodySetTransform(handle, cast body.backendHandle, x, y, angle);
		#end
	}

	public function getBodyVelocityX(body:Body2D):Float
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyGetVelocityX(handle, cast body.backendHandle);
		#else
		return 0.0;
		#end
	}

	public function getBodyVelocityY(body:Body2D):Float
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyGetVelocityY(handle, cast body.backendHandle);
		#else
		return 0.0;
		#end
	}

	public function setBodyLinearVelocity(body:Body2D, x:Float, y:Float):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodySetLinearVelocity(handle, cast body.backendHandle, x, y);
		#end
	}

	public function getBodyAngularVelocity(body:Body2D):Float
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyGetAngularVelocity(handle, cast body.backendHandle);
		#else
		return 0.0;
		#end
	}

	public function setBodyAngularVelocity(body:Body2D, value:Float):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodySetAngularVelocity(handle, cast body.backendHandle, value);
		#end
	}

	public function getBodyGravityScale(body:Body2D):Float
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyGetGravityScale(handle, cast body.backendHandle);
		#else
		return 1.0;
		#end
	}

	public function setBodyGravityScale(body:Body2D, value:Float):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodySetGravityScale(handle, cast body.backendHandle, value);
		#end
	}

	public function getBodyLinearDamping(body:Body2D):Float
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyGetLinearDamping(handle, cast body.backendHandle);
		#else
		return 0.0;
		#end
	}

	public function setBodyLinearDamping(body:Body2D, value:Float):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodySetLinearDamping(handle, cast body.backendHandle, value);
		#end
	}

	public function getBodyAngularDamping(body:Body2D):Float
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyGetAngularDamping(handle, cast body.backendHandle);
		#else
		return 0.0;
		#end
	}

	public function setBodyAngularDamping(body:Body2D, value:Float):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodySetAngularDamping(handle, cast body.backendHandle, value);
		#end
	}

	public function getBodyBullet(body:Body2D):Bool
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyIsBullet(handle, cast body.backendHandle);
		#else
		return false;
		#end
	}

	public function setBodyBullet(body:Body2D, value:Bool):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodySetBullet(handle, cast body.backendHandle, value);
		#end
	}

	public function getBodyFixedRotation(body:Body2D):Bool
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyIsFixedRotation(handle, cast body.backendHandle);
		#else
		return false;
		#end
	}

	public function setBodyFixedRotation(body:Body2D, value:Bool):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodySetFixedRotation(handle, cast body.backendHandle, value);
		#end
	}

	public function getBodySleepingAllowed(body:Body2D):Bool
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyIsSleepEnabled(handle, cast body.backendHandle);
		#else
		return true;
		#end
	}

	public function setBodySleepingAllowed(body:Body2D, value:Bool):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodySetSleepEnabled(handle, cast body.backendHandle, value);
		#end
	}

	public function getBodyAwake(body:Body2D):Bool
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyIsAwake(handle, cast body.backendHandle);
		#else
		return true;
		#end
	}

	public function setBodyAwake(body:Body2D, value:Bool):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodySetAwake(handle, cast body.backendHandle, value);
		#end
	}

	public function getBodyEnabled(body:Body2D):Bool
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyIsEnabled(handle, cast body.backendHandle);
		#else
		return true;
		#end
	}

	public function setBodyEnabled(body:Body2D, value:Bool):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodySetEnabled(handle, cast body.backendHandle, value);
		#end
	}

	public function getBodyMass(body:Body2D):Float
	{
		#if (cpp && gxe_box2d_native)
		return NativeBox2DBridge.bodyGetMass(handle, cast body.backendHandle);
		#else
		return 0.0;
		#end
	}

	public function setShapeMaterial(shape:Shape2D):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.shapeSetMaterial(handle, cast shape.backendHandle, shape.material.density, shape.material.friction, shape.material.restitution);
		#end
	}

	public function setShapeSensor(shape:Shape2D, sensor:Bool):Void
	{
		#if (cpp && gxe_box2d_native)
		recreateShape(shape);
		#end
	}

	public function setShapeFilter(shape:Shape2D, categoryBits:Int, maskBits:Int, groupIndex:Int):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.shapeSetFilter(handle, cast shape.backendHandle, categoryBits, maskBits, groupIndex);
		#end
	}

	public function applyForce(body:Body2D, forceX:Float, forceY:Float, pointX:Float, pointY:Float, wake:Bool):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodyApplyForce(handle, cast body.backendHandle, forceX, forceY, pointX, pointY, wake);
		#end
	}

	public function applyForceToCenter(body:Body2D, forceX:Float, forceY:Float, wake:Bool):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodyApplyForceToCenter(handle, cast body.backendHandle, forceX, forceY, wake);
		#end
	}

	public function applyImpulse(body:Body2D, impulseX:Float, impulseY:Float, pointX:Float, pointY:Float, wake:Bool):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodyApplyImpulse(handle, cast body.backendHandle, impulseX, impulseY, pointX, pointY, wake);
		#end
	}

	public function applyImpulseToCenter(body:Body2D, impulseX:Float, impulseY:Float, wake:Bool):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodyApplyImpulseToCenter(handle, cast body.backendHandle, impulseX, impulseY, wake);
		#end
	}

	public function applyTorque(body:Body2D, value:Float, wake:Bool):Void
	{
		#if (cpp && gxe_box2d_native)
		NativeBox2DBridge.bodyApplyTorque(handle, cast body.backendHandle, value, wake);
		#end
	}

	public function pickBodyAt(x:Float, y:Float):Body2D
	{
		var shape = pickShapeAt(x, y);
		return shape != null ? shape.body : null;
	}

	public function pickShapeAt(x:Float, y:Float):Shape2D
	{
		#if (cpp && gxe_box2d_native)
		var handle = NativeBox2DBridge.worldPickShapeAt(this.handle, x, y);
		return handle != 0 ? resolveShape(handle) : null;
		#else
		return null;
		#end
	}

	public function queryAABB(x:Float, y:Float, width:Float, height:Float, ?out:Array<Shape2D>):Array<Shape2D>
	{
		if (out == null) out = [];
		else out.resize(0);

		#if (cpp && gxe_box2d_native)
		var count = NativeBox2DBridge.worldQueryAABB(this.handle, x, y, width, height);
		for (index in 0...count)
		{
			var shape = resolveShape(NativeBox2DBridge.worldGetQueryShapeHandle(this.handle, index));
			if (shape != null) out.push(shape);
		}
		#end
		return out;
	}

	public function raycastClosest(x1:Float, y1:Float, x2:Float, y2:Float, ?out:RaycastHit2D):RaycastHit2D
	{
		if (out == null) out = new RaycastHit2D();
		out.clear();

		#if (cpp && gxe_box2d_native)
		if (!NativeBox2DBridge.worldRaycastClosest(handle, x1, y1, x2, y2)) return null;
		var shape = resolveShape(NativeBox2DBridge.worldGetRaycastShapeHandle(handle));
		if (shape == null) return null;
		return out.set(
			shape.body,
			shape,
			NativeBox2DBridge.worldGetRaycastPointX(handle),
			NativeBox2DBridge.worldGetRaycastPointY(handle),
			NativeBox2DBridge.worldGetRaycastNormalX(handle),
			NativeBox2DBridge.worldGetRaycastNormalY(handle),
			NativeBox2DBridge.worldGetRaycastFraction(handle),
			NativeBox2DBridge.worldGetRaycastDistance(handle)
		);
		#else
		return null;
		#end
	}

	#if (cpp && gxe_box2d_native)
	private function queueContacts():Void
	{
		touching.beginStep();
		var beginCount = NativeBox2DBridge.worldGetBeginContactCount(handle);
		for (index in 0...beginCount)
		{
			var shapeA = resolveShape(NativeBox2DBridge.worldGetBeginContactShapeA(handle, index));
			var shapeB = resolveShape(NativeBox2DBridge.worldGetBeginContactShapeB(handle, index));
			if (shapeA == null || shapeB == null) continue;
			touching.begin(new Contact2D().set(
				world,
				shapeA.body,
				shapeB.body,
				shapeA,
				shapeB,
				NativeBox2DBridge.worldGetBeginContactPointX(handle, index),
				NativeBox2DBridge.worldGetBeginContactPointY(handle, index),
				NativeBox2DBridge.worldGetBeginContactNormalX(handle, index),
				NativeBox2DBridge.worldGetBeginContactNormalY(handle, index),
				NativeBox2DBridge.worldGetBeginContactPointCount(handle, index)
			));
		}

		var endCount = NativeBox2DBridge.worldGetEndContactCount(handle);
		for (index in 0...endCount)
		{
			var shapeA = resolveShape(NativeBox2DBridge.worldGetEndContactShapeA(handle, index));
			var shapeB = resolveShape(NativeBox2DBridge.worldGetEndContactShapeB(handle, index));
			if (shapeA == null || shapeB == null) continue;
			touching.end(shapeA, shapeB);
		}
	}
	#end

	private function resolveShape(handle:Int):Shape2D
	{
		if (handle == 0) return null;
		for (body in world.bodies)
		{
			if (body == null) continue;
			for (shape in body.shapes)
			{
				if (shape != null && shape.backendHandle == handle) return shape;
			}
		}
		return null;
	}
}
