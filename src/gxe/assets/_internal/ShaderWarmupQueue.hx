package gxe.assets._internal;

import gx.utils.TimeTools;
import gx.runtime.GraphaxeRuntime;

/** Bounded, runtime-owned queue; compile/link is an indivisible driver operation. */
@:dox(hide)
class ShaderWarmupQueue {
	public var length(get,never):Int;
	public var compilations(default,null):Int=0;
	public var failures(default,null):Int=0;
	public var deferrals(default,null):Int=0;
	public var lastMilliseconds(default,null):Float=0;
	public var lastError(default,null):String;
	public var estimatedMilliseconds(default,null):Float=0;
	private var entries:Array<ShaderWarmupEntry>=[];
	private var cursor=0;
	private var clock:Void->Float;
	public function new(?clock:Void->Float) this.clock=clock!=null ? clock : TimeTools.nowSeconds;
	private function get_length():Int return entries.length;
	public function observe(task:IShaderWarmupTask,now:Float,frame:Int,limit:Int):Void {
		for(entry in entries)if(entry.task==task) {
			entry.lastSeen=now;if(entry.frame!=frame){entry.frame=frame;entry.frames++;}return;
		}
		if(entries.length<limit)entries.push(new ShaderWarmupEntry(task,now,frame));
	}
	public function remove(task:IShaderWarmupTask):Void {
		for(entry in entries)if(entry.task==task){entries.remove(entry);break;}
	}
	public function clear():Void {entries.resize(0);cursor=0;estimatedMilliseconds=0;}
	public function beginPass():Void lastMilliseconds=0;
	/** Also learn from required draw-time/loading-screen compilations, not just speculation. */
	public function record(milliseconds:Float):Void {
		if(Math.isFinite(milliseconds) && milliseconds>0)estimatedMilliseconds=Math.max(estimatedMilliseconds,milliseconds);
	}
	/** One attempt per pass, including failures. No retries for a failed observed task
	 * until it expires or is explicitly removed (e.g. after a context reset).
	 */
	public function advance(runtime:GraphaxeRuntime,now:Float,deadline:Float,options:gxe.assets.AssetResidencyOptions,allowed:Bool):Void {
		lastMilliseconds=0;
		var scans=Std.int(Math.min(entries.length,options.maxScanPerFrame));
		for(_ in 0...scans) {
			if(cursor>=entries.length)cursor=0;
			var entry=entries[cursor];
			if(now-entry.lastSeen>=options.idleSeconds || !entry.task.canWarmShaders(runtime)) {
				entries.splice(cursor,1);continue;
			}
			cursor++;
			if(entry.failed || !entry.task.hasColdShaders(runtime))continue;
			if(now-entry.firstSeen<options.minimumAgeSeconds || entry.frames<options.minimumUsedFrames)continue;
			var start=clock(),remaining=(deadline-start)*1000;
			if(!allowed || !Math.isFinite(remaining) || remaining<Math.max(options.shaderWarmupEstimateMilliseconds,estimatedMilliseconds)) {
				deferrals++;continue;
			}
			try {entry.task.warmShader(runtime);compilations++;}
			catch(error:Dynamic){entry.failed=true;failures++;lastError=Std.string(error);}
			lastMilliseconds=Math.max(0,(clock()-start)*1000);
			record(lastMilliseconds);
			return;
		}
	}
}

private class ShaderWarmupEntry {
	public var task:IShaderWarmupTask;
	public var firstSeen:Float;
	public var lastSeen:Float;
	public var frame:Int;
	public var frames=1;
	public var failed=false;
	public function new(task:IShaderWarmupTask,now:Float,frame:Int) {
		this.task=task;firstSeen=lastSeen=now;this.frame=frame;
	}
}
