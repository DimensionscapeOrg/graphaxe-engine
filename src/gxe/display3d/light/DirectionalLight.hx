package gxe.display3d.light;

/**
 * Simple directional light for the 3D display tree.
 *
 * The light shines along its local negative `Z` axis, so the default unrotated
 * light behaves like a straightforward view-facing key light.
 */
class DirectionalLight extends Light3D
{
	/**
	 * Creates a directional light that shines along local negative `Z`.
	 *
	 * @param color RGB light color.
	 * @param intensity Brightness multiplier.
	 */
	public function new(color:Int = 0xFFFFFF, intensity:Float = 1.0)
	{
		super(color, intensity);
	}
}
