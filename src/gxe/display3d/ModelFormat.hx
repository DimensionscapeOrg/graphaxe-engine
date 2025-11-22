package gxe.display3d;

/**
 * Known model formats for simple 3D display-list nodes.
 */
enum abstract ModelFormat(String) from String to String
{
	public static inline final GLB:ModelFormat = "glb";
	public static inline final GLTF:ModelFormat = "gltf";
	public static inline final OBJ:ModelFormat = "obj";

	/**
	 * Checks whether a format value is one of the built-in constants.
	 *
	 * @param value Format value to validate.
	 * @return `true` when the value is a supported model format.
	 */
	public static function isValid(value:ModelFormat):Bool
	{
		return value == OBJ || value == GLTF || value == GLB;
	}
}
