package;

import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TexturePlacement;
import gx.textures.TextureArrayPreparationStep;
import gx.textures._internal.TextureArrayPreparation;
import gx.math.Rectangle;
import gx.rendering.ITextureArrayPreparationContext;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;

@:access(gxe.assets._internal.ResidencyCoordinator)
class AssetMigrationSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void { checks++;if(!ok)throw label; }
	static function opts():AssetResidencyOptions {
		var result=new AssetResidencyOptions();result.minimumAgeSeconds=0;result.minimumUsedFrames=1;result.maintenanceMilliseconds=60000;
		result.requireBatchBenefitEvidence=false;result.migrationEnabled=false;result.minimumMigrationAgeSeconds=0;
		result.migrationIntervalSeconds=.01;result.minimumCompactionBytes=1;result.promotionMode=Immediate;return result;
	}
	static function main():Void {
		var packer=new gx.textures._internal.ShelfAtlasPacker(32,32);
		check(!packer.canFit(64,8,1) && packer.reserve(64,8,1)==null,"Wide short payloads cannot slip beyond the first shelf edge");
		check(!packer.canFit(32,8,1) && !packer.canFit(0,8,1),"Extrusion and empty dimensions are included in fit validation");
		check(packer.canFit(30,30,1) && packer.reserve(30,30,1)!=null,"Rejected reservations leave the valid page untouched");
		// GX preflights the entire release before changing even the first source.
		var sources=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2)],family=new TextureArrayFamily("owned");
		family.addTextureDataBatch([for(source in sources)source.data]);var backing=Texture.fromColor(16,16,3);
		var first=TexturePlacement.afterFamilyRelease(sources[0].data,backing,new Rectangle(0,0,8,8),family);
		check(!first.valid,"An owned-family replacement is unpublished until membership release");
		var threw=false;try TexturePlacement.publishBatch([first],[family]) catch(_:Dynamic)threw=true;
		check(threw && sources[0].data.arrayFamily==family && sources[0].data.placement==null,"Partial family release fails without mutation");
		var second=TexturePlacement.afterFamilyRelease(sources[1].data,backing,new Rectangle(8,0,8,8),family);
		@:privateAccess sources[1].data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("112233FF"));
		threw=false;try TexturePlacement.publishBatch([first,second],[family])catch(_:Dynamic)threw=true;
		check(threw && sources[0].data.arrayFamily==family,"Stale generation fails before releasing any source");
		second=TexturePlacement.afterFamilyRelease(sources[1].data,backing,new Rectangle(8,0,8,8),family);
		TexturePlacement.publishBatch([first,second],[family]);
		check(first.valid && second.valid && sources[0].data.arrayFamily==null && !sources[0].data.allowFamilyPlacement,"Complete atomic replacement preserves permissions");
		first.retire();second.retire();for(source in sources)source.dispose();backing.dispose();
		var linked=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2)],last=Texture.fromColor(8,8,3);
		var chain=[new TexturePlacement(linked[0].data,linked[1],new Rectangle(0,0,8,8)),new TexturePlacement(linked[1].data,last,new Rectangle(0,0,8,8))];
		threw=false;try TexturePlacement.publishBatch(chain)catch(_:Dynamic)threw=true;
		check(threw && linked[0].data.placement==null && linked[1].data.placement==null,"Placement chains fail before any publication");
		for(source in linked)source.dispose();last.dispose();
		// Compact an eight-layer owned family with six holes, keeping its backing until ready.
		var options=opts(),manager=new ResidencyCoordinator(options),context=new MigrationPreparation();
		sources=[for(i in 0...8)Texture.fromColor(32,32,i)];manager.advance(0,true,4096,context);for(source in sources)manager.observeTexture(source);
		manager.advance(.1,true,4096,context);var oldPlacement=sources[0].data.placement;family=oldPlacement.backing.data.arrayFamily;
		check(manager.stats.promoted==8 && manager.stats.residentBytes==32768,"Owned baseline cohort");
		check(context.lastDeadline==null,"Immediate array work omits the cooperative deadline");
		for(i in 2...8)sources[i].data.automaticBatching=false;manager.advance(.2,true,4096,context);
		var processor=new gx.rendering.BatchProcessor();processor.textureUsageObserver=manager;
		var image=new gx.display.Image(sources[0]);
		processor.addRawBatch(image.vertexData.rawData,4,image.indexData.rawData,6,gx.display.BlendMode.NORMAL,
			gx.rendering.BatchTextureInfo.textureArray(family,new lime.utils.Float32Array(4),4),1,true,new BindingContext());processor.reset();image.dispose();
		options.promotionMode=Paced;options.migrationEnabled=true;options.maxPromotionBytesPerFrame=4096;manager.advance(.3,true,4096,context);
		check(manager.stats.pendingMigrationBytes==0 && sources[0].data.placement==oldPlacement,"Caller-authored raw family bindings pin the old generation");
		manager.replayRetainedFrame();
		manager.advance(.4,true,4096,context);manager.replayRetainedFrame();
		check(manager.records[0].bindingUntil>=15.4,"Retained replay renews unremappable binding protection");
		manager.advance(15.3,true,4096,context);manager.observeTexture(sources[0]);manager.observeTexture(sources[1]);
		manager.advance(15.5,true,4096,context);
		check(manager.stats.pendingMigrationBytes==8192 && manager.stats.residentBytes==40960,"Reserve peak old plus new, not just net residency");
		check(manager.stats.peakReservedBytes==40960,"Reservation peak records concurrent generations");
		check(sources[0].data.placement==oldPlacement && oldPlacement.valid,"Old prepared placement remains live throughout preparation");
		manager.advance(15.6,true,4096,context);
		check(manager.stats.lastPreparedUploadBytes==0 && manager.stats.pendingMigrationBytes==8192 && sources[0].data.placement==oldPlacement,"CPU build remains unpublished");
		manager.advance(15.7,true,4096,context);
		manager.advance(15.71,true,4096,context);manager.advance(15.72,true,4096,context);
		check(manager.stats.migrations==1 && manager.stats.pendingMigrationBytes==0 && manager.stats.residentBytes==8192,"Dense generation retires old raw allocation");
		check(context.lastDeadline!=null && Math.isFinite(context.lastDeadline),"Paced migration forwards the same finite pass deadline as initial promotion");
		check(manager.stats.peakReservedBytes==40960,"Successful compaction does not erase temporary peak");
		check(manager.stats.promoted==2 && manager.stats.lastMigrationReclaimedBytes==24576,"Migration does not double-count promoted resources");
		check(sources[0].data.placement.valid && sources[1].data.placement.valid && sources[0].data.arrayFamily==null,"Owned sources retain identity through borrowed replacement");
		manager.advance(15.8,true,4096,context);check(manager.stats.migrations==1,"Dense stable cohorts do not churn");
		manager.close();check(manager.stats.residentBytes==0 && sources[0].data.placement==null && !sources[0].data.disposed,"Close retires new backing, not sources");for(source in sources)source.dispose();
		// Two older producer cohorts earn a shared replacement from current ordered pressure.
		for(kind in 0...10) {
			options=opts();manager=new ResidencyCoordinator(options);context=new MigrationPreparation();
			sources=[for(i in 0...4)Texture.fromColor(8,8,i)];var originals:Array<TextureArrayFamily>=[];
			var callerBacking:Texture=null,callerPlacement:TexturePlacement=null;
			for(i in 0...4) { family=new TextureArrayFamily("producer-"+kind+"-"+i);family.addTexture(sources[i]);sources[i].data.allowFamilyPlacement=true;originals.push(family); }
			manager.advance(0,true,4096,context);for(i in 0...2)manager.observeTexture(sources[i]);manager.advance(.1,true,4096,context);
			for(i in 2...4)manager.observeTexture(sources[i]);manager.advance(.2,true,4096,context);
			check(manager.stats.families==2,"Two separate frozen producer cohorts");
			options.requireBatchBenefitEvidence=true;
			for(frame in 3...5) {manager.advance(frame*.1,true,4096,context);for(source in sources)manager.observeTexture(source);manager.textureCapacityReached(sources,1,1);}
			options.migrationEnabled=true;options.maxPromotionBytesPerFrame=512;
			options.promotionMode=Paced;
			if(kind==6)options.maxResidentBytes=2047;
			manager.advance(.5,true,4096,context);
			if(kind==6) { check(manager.stats.pendingMigrationBytes==0 && manager.stats.migrationPeakSkips>0,"Peak memory rejects migration even when net size fits"); }
			else {
				check(manager.stats.pendingMigrationBytes==1024 && manager.stats.promoted==4,"Cross-cohort reservation preserves existing publication");
				var old=sources[3].data.placement;
				manager.advance(.6,true,4096,context);manager.advance(.61,true,4096,context);manager.advance(.62,true,4096,context);
				check(manager.stats.lastPreparedUploadBytes==512 && sources[3].data.placement==old,"Partial upload keeps old producer generation");
				if(kind==1)@:privateAccess sources[0].data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("112233FF"));
				if(kind==2)sources[0].data.allowFamilyPlacement=false;
				if(kind==4)context.fail=true;
				if(kind==5)options.maxResidentBytes=1024;
				if(kind==7)manager.observeRawTextureBindings(gx.rendering.BatchTextureInfo.multiSampler([sources[3]],new lime.utils.Float32Array(4),4));
				if(kind==9) { callerBacking=Texture.fromColor(8,8,0x123456);context.onComplete=function() {
					callerPlacement=new TexturePlacement(sources[0].data,callerBacking,new Rectangle(0,0,8,8));sources[0].data.setPlacement(callerPlacement);
				}; }
				manager.advance(.7,kind!=8,4096,kind==3 ? new MigrationPreparation() : context);
				if(kind==0) {
					check(manager.stats.migrations==1 && manager.stats.families==1 && manager.stats.residentBytes==1024,"Two frozen producer cohorts merge after readiness");
					check(sources[3].data.placement!=old && sources[3].data.placement.valid && !old.valid,"New generation publishes and old placement retires");
				} else {
					check(manager.stats.migrations==0 && manager.stats.pendingMigrationBytes==0 && manager.stats.migrationCancellations==1,"Cancellation releases only temporary generation");
					check(kind==8 || kind==3 ? sources[3].data.placement==null && !old.valid : sources[3].data.placement==old && old.valid,"Cancellation keeps the supported old path or falls back on capability/context loss");
					if(kind==3)check(manager.stats.contextResets==1,"Replacement adapter cannot inherit old GPU readiness");
					if(kind==9)check(sources[0].data.placement==callerPlacement && callerPlacement.valid,"Acknowledgement cannot overwrite a caller binding changed during upload");
					manager.advance(.8,true,4096,context);check(manager.stats.pendingMigrationBytes==0,"Cancelled sources respect retry backoff");
				}
			}
			for(i in 0...4)check(sources[i].data.arrayFamily==originals[i] && !sources[i].data.disposed,"Producer membership remains authoritative");
			manager.close();if(callerPlacement!=null)callerPlacement.retire();if(callerBacking!=null)callerBacking.dispose();for(source in sources)source.dispose();for(original in originals)original.dispose();
		}
		// Tree compaction can keep a single surviving region and shrink its page on no-array contexts.
		options=opts();manager=new ResidencyCoordinator(options);sources=[for(i in 0...16)Texture.fromColor(i==0 ? 8 : 24,i==0 ? 8 : 24,i)];
		var treeContext=new ResidencyPreparationFixture();
		manager.advance(0,false,4096,null,null,treeContext);for(source in sources)manager.observeTexture(source);
		for(frame in 1...14)manager.advance(frame*.1,false,4096,null,null,treeContext);
		var oldBytes=manager.stats.residentBytes;check(oldBytes>4096,"Tree baseline has multiple frozen pages");
		for(i in 1...16)sources[i].data.automaticBatching=false;manager.advance(1.4,false,4096,null,null,treeContext);
		options.migrationEnabled=true;options.minimumTreeOccupancy=.01;manager.advance(1.5,false,4096,null,null,treeContext);
		check(manager.stats.migrations>0 && manager.stats.residentBytes<oldBytes && sources[0].data.placement.valid,"Single live tree member can reclaim oversized page without arrays: "+haxe.Json.stringify(manager.stats));
		var backingPage=sources[0].data.placement.backing;manager.observeTexture(backingPage);
		check(!backingPage.data.automaticBatching && !manager.byData.exists(backingPage.data),"Managed pages cannot recursively become placement sources");
		manager.close();for(source in sources)source.dispose();
		trace('AssetMigrationSmoke: $checks checks passed');
	}
}
private class BindingContext extends gx._internal.lime.rendering.GLRenderContext {
	public function new(){super();}
	override public function supportsTextureArrays():Bool return false;
	override public function supportsOpaqueNormalAdditiveBatching():Bool return false;
}
private class MigrationPreparation implements ITextureArrayPreparationContext {
	public var fail=false;
	public var lastDeadline:Null<Float>;
	public var onComplete:Void->Void;
	var plans:haxe.ds.ObjectMap<TextureArrayFamily,TextureArrayPreparation>=new haxe.ds.ObjectMap();
	public function new(){}
	public function cancelTextureArrayPreparation(family:TextureArrayFamily):Void {plans.remove(family);}
	public function prepareTextureArray(family:TextureArrayFamily,budget:Int,?deadline:Float):TextureArrayPreparationStep {
		lastDeadline=deadline;
		if(fail)throw "Synthetic migration failure";
		var plan=plans.get(family),allocated:Float=0;
		if(plan==null){plan=new TextureArrayPreparation(family);plans.set(family,plan);return new TextureArrayPreparationStep(false,0,family.width*1.0*family.height*family.layerCount*4);}
		var bytes=0,region=plan.next(budget);
		while(region!=null){bytes+=Std.int(region.rect.width*region.rect.height*4);plan.acknowledge(region);region=plan.next(budget-bytes);}
		if(plan.complete && onComplete!=null) { var callback=onComplete;onComplete=null;callback(); }
		return new TextureArrayPreparationStep(plan.complete,bytes,allocated);
	}
}
