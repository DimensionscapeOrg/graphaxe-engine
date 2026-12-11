package;

import gx.math.Rectangle;
import gx.rendering.ITextureArrayPreparationContext;
import gx.rendering.ITextureArrayRefreshContext;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureArrayPreparationStep;
import gx.textures.TextureData;
import gx.textures._internal.TextureLayerPreparation;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;

@:access(gxe.assets._internal.ResidencyCoordinator)
class AssetRefreshSmoke {
	static var checks = 0;
	static function check(ok:Bool, label:String):Void { checks++; if (!ok) throw label; }
	static function options():AssetResidencyOptions {
		var result = new AssetResidencyOptions(); result.requireBatchBenefitEvidence = false;
		result.minimumAgeSeconds = 0; result.minimumUsedFrames = 1; result.maintenanceMilliseconds = 60000;
		return result;
	}
	static function fixture():Array<Texture> {
		var result = [Texture.fromColor(512,512,0x123456), Texture.fromColor(512,512,0x654321)];
		for (i in 0...result.length) { var texture = result[i], family = new TextureArrayFamily("refresh-source-"+i); family.addTexture(texture); texture.data.allowFamilyPlacement = true; }
		return result;
	}
	static function promote(manager:ResidencyCoordinator, sources:Array<Texture>, context:RefreshContext):Void {
		manager.options.promotionMode=Immediate;
		manager.advance(0,true,4096,context,context); for (source in sources) manager.observeTexture(source);
		manager.advance(.1,true,4096,context,context); manager.advance(.2,true,4096,context,context);
		manager.options.promotionMode=Paced;
	}
	static function changed(source:Texture):Void {
		@:privateAccess source.data.__replacePixels(512,512,haxe.io.Bytes.alloc(512*512*4),source.data.premultipliedAlpha);
	}
	static function dispose(manager:ResidencyCoordinator, sources:Array<Texture>):Void {
		manager.close(); for (source in sources) { if (source.data != null) source.data.arrayFamily.dispose(); source.dispose(); }
	}
	static function main():Void {
		var manager = new ResidencyCoordinator(options()), sources = fixture(), context = new RefreshContext();
		promote(manager,sources,context); check(manager.stats.promoted == 2,"Fixture publishes large borrowed cohort");
		var family = sources[0].data.placement.backing.data.arrayFamily, bytes = manager.stats.residentBytes;
		changed(sources[0]);
		for (step in 0...4) {
			manager.advance(.3+step*.1,true,4096,context,context);
			check(manager.stats.lastRefreshUploadBytes == 262144 && manager.stats.lastPromotionBytes == 262144,"Refresh uploads respect the shared frame budget");
			check(manager.stats.residentBytes == bytes && context.allocated == bytes,"In-place refresh reserves no duplicate cohort allocation");
			check(sources[1].data.placement.valid && sources[1].data.placement.backing.data.arrayFamily == family,"Unchanged peers retain their backing");
			check(sources[0].data.placement.valid == (step == 3),"Only complete layer refresh can republish");
		}
		check(manager.stats.pendingRefreshes == 0,"Completed refresh clears pending state");
		changed(sources[0]); manager.advance(.8,true,4096,context,context);
		check(manager.stats.pendingRefreshes == 1,"Second large update starts a fresh row plan");
		@:privateAccess sources[0].data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("112233FF"));
		for (step in 0...4) manager.advance(.9+step*.1,true,4096,context,context);
		check(sources[0].data.placement.valid && context.restarts == 1,"A mid-upload edit restarts the region rather than publishing mixed revisions");
		changed(sources[0]); context.fail = true; manager.advance(1.4,true,4096,context,context);
		check(!sources[0].data.placement.valid && manager.stats.pendingRefreshes == 1 && manager.stats.preparationFailures == 1,"Failure keeps the original source active");
		var calls = context.calls; manager.advance(1.5,true,4096,context,context);
		check(context.calls == calls,"Failed refresh has a retry delay"); context.fail = false;
		for (step in 0...4) manager.advance(2.5+step*.1,true,4096,context,context);
		check(sources[0].data.placement.valid && manager.stats.pendingRefreshes == 0,"Retry completes without allocating or granting stale placement");
		changed(sources[0]); manager.advance(3,true,4096,context,context);
		sources[0].data.automaticBatching = false; manager.advance(3.1,true,4096,context,context);
		check(sources[0].data.placement == null && sources[1].data.placement.valid && context.cancels == 1,"Opt-out cancels layer work and preserves producer/peer ownership");
		dispose(manager,sources); check(manager.stats.pendingRefreshes == 0,"Close clears refresh bookkeeping");
		manager = new ResidencyCoordinator(options()); sources = fixture(); context = new RefreshContext(); promote(manager,sources,context);
		changed(sources[0]); manager.advance(.3,true,4096,context,context);
		manager.advance(.4,true,4096,context,null);
		check(context.cancels == 1 && manager.stats.pendingRefreshes == 1 && !sources[0].data.placement.valid,"Lost refresh capability releases its marker but keeps unacknowledged pixels unpublished");
		var replacementContext = new RefreshContext();
		for (step in 0...4) manager.advance(.5+step*.1,true,4096,replacementContext,replacementContext);
		check(sources[0].data.placement.valid && manager.stats.pendingRefreshes == 0,"Replacement context must complete its own readiness acknowledgement");
		dispose(manager,sources);
		for (kind in 0...4) {
			manager = new ResidencyCoordinator(options()); sources = fixture(); context = new RefreshContext(); promote(manager,sources,context);
			changed(sources[0]); manager.advance(.3,true,4096,context,context);
			if (kind == 0) sources[0].data.allowFamilyPlacement = false;
			if (kind == 1) { sources[0].data.arrayFamily.dispose(); sources[0].dispose(); }
			if (kind == 2) manager.advance(.4,false,4096,context,context);
			else if (kind == 3) manager.advance(20,true,4096,context,context);
			else manager.advance(.4,true,4096,context,context);
			check(manager.stats.pendingRefreshes == 0 && context.cancels == 1,"Revocation/disposal/capability/idle retirement cancel pending layer work");
			dispose(manager,sources);
		}
		var data = Texture.fromColor(8,8,0), rawFamily = new TextureArrayFamily("refresh-rows"); rawFamily.addTexture(data);
		var plan = new TextureLayerPreparation(data.data,new Rectangle(2,3,3,4));
		check(plan.next(11) == null,"Regional row cost controls the minimum step budget");
		var part = plan.next(24); check(part.x == 2 && part.y == 3 && part.width == 3 && part.height == 2,"Regional row plan retains offsets");
		plan.acknowledge(part); check(plan.rows == 2 && !plan.complete,"Only acknowledged rows advance");
		@:privateAccess data.data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("102030FF"));
		check(!plan.matches(),"Pixel changes invalidate the regional snapshot");
		rawFamily.dispose(); data.dispose(); trace('AssetRefreshSmoke: $checks checks passed');
	}
}

