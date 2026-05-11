package;

import gxe.assets._internal.ShaderWarmupQueue;
import gxe.assets._internal.IShaderWarmupTask;
import gxe.assets.AssetResidencyOptions;

/** Deterministic policy checks; no GL compilation or GPU-time claims. */
class ShaderWarmupSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function main():Void {
		var clock=0.0,options=new AssetResidencyOptions(),queue=new ShaderWarmupQueue(function()return clock);
		var a=new WarmupTask(),b=new WarmupTask();
		queue.observe(a,0,0,2);queue.observe(a,0,0,2);queue.observe(b,0,0,2);queue.observe(new WarmupTask(),0,0,2);
		check(queue.length==2,"Bounded deduplicated registry");
		queue.advance(null,.1,.001,options,true);check(a.calls+b.calls==0,"Cold resources wait for minimum age");
		queue.observe(a,.3,1,2);queue.advance(null,.3,.001,options,true);
		check(a.calls==0,"A task must be observed in distinct frames");
		queue.observe(a,.3,2,2);queue.observe(b,.3,1,2);queue.observe(b,.3,2,2);
		queue.advance(null,.3,.001,options,false);check(a.calls+b.calls==0,"No discretionary work during pressure or zero headroom");
		queue.advance(null,.3,.00001,options,true);check(a.calls+b.calls==0 && queue.deferrals>0,"Bootstrap estimate must fit remaining budget");
		queue.advance(null,.3,.001,options,true);check(a.calls+b.calls==1,"Only one variant per pass");
		queue.advance(null,.3,.001,options,true);check(a.calls==1 && b.calls==1,"Round-robin tasks do not starve");
		a.cold=false;b.cold=false;queue.advance(null,.3,.001,options,true);
		check(queue.compilations==2,"Ready tasks do not compile again");
		a.cold=true;a.valid=false;queue.advance(null,.3,.001,options,true);
		check(queue.length==1,"Disposed or opted-out tasks release references");
		queue.remove(b);check(queue.length==0,"Explicit renderer release cancels registration");
		queue.observe(a,0,0,2);queue.advance(null,options.idleSeconds,.001,options,true);
		check(queue.length==0,"Unobserved tasks expire");
		a.valid=true;a.fail=true;queue.observe(a,0,0,2);queue.observe(a,0,1,2);queue.observe(a,0,2,2);
		queue.advance(null,.3,.001,options,true);queue.advance(null,.3,.001,options,true);
		check(queue.failures==1 && queue.lastError=="Fixture compile failure","Failures are reported and cannot retry every frame");
		queue.clear();check(queue.length==0,"Closing/resetting runtime clears tasks");
		a.fail=false;a.calls=0;a.onCompile=function()clock+=.002;
		queue.observe(a,0,0,2);queue.observe(a,0,1,2);queue.observe(a,0,2,2);
		queue.advance(null,.3,.001,options,true);
		check(a.calls==1 && queue.lastMilliseconds==2,"Indivisible compile CPU time is measured even if it overruns");
		queue.advance(null,.3,clock+.001,options,true);
		check(a.calls==1,"Known expensive compiles are deferred instead of forced into small budgets");
		queue.advance(null,.3,clock+.003,options,true);check(a.calls==2,"Larger available allowance admits measured work");
		queue.beginPass();check(queue.lastMilliseconds==0,"Skipped passes do not report stale compile time");
		b.calls=0;b.cold=true;queue.observe(b,0,0,2);queue.observe(b,0,1,2);queue.observe(b,0,2,2);
		queue.advance(null,.3,clock+.001,options,true);
		check(b.calls==0,"Measured runtime cost also guards newly registered renderers");
		queue.clear();check(queue.estimatedMilliseconds==0,"A context-generation reset clears stale cost feedback");
		queue.record(2);queue.record(.5);queue.record(Math.NaN);queue.record(-1);
		check(queue.estimatedMilliseconds==2,"Required compilations seed conservative feedback without invalid samples");
		queue.clear();queue.advance(null,.3,clock+.003,options,true);check(queue.length==0,"Empty queues are safe");
		var rejected=false;options.shaderWarmupEstimateMilliseconds=Math.NaN;
		try options.validate()catch(_:gx.errors.ArgumentError)rejected=true;
		check(rejected,"Invalid estimate is rejected");
		options.shaderWarmupEstimateMilliseconds=.05;options.maxShaderWarmupTasks=0;rejected=false;
		try options.validate()catch(_:gx.errors.ArgumentError)rejected=true;
		check(rejected,"Invalid registry bound is rejected");
		trace('ShaderWarmupSmoke: $checks checks passed');
	}
}

private class WarmupTask implements IShaderWarmupTask {
	public var valid=true;
	public var cold=true;
	public var fail=false;
	public var calls=0;
	public var onCompile:Void->Void;
	public function new(){}
	public function canWarmShaders(runtime:gx.runtime.GraphaxeRuntime):Bool return valid;
	public function hasColdShaders(runtime:gx.runtime.GraphaxeRuntime):Bool return cold;
	public function warmShader(runtime:gx.runtime.GraphaxeRuntime):Void {
		calls++;if(fail)throw "Fixture compile failure";
		if(onCompile!=null)onCompile();
	}
}
