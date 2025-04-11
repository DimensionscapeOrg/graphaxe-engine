package gxe.members;

import gxe.flags.CollisionMask;

/**
 * Collision-facing state such as allowed sides and per-frame touching flags.
 */
class CollisionState extends State
{
	private static inline var NONE_BITS:Int = 0;
	private static inline var ANY_BITS:Int = 15;

	public var allowCollisions(get, set):CollisionMask;
	public var touching(default, null):CollisionMask = cast NONE_BITS;
	public var wasTouching(default, null):CollisionMask = cast NONE_BITS;
	public var solid(get, set):Bool;

	private var _allowCollisions:CollisionMask = cast ANY_BITS;

	public function new()
	{
		super();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		wasTouching = touching;
		touching = cast NONE_BITS;
	}

	public function markTouching(flags:CollisionMask):Void
	{
		touching = cast ((cast touching:Int) | (cast flags:Int));
	}

	@:forward
	public function resetTouching():Void
	{
		touching = cast NONE_BITS;
		wasTouching = cast NONE_BITS;
	}

	public inline function isTouching(direction:CollisionMask):Bool
	{
		return ((cast touching:Int) & (cast direction:Int)) != 0;
	}

	public inline function justTouched(direction:CollisionMask):Bool
	{
		var maskBits:Int = cast direction;
		return (((cast touching:Int) & maskBits) != 0) && (((cast wasTouching:Int) & maskBits) == 0);
	}

	private inline function get_allowCollisions():CollisionMask
	{
		return _allowCollisions;
	}

	private function set_allowCollisions(value:CollisionMask):CollisionMask
	{
		_allowCollisions = value;
		return value;
	}

	private inline function get_solid():Bool
	{
		return (cast _allowCollisions:Int) != NONE_BITS;
	}

	private function set_solid(value:Bool):Bool
	{
		_allowCollisions = cast (value ? ANY_BITS : NONE_BITS);
		return value;
	}
}
