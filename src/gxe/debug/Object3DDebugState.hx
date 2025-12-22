package gxe.debug;

class Object3DDebugState
{
	public var cameraX:Float = -3.0;
	public var cameraY:Float = -2.0;
	public var cameraZ:Float = -8.0;
	public var fieldOfView:Float = 20.0;
	public var rigRotationX:Float = 0.0;
	public var rigRotationY:Float = 0.0;
	public var rigRotationZ:Float = 0.0;
	public var objectX:Float = 0.0;
	public var objectY:Float = 0.0;
	public var objectZ:Float = 0.0;
	public var objectRotationX:Float = 0.0;
	public var objectRotationY:Float = 0.0;
	public var objectRotationZ:Float = 0.0;
	public var objectScaleX:Float = 1.0;
	public var objectScaleY:Float = 1.0;
	public var objectScaleZ:Float = 1.0;

	public function new() {}

	public function clone():Object3DDebugState
	{
		var next = new Object3DDebugState();
		next.copyFrom(this);
		return next;
	}

	public function copyFrom(other:Object3DDebugState):Void
	{
		if (other == null) return;
		cameraX = other.cameraX;
		cameraY = other.cameraY;
		cameraZ = other.cameraZ;
		fieldOfView = other.fieldOfView;
		rigRotationX = other.rigRotationX;
		rigRotationY = other.rigRotationY;
		rigRotationZ = other.rigRotationZ;
		objectX = other.objectX;
		objectY = other.objectY;
		objectZ = other.objectZ;
		objectRotationX = other.objectRotationX;
		objectRotationY = other.objectRotationY;
		objectRotationZ = other.objectRotationZ;
		objectScaleX = other.objectScaleX;
		objectScaleY = other.objectScaleY;
		objectScaleZ = other.objectScaleZ;
	}
}
