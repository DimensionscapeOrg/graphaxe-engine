package gxe.assets._internal;

/** Bounded CPU-cost feedback for staged adapter calls only. No GPU timing or frame-headroom claim. */
@:dox(hide)
class ResidencyUploadBudget {
	public var millisecondsPerByte(default,null):Float = 0;
	private var context:Dynamic;
	public function new() {}
	public function bind(value:Dynamic):Void {
		if(context!=value){context=value;millisecondsPerByte=0;}
	}
	/** A row is the smallest progress unit, never permission to exceed the hard byte limit. */
	public function quote(hardBytes:Int,milliseconds:Float,rowBytes:Int,adaptive:Bool):Int {
		if(hardBytes<=0 || !Math.isFinite(milliseconds) || milliseconds<=0 || rowBytes<=0 || hardBytes<rowBytes)return 0;
		if(!adaptive)return hardBytes;
		var limit=hardBytes;
		if(millisecondsPerByte>0) {
			var predicted=milliseconds/millisecondsPerByte;
			if(predicted<limit)limit=Std.int(Math.max(rowBytes,Math.floor(predicted)));
		}
		return Std.int(Math.floor(limit/rowBytes))*rowBytes;
	}
	/** Allocation calls and zero/coarse-clock samples do not estimate row throughput.
	 * Expensive samples take effect immediately; recovery is at most 1/32 per successful sample.
	 */
	public function record(bytes:Int,milliseconds:Float,allocated:Float,requestedBytes:Int=0):Bool {
		if(bytes<=0 || !Math.isFinite(allocated) || allocated!=0 || !Math.isFinite(milliseconds) || milliseconds<=0)return false;
		// Small final tails/underfilled calls are mostly fixed adapter overhead, not
		// representative throughput for the requested work quantum.
		if(requestedBytes>0 && bytes<requestedBytes/2)return false;
		var cost=milliseconds/bytes;
		millisecondsPerByte=Math.max(cost,millisecondsPerByte*31/32);return true;
	}
}
