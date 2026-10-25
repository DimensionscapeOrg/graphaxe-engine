package gxe.assets;

/** Configure before the engine first attaches to a runtime. Existing streams/queues
 * retain their frozen settings. These defaults apply to TextureStream, not eager loaders.
 */
class TextureLoadingOptions
{
	/** Native RGB8/RGBA8 row loading for streams without explicit options. */
	public var pngRowUploads:Bool = true;
	/** Opt-in one native CPU worker shared by the runtime queue and reload recipes.
	 * Trades additional staging/handoffs for owner responsiveness; native startup
	 * preparation remains the application's responsibility.
	 */
	public var backgroundPngDecode:Bool = false;
	/** Extra bounded worker mailbox, charged to the queue's shared decoder allowance. */
	public var workerStripBytes:Int = 131072;
	public function new() {}
	public function validate():Void
	{
		if (workerStripBytes < 4 || workerStripBytes > 1048576)
			throw new gx.errors.ArgumentError("Invalid engine PNG worker strip size.");
	}
}
