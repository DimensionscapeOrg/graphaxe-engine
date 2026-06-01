package gxe.rendering;

/** Retained buffer capacities only. Excludes source arrays, CPU/instance staging and driver overhead. */
class GeometryCacheStats {
	public var buffers:Int=0;
	public var bytes:Float=0;
	public var peakBytes:Float=0;
	public var hits:Int=0;
	public var misses:Int=0;
	public var evictions:Int=0;
	public var uncachedBuffers:Int=0;
	public var scans:Int=0;
	public var generationDrops:Int=0;
	public function new(){}
}
