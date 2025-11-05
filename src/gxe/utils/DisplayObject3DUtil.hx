package gxe.utils;

import gx.math.Vector3D;
import gxe.display3d.DisplayObject3D;

/**
 * Shared transform/orientation helpers for 3D display objects.
 */
class DisplayObject3DUtil
{
	/**
	 * Rotates an object so its local `-Z` forward axis points along the provided world direction.
	 *
	 * @param displayObject Object to rotate.
	 * @param direction World-space direction to face.
	 * @return The same display object instance for chaining.
	 */
	public static function lookAtDirection(displayObject:DisplayObject3D, direction:Vector3D):DisplayObject3D
	{
		if (displayObject == null || direction == null) return displayObject;

		var normalized = Vector3DUtil.normalize(direction);
		if (Vector3DUtil.lengthSquared(normalized) <= MathUtil.EPSILON) return displayObject;

		displayObject.rotationX = Math.asin(MathUtil.clamp(normalized.y, -1.0, 1.0));
		displayObject.rotationY = Math.atan2(-normalized.x, -normalized.z);
		displayObject.rotationZ = 0.0;
		return displayObject;
	}

	/**
	 * Rotates an object so its local `-Z` forward axis points from `source` toward `target`.
	 *
	 * @param displayObject Object to rotate.
	 * @param source World-space source point.
	 * @param target World-space target point.
	 * @return The same display object instance for chaining.
	 */
	public static function lookAtPoint(displayObject:DisplayObject3D, source:Vector3D, target:Vector3D):DisplayObject3D
	{
		if (displayObject == null || source == null || target == null) return displayObject;
		return lookAtDirection(displayObject, Vector3DUtil.direction(source, target));
	}
}
