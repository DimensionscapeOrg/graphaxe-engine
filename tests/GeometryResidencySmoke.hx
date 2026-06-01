package;

import gxe.rendering.GeometryCacheOptions;
import gxe.rendering.GeometryCacheStats;
import gxe.rendering._internal.GeometryResidency;

/** Deterministic admission/LRU checks. No native deletion or GPU memory claims. */
class GeometryResidencySmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function main():Void {
		var options=new GeometryCacheOptions(),stats=new GeometryCacheStats(),deleted:Array<Dynamic>=[],clock=0.0;
		options.maxBytes=100;options.maxBuffers=3;
		var cache=new GeometryResidency(options,stats,function(source)deleted.push(source),function()return clock);
		var a={},b={},c={},d={};
		cache.beginSubmission(0);check(cache.reserve(a,40) && cache.reserve(b,40),"Cold capacities admitted within combined limit");
		check(stats.buffers==2 && stats.bytes==80 && stats.peakBytes==80,"Actual capacity accounting");
		check(cache.reserve(a,40) && stats.hits==1 && stats.buffers==2,"Shared source identity is counted once");
		check(!cache.reserve(c,40) && stats.bytes==80 && deleted.length==0,"Current submission pins cannot be evicted to admit another buffer");
		cache.beginSubmission(1);check(cache.reserve(c,40),"New submission can retire previous least-recent source");
		check(deleted.length==1 && deleted[0]==b && stats.bytes==80,"Touch order controls LRU, not insertion order");
		check(!cache.reserve(d,101) && stats.bytes==80,"Oversized geometry bypasses retained cache without unrelated eviction");
		check(cache.reserve(c,60) && stats.bytes==100,"Growth charges capacity delta once");
		check(!cache.reserve(c,110) && stats.bytes==40 && deleted[1]==c,"Oversized growth retires the old cache entry and falls back safely");
		cache.beginSubmission(2);cache.reserve(b,30);cache.reserve(c,30);options.maxBuffers=2;
		cache.beginSubmission(3);check(cache.reserve(d,30) && stats.buffers==2 && stats.bytes==60,"Buffer-count reductions reconcile on admission");
		options.maxBytes=0;cache.maintain(3,.01);check(stats.bytes==0 && stats.buffers==0,"Safe maintenance applies smaller byte limits");
		options.maxBytes=100;options.maxBuffers=3;cache.beginSubmission(4);cache.reserve(a,30);cache.reserve(b,30);
		cache.beginSubmission(10);cache.reserve(a,30);cache.maintain(20,.01);
		check(stats.buffers==1 && stats.bytes==30,"Idle maintenance retires oldest sources but preserves recent use");
		clock=.02;cache.maintain(100,.01);check(stats.buffers==1,"Elapsed deadline stops cleanup");
		clock=0;options.maxScans=1;cache.beginSubmission(21);cache.reserve(b,30);cache.reserve(c,30);cache.maintain(100,.01);
		check(stats.buffers==2,"Maintenance deletion count is bounded");
		cache.beginSubmission(22);check(!cache.reserve(d,90),"Limited admission scans fall back rather than exceed memory limits");
		check(!cache.reserve({},80) && stats.bytes==30,"Later admissions share the same exhausted scan allowance");
		check(stats.bytes<=options.maxBytes && stats.buffers<=options.maxBuffers,"Fallback cannot grow retained storage");
		cache.cancel(c);check(stats.buffers==0,"Failed upload reservation can be cancelled");
		options.maxScans=64;cache.beginSubmission(23);cache.reserve(a,40);var before=deleted.length;
		cache.clear(true);check(stats.bytes==0 && stats.generationDrops==1 && deleted.length==before,"Lost-generation reset forgets without native deletion");
		cache.beginSubmission(24);cache.reserve(a,40);cache.clear();check(stats.generationDrops==1,"Normal disposal bookkeeping is not a driver-loss report");
		options.maxBuffers=0;cache.beginSubmission(25);check(!cache.reserve(a,40),"Zero buffer limit disables retention");
		var rejected=false;try cache.reserve(a,Math.NaN)catch(_:gx.errors.ArgumentError)rejected=true;
		check(rejected,"Invalid capacity rejected");
		rejected=false;try cache.maintain(30,Math.NaN)catch(_:gx.errors.ArgumentError)rejected=true;
		check(rejected,"Invalid deadline cannot drain the cache accidentally");
		options.idleSeconds=0;rejected=false;try options.validate()catch(_:gx.errors.ArgumentError)rejected=true;
		check(rejected,"Invalid policy rejected");
		trace('GeometryResidencySmoke: $checks checks passed');
	}
}
