package gxe.display3d;

/**
 * Camera-facing behavior for textured 3D image nodes.
 */
enum abstract BillboardMode(String) from String to String
{
	/** Uses the node's normal transform with no camera-facing behavior. */
	public static inline final NONE:BillboardMode = "none";
	/** Fully faces the active camera. */
	public static inline final FULL:BillboardMode = "full";
	/** Faces the active camera only around the world Y axis. */
	public static inline final Y_AXIS:BillboardMode = "yAxis";

	/**
	 * Checks whether a billboard mode value is one of the built-in constants.
	 *
	 * @param value Mode value to validate.
	 * @return `true` when the value is a supported billboard mode.
	 */
	public static inline function isValid(value:BillboardMode):Bool
	{
		return value == NONE || value == FULL || value == Y_AXIS;
	}

	/**
	 * Normalizes a billboard mode value to a supported constant.
	 *
	 * @param value Mode value to normalize.
	 * @return The original value when valid, otherwise `NONE`.
	 */
	public static inline function resolve(value:BillboardMode):BillboardMode
	{
		return isValid(value) ? value : NONE;
	}
}
