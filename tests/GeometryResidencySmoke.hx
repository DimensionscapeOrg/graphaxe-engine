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
		sharedBudgetChecks();
		trace('GeometryResidencySmoke: $checks checks passed');
	}
	static function sharedBudgetChecks():Void {
		var policy=new gxe.assets.AssetResidencyOptions(),total=new gxe.assets.AssetResidencyStats();
		policy.maxGeometryBytes=100;policy.maxGeometryBuffers=3;policy.minimumAgeSeconds=.25;
		var budget=new gxe.assets._internal.GeometryBudget(policy,total);
		var firstStats=new GeometryCacheStats(),secondStats=new GeometryCacheStats(),deleted:Array<Dynamic>=[],clock=0.0;
		var firstOptions=new GeometryCacheOptions();
		var first=new GeometryResidency(firstOptions,firstStats,function(s)deleted.push(s),function()return clock);
		var second=new GeometryResidency(new GeometryCacheOptions(),secondStats,function(s)deleted.push(s),function()return clock);
		first.setBudget(budget);second.setBudget(budget);first.beginSubmission(0);second.beginSubmission(.01);
		var a={},b={},c={};
		check(first.reserve(a,60) && second.reserve(b,40),"Separate renderer caches share runtime byte admission");
		check(total.geometryRetainedBytes==100 && total.geometryRetainedBuffers==2,"Shared ledger counts distinct GPU copies");
		check(!second.reserve(c,50) && firstStats.bytes==60 && deleted.length==0,"Denial does not delete another renderer during submission");
		first.maintain(.1,1);check(firstStats.bytes==60,"Admission pressure does not retire hot geometry");
		clock=2;first.maintain(1,1);check(firstStats.bytes==60,"Shared retirement honors cooperative deadline");
		clock=0;first.maintain(1,1);check(firstStats.bytes==0 && total.geometryRetainedBytes==40,"Cold cache retirement releases shared headroom");
		second.beginSubmission(1);check(second.reserve(c,50) && total.geometryRetainedBytes==90,"Deferred geometry can use reclaimed headroom");
		second.cancel(c);check(total.geometryRetainedBytes==40 && total.geometryRetainedBuffers==1,"Failed uploads release aggregate reservations");
		first.beginSubmission(2);check(first.reserve(a,30) && second.reserve(c,30),"Shared byte cap admits multiple small buffers");
		check(!first.reserve({},1) && total.geometryRetainedBuffers==3,"Shared buffer count cap applies across renderers");
		second.clear(true);check(total.geometryRetainedBytes==30 && total.geometryRetainedBuffers==1 && secondStats.generationDrops==2,"Generation loss releases ledger without native deletion");
		first.beginSubmission(3);check(first.reserve(a,70) && total.geometryRetainedBytes==70,"Growth charges only shared capacity delta");
		policy.maxGeometryBytes=20;first.maintain(3,1);check(total.geometryRetainedBytes==0,"Lower runtime limits reconcile at safe maintenance");
		policy.maxGeometryBytes=100;policy.maxGeometryCaches=1;
		first.beginSubmission(4);second.beginSubmission(4);check(first.reserve(a,40),"Bounded registry accepts first cache");
		check(!second.reserve(b,30) && total.geometryRetainedBytes==40,"Registration overflow cannot bypass global budget");
		first.clear();check(second.reserve(b,30),"Empty caches release registry slots for later admissions");
		budget.close();check(total.geometryRetainedBytes==0 && secondStats.bytes==30 && secondStats.buffers==1,"Policy detach leaves renderer-owned storage live and removes aggregate reservations");
		second.beginSubmission(5);check(second.reserve(c,80) && secondStats.bytes==110,"Detached renderer returns to independent local limits");
		second.setBudget(budget);check(total.geometryRetainedBytes==110,"Attaching existing storage accounts its full capacity without hiding debt");
		second.maintain(5,1);check(total.geometryRetainedBytes<=100,"Existing attachment debt reconciles safely");
		second.clear();policy.maxGeometryBytes=0;second.beginSubmission(6);
		check(!second.reserve(b,10) && total.geometryRetainedBytes==0,"Zero shared byte budget disables retention, not uncached drawing");
		policy.maxGeometryBytes=100;policy.maxGeometryBuffers=0;
		check(!second.reserve(b,10),"Zero shared buffer budget disables retention");
		policy.maxGeometryBuffers=3;second.beginSubmission(7);second.reserve(b,30);
		check(!first.reserve(a,101),"Oversized admission falls back");
		second.maintain(8,1);check(total.geometryRetainedBytes==30,"Impossible oversized requests do not flush other caches");
		second.beginSubmission(9);second.reserve(c,30);
		check(!second.reserve(b,110) && secondStats.bytes==30 && total.geometryRetainedBytes==30,"Impossible growth does not evict unrelated storage or request shared pressure");
		second.maintain(10,1);check(secondStats.bytes==30,"Impossible growth leaves no latent shared pressure");
		policy.maxGeometryBytes=-1;var rejected=false;try policy.validate()catch(_:gx.errors.ArgumentError)rejected=true;
		check(rejected,"Negative shared byte limits rejected");policy.maxGeometryBytes=100;
		policy.maxGeometryBuffers=65537;rejected=false;try policy.validate()catch(_:gx.errors.ArgumentError)rejected=true;
		check(rejected,"Unbounded shared handle limits rejected");
		policy.maxGeometryBuffers=3;second.clear();first.clear();
		first.beginSubmission(11);first.reserve(a,60);
		var independent=new GeometryResidency(new GeometryCacheOptions(),new GeometryCacheStats(),function(s)deleted.push(s),function()return clock);
		independent.beginSubmission(11);independent.reserve(b,40);var before=deleted.length;
		independent.setBudget(budget);
		check(deleted.length==before+1 && total.geometryRetainedBytes==60,"Attaching an existing cache to a full registry retires only its own standalone storage");
		check(!independent.reserve(c,40) && total.geometryRetainedBytes==60,"Overflow attachment cannot sneak new storage into the shared ledger");
		first.clear();policy.maxGeometryCaches=2;first.beginSubmission(12);first.reserve(a,80);
		independent.beginSubmission(12);check(!independent.reserve(b,40),"Ordinary denied requests create pressure");
		firstOptions.idleSeconds=1000;
		first.maintain(12+policy.idleSeconds+1,1);
		check(total.geometryRetainedBytes==80,"Expired pressure does not reserve capacity forever before the renderer idle threshold");
	}
}
