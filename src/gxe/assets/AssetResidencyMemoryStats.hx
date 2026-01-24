package gxe.assets;

/** Explicit diagnostic snapshot, not a per-frame scan or a total VRAM claim.
 * Original resources include related authored family storage and separate 2D copies.
 * CPU byte buffers are counted once by identity, including retained source revisions.
 * Scheduler reservations are not necessarily allocated. Pending bytes are subsets.
 */
class AssetResidencyMemoryStats {
	/** Null when the context does not implement GX's optional memory contract. */
	public var context:gx.rendering.TextureMemoryStats;
	public var originalGpuBytes:Float=0;
	public var managedGpuBytes:Float=0;
	public var pendingManagedGpuBytes:Float=0;
	/** CPU source buffers retained by tracked payloads/families and preparation snapshots. */
	public var sourceCpuBytes:Float=0;
	/** Additional unique managed payload buffers; borrowed replica bytes do not count twice.
	 * Includes an old source buffer still retained by a replica after source replacement.
	 */
	public var managedCpuBytes:Float=0;
	public var reservedManagedBytes:Float=0;
	public var peakReservedManagedBytes:Float=0;
	public var reservedTemporaryBytes:Float=0;
	public function new() {}
}
