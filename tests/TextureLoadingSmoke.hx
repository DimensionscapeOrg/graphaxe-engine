package;

import gx.runtime.GraphaxeRuntime;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.TextureUploadQueue;
import gxe.assets.TextureLoadingOptions;
import gxe.assets._internal.TextureLoadingPolicy;

/** Construction/ownership policy checks; actual uploads belong to the native oracle. */
@:access(gx.runtime.GraphaxeRuntime)
class TextureLoadingSmoke
{
	static var checks = 0;
	static function check(ok:Bool, label:String):Void { checks++; if (!ok) throw label; }
	static function runtime():GraphaxeRuntime return Type.createEmptyInstance(GraphaxeRuntime);
	static function main():Void
	{
		var options = new TextureLoadingOptions(), invalid = new TextureLoadingOptions();
		check(options.pngRowUploads && !options.backgroundPngDecode && options.workerStripBytes == 131072, "Bounded rows default on, background execution explicit");
		invalid.workerStripBytes = 3; var rejected = false;
		try invalid.validate() catch (_:gx.errors.ArgumentError) rejected = true;
		check(rejected, "Invalid mailbox is rejected before installing policy");
		options.backgroundPngDecode = true;
		var owner = runtime(), policy = new TextureLoadingPolicy(options);
		policy.attach(owner);
		if (gx.textures.PngRowDecoder.supported)
		{
			check(owner.textureStreamDefaults != null && owner.textureStreamDefaults.pngRowUploads, "Native runtime inherits rows");
			var queue = owner.textureUploads;
			check(queue.maxDecoderBytes == 1048576 && queue.uploadBytesPerStep == 262144 && queue.maxDecoderStartsPerStep == 1, "Existing aggregate limits preserved");
			var worker:gx.textures.TextureWorkExecutor = Reflect.field(queue, "executor");
			check(worker != null && worker.accepting && worker.pending == 0, "One idle worker is prepared before rendering");
			var inherited = new TextureStream(null, null, owner), explicit = new TextureStream(null, new TextureStreamOptions(), owner);
			check(inherited.options.pngRowUploads && !explicit.options.pngRowUploads, "Explicit stream opt-out wins");
			policy.detach();
			check(owner.textureStreamDefaults == null && worker.accepting && owner.textureUploads == queue, "Detaching restores defaults without killing leases or workers");
			check(inherited.options.pngRowUploads, "Existing stream configuration remains frozen");
			inherited.dispose(); explicit.dispose(); queue.dispose();
			check(!worker.accepting, "Runtime queue disposal shuts down its owned pool");
		}
		else
		{
			check(owner.textureStreamDefaults == null && owner.textureUploadQueue == null, "Unsupported targets keep GX defaults without a worker");
			policy.detach();
		}
		owner = runtime(); options = new TextureLoadingOptions(); options.pngRowUploads = false;
		policy = new TextureLoadingPolicy(options); policy.attach(owner);
		check(owner.textureStreamDefaults == null && owner.textureUploadQueue == null, "Engine row opt-out creates no service"); policy.detach();
		owner = runtime(); var authored = new TextureStreamOptions(); owner.textureStreamDefaults = authored;
		policy = new TextureLoadingPolicy(new TextureLoadingOptions()); policy.attach(owner); policy.detach();
		check(owner.textureStreamDefaults == authored && owner.textureUploadQueue == null, "Authored runtime defaults win and survive detach");
		owner = runtime(); var custom = owner.initializeTextureUploads(function() return new TextureUploadQueue(function() return null));
		policy = new TextureLoadingPolicy(new TextureLoadingOptions()); policy.attach(owner);
		check(owner.textureUploads == custom, "Preexisting queues are never replaced");
		var later = new TextureStreamOptions(); owner.textureStreamDefaults = later; policy.detach();
		check(owner.textureStreamDefaults == later, "Detach preserves later caller overrides"); custom.dispose();
		if (gx.textures.PngRowDecoder.supported)
		{
			owner = runtime(); options = new TextureLoadingOptions(); options.backgroundPngDecode = false;
			policy = new TextureLoadingPolicy(options); policy.attach(owner);
			check(owner.textureStreamDefaults.pngRowUploads && Reflect.field(owner.textureUploads, "executor") == null, "Inline row option keeps bounded decoding without a worker");
			policy.detach(); owner.textureUploads.dispose();
		}
		trace('TextureLoadingSmoke: $checks checks passed');
	}
}
