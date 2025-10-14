package gxe.rendering;

import gxe.display3d.View3D;
import gx.gpu.GPUContext;

/**
 * Renderer contract used by `View3D`.
 */
interface IView3DRenderer
{
	/**
	 * Draws a `View3D` scene into the active Graphaxe GPU context.
	 *
	 * @param view View being rendered.
	 * @param context Active GPU context associated with the view's render target.
	 */
	function render(view:View3D, context:GPUContext):Void;
}
