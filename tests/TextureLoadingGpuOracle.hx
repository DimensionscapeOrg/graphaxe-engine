package;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gxe.assets.AssetResidency;

/** Real native file loading through inherited engine policy. Correctness only;
 * yields to CPU workers and performs readbacks, not a frame-time benchmark. It writes
 * its pictures itself, unless GX_TEXTURE_BENCHMARK_MANIFEST names some.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.textures.TextureUploadQueue)
class TextureLoadingGpuOracle
{
	public static function run(runtime:GraphaxeRuntime, assets:AssetResidency):Dynamic
	{
		#if sys
		if (runtime.isRenderScopeActive()) throw "Loading oracle requires a safe boundary";
		var checks = 0, errors:Array<String> = [], savedEnabled = assets.enabled;
		function check(ok:Bool, label:String):Void { checks++; if (!ok) throw label; }
		var streams:Array<TextureStream> = [], eager:Array<Texture> = [], root = new Sprite();
		var images:Array<Image> = [], sources:Array<Texture> = [], written:Array<String> = [];
		var target = runtime.createRenderTexture(192, 64, true, false, 1);
		var queue = runtime.textureUploads, started = gx.utils.TimeTools.nowSeconds(), maxUpload = 0, maxStarts = 0;
		var blocker:gx.textures.TextureDecoderBudget.TextureDecoderReservation = null;
		function advance():Void
		{
			queue.advance();
			maxUpload = Std.int(Math.max(maxUpload, queue.lastUploadedBytes));
			maxStarts = Std.int(Math.max(maxStarts, queue.lastDecoderStarts));
			check(queue.lastUploadedBytes <= 262144 && queue.lastDecoderStarts <= 1, "Runtime upload/start limits preserved");
			check(queue.decoderAllocatedBytes <= 1048576, "One shared decoder allowance");
		}
		function awaitLoaded():Void
		{
			var deadline = gx.utils.TimeTools.nowSeconds() + 10;
			while (true)
			{
				advance(); var loaded = true;
				for (stream in streams) for (i in 0...stream.textureCount)
				{
					var entry = stream.getEntryAt(i); check(entry.lastError == null, "Stream load has no error");
					if (!entry.resident) loaded = false;
				}
				if (loaded) break;
				check(gx.utils.TimeTools.nowSeconds() < deadline, "Runtime loading makes bounded progress");
				Sys.sleep(.001);
			}
		}
		function compare():Void
		{
			for (i in 0...images.length) { images[i].texture = sources[i]; images[i].width = images[i].height = 64; }
			runtime.renderToTexture(target, root, new Matrix(), 1, true, 0x112233, 1);
			var actual = runtime.context.captureRenderTarget(target.renderTarget);
			for (i in 0...images.length) { images[i].texture = eager[i]; images[i].width = images[i].height = 64; }
			runtime.renderToTexture(target, root, new Matrix(), 1, true, 0x112233, 1);
			var reference = runtime.context.captureRenderTarget(target.renderTarget);
			for (y in 0...64) for (x in 0...192)
				check(reference.getPixel32(x, y) == actual.getPixel32(x, y), "Engine rows match eager image pixels/alpha at " + x + "," + y
					+ " expected=" + StringTools.hex(reference.getPixel32(x, y), 8) + " actual=" + StringTools.hex(actual.getPixel32(x, y), 8));
			actual.dispose(); reference.dispose();
			for (i in 0...images.length) images[i].texture = sources[i];
		}
		try
		{
			check(assets.enabled && runtime.textureStreamDefaults != null && runtime.textureStreamDefaults.pngRowUploads, "Engine installs native stream defaults");
			check(queue.entries.length == 0, "Isolated fixture starts without another loading owner");
			var paths:Array<String> = [], named = Sys.getEnv("GX_TEXTURE_BENCHMARK_MANIFEST");
			if (named != null && named != "")
			{
				var manifest:Dynamic = haxe.Json.parse(sys.io.File.getContent(named));
				for (dataset in (cast manifest.datasets:Array<Dynamic>))
					if (dataset.id == "equipment102") { paths.push(dataset.items[0].source); paths.push(dataset.items[1].source); }
					else if (dataset.id == "background1024") paths.push(dataset.items[0].source);
			}
			else for (size in [102, 96, 1024])
			{
				var path = haxe.io.Path.join([Sys.getCwd(), ".tmp-loading-" + size + "-" + Date.now().getTime() + ".png"]);
				written.push(path); paths.push(path);
				sys.io.File.saveBytes(path, support.PngFixture.encode(size, size, size == 96 ? 3 : 4));
			}
			check(paths.length == 3, "Three source PNGs including a large background");
			var first = new TextureStream(runtime.assets, null, runtime), second = new TextureStream(runtime.assets, null, runtime);
			streams = [first, second];
			blocker = queue.decoderBudget.tryReserve(queue.maxDecoderBytes);
			check(blocker != null, "Shared allowance can be held before registration");
			for (i in 0...paths.length)
			{
				var stream = i == 2 ? second : first, id = "item" + i;
				var texture = stream.addPath(id, paths[i]); sources.push(texture); stream.request(id);
				check(stream.getEntry(id).loadPath == "png-rows", "Default selects bounded PNG rows without stream configuration");
				var image = new Image(texture); image.x = i * 64; image.width = image.height = 64; images.push(image); root.addChild(image);
				eager.push(Texture.fromFile(paths[i])); eager[i].data.automaticBatching = false;
			}
			for (ticket in queue.entries) check(ticket.backgroundDecode == assets.loadingOptions.backgroundPngDecode,
				"Native queue honors the engine's configured CPU execution path");
			advance(); advance(); check(first.residentCount + second.residentCount == 0 && queue.lastDecoderStarts == 0, "Busy allowance yields without eager fallback");
			blocker.release(); blocker = null; awaitLoaded();
			check(queue.decoderAllocatedBytes == 0, "Completed originals release decoder memory"); compare();
			// Independent streams retain stable wrappers across context generation recovery.
			runtime.context.invalidate(); runtime.context.getMaxBatchTextureSlots(); advance(); awaitLoaded();
			check(first.getEntry("item0").texture == sources[0] && second.getEntry("item2").texture == sources[2], "Recovery retains source identity across streams"); compare();
			var explicit = new TextureStream(runtime.assets, new TextureStreamOptions(), runtime); streams.push(explicit);
			var count = queue.entries.length; explicit.addPath("inline", paths[0]); explicit.request("inline");
			check(!explicit.options.pngRowUploads && queue.entries.length == count, "Explicit stream options keep out of the engine's queue");
			// Lime reads the whole picture on a thread and gives it back as it updates
			var app = lime.app.Application.current, deadline = gx.utils.TimeTools.nowSeconds() + 10;
			while (explicit.residentCount == 0 && gx.utils.TimeTools.nowSeconds() < deadline) { app.onUpdate.dispatch(16); Sys.sleep(.001); }
			check(explicit.residentCount == 1 && explicit.getEntry("inline").lastError == null, "Explicit stream options load the whole picture");
			var cancel = new TextureStream(runtime.assets, null, runtime); cancel.addPath("cancel", paths[2]); cancel.request("cancel");
			advance(); cancel.dispose(); advance();
			assets.enabled = false;
			check(runtime.textureStreamDefaults == null && runtime.textureUploads == queue, "Engine opt-out restores defaults without destroying shared work");
			check(first.options.pngRowUploads, "Existing streams retain accepted configuration after opt-out"); compare();
		}
		catch (error:Dynamic) errors.push(Std.string(error));
		if (blocker != null) blocker.release();
		root.dispose(); for (stream in streams) stream.dispose();
		for (texture in eager) texture.dispose(); target.dispose();
		queue.advance();
		var cleanupDeadline = gx.utils.TimeTools.nowSeconds() + 5;
		while (queue.decoderAllocatedBytes > 0 && gx.utils.TimeTools.nowSeconds() < cleanupDeadline) { queue.advance(); Sys.sleep(.001); }
		if (queue.pendingBytes != 0 || queue.residentBytes != 0 || queue.decoderAllocatedBytes != 0) errors.push("Runtime queue did not drain after stream disposal");
		for (path in written) if (sys.FileSystem.exists(path)) sys.FileSystem.deleteFile(path);
		assets.enabled = savedEnabled; runtime.invalidateRenderStateCache();
		return {success:errors.length == 0, assertions:checks, errors:errors, maxUploadBytes:maxUpload,
			maxDecoderStarts:maxStarts, peakDecoderBytes:queue.peakDecoderBytes, milliseconds:(gx.utils.TimeTools.nowSeconds() - started) * 1000};
		#else
		throw "Native loading oracle requires files and CPU workers";
		#end
	}
}
