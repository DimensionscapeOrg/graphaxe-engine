package;

import gx.assets._internal.FileAssetSource;
import gx.display.BitmapData;
import gx.display.Image;
import gx.display.Sprite;
import gx.events.Event;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureUploadQueue;
import gx.textures.TextureUploadQueue.TextureUploadTicket;
import gx.textures.TextureWorkExecutor;
import gx.utils.TimeTools;

/** Native, opt-in, real ENTER_FRAME comparison. Same files/quotas and real GL, no sleeps,
 * synthetic clock, GPU finish, per-frame readbacks or changed application frame cap.
 * Reference validation/setup/cleanup are excluded from measured loading boundaries.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
class PngRowFrameProfile extends Sprite {
	#if ((cpp || neko) && !macro)
	var gl:gx._internal.lime.rendering.GLRenderContext;
	var executor:TextureWorkExecutor;
	var queue:TextureUploadQueue;
	var tickets:Array<TextureUploadTicket>;
	var items:Array<Dynamic> = [];
	var images:Array<Image> = [];
	var placeholder:Texture;
	var target:gx.textures.RenderTexture;
	var reference:BitmapData;
	var painter = new Painter();
	var scene = new Sprite();
	// First pair warms both paths. The measured pairs alternate their order.
	var order = [false, true, true, false, false, true, true, false];
	var trial:Int = 0;
	var phase:Int = 0;
	var started:Float;
	var previous:Float;
	var loadedAt:Float;
	var registration:Float;
	var frameTimes:Array<Float>;
	var advances:Array<Float>;
	var trials:Array<Dynamic> = [];
	var errors:Array<String> = [];
	var result:Dynamic;
	var viewWidth:Int = 512;
	var viewHeight:Int;
	var liveFrames:Int = 0;
	var owner:GraphaxeRuntime;
	public function new(owner:GraphaxeRuntime) {
		super(); this.owner = owner; gl = cast owner.context; addChild(scene);
		var path = Sys.getEnv("GX_TEXTURE_BENCHMARK_MANIFEST");
		if (path == null) throw "Set GX_TEXTURE_BENCHMARK_MANIFEST for the PNG frame profile.";
		var manifest:Dynamic = haxe.Json.parse(sys.io.File.getContent(path));
		for (dataset in (cast manifest.datasets:Array<Dynamic>))
			if (dataset.id == "equipment102" || dataset.id == "background1024")
				for (item in (cast dataset.items:Array<Dynamic>)) items.push(item);
		if (items.length == 0) throw "PNG frame profile has no equipment/background inputs.";
		for (item in items) if (haxe.crypto.Sha256.make(sys.io.File.getBytes(item.source)).toHex() != item.sha256)
			throw "Frame profile source changed: " + item.source;
		viewHeight = Std.int(Math.ceil(items.length / 8)) * 64;
		target = owner.createRenderTexture(viewWidth, viewHeight, true, false, 1);
		var eager:Array<Texture> = [];
		for (i in 0...items.length) {
			var texture = Texture.fromFile(items[i].source, options()); texture.data.automaticBatching = false; eager.push(texture);
			var image = new Image(texture); image.x = (i % 8) * 64; image.y = Std.int(i / 8) * 64;
			image.width = image.height = 64; images.push(image); scene.addChild(image);
		}
		draw(); reference = gl.captureRenderTarget(target.renderTarget);
		var pixel = new BitmapData(1, 1, true, 0xFF193547); placeholder = Texture.fromBitmapData(pixel); pixel.dispose(); placeholder.data.automaticBatching = false;
		for (image in images) { image.texture = placeholder; image.width = image.height = 64; }
		for (texture in eager) texture.dispose();
		executor = new TextureWorkExecutor(1, 8);
		addEventListener(Event.ENTER_FRAME, tick);
	}
	function options():TextureOptions return new TextureOptions(1, false, false);
	function draw():Void painter.renderToTarget(scene, gl, target.renderTarget, viewWidth, viewHeight, new Matrix(), 1, 0x193547, 1, true);
	function tick(_:Event):Void {
		liveFrames++;
		try {
			if (phase == 0) { begin(); phase = 1; return; }
			if (phase == 2) { finishTrial(); return; }
			var now = TimeTools.nowSeconds(); frameTimes.push((now - previous) * 1000); previous = now;
			var start = TimeTools.nowSeconds(); queue.advance(); advances.push((TimeTools.nowSeconds() - start) * 1000);
			if (queue.lastUploadedBytes > 262144 || queue.decoderAllocatedBytes > 1048576 || queue.lastDecoderStarts > 1)
				throw "Loading exceeded configured memory/upload/startup limits.";
			var complete = true;
			for (ticket in tickets) { if (ticket.cancelled) throw "PNG frame profile load failed."; if (!ticket.ready) complete = false; }
			if (complete) { loadedAt = TimeTools.nowSeconds(); phase = 2; }
			if (TimeTools.nowSeconds() - started > 30) throw "PNG frame profile timed out.";
		} catch (error:Dynamic) { errors.push(Std.string(error)); finish(); }
	}
	function begin():Void {
		queue = new TextureUploadQueue(function() return gl, gl.isFrameActive, null, 262144, 262144,
			134217728, 256, 65536, 1048576, null, 1, order[trial] ? executor : null, 65536);
		tickets = []; frameTimes = []; advances = []; started = TimeTools.nowSeconds(); previous = started;
		for (i in 0...items.length) {
			var image = images[i];
			tickets.push(queue.enqueuePng(new FileAssetSource(items[i].source), options(), function(ticket) {
				ticket.texture.data.automaticBatching = false; image.texture = ticket.texture; image.width = image.height = 64;
			}, function(error) errors.push(Std.string(error))));
		}
		registration = (TimeTools.nowSeconds() - started) * 1000;
		for (ticket in tickets) if (ticket.backgroundDecode != order[trial]) throw "Requested CPU execution path was not selected.";
	}
	function finishTrial():Void {
		// Outside the recorded interval: final pixels vs the eager reference, then retire all leases.
		draw(); var actual = gl.captureRenderTarget(target.renderTarget), parity = true;
		for (y in 0...viewHeight) for (x in 0...viewWidth) if (actual.getPixel32(x, y) != reference.getPixel32(x, y)) parity = false;
		actual.dispose(); if (!parity) errors.push("Eager/row final pixels differ.");
		if (queue.decoderAllocatedBytes != 0) errors.push("Completed load retains a decoder reservation.");
		trials.push({background:order[trial], warmup:trial < 2, frames:advances.length,
			loadMilliseconds:(loadedAt - started) * 1000, registrationMilliseconds:registration,
			advanceMilliseconds:distribution(advances), frameIntervalMilliseconds:distribution(frameTimes),
			peakDecoderBytes:queue.peakDecoderBytes, uploadBufferBytes:queue.peakStagingBytes, pixelParity:parity});
		for (image in images) { image.texture = placeholder; image.width = image.height = 64; }
		queue.dispose(); queue = null; tickets = null;
		trial++; phase = 0;
		if (trial == order.length) finish();
	}
	function finish():Void {
		removeEventListener(Event.ENTER_FRAME, tick);
		result = {complete:true, success:errors.length == 0 && trial == order.length, errors:errors,
			renderer:gl.contextRendererSummary, version:gl.contextVersionSummary, profile:gl.getGraphicsProfileSummary(),
			items:items.length, warmupTrials:2, measuredTrials:6, liveFrames:liveFrames,
			cache:"Warm OS/process; SHA verification and eager reference before trials",
			clock:"Actual ENTER_FRAME wall intervals; no synthetic frame clock or frame-cap change",
			gpuTiming:false, readbacksDuringMeasuredFrames:false, trials:trials,
			limits:{workers:1, pendingTasks:8, decoderBytes:1048576, workerStripBytes:65536, uploadBytesPerStep:262144, decoderStartsPerStep:1}};
	}
	static function distribution(values:Array<Float>):Dynamic {
		var sorted = values.copy(); sorted.sort(function(a, b) return a < b ? -1 : a > b ? 1 : 0);
		function percentile(p:Float):Float return sorted.length == 0 ? 0 : sorted[Std.int(Math.ceil(sorted.length * p)) - 1];
		return {samples:sorted.length, median:percentile(.5), p95:percentile(.95), p99:percentile(.99), max:percentile(1)};
	}
	public function snapshot():Dynamic return result != null ? result : {complete:false, trial:trial, background:order[trial], phase:phase, liveFrames:liveFrames};
	override public function dispose():Void {
		removeEventListener(Event.ENTER_FRAME, tick);
		if (queue != null) queue.dispose();
		super.dispose(); for (resource in [placeholder, target]) if (resource != null) resource.dispose();
		if (reference != null) reference.dispose(); if (executor != null) executor.shutdown();
	}
	#else
	public function new(owner:GraphaxeRuntime) { super(); throw "Native PNG frame profile is unavailable."; }
	public function snapshot():Dynamic return null;
	#end
}
