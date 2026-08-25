package gxe.rendering._internal;

import haxe.ds.ObjectMap;
import gxe.rendering.GeometryCacheOptions;
import gxe.rendering.GeometryCacheStats;

/** Source-identity LRU with allocation-free hits. No backend, source ownership or scheduling policy. */
@:dox(hide)
class GeometryResidency {
	private var entries=new ObjectMap<Dynamic,GeometryEntry>();
	private var oldest:GeometryEntry;
	private var newest:GeometryEntry;
	private var serial=0;
	private var remainingScans=0;
	private var now:Float=0;
	private var options:GeometryCacheOptions;
	private var stats:GeometryCacheStats;
	private var release:Dynamic->Void;
	private var clock:Void->Float;
	private var budget:gxe.assets._internal.GeometryBudget;
	public function setBudget(value:gxe.assets._internal.GeometryBudget):Void {
		if(budget==value)return;
		if(budget!=null){budget.change(-stats.bytes,-stats.buffers);budget.unregister(this);}
		budget=value;
		if(budget!=null && stats.buffers>0) {
			if(budget.register(this))budget.change(stats.bytes,stats.buffers);
			else {
				// Existing standalone storage cannot bypass a full engine registration bound.
				var denied=budget;budget=null;
				while(oldest!=null)remove(oldest,true);
				budget=denied;
			}
		}
	}
	public function new(options:GeometryCacheOptions,stats:GeometryCacheStats,release:Dynamic->Void,?clock:Void->Float) {
		this.options=options;this.stats=stats;this.release=release;this.clock=clock!=null ? clock : gx.utils.TimeTools.nowSeconds;
	}
	public function beginSubmission(now:Float):Void {
		if(!Math.isFinite(now))throw new gx.errors.ArgumentError("Geometry observation time must be finite.");
		options.validate();this.now=now;serial++;remainingScans=options.maxScans;
	}
	/** Reserve actual allocated capacity before allocation. False requires a draw-local buffer.
	 * Buffers already used in this submission remain pinned through subsequent admissions.
	 */
	public function reserve(source:Dynamic,bytes:Float):Bool {
		if(source==null || !Math.isFinite(bytes) || bytes<=0)throw new gx.errors.ArgumentError("Geometry reservation needs a source and positive byte capacity.");
		var entry=entries.get(source);
		if(entry!=null && entry.bytes==bytes && stats.bytes<=options.maxBytes && stats.buffers<=options.maxBuffers) {
			stats.hits++;touch(entry);return true;
		}
		stats.misses++;
		var extra=entry==null ? 1 : 0,delta=bytes-(entry!=null ? entry.bytes : 0),candidate=oldest;
		if(bytes<=options.maxBytes && options.maxBuffers>0 && (budget==null || budget.canRetain(bytes))) {
			while((stats.bytes+delta>options.maxBytes || stats.buffers+extra>options.maxBuffers)
				&& candidate!=null && remainingScans>0) {
				var next=candidate.next;remainingScans--;stats.scans++;
				if(candidate!=entry && candidate.serial!=serial)remove(candidate,true);
				candidate=next;
			}
			if(stats.bytes+delta<=options.maxBytes && stats.buffers+extra<=options.maxBuffers
				&& (budget==null || (budget.allows(delta,extra,now) && budget.register(this)))) {
				if(entry==null){entry=new GeometryEntry(source);entries.set(source,entry);stats.buffers++;}
				if(budget!=null)budget.change(delta,extra);
				stats.bytes+=delta;entry.bytes=bytes;touch(entry);
				stats.peakBytes=Math.max(stats.peakBytes,stats.bytes);return true;
			}
		}
		if(entry!=null)remove(entry,true);
		stats.uncachedBuffers++;return false;
	}
	/** Cooperative safe-boundary cleanup. A driver deletion cannot be interrupted. */
	public function maintain(now:Float,deadline:Float):Void {
		if(!Math.isFinite(now) || Math.isNaN(deadline))throw new gx.errors.ArgumentError("Invalid geometry maintenance time.");
		options.validate();
		for(_ in 0...options.maxScans) {
			if(oldest==null || clock()>=deadline)return;
			if(stats.bytes<=options.maxBytes && stats.buffers<=options.maxBuffers && now-oldest.lastSeen<options.idleSeconds
				&& (budget==null || !budget.needsRetirement(now,oldest.lastSeen)))return;
			stats.scans++;remove(oldest,true);
		}
	}
	/** Failed allocation/upload must not leave a reservation that pretends it is usable. */
	public function cancel(source:Dynamic):Void {var entry=entries.get(source);if(entry!=null)remove(entry,true);}
	/** Forget lost generations without deleting potentially recycled native object names. */
	public function clear(lostGeneration:Bool=false):Void {
		if(budget!=null){budget.change(-stats.bytes,-stats.buffers);budget.unregister(this);}
		if(lostGeneration)stats.generationDrops+=stats.buffers;
		entries=new ObjectMap();oldest=newest=null;stats.buffers=0;stats.bytes=0;
	}
	private function touch(entry:GeometryEntry):Void {
		entry.lastSeen=now;entry.serial=serial;
		if(newest==entry)return;
		unlink(entry);entry.previous=newest;if(newest!=null)newest.next=entry;else oldest=entry;
		newest=entry;
	}
	private function unlink(entry:GeometryEntry):Void {
		if(entry.previous!=null)entry.previous.next=entry.next;else if(oldest==entry)oldest=entry.next;
		if(entry.next!=null)entry.next.previous=entry.previous;else if(newest==entry)newest=entry.previous;
		entry.next=entry.previous=null;
	}
	private function remove(entry:GeometryEntry,delete:Bool):Void {
		unlink(entry);entries.remove(entry.source);stats.bytes-=entry.bytes;stats.buffers--;stats.evictions++;
		if(budget!=null){budget.change(-entry.bytes,-1);if(stats.buffers==0)budget.unregister(this);}
		if(delete)release(entry.source);
		entry.source=null;
	}
}

private class GeometryEntry {
	public var source:Dynamic;
	public var bytes:Float=0;
	public var lastSeen:Float=0;
	public var serial:Int=-1;
	public var previous:GeometryEntry;
	public var next:GeometryEntry;
	public function new(source:Dynamic)this.source=source;
}
