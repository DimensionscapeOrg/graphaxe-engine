package gxe.utils;

import gxe.camera.Camera3D;
import gx.math.Vector3D;

/**
 * Orientation helpers for `Camera3D`.
 *
 * ## Coordinate convention - IMPORTANT: graphaxe 3D is Y-DOWN
 *
 * The 3D renderer projects with **+Y pointing DOWN the screen** (it negates Y in
 * the projection, matching the 2D engine's screen-space Y-down origin). So in world
 * space **"up" is `-Y`** and **"down" is `+Y`**. This is the opposite of the Y-up
 * convention most 3D tools/tutorials assume - authoring content Y-up makes the world
 * render **upside down**. To stay upright:
 *
 *   - Author mesh vertices with up = `-Y` (a mountain peak has a *smaller* Y than the
 *     valley floor). See `gxe.display3d.Mesh3D`.
 *   - Place a camera *above* a scene at a **negative** Y; look *down* toward the
 *     ground (`+Y`).
 *   - Feed `lookAtDirection` / `lookAtPoint` coordinates in this Y-down space - they
 *     are correct, but they faithfully aim in whatever convention you give them, so
 *     Y-up inputs produce a mirrored view. `WORLD_UP` below is the up axis to use.
 *   - The blessed `placeOrbit(...)` helper handles all of this for you.
 *
 * Cameras also use a different facing convention than display objects: with zero
 * rotation, a camera looks forward along world `+Z`.
 */
class Camera3DUtil
{
	/** World "up" axis in graphaxe's Y-down 3D space: `(0, -1, 0)`. */
	public static final WORLD_UP:Vector3D = new Vector3D(0.0, -1.0, 0.0);

	/**
	 * Rotates a camera so its local `+Z` forward axis points along the provided world direction.
	 *
	 * @param camera Camera to rotate.
	 * @param direction World-space direction to face.
	 * @return The same camera instance for chaining.
	 */
	public static function lookAtDirection(camera:Camera3D, direction:Vector3D):Camera3D
	{
		if (camera == null || direction == null) return camera;

		var normalized = Vector3DUtil.normalize(direction);
		if (Vector3DUtil.lengthSquared(normalized) <= MathUtil.EPSILON) return camera;

		camera.rotationX = -Math.asin(MathUtil.clamp(normalized.y, -1.0, 1.0));
		camera.rotationY = Math.atan2(normalized.x, normalized.z);
		camera.rotationZ = 0.0;
		return camera;
	}

	/**
	 * Rotates a camera so it looks from `source` toward `target`.
	 *
	 * @param camera Camera to rotate.
	 * @param source World-space source point.
	 * @param target World-space target point.
	 * @return The same camera instance for chaining.
	 */
	public static function lookAtPoint(camera:Camera3D, source:Vector3D, target:Vector3D):Camera3D
	{
		if (camera == null || source == null || target == null) return camera;
		return lookAtDirection(camera, Vector3DUtil.direction(source, target));
	}

	/**
	 * Blessed helper for the common "world camera" case: position the camera `distance`
	 * units from `target`, orbited by `yaw` around the vertical axis, tilted `pitchDown`
	 * radians toward the ground, then aim it at `target`. Handles the engine's Y-down
	 * convention internally, so callers think in intuitive terms:
	 *   - `pitchDown` 0 = level (looking at the horizon); larger = more top-down.
	 *   - `yaw` 0 = facing `+Z`; rotates the orbit around `target`.
	 *
	 * Example (terrain centered at `target`, viewed from above & south):
	 *   `Camera3DUtil.placeOrbit(view.camera, center, 0.0, 0.3, 800.0);`
	 *
	 * @param camera    Camera to place and orient.
	 * @param target    World-space point to look at.
	 * @param yaw       Orbit angle around the vertical axis, radians.
	 * @param pitchDown Downward tilt, radians (0 = level, ~1.4 = nearly top-down).
	 * @param distance  Distance from the camera to `target`.
	 * @return The same camera instance for chaining.
	 */
	public static function placeOrbit(camera:Camera3D, target:Vector3D, yaw:Float, pitchDown:Float, distance:Float):Camera3D
	{
		if (camera == null || target == null) return camera;
		var cp = Math.cos(pitchDown);
		// +Y is DOWN in graphaxe 3D, so a downward gaze has a positive Y component.
		var fx = Math.sin(yaw) * cp;
		var fy = Math.sin(pitchDown);
		var fz = Math.cos(yaw) * cp;
		camera.x = target.x - fx * distance;
		camera.y = target.y - fy * distance;
		camera.z = target.z - fz * distance;
		return lookAtDirection(camera, new Vector3D(fx, fy, fz));
	}

	/**
	 * Returns the camera's forward direction in world space.
	 *
	 * @param camera Camera whose forward direction should be sampled.
	 * @param out Optional vector to reuse.
	 * @return Forward unit vector in world space.
	 */
	public static function getForward(camera:Camera3D, ?out:Vector3D):Vector3D
	{
		if (out == null) out = new Vector3D();
		if (camera == null) return out.setTo(0.0, 0.0, 1.0);

		var pitch = camera.rotationX;
		var yaw = camera.rotationY;
		var cosPitch = Math.cos(pitch);
		return out.setTo(
			Math.sin(yaw) * cosPitch,
			-Math.sin(pitch),
			Math.cos(yaw) * cosPitch
		);
	}
}
