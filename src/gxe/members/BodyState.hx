package gxe.members;

import gx.math.Vector3D;

/**
 * Coarse collision/body-style state similar to what many gameplay objects need.
 */
class BodyState extends TransformState
{
	public var size(default, null):Vector3D = new Vector3D();
	public var width(get, set):Float;
	public var height(get, set):Float;
	public var depth(get, set):Float;

	public var angle:Float = 0.0;
	public var moves:Bool = true;
	public var immovable:Bool = false;
	public var mass:Float = 1.0;
	public var elasticity:Float = 0.0;

	public function new()
	{
		super();
	}

	public function setSize(width:Float, height:Float, depth:Float = 0.0):BodyState
	{
		size.setTo(width, height, depth);
		return this;
	}

	private inline function get_width():Float
	{
		return size.x;
	}

	private inline function set_width(value:Float):Float
	{
		size.x = value;
		return value;
	}

	private inline function get_height():Float
	{
		return size.y;
	}

	private inline function set_height(value:Float):Float
	{
		size.y = value;
		return value;
	}

	private inline function get_depth():Float
	{
		return size.z;
	}

	private inline function set_depth(value:Float):Float
	{
		size.z = value;
		return value;
	}
}
