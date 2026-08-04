package gxe.assets;

/** Known renderer-owned buffer allocations. Not total VRAM or total heap usage.
 * Textures, targets, shader/driver storage and transient allocation peaks are excluded.
 * CPU source arrays and retained staging storage are separate from GPU copies.
 */
class AssetMemoryStats {
	public var gpuBufferBytes:Float=0;
	public var gpuBuffers:Int=0;
	public var sourceCpuBytes:Float=0;
	public var stagingCpuBytes:Float=0;
	/** Live program objects; byte size is unknown, not zero. */
	public var programs:Int=0;
	public function new(){}
}
