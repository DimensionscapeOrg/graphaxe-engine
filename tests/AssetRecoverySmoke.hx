package;

import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;

@:access(gxe.assets._internal.ResidencyCoordinator)
class AssetRecoverySmoke {
	static var checks=0;
	static function check(value:Bool,label:String):Void {checks++;if(!value)throw label;}
	static function options():AssetResidencyOptions {
		var opts=new AssetResidencyOptions();opts.minimumAgeSeconds=0;opts.minimumUsedFrames=1;
		opts.requireBatchBenefitEvidence=false;opts.migrationEnabled=false;opts.maintenanceMilliseconds=60000;
		opts.minimumTreeOccupancy=.1;opts.idleSeconds=100;opts.promotionMode=Immediate;return opts;
	}
	static function advance(manager:ResidencyCoordinator,context:ResidencyPreparationFixture,sources:Array<Texture>,time:Float,arrays:Bool):Void {
		for(source in sources)manager.observeTexture(source);
		manager.advance(time,arrays,4096,context,context,context);
	}
	static function recover(arrays:Bool):Void {
		var opts=options(),context=new ResidencyPreparationFixture(),manager=new ResidencyCoordinator(opts);
		var sources=[Texture.fromColor(8,8,1),Texture.fromColor(arrays ? 8 : 16,8,2)];
		advance(manager,context,sources,0,arrays);advance(manager,context,sources,.1,arrays);
		check(manager.stats.promoted==2,"Initial managed generation");
		var old=sources[0].data.placement,bytes=manager.stats.residentBytes;
		advance(manager,context,sources,.2,arrays);
		check(sources[0].data.placement==old && manager.stats.contextResets==0,"Stable generation has no retirement or rebuild");
		opts.promotionMode=Paced;opts.maxPromotionBytesPerFrame=128;opts.maxCpuCopyBytesPerFrame=128;
		context.invalidate();advance(manager,context,sources,.3,arrays);
		check(manager.stats.contextResets==1 && manager.stats.recoveryRetirements==1,"Lost cohort retired exactly once");
		check(!old.valid && sources[0].data.placement==null && sources[1].data.placement==null,"Both sources fall back before partial recovery");
		check(manager.stats.lastPromotionBytes<=128 && manager.stats.lastCpuCopyBytes<=128,"Reset obeys shared quotas");
		check(manager.stats.promoted==0 && manager.stats.residentBytes<=bytes,"Lost storage is not double-reserved");
		for(i in 0...100) {
			advance(manager,context,sources,.4+i*.01,arrays);
			check(manager.stats.lastPromotionBytes<=128 && manager.stats.lastCpuCopyBytes<=128,"Every recovery slice stays bounded");
			check((sources[0].data.placement==null)==(sources[1].data.placement==null),"Whole-generation publication stays atomic");
			if(manager.stats.promoted==2)break;
		}
		check(manager.stats.promoted==2 && sources[0].data.placement.valid,"Recovered generation ready before publication");
		check(sources[0].data.placement!=old && manager.stats.residentBytes==bytes,"New generation replaces lost identity without growth");
		check(manager.stats.contextResets==1,"Recovery steps do not recount reset");
		var replacement=new ResidencyPreparationFixture();advance(manager,replacement,sources,2,arrays);
		check(manager.stats.contextResets==2 && sources[0].data.placement==null,"Different adapter invalidates old GPU readiness");
		manager.close();check(manager.stats.residentBytes==0,"Close cancels unpublished recovery reservations");
		for(source in sources){check(!source.data.disposed,"Original source ownership preserved");source.dispose();}
	}
	static function main():Void {
		recover(true);recover(false);
		var opts=options(),context=new ResidencyPreparationFixture(),manager=new ResidencyCoordinator(opts);
		var sources=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2)];
		var authored=[new TextureArrayFamily("recovery-source-a"),new TextureArrayFamily("recovery-source-b")];
		for(i in 0...2){authored[i].addTexture(sources[i]);sources[i].data.allowFamilyPlacement=true;}
		advance(manager,context,sources,0,true);advance(manager,context,sources,.1,true);
		var backing=sources[0].data.placement.backing.data.arrayFamily;
		var raw=new gx.rendering.BatchTextureInfo(gx.rendering.TextureBatchMode.TEXTURE_ARRAY);raw.arrayFamily=backing;
		manager.observeRawTextureBindings(raw);context.invalidate();advance(manager,context,sources,.2,true);
		check(manager.stats.recoveryPinnedSkips==1 && manager.stats.recoveryRetirements==0,"Raw binding retains exact managed family identity");
		check(sources[0].data.placement.backing.data.arrayFamily==backing,"No partial staged upload of pinned raw family");
		for(i in 0...2)check(sources[i].data.arrayFamily==authored[i],"Authored family remains untouched");
		manager.close();for(i in 0...2){authored[i].dispose();sources[i].dispose();}
		opts=options();opts.promotionMode=Paced;context=new ResidencyPreparationFixture();manager=new ResidencyCoordinator(opts);
		sources=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2)];
		advance(manager,context,sources,0,true);advance(manager,context,sources,.1,true);
		check(manager.stats.pendingPreparationBytes>0,"Unpublished work exists before reset");
		context.invalidate();advance(manager,context,sources,.2,true);
		check(manager.stats.pendingPreparationBytes==0 && manager.stats.residentBytes==0,"Reset cancels unpublished work without leaking reservations");
		check(manager.stats.preparationFailures==0 && sources[0].data.placement==null,"Lost preparation is cancellation, not failed publication");
		manager.close();for(source in sources)source.dispose();
		// Old ordered evidence must not admit another generation on a reset device.
		opts=options();opts.requireBatchBenefitEvidence=true;context=new ResidencyPreparationFixture();manager=new ResidencyCoordinator(opts);
		sources=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2)];
		for(i in 0...2){advance(manager,context,sources,i*.1,true);manager.textureCapacityReached(sources,1,1);}
		check(manager.stats.benefitWindows>0,"Evidence existed on the old device");
		context.invalidate();advance(manager,context,sources,.3,true);
		check(manager.stats.benefitWindows==0 && manager.stats.promoted==0 && manager.stats.pendingPreparationBytes==0,"Reset cannot spend stale benefit evidence");
		for(i in 0...4)advance(manager,context,sources,.4+i*.01,true);
		check(manager.stats.promoted==0 && manager.stats.pendingPreparationBytes==0,"Warm sources alone do not bypass fresh-pressure admission");
		manager.close();for(source in sources)source.dispose();
		trace("AssetRecoverySmoke: "+checks+" checks passed");
	}
}
