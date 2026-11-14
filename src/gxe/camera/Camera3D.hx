package gxe.camera;

import gx.math.Vector3D;

/**
 * Explicit 3D camera state used by `View3D`.
 */
class Camera3D
{
	/** Vertical field of view in degrees for perspective projection. */
	public var fieldOfView:Float = 60.0;
	/** Far clip plane distance. */
	public var far:Float = 2000.0;
	/** Near clip plane distance. */
	public var near:Float = 0.1;
	/** Camera position in view space. */
	public var position(default, null):Vector3D;
	/** Camera rotation in radians. */
	public var rotation(default, null):Vector3D;
	/** Camera scale or zoom vector. */
	public var scale(default, null):Vector3D;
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

	/**
	 * Creates a lightweight 3D camera value object.
	 */
	public function new()
	{
		position = new Vector3D();
		rotation = new Vector3D();
		scale = new Vector3D(1.0, 1.0, 1.0);
	}

	public function dispose():Void {}

	/**
	 * Copies camera state from another camera.
	 *
	 * @param other Source camera to copy from.
	 * @return This camera for chaining.
	 */
	public function copyFrom(other:Camera3D):Camera3D
	{
		if (other == null) return this;
		fieldOfView = other.fieldOfView;
		far = other.far;
		near = other.near;
		position.copyFrom(other.position);
		rotation.copyFrom(other.rotation);
		scale.copyFrom(other.scale);
		return this;
	}

	/**
	 * Whether `other` holds the same camera state as this one (everything `copyFrom` copies).
	 *
	 * @param other Camera to compare with.
	 * @return True when copying `other` would change nothing.
	 */
	public function equals(other:Camera3D):Bool
	{
		if (other == null) return false;
		return fieldOfView == other.fieldOfView && far == other.far && near == other.near
			&& position.x == other.position.x && position.y == other.position.y && position.z == other.position.z
			&& rotation.x == other.rotation.x && rotation.y == other.rotation.y && rotation.z == other.rotation.z
			&& scale.x == other.scale.x && scale.y == other.scale.y && scale.z == other.scale.z;
	}

	/**
	 * Sets all position axes at once.
	 *
	 * @param x New world-space X position.
	 * @param y New world-space Y position.
	 * @param z New world-space Z position.
	 * @return This camera for chaining.
	 */
	public function setPosition(x:Float, y:Float, z:Float):Camera3D
	{
		position.x = x;
		position.y = y;
		position.z = z;
		return this;
	}

	/**
	 * Sets all rotation axes at once.
	 *
	 * Rotation values are expressed in radians.
	 *
	 * @param x Pitch in radians.
	 * @param y Yaw in radians.
	 * @param z Roll in radians.
	 * @return This camera for chaining.
	 */
	public function setRotation(x:Float, y:Float, z:Float):Camera3D
	{
		rotation.x = x;
		rotation.y = y;
		rotation.z = z;
		return this;
	}

	/**
	 * Sets all scale axes at once.
	 *
	 * @param x New X scale.
	 * @param y New Y scale.
	 * @param z New Z scale.
	 * @return This camera for chaining.
	 */
	public function setScale(x:Float, y:Float, z:Float):Camera3D
	{
		scale.x = x;
		scale.y = y;
		scale.z = z;
		return this;
	}

	private inline function get_x():Float
	{
		return position.x;
	}

	private function set_x(value:Float):Float
	{
		position.x = value;
		return value;
	}

	private inline function get_y():Float
	{
		return position.y;
	}

	private function set_y(value:Float):Float
	{
		position.y = value;
		return value;
	}

	private inline function get_z():Float
	{
		return position.z;
	}

	private function set_z(value:Float):Float
	{
		position.z = value;
		return value;
	}

	private inline function get_rotationX():Float
	{
		return rotation.x;
	}

	private function set_rotationX(value:Float):Float
	{
		rotation.x = value;
		return value;
	}

	private inline function get_rotationY():Float
	{
		return rotation.y;
	}

	private function set_rotationY(value:Float):Float
	{
		rotation.y = value;
		return value;
	}

	private inline function get_rotationZ():Float
	{
		return rotation.z;
	}

	private function set_rotationZ(value:Float):Float
	{
		rotation.z = value;
		return value;
	}

	private inline function get_scaleX():Float
	{
		return scale.x;
	}

	private function set_scaleX(value:Float):Float
	{
		scale.x = value;
		return value;
	}

	private inline function get_scaleY():Float
	{
		return scale.y;
	}

	private function set_scaleY(value:Float):Float
	{
		scale.y = value;
		return value;
	}

	private inline function get_scaleZ():Float
	{
		return scale.z;
	}

	private function set_scaleZ(value:Float):Float
	{
		scale.z = value;
		return value;
	}
}
