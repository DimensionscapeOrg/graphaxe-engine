package gxe.display3d;

import gx.math.Vector3D;

/**
 * Base class for nodes in the 3D display list.
 */
class DisplayObject3D
{
	/** Opacity multiplier in the range `0..1`. */
	public var alpha(get, set):Float;
	/** Optional object name. */
	public var name:String;
	/** Parent container, or `null` when detached. */
	public var parent(default, null):DisplayObjectContainer3D;
	/** Local position. */
	public var position(default, null):Vector3D;
	/** Local Euler rotation in radians. */
	public var rotation(default, null):Vector3D;
	/** Owning 3D stage, or `null` when detached. */
	public var stage3D(get, never):Stage3D;
	/** Local scale. */
	public var scale(default, null):Vector3D;
	/** Optional caller-owned payload. */
	public var userData:Dynamic;
	/** Whether the object should be considered for rendering. */
	public var visible(get, set):Bool;
	/** Convenience alias for `position.x`. */
	public var x(get, set):Float;
	/** Convenience alias for `position.y`. */
	public var y(get, set):Float;
	/** Convenience alias for `position.z`. */
	public var z(get, set):Float;
	/** Convenience alias for `rotation.x`. */
	public var rotationX(get, set):Float;
	/** Convenience alias for `rotation.y`. */
	public var rotationY(get, set):Float;
	/** Convenience alias for `rotation.z`. */
	public var rotationZ(get, set):Float;
	/** Convenience alias for `scale.x`. */
	public var scaleX(get, set):Float;
	/** Convenience alias for `scale.y`. */
	public var scaleY(get, set):Float;
	/** Convenience alias for `scale.z`. */
	public var scaleZ(get, set):Float;

	private var _alpha:Float = 1.0;
	private var _visible:Bool = true;

	/**
	 * Creates a detached 3D node with identity transform state.
	 */
	public function new()
	{
		position = new Vector3D();
		rotation = new Vector3D();
		scale = new Vector3D(1.0, 1.0, 1.0);
	}

	/**
	 * Disposes node-owned state and removes the object from its parent.
	 */
	public function dispose():Void
	{
		removeFromParent();
	}

	/**
	 * Marks the owning `View3D` dirty when the node changes.
	 *
	 * Call this after mutating nested mutable state such as `position`, `rotation`,
	 * or `scale` without going through a property setter.
	 */
	public function invalidate():Void
	{
		var stageRef = stage3D;
		if (stageRef != null) stageRef.__invalidateFromChild();
	}

	/**
	 * Removes the node from its parent container.
	 */
	public function removeFromParent():Void
	{
		if (parent != null) parent.removeChild(this);
	}

	@:allow(gxe.display3d.DisplayObjectContainer3D)
	private function __setParent(value:DisplayObjectContainer3D):Void
	{
		parent = value;
	}

	private function get_stage3D():Stage3D
	{
		var current:DisplayObject3D = this;
		while (current != null)
		{
			var stageRef:Stage3D = Std.downcast(current, Stage3D);
			if (stageRef != null) return stageRef;
			current = current.parent;
		}

		return null;
	}

	private inline function get_alpha():Float
	{
		return _alpha;
	}

	private function set_alpha(value:Float):Float
	{
		var resolved = value;
		if (resolved < 0.0) resolved = 0.0;
		else if (resolved > 1.0) resolved = 1.0;
		if (_alpha == resolved) return resolved;
		_alpha = resolved;
		invalidate();
		return resolved;
	}

	private inline function get_visible():Bool
	{
		return _visible;
	}

	private function set_visible(value:Bool):Bool
	{
		if (_visible == value) return value;
		_visible = value;
		invalidate();
		return value;
	}

	private inline function get_x():Float
	{
		return position.x;
	}

	private function set_x(value:Float):Float
	{
		if (position.x == value) return value;
		position.x = value;
		invalidate();
		return value;
	}

	private inline function get_y():Float
	{
		return position.y;
	}

	private function set_y(value:Float):Float
	{
		if (position.y == value) return value;
		position.y = value;
		invalidate();
		return value;
	}

	private inline function get_z():Float
	{
		return position.z;
	}

	private function set_z(value:Float):Float
	{
		if (position.z == value) return value;
		position.z = value;
		invalidate();
		return value;
	}

	private inline function get_rotationX():Float
	{
		return rotation.x;
	}

	private function set_rotationX(value:Float):Float
	{
		if (rotation.x == value) return value;
		rotation.x = value;
		invalidate();
		return value;
	}

	private inline function get_rotationY():Float
	{
		return rotation.y;
	}

	private function set_rotationY(value:Float):Float
	{
		if (rotation.y == value) return value;
		rotation.y = value;
		invalidate();
		return value;
	}

	private inline function get_rotationZ():Float
	{
		return rotation.z;
	}

	private function set_rotationZ(value:Float):Float
	{
		if (rotation.z == value) return value;
		rotation.z = value;
		invalidate();
		return value;
	}

	private inline function get_scaleX():Float
	{
		return scale.x;
	}

	private function set_scaleX(value:Float):Float
	{
		if (scale.x == value) return value;
		scale.x = value;
		invalidate();
		return value;
	}

	private inline function get_scaleY():Float
	{
		return scale.y;
	}

	private function set_scaleY(value:Float):Float
	{
		if (scale.y == value) return value;
		scale.y = value;
		invalidate();
		return value;
	}

	private inline function get_scaleZ():Float
	{
		return scale.z;
	}

	private function set_scaleZ(value:Float):Float
	{
		if (scale.z == value) return value;
		scale.z = value;
		invalidate();
		return value;
	}
}
