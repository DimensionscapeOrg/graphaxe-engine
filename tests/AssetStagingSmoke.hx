package;

import gx.textures.Texture;
import gxe.assets.AssetResidencyOptions;
import gxe.assets.AssetPromotionMode;
import gxe.assets._internal.ResidencyCoordinator;

@:access(gxe.assets._internal.ResidencyCoordinator)
class AssetStagingSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function opts():AssetResidencyOptions {
		var result=new AssetResidencyOptions();result.minimumAgeSeconds=0;result.minimumUsedFrames=1;
		result.requireBatchBenefitEvidence=false;result.migrationEnabled=false;result.maintenanceMilliseconds=60000;
		result.adaptiveUploadBudget=false;return result;
	}
	static function step(manager:ResidencyCoordinator,sources:Array<Texture>,context:ResidencyPreparationFixture,at:Float,arrays=true):Void {
		for(source in sources)manager.observeTexture(source);manager.advance(at,arrays,4096,context,context,context);
	}
	static function main():Void {
		var facade=new gxe.assets.AssetResidency();check(facade.promotionMode==AssetPromotionMode.Paced,"Public default is paced");
		facade.promotionMode=Immediate;facade.enabled=false;check(facade.options.promotionMode==Immediate,"Toggle retained while detached/disabled");
		var threw=false;try facade.promotionMode=cast "broken" catch(_:Dynamic)threw=true;check(threw,"Invalid public mode rejected");
		for(producer in [false,true]) {
			var options=opts(),manager=new ResidencyCoordinator(options),context=new ResidencyPreparationFixture();
			var sources=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2)];
			var originals:Array<gx.textures.TextureArrayFamily>=[];
			if(producer)for(i in 0...2){var family=new gx.textures.TextureArrayFamily('source-$i');family.addTexture(sources[i]);sources[i].data.allowFamilyPlacement=true;originals.push(family);}
			step(manager,sources,context,0);check(manager.stats.promoted==0 && context.calls==0,"Admission never publishes or uploads even a tiny cohort");
			step(manager,sources,context,.1);check(manager.stats.promoted==0 && context.calls==0,"CPU metadata is a separate preparation step");
			step(manager,sources,context,.2);check(manager.stats.promoted==0 && context.allocations==1 && context.uploads==0,"Allocation-only boundary keeps originals active");
			step(manager,sources,context,.3);check(manager.stats.promoted==2 && context.uploads==1,"Upload readiness publishes complete cohort");
			check(sources[0].data.placement.valid && sources[0].data.placement.backing.data.arrayFamily==sources[1].data.placement.backing.data.arrayFamily,"Shared prepared array with stable source identity");
			check(sources[0].data.arrayFamily==(producer ? originals[0] : null),"Never takes ownership of original family membership");
			manager.close();for(source in sources)source.dispose();for(family in originals)family.dispose();
		}
		var options=opts(),manager=new ResidencyCoordinator(options),context=new ResidencyPreparationFixture();
		var sources=[Texture.fromColor(17,10,0x123456),Texture.fromColor(10,17,0x654321)];options.maxCpuCopyBytesPerFrame=128;options.maxPromotionBytesPerFrame=256;
		for(i in 0...80) {
			step(manager,sources,context,i*.01,false);
			check(manager.stats.lastCpuCopyBytes<=128 && manager.stats.lastPreparedUploadBytes<=256,"Tree copy and upload quotas independent");
			if(manager.stats.promoted==2)break;
		}
		check(manager.stats.promoted==2 && context.allocations==1,"No-array tree becomes GPU-ready before publication");
		var placement=sources[0].data.placement,page=placement.backing.data,x=Std.int(placement.offsetU*page.width),y=Std.int(placement.offsetV*page.height);
		for(py in -1...sources[0].data.height+1)for(px in -1...sources[0].data.width+1)for(channel in 0...4) {
			var sx=Std.int(Math.max(0,Math.min(sources[0].data.width-1,px))),sy=Std.int(Math.max(0,Math.min(sources[0].data.height-1,py)));
			check(page.pixels.get(((y+py)*page.width+x+px)*4+channel)==sources[0].data.pixels.get((sy*sources[0].data.width+sx)*4+channel),"Incremental packing preserves source and extrusion pixels");
		}
		@:privateAccess sources[0].data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("10203040"));
		for(i in 80...180){step(manager,sources,context,i*.01,false);if(sources[0].data.placement.valid)break;}
		check(sources[0].data.placement.valid && sources[0].data.placement.backing!=placement.backing && manager.stats.treeRefreshes==1,"Dirty tree prepares independent generation while peers stay drawable");
		manager.close();for(source in sources)source.dispose();
		// Explicit immediate work ignores pacing but retains the same checks and allocation boundary.
		options=opts();options.promotionMode=Immediate;options.maintenanceMilliseconds=.000001;options.maxPromotionBytesPerFrame=1;
		manager=new ResidencyCoordinator(options);context=new ResidencyPreparationFixture();sources=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2),Texture.fromColor(16,16,3),Texture.fromColor(16,16,4)];
		step(manager,sources,context,0);check(manager.stats.promoted==4 && context.allocations==2 && context.uploads==2,"Immediate drains multiple eligible cohorts at one safe boundary");
		manager.memoryPressureBytes=0;step(manager,sources,context,.1);check(manager.stats.promoted<4 && manager.stats.lastPreparedUploadBytes==0,"Immediate cannot override pressure or repromote");
		manager.close();for(source in sources)source.dispose();
		options=opts();options.promotionMode=Immediate;options.maxAllocationBytes=256;
		manager=new ResidencyCoordinator(options);context=new ResidencyPreparationFixture();sources=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2)];
		step(manager,sources,context,0);check(manager.stats.promoted==0 && context.allocations==0 && manager.stats.allocationLimitSkips>0,"Immediate respects indivisible allocation ceiling");
		manager.close();for(source in sources)source.dispose();
		options=opts();options.promotionMode=Immediate;manager=new ResidencyCoordinator(options);context=new ResidencyPreparationFixture();context.stalled=true;
		sources=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2)];step(manager,sources,context,0);
		check(context.calls<=2 && manager.stats.promoted==0,"Zero-progress acknowledgement never spins or publishes");
		context.stalled=false;context.onReady=function(){sources[0].data.automaticBatching=false;};step(manager,sources,context,.1);
		check(manager.stats.promoted==0 && manager.stats.residentBytes==0 && sources[0].data.placement==null,"Immediate rechecks caller state after acknowledgement");
		manager.close();for(source in sources)source.dispose();
		options=opts();manager=new ResidencyCoordinator(options);sources=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2)];
		for(source in sources)manager.observeTexture(source);manager.advance(0,true,4096);
		check(manager.stats.promoted==0 && manager.stats.preparationCapabilitySkips>0,"Missing readiness capability safely keeps originals");manager.close();for(source in sources)source.dispose();
		trace('AssetStagingSmoke: $checks checks passed');
	}
}
