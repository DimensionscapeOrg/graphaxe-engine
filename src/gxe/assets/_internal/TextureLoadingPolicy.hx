package gxe.assets._internal;

import gx.runtime.GraphaxeRuntime;
import gx.textures.PngRowDecoder;
import gx.textures.TextureStreamOptions;
import gx.textures.TextureUploadQueue;
import gx.textures.TextureWorkExecutor;
import gxe.assets.TextureLoadingOptions;

/** Installs construction defaults only. GX's runtime owns the one queue; streams
 * and source textures retain their existing owners. No new maintenance scheduler.
 */
@:dox(hide)
class TextureLoadingPolicy
{
	public final options:TextureLoadingOptions;
	var runtime:GraphaxeRuntime;
	var installed:TextureStreamOptions;
	public function new(options:TextureLoadingOptions) this.options = options;
	public function attach(runtime:GraphaxeRuntime):Void
	{
		options.validate();
		if (this.runtime != null || runtime == null) return;
		this.runtime = runtime;
		// Caller-authored runtime defaults and previously initialized queues win.
		if (!options.pngRowUploads || !PngRowDecoder.supported || runtime.textureStreamDefaults != null) return;
		runtime.initializeTextureUploads(function() return new EngineTextureUploadQueue(runtime,
			options.backgroundPngDecode && TextureWorkExecutor.supported, options.workerStripBytes));
		installed = new TextureStreamOptions(); installed.pngRowUploads = true;
		runtime.textureStreamDefaults = installed;
	}
	public function detach():Void
	{
		if (runtime != null && installed != null && runtime.textureStreamDefaults == installed)
			runtime.textureStreamDefaults = null;
		installed = null; runtime = null;
		// Keep already accepted work and published reload recipes alive. The queue
		// and its worker are disposed by the runtime, never by an engine opt-out.
	}
}

private class EngineTextureUploadQueue extends TextureUploadQueue
{
	var executor:TextureWorkExecutor;
	public function new(runtime:GraphaxeRuntime, background:Bool, stripBytes:Int)
	{
		var worker = background ? new TextureWorkExecutor(1, 8) : null;
		super(function() {
			var context = runtime.getTextureGenerationContext();
			return Std.isOfType(context, gx.rendering.ITextureUploadContext) ? cast context : null;
		}, runtime.isRenderScopeActive, function() { if (runtime.window != null) runtime.window.activate(); },
			262144, 262144, 134217728, 256, 65536, 1048576, null, 1, worker, stripBytes);
		executor = worker;
	}
	override public function dispose():Void
	{
		super.dispose();
		if (executor != null) { executor.shutdown(); executor = null; }
	}
}
