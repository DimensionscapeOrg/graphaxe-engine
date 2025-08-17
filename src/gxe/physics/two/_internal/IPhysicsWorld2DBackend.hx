package gxe.physics.two._internal;

import gxe.physics.two.Body2D;
import gxe.physics.two.BodyType2D;
import gxe.physics.two.PhysicsBackendKind2D;
import gxe.physics.two.PhysicsCapabilities2D;
import gxe.physics.two.RaycastHit2D;
import gxe.physics.two.Shape2D;

interface IPhysicsWorld2DBackend
{
	public var kind(default, null):PhysicsBackendKind2D;
	public var capabilities(default, null):PhysicsCapabilities2D;

	public function destroy():Void;
	public function step(delta:Float):Void;
	public function setGravity(x:Float, y:Float):Void;

	public function createBody(body:Body2D):Void;
	public function destroyBody(body:Body2D):Void;
	public function createShape(body:Body2D, shape:Shape2D):Void;
	public function recreateShape(shape:Shape2D):Void;
	public function destroyShape(shape:Shape2D):Void;

	public function getBodyType(body:Body2D):BodyType2D;
	public function setBodyType(body:Body2D, value:BodyType2D):Void;
	public function getBodyX(body:Body2D):Float;
	public function getBodyY(body:Body2D):Float;
	public function getBodyAngle(body:Body2D):Float;
	public function setBodyTransform(body:Body2D, x:Float, y:Float, angle:Float):Void;
	public function getBodyVelocityX(body:Body2D):Float;
	public function getBodyVelocityY(body:Body2D):Float;
	public function setBodyLinearVelocity(body:Body2D, x:Float, y:Float):Void;
	public function getBodyAngularVelocity(body:Body2D):Float;
	public function setBodyAngularVelocity(body:Body2D, value:Float):Void;
	public function getBodyGravityScale(body:Body2D):Float;
	public function setBodyGravityScale(body:Body2D, value:Float):Void;
	public function getBodyLinearDamping(body:Body2D):Float;
	public function setBodyLinearDamping(body:Body2D, value:Float):Void;
	public function getBodyAngularDamping(body:Body2D):Float;
	public function setBodyAngularDamping(body:Body2D, value:Float):Void;
	public function getBodyBullet(body:Body2D):Bool;
	public function setBodyBullet(body:Body2D, value:Bool):Void;
	public function getBodyFixedRotation(body:Body2D):Bool;
	public function setBodyFixedRotation(body:Body2D, value:Bool):Void;
	public function getBodySleepingAllowed(body:Body2D):Bool;
	public function setBodySleepingAllowed(body:Body2D, value:Bool):Void;
	public function getBodyAwake(body:Body2D):Bool;
	public function setBodyAwake(body:Body2D, value:Bool):Void;
	public function getBodyEnabled(body:Body2D):Bool;
	public function setBodyEnabled(body:Body2D, value:Bool):Void;
	public function getBodyMass(body:Body2D):Float;

	public function setShapeMaterial(shape:Shape2D):Void;
	public function setShapeSensor(shape:Shape2D, sensor:Bool):Void;
	public function setShapeFilter(shape:Shape2D, categoryBits:Int, maskBits:Int, groupIndex:Int):Void;

	public function applyForce(body:Body2D, forceX:Float, forceY:Float, pointX:Float, pointY:Float, wake:Bool):Void;
	public function applyForceToCenter(body:Body2D, forceX:Float, forceY:Float, wake:Bool):Void;
	public function applyImpulse(body:Body2D, impulseX:Float, impulseY:Float, pointX:Float, pointY:Float, wake:Bool):Void;
	public function applyImpulseToCenter(body:Body2D, impulseX:Float, impulseY:Float, wake:Bool):Void;
	public function applyTorque(body:Body2D, value:Float, wake:Bool):Void;

	public function pickBodyAt(x:Float, y:Float):Body2D;
	public function pickShapeAt(x:Float, y:Float):Shape2D;
	public function queryAABB(x:Float, y:Float, width:Float, height:Float, ?out:Array<Shape2D>):Array<Shape2D>;
	public function raycastClosest(x1:Float, y1:Float, x2:Float, y2:Float, ?out:RaycastHit2D):RaycastHit2D;
}
