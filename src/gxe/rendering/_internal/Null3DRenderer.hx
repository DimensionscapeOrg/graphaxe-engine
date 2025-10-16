package gxe.rendering._internal;

import gxe.display3d.View3D;
import gx.gpu.GPUContext;
import gxe.rendering.IView3DRenderer;

/**
 * Default no-op renderer used until a real 3D renderer is attached.
 */
class Null3DRenderer implements IView3DRenderer
{
	/**
	 * Creates a no-op renderer.
	 */
	public function new() {}

	/**
	 * Performs no rendering.
	 *
	 * @param view View that would have been rendered.
	 * @param context GPU context that would have been used.
	 */
	public function render(view:View3D, context:GPUContext):Void {}
}
