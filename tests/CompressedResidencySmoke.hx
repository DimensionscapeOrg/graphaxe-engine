package;

import gx.assets.BytesAssetSource;
import gx.textures.Texture;
import gx.textures.TextureData;
import gx.textures.TextureArrayFamily;
import gx.textures.TexturePayloadSnapshot;
import gx.textures.CompressedTextureData.CompressedTextureLevel;
import gx.textures._internal.TextureArrayPreparation;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import support.Ktx2Fixture;

/** CPU policy/lifecycle checks. The independent native oracle verifies actual GL bytes and draws. */
@:access(gxe.assets._internal.ResidencyCoordinator)
@:access(gx.textures.TextureData)
class CompressedResidencySmoke {
	static var checks=0;
	static function check(value:Bool,label:String):Void {checks++;if(!value)throw label;}
	static function rejects(action:Void->Void,label:String):Void {var failed=false;try action() catch(_:Dynamic)failed=true;check(failed,label);}
	static function texture(phase=0,levels=4,srgb=false):Texture return Texture.fromKtx2Bytes(Ktx2Fixture.bc7Colors(16,16,levels,srgb,phase));
	static function opts():AssetResidencyOptions {
		var value=new AssetResidencyOptions();value.minimumAgeSeconds=0;value.minimumUsedFrames=1;value.maintenanceMilliseconds=60000;
		value.requireBatchBenefitEvidence=false;value.migrationEnabled=false;value.adaptiveUploadBudget=false;
		value.maxPromotionBytesPerFrame=64;value.preparationRetrySeconds=.01;return value;
	}
	static function step(manager:ResidencyCoordinator,sources:Array<Texture>,context:ResidencyPreparationFixture,at:Float,arrays=true):Void {
		for(source in sources)manager.observeTexture(source);manager.advance(at,arrays,4096,context,context,context);
		check(manager.stats.lastPromotionBytes<=manager.options.maxPromotionBytesPerFrame,"shared compressed upload quota");
	}
	static function main():Void {
		var a=texture(),b=texture(1),row=TexturePayloadSnapshot.firstRowBytes(a.data),bytes=a.data.compressed.totalBytes;
		check(bytes==352 && row==64,"block/mip bytes, not an RGBA estimate");
		var family=new TextureArrayFamily("compressed-plan");family.addTexture(a);family.addTexture(b);
		var plan=new TextureArrayPreparation(family);check(plan.byteLength==704 && plan.minimumRowBytes==64,"all compressed levels/layers reserved");
		check(plan.next(63)==null,"block rows never exceed a too-small budget");
		var uploaded=0,parts=0;
		while(!plan.complete) {
			var part=plan.next(71);check(part!=null && part.byteLength<=71,"odd budget cannot split block rows");
			check(part.bytes==part.data.compressed.levels[part.level].bytes,"plan borrows compressed buffers");
			uploaded+=part.byteLength;parts++;plan.acknowledge(part);
		}
		check(uploaded==704 && parts==14,"every mip of both layers acknowledged once");
		family.dispose();a.dispose();b.dispose();
		var options=opts(),manager=new ResidencyCoordinator(options),context=new ResidencyPreparationFixture(),sources=[texture(),texture(1)];
		step(manager,sources,context,0);check(manager.stats.pendingPreparationBytes==704,"compressed cohort reservation");
		for(i in 1...25)step(manager,sources,context,i*.1);
		check(manager.stats.promoted==2 && manager.stats.residentBytes==704,"compressed promotion completed under shared quotas");
		check(sources[0].data.arrayFamily==null && sources[0].data.placement.valid,"original identity/membership retained");
		var backing=sources[0].data.placement.backing.data;
		check(backing.compressed==sources[0].data.compressed && backing.pixels==null,"no decode or duplicate block copy");
		var memory=manager.inspectMemory(null);check(memory.sourceCpuBytes==704 && memory.managedCpuBytes==0,"borrowed blocks deduplicated in CPU diagnostics");
		sources[0].data.__markContentUpdated();check(!sources[0].data.placement.valid,"compressed source edit invalidates placement immediately");
		step(manager,sources,context,3);check(sources[0].data.placement==null && manager.stats.pendingRefreshes==0,"changed compressed member retires instead of RGBA refresh");
		check(!sources[0].data.disposed,"retirement cannot dispose source");manager.close();for(source in sources)source.dispose();
		// Format, mip-count, alpha and size differences never enter one array or a raw atlas fallback.
		options=opts();manager=new ResidencyCoordinator(options);context=new ResidencyPreparationFixture();
		sources=[texture(),texture(0,4,true),texture(0,1),Texture.fromColor(16,16,0x123456)];
		for(i in 0...10)step(manager,sources,context,i*.1);
		check(manager.stats.promoted==0 && manager.stats.residentBytes==0,"incompatible layouts remain original");manager.close();for(source in sources)source.dispose();
		for(arrays in [false,true]) {
			manager=new ResidencyCoordinator(opts());context=new ResidencyPreparationFixture();context.compressedSupported=false;sources=[texture(),texture(1)];
			for(i in 0...10)step(manager,sources,context,i*.1,arrays);
			check(context.calls==0 && manager.stats.residentBytes==0 && manager.stats.preparationFailures==0,"unsupported compressed transport has no allocations, failures or atlas decode");
			manager.close();for(source in sources)source.dispose();
		}
		manager=new ResidencyCoordinator(opts());context=new ResidencyPreparationFixture();sources=[texture(),texture(1)];
		step(manager,sources,context,0);step(manager,sources,context,.1);
		var payload=sources[0].data.compressed,old=payload.levels[0];
		payload.levels[0]=new CompressedTextureLevel(old.width,old.height,old.bytes.sub(0,old.bytes.length));
		step(manager,sources,context,.2);check(manager.stats.promoted==0 && manager.stats.pendingPreparationBytes==0,"level-buffer replacement cancels unpublished work even without revision");
		manager.close();for(source in sources)source.dispose();
		// A callback after driver acknowledgement must not bless a newly changed original source.
		options=opts();options.maxPromotionBytesPerFrame=4096;manager=new ResidencyCoordinator(options);context=new ResidencyPreparationFixture();sources=[texture(),texture(1)];
		context.onReady=function()sources[0].data.__markContentUpdated();
		for(i in 0...4)step(manager,sources,context,i*.1);
		check(manager.stats.promoted==0 && manager.stats.residentBytes==0,"post-ack mutation cancels publication atomically");manager.close();for(source in sources)source.dispose();
		// Recovery reuses the ordinary scheduler and never takes ownership of originals.
		manager=new ResidencyCoordinator(options);context=new ResidencyPreparationFixture();sources=[texture(),texture(1)];
		for(i in 0...5)step(manager,sources,context,i*.1);check(manager.stats.promoted==2,"recovery baseline");
		context.invalidate();step(manager,sources,context,.5);check(manager.stats.contextResets==1 && manager.stats.promoted==0,"lost compressed storage retired");
		for(i in 6...12)step(manager,sources,context,i*.1);check(manager.stats.promoted==2 && manager.stats.residentBytes==704,"complete compressed recovery via paced admission");
		manager.close();for(source in sources)source.dispose();
		// Compaction retains all mip levels and accounts for the old/new overlap.
		options=opts();options.maxPromotionBytesPerFrame=4096;options.promotionMode=Immediate;
		options.minimumMigrationAgeSeconds=0;options.minimumCompactionBytes=1;options.migrationIntervalSeconds=.01;
		manager=new ResidencyCoordinator(options);context=new ResidencyPreparationFixture();sources=[for(i in 0...6)texture(i%3)];
		for(i in 0...4)step(manager,sources,context,i*.1);check(manager.stats.promoted==6,"compaction baseline");
		for(i in 2...6)sources[i].data.automaticBatching=false;
		step(manager,sources,context,.5);options.migrationEnabled=true;
		for(i in 6...20)step(manager,sources,context,i*.1);
		check(manager.stats.migrations>0 && manager.stats.residentBytes==704,"compressed sparse cohort compacts without decoding");
		check(manager.stats.peakReservedBytes>=2816 && sources[0].data.placement.backing.data.compressed.levels.length==4,"old/new reservation overlap and mip chain preserved");
		manager.close();for(source in sources)source.dispose();
		trace('CompressedResidencySmoke: $checks checks passed');
	}
}
