package gxe.rendering;

/** Optional lifecycle for renderers whose ownership is transferred to a View3D. */
interface IView3DRendererLifecycle {
	function dispose():Void;
}
