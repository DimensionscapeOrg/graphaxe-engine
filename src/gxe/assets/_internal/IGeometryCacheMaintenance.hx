package gxe.assets._internal;

/** Optional engine maintenance participation; does not own the renderer. */
@:dox(hide)
interface IGeometryCacheMaintenance {
	function hasGeometryCache(runtime:gx.runtime.GraphaxeRuntime):Bool;
	function maintainGeometryCache(runtime:gx.runtime.GraphaxeRuntime,now:Float,deadline:Float):Void;
}
