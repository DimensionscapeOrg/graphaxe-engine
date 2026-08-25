package gxe.assets._internal;

import haxe.ds.ObjectMap;
import gxe.rendering._internal.GeometryResidency;

/** Runtime-wide retained geometry reservations, separate from texture and temporary storage. */
@:dox(hide)
class GeometryBudget {
	private var options:gxe.assets.AssetResidencyOptions;
	private var stats:gxe.assets.AssetResidencyStats;
	private var caches=new ObjectMap<GeometryResidency,Bool>();
	private var count=0;
	private var requestedBytes:Float=0;
	private var requestedBuffers=0;
	private var requestedAt:Float=0;
	public function new(options:gxe.assets.AssetResidencyOptions,stats:gxe.assets.AssetResidencyStats) {
		this.options=options;this.stats=stats;
	}
	public function register(cache:GeometryResidency):Bool {
		if(caches.exists(cache))return true;
		if(count>=options.maxGeometryCaches){stats.geometryBudgetDeferrals++;return false;}
		caches.set(cache,true);count++;return true;
	}
	public function unregister(cache:GeometryResidency):Void {if(caches.remove(cache))count--;}
	public function canRetain(capacity:Float):Bool {
		if(capacity<=options.maxGeometryBytes && options.maxGeometryBuffers>0)return true;
		stats.geometryBudgetDeferrals++;return false;
	}
	public function allows(bytes:Float,buffers:Int,now:Float):Bool {
		if(stats.geometryRetainedBytes+bytes<=options.maxGeometryBytes
			&& stats.geometryRetainedBuffers+buffers<=options.maxGeometryBuffers)return true;
		stats.geometryBudgetDeferrals++;
		// An impossible request must not flush an otherwise useful cache.
		if(bytes<=options.maxGeometryBytes && buffers<=options.maxGeometryBuffers) {
			requestedBytes=Math.max(requestedBytes,Math.max(0,bytes));
			requestedBuffers=Std.int(Math.max(requestedBuffers,Math.max(0,buffers)));requestedAt=now;
		}
		return false;
	}
	public function change(bytes:Float,buffers:Int):Void {
		stats.geometryRetainedBytes+=bytes;stats.geometryRetainedBuffers+=buffers;
		stats.peakGeometryRetainedBytes=Math.max(stats.peakGeometryRetainedBytes,stats.geometryRetainedBytes);
	}
	/** Reduced hard limits reconcile immediately; admission pressure only retires cold entries.
	 * Requests expire so a disappeared oversized working set cannot leave a permanent reserve.
	 */
	public function needsRetirement(now:Float,lastSeen:Float):Bool {
		if(stats.geometryRetainedBytes>options.maxGeometryBytes || stats.geometryRetainedBuffers>options.maxGeometryBuffers)return true;
		if(now-requestedAt>options.idleSeconds){requestedBytes=0;requestedBuffers=0;}
		if(stats.geometryRetainedBytes+requestedBytes<=options.maxGeometryBytes
			&& stats.geometryRetainedBuffers+requestedBuffers<=options.maxGeometryBuffers) {
			requestedBytes=0;requestedBuffers=0;return false;
		}
		return now-lastSeen>=options.minimumAgeSeconds;
	}
	/** Detaching policy does not dispose renderer-owned buffers or source geometry. */
	public function close():Void {
		var retained=[for(cache in caches.keys())cache];
		for(cache in retained)cache.setBudget(null);
		requestedBytes=0;requestedBuffers=0;
	}
}
