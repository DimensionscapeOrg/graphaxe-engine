package gxe.assets._internal;

/** CPU estimates only. No use of simulation delta, callback gaps, GPU timing or presentation waits. */
@:dox(hide)
class ResidencyFrameBudget {
	public var renderMilliseconds(default,null):Float=0;
	public var sampled(default,null):Bool=false;
	private var lastSample:Float=-1;
	public function new() {}
	public function record(now:Float,renderMilliseconds:Float,successful:Bool):Void {
		if(!successful || !Math.isFinite(renderMilliseconds) || renderMilliseconds<0) { sampled=false;return; }
		if(!sampled || now-lastSample>.5) this.renderMilliseconds=renderMilliseconds;
		else this.renderMilliseconds=Math.max(renderMilliseconds,this.renderMilliseconds*31/32);
		lastSample=now;sampled=true;
	}
	public function quote(now:Float,hard:Float,fps:Float,update:Float,elapsed:Float,reserve:Float,share:Float):Float {
		// An uncapped/unknown target keeps the small configured cap; never infer idle time.
		if(!Math.isFinite(fps) || fps<=0)return hard;
		if(!Math.isFinite(update) || update<0 || !Math.isFinite(elapsed) || elapsed<0)return 0;
		var estimated=sampled && now-lastSample<=.5 ? renderMilliseconds : 0;
		// Even a cold/resumed frame must honor an already-expensive current update.
		// A fixed millisecond reserve must not consume an entire high-refresh frame interval.
		var safety=Math.min(reserve,100/fps);
		return Math.max(0,Math.min(hard,(1000/fps-update-elapsed-estimated-safety)*share));
	}
}
