package;

import gx.assets.IAssetByteSource;
import gx.textures.PngRowDecoder;
import gx.textures.PngTextureRowSource;
import gx.textures.Texture;
import gx.textures.TextureData;
import gx.textures.TextureDecoderBudget;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import support.PngFixture;
import support.PngFixture.PngSource;

/** Real PNG readers and normal engine policy; the adapter is deliberately not a GPU. */
@:access(gxe.assets._internal.ResidencyCoordinator)
class PngTextureResidencySmoke {
	static var checks = 0;
	static function check(value:Bool, message:String):Void { checks++; if (!value) throw message; }
	public static function main():Void { @:privateAccess StreamedTextureResidencySmoke.main(); run(); }
	public static function run():Void {
		if (!PngRowDecoder.supported) return;
		for (kind in ["promote", "busy", "cancel", "corrupt", "mixed-first", "mixed-last"]) {
			var options = new AssetResidencyOptions();
			options.minimumAgeSeconds = 0; options.minimumUsedFrames = 1; options.requireBatchBenefitEvidence = false;
			options.maintenanceMilliseconds = 60000; options.maxPromotionBytesPerFrame = 64; options.adaptiveUploadBudget = false;
			options.migrationEnabled = false;
			var first = new PngOwner(), second = new PngOwner(first.budget, kind == "corrupt");
			var retained = Texture.fromPixels(16, 16, PngFixture.pixels(16, 16), false);
			var sources = kind == "mixed-first" ? [retained, first.texture] : kind == "mixed-last" ? [first.texture, retained] : [first.texture, second.texture];
			var context = new ResidencyPreparationFixture(), manager = new ResidencyCoordinator(options);
			var blocker = kind == "busy" ? first.budget.tryReserve(first.budget.limit) : null;
			for (i in 0...100) {
				for (source in sources) manager.observeTexture(source);
				manager.advance(i * .1, true, 4096, context, context, context);
				check(manager.stats.lastPreparedUploadBytes <= 64, "PNG shares normal transfer pacing");
				check(first.budget.reservedBytes <= first.budget.limit, "PNG shares one decoder allowance");
				if (blocker != null && i == 8) {
					check(first.inputs.length == 0 && second.inputs.length == 0, "busy memory opens no files");
					check(manager.stats.promoted == 0 && manager.stats.preparationFailures == 0, "busy memory yields, not failure/retry");
					blocker.release(); blocker = null;
				}
				if (kind == "cancel" && first.inputs.length > 0) break;
				if (kind == "corrupt" && manager.stats.preparationFailures > 0) { first.live = false; second.live = false; break; }
			}
			if (kind == "cancel" || kind == "corrupt") check(manager.stats.promoted == 0, "incomplete/invalid pixels never publish");
			else {
				check(manager.stats.promoted == 2, "compatible PNG and retained members promote regardless of ordering");
				check(first.inputs.length == 1 && first.inputs[0].closed == 1, "one source open, one close across yields");
				check(first.budget.reservedBytes == 0, "completion releases decoder allowance");
				check(first.texture.data.placement.valid, "PNG publishes through normal placement");
				first.live = false; check(!first.texture.data.placement.valid, "producer revocation declines placement immediately");
			}
			manager.close(); check(first.budget.reservedBytes == 0, "cancel/error releases active reader reservation");
			check(!first.texture.data.disposed, "batch policy never owns original source");
			for (owner in [first, second]) { for (input in owner.inputs) check(input.closed == 1, "every opened PNG input closes"); owner.texture.dispose(); }
			retained.dispose();
		}
		trace('PngTextureResidencySmoke: $checks checks passed');
	}
}

@:access(gx.textures.TextureData)
private class PngOwner {
	public var texture:Texture;
	public var live:Bool = true;
	public var budget:TextureDecoderBudget;
	public var inputs:Array<PngSource> = [];
	public function new(?budget:TextureDecoderBudget, corrupt:Bool = false) {
		var bytes = PngFixture.encode(16, 16, 4, 17), probe = new PngRowDecoder(new PngSource(bytes));
		var spec = probe.spec, required = probe.scratchBytes; probe.close();
		this.budget = budget != null ? budget : new TextureDecoderBudget(required);
		if (corrupt) bytes.set(bytes.length - 1, bytes.get(bytes.length - 1) ^ 1);
		var data = new TextureData(16, 16, null, false); data.uploadOnly = true; data.uploadSpec = spec;
		data.rowSource = new PngTextureRowSource(spec, required, this.budget, function(ready, failed) {
			var source = new PngSource(bytes); inputs.push(source); ready(source);
		}, function() return live);
		texture = new Texture(data);
	}
}
