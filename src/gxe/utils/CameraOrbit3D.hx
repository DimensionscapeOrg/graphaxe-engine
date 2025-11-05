package gxe.utils;

import gxe.camera.Camera3D;
import gx.math.Vector3D;

/**
 * Lightweight orbit helper for `Camera3D`.
 *
 * This keeps orbit behavior separate from camera state so the base camera
 * remains a simple value object.
 */
class CameraOrbit3D
{
	/** Camera this orbit helper drives. */
	public var camera:Null<Camera3D>;
	/** Orbit focus point in world space. */
	public var target(default, null):Vector3D;
	/** Orbit distance from the target. */
	public var distance(default, set):Float = 1000.0;
	/** Horizontal orbit angle in radians. */
	public var azimuth:Float = 0.0;
	/** Vertical orbit angle in radians. */
	public var elevation(default, set):Float = 0.0;
	/** Extra roll applied after looking at the target. */
	public var roll:Float = 0.0;
	/** Whether `apply()` should also orient the camera toward the target. */
	public var lookAtTarget:Bool = true;
	/** Optional minimum orbit distance. */
	public var minDistance:Float = 0.0;
	/** Optional maximum orbit distance. */
	public var maxDistance:Null<Float>;
	/** Minimum allowed elevation in radians. */
	public var minElevation:Float = -Math.PI * 0.499;
	/** Maximum allowed elevation in radians. */
	public var maxElevation:Float = Math.PI * 0.499;

	/**
	 * Creates a 3D camera-orbit helper.
	 *
	 * @param camera Optional camera to drive immediately.
	 */
	public function new(?camera:Camera3D)
	{
		this.camera = camera;
		target = new Vector3D();
	}

	/**
	 * Clears the controlled camera reference.
	 */
	public function dispose():Void
	{
		camera = null;
	}

	/**
	 * Assigns the camera controlled by this helper.
	 *
	 * @param camera Camera to orbit.
	 * @return This helper for chaining.
	 */
	public function setCamera(camera:Camera3D):CameraOrbit3D
	{
		this.camera = camera;
		return this;
	}

	/**
	 * Sets the world-space orbit target.
	 *
	 * @param x Target X.
	 * @param y Target Y.
	 * @param z Target Z.
	 * @return This helper for chaining.
	 */
	public function setTarget(x:Float, y:Float, z:Float):CameraOrbit3D
	{
		target.setTo(x, y, z);
		return this;
	}

	/**
	 * Sets the orbit angles and roll.
	 *
	 * @param azimuth Horizontal orbit angle in radians.
	 * @param elevation Vertical orbit angle in radians.
	 * @param roll Extra roll in radians.
	 * @return This helper for chaining.
	 */
	public function setAngles(azimuth:Float, elevation:Float, roll:Float = 0.0):CameraOrbit3D
	{
		this.azimuth = azimuth;
		this.elevation = elevation;
		this.roll = roll;
		clamp();
		return this;
	}

	/**
	 * Adjusts the orbit angles by deltas.
	 *
	 * @param deltaAzimuth Horizontal angle delta in radians.
	 * @param deltaElevation Vertical angle delta in radians.
	 * @return This helper for chaining.
	 */
	public function orbit(deltaAzimuth:Float, deltaElevation:Float = 0.0):CameraOrbit3D
	{
		azimuth += deltaAzimuth;
		elevation += deltaElevation;
		clamp();
		return this;
	}

	/**
	 * Adjusts orbit distance by a delta.
	 *
	 * @param delta Distance delta.
	 * @return This helper for chaining.
	 */
	public function dolly(delta:Float):CameraOrbit3D
	{
		distance += delta;
		clamp();
		return this;
	}

	/**
	 * Applies the current orbit state to the assigned camera.
	 */
	public function apply():CameraOrbit3D
	{
		if (camera == null) return this;
		clamp();

		var cosElevation = Math.cos(elevation);
		var forwardX = Math.sin(azimuth) * cosElevation;
		var forwardY = -Math.sin(elevation);
		var forwardZ = Math.cos(azimuth) * cosElevation;

		camera.x = target.x - forwardX * distance;
		camera.y = target.y - forwardY * distance;
		camera.z = target.z - forwardZ * distance;

		if (lookAtTarget)
		{
			Camera3DUtil.lookAtPoint(camera, camera.position, target);
			camera.rotationZ = roll;
		}

		return this;
	}

	private function clamp():Void
	{
		if (distance < minDistance) distance = minDistance;
		if (maxDistance != null && distance > maxDistance) distance = maxDistance;
		elevation = MathUtil.clamp(elevation, minElevation, maxElevation);
	}

	private function set_distance(value:Float):Float
	{
		distance = value < 0.0 ? -value : value;
		if (distance < minDistance) distance = minDistance;
		if (maxDistance != null && distance > maxDistance) distance = maxDistance;
		return distance;
	}

	private function set_elevation(value:Float):Float
	{
		elevation = MathUtil.clamp(value, minElevation, maxElevation);
		return elevation;
	}
}
