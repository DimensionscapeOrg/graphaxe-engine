package gxe.assets;

/** Optional, on-demand accounting of renderer-owned resources. Never called by maintenance.
 * Report current allocations, not reservations, uploads or estimated driver overhead.
 */
interface IAssetMemorySource {
	function collectMemory(runtime:gx.runtime.GraphaxeRuntime,collector:AssetMemoryCollector):Void;
}