private class RefreshContext implements ITextureArrayPreparationContext implements ITextureArrayRefreshContext {
	public var allocated:Float = 0;
	public var calls = 0;
	public var cancels = 0;
	public var restarts = 0;
	public var fail = false;
	var plans:haxe.ds.ObjectMap<TextureData,TextureLayerPreparation> = new haxe.ds.ObjectMap();
	public function new() {}
	public function prepareTextureArray(family:TextureArrayFamily, maxUploadBytes:Int, ?deadline:Float):TextureArrayPreparationStep {
		// CPU fixture bypasses initial uploads; the separate preparation suite covers them.
		var bytes = family.width*1.0*family.height*family.layerCount*4; allocated += bytes;
		return new TextureArrayPreparationStep(true,0,bytes);
	}
	public function cancelTextureArrayPreparation(family:TextureArrayFamily):Void {}
	public function cancelTextureArrayLayerRefresh(data:TextureData):Void { cancels++; plans.remove(data); }
	public function refreshTextureArrayLayer(data:TextureData, maxBytes:Int):TextureArrayPreparationStep {
		calls++; if (fail) throw "Synthetic refresh failure";
		var plan = plans.get(data);
		if (plan == null || !plan.matches()) {
			if (plan != null) restarts++;
			plan = new TextureLayerPreparation(data,new Rectangle(0,0,data.width,data.height)); plans.set(data,plan);
		}
		var part = plan.next(maxBytes), bytes = 0;
		if (part != null) { bytes = Std.int(part.width*part.height*4); plan.acknowledge(part); }
		if (plan.complete) plans.remove(data);
		return new TextureArrayPreparationStep(plan.complete,bytes);
	}
}
