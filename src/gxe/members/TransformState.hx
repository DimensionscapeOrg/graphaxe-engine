package gxe.members;

import gx.math.Vector3D;

/**
 * Basic spatial state for a game object.
 */
class TransformState extends State
{
	public var position(default, null):Vector3D = new Vector3D();
	public var last(default, null):Vector3D = new Vector3D();

	public var x(get, set):Float;
	public var y(get, set):Float;
	public var z(get, set):Float;

	public function new()
	{
		super();
	}

	public function reset(x:Float = 0.0, y:Float = 0.0, z:Float = 0.0):Void
	{
		setPosition(x, y, z);
		last.copyFrom(position);
	}

	public function setPosition(x:Float, y:Float, z:Float = 0.0):TransformState
	{
		position.setTo(x, y, z);
		return this;
	}

	private inline function get_x():Float
	{
		return position.x;
	}

	private inline function set_x(value:Float):Float
	{
		position.x = value;
		return value;
	}

	private inline function get_y():Float
	{
		return position.y;
	}

	private inline function set_y(value:Float):Float
	{
		position.y = value;
		return value;
	}

	private inline function get_z():Float
	{
		return position.z;
	}

	private inline function set_z(value:Float):Float
	{
		position.z = value;
		return value;
	}
}
