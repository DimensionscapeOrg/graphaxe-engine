package;

import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureData;
import gx.textures.TextureArrayPreparationStep;
import gx.textures._internal.TextureArrayPreparation;
import gx.textures._internal.TextureLayerPreparation;
import gx.rendering.ITextureArrayPreparationContext;
import gx.rendering.ITextureArrayRefreshContext;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import gxe.assets._internal.ResidencyUploadBudget;

@:access(gxe.assets._internal.ResidencyCoordinator)
class AssetBudgetSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function options():AssetResidencyOptions {
		var result=new AssetResidencyOptions();result.minimumAgeSeconds=0;result.minimumUsedFrames=1;
		result.requireBatchBenefitEvidence=false;result.migrationEnabled=false;result.maintenanceMilliseconds=60000;return result;
	}
	static function producer(size:Int,id:String):Texture {
		var source=Texture.fromColor(size,size,0x123456),family=new TextureArrayFamily(id);
		family.addTexture(source);source.data.allowFamilyPlacement=true;return source;
	}
	static function dispose(manager:ResidencyCoordinator,sources:Array<Texture>):Void {
		manager.close();for(source in sources){if(source.data.arrayFamily!=null)source.data.arrayFamily.dispose();source.dispose();}
	}
	static function main():Void {
		TestClock.seconds=0;
		try run()catch(error:Dynamic){TestClock.seconds=-1;throw error;}
		TestClock.seconds=-1;
	}
	static function run():Void {
		var accounting=new ResidencyCoordinator(options());
		accounting.recordUpload(new TextureArrayPreparationStep(false,0,0,0,true),1.5,262144);
		check(accounting.stats.lastAllocationMilliseconds==1.5 && accounting.stats.lastUploadMilliseconds==0,"Name-only work is allocation cost, not row throughput");
		check(accounting.stats.allocationYields==1 && accounting.stats.residentBytes==0 && accounting.stats.lastPreparedUploadBytes==0,"Allocation yield does not invent storage or transfer bytes");
		check(accounting.stats.uploadCostSamples==0 && accounting.stats.estimatedUploadMillisecondsPerKiB==0,"Name creation cannot poison transfer feedback");
		accounting.close();
		var budget=new ResidencyUploadBudget(),first={},second={};budget.bind(first);
		check(budget.quote(262144,.1,1024,true)==262144,"Cold throughput does not invent a speed estimate");
		check(!budget.record(262144,10,16777216) && budget.millisecondsPerByte==0,"Allocation latency is excluded from throughput");
		check(!budget.record(0,1,0) && !budget.record(1024,0,0) && !budget.record(1024,Math.NaN,0),"Empty/coarse/invalid samples do not poison feedback");
		check(budget.record(262144,1,0),"Successful row payload supplies CPU cost");
		check(!budget.record(1024,5,0,262144) && budget.millisecondsPerByte==1/262144,"Underfilled tail calls do not poison full-chunk throughput");
		check(budget.quote(262144,.1,1024,true)==25600,"Measured throughput reduces a subsequent chunk to complete rows");
		check(budget.quote(7000,.1,1024,true)==6144 && budget.quote(7000,.1,1024,false)==7000,"Hard cap and opt-out remain independent of row rounding");
		check(budget.quote(1023,1,1024,true)==0 && budget.quote(262144,0,1024,true)==0 && budget.quote(262144,Math.NaN,1024,true)==0,"No row or CPU opportunity defers without exceeding a ceiling");
		check(budget.quote(262144,.0000001,1024,true)==1024,"One complete row permits progress under a pessimistic estimate");
		var previous=budget.millisecondsPerByte;budget.record(262144,.01,0);
		check(budget.millisecondsPerByte==previous*31/32,"Recovery is slow, not a full-speed jump after one cheap sample");
		budget.record(1024,2,0);check(budget.millisecondsPerByte==2/1024,"Cost spikes take effect immediately");
		budget.bind(first);check(budget.millisecondsPerByte==2/1024,"Same adapter retains feedback");
		budget.bind(second);check(budget.millisecondsPerByte==0,"Changed adapter/context starts without stale throughput");
		var opts=options();opts.uploadTimeFraction=0;var threw=false;try opts.validate()catch(_:Dynamic)threw=true;
		check(threw,"Invalid upload share is rejected");opts.uploadTimeFraction=1.1;threw=false;try opts.validate()catch(_:Dynamic)threw=true;check(threw,"Share cannot borrow beyond phase time");
		// Slow uploads overrun the cooperative deadline deliberately. Rotation must still
		// give unrelated warmed textures a discovery/admission opportunity, without publishing
		// a partially uploaded producer generation. The adapter is what takes the time.
		opts=options();opts.maxPromotionBytesPerFrame=8192;
		var manager=new ResidencyCoordinator(opts),context=new BudgetContext(),sources=[producer(128,"slow-a"),producer(128,"slow-b")];
		manager.advance(0,true,4096,context,context);for(source in sources)manager.observeTexture(source);
		manager.advance(.1,true,4096,context,context);check(manager.stats.pendingPreparationBytes==131072,"Slow fixture reserves its complete backing");
		var ordinary=[for(i in 0...4)Texture.fromColor(8,8,i)];for(source in ordinary)manager.observeTexture(source);
		opts.maintenanceMilliseconds=.35;context.delaySeconds=.003;
		for(frame in 2...100) {
			for(source in sources)manager.observeTexture(source);for(source in ordinary)manager.observeTexture(source);
			manager.advance(frame/10,true,4096,context,context);
			check(manager.stats.lastPromotionBytes<=8192 && manager.stats.residentBytes<=opts.maxResidentBytes,"Slow adapter cannot exceed hard ceilings");
		}
		check(manager.stats.promoted==4 && ordinary[0].data.placement!=null,"Discovery and packing progress despite sustained slow uploads: "+haxe.Json.stringify(manager.stats));
		check(manager.stats.pendingPreparationBytes>0 && sources[0].data.placement==null,"Partial producer generation remains unpublished");
		check(manager.stats.uploadCostSamples>0 && manager.stats.adaptiveUploadThrottles>0 && manager.stats.deadlineExceededPasses>0,"Real adapter-call feedback and cooperative overruns are diagnosed");
		dispose(manager,sources);for(source in ordinary)source.dispose();
		// Continuously dirtied first member must not monopolize the shared byte quota.
		opts=options();opts.maxPromotionBytesPerFrame=4096;opts.adaptiveUploadBudget=false;
		manager=new ResidencyCoordinator(opts);context=new BudgetContext();context.instantPreparation=true;
		sources=[for(i in 0...4)producer(64,"hot-"+i)];manager.advance(0,true,4096,context,context);
		for(source in sources)manager.observeTexture(source);manager.advance(.1,true,4096,context,context);manager.advance(.2,true,4096,context,context);
		manager.advance(.25,true,4096,context,context);
		check(manager.stats.promoted==4,"Refresh fairness fixture publishes");
		var pixels=haxe.io.Bytes.alloc(64*64*4);for(source in sources)@:privateAccess source.data.__replacePixels(64,64,pixels,true);
		for(frame in 3...35) {
			@:privateAccess sources[0].data.__replacePixels(64,64,pixels,true);
			for(source in sources)manager.observeTexture(source);manager.advance(frame/10,true,4096,context,context);
			check(manager.stats.lastRefreshUploadBytes<=4096,"Rotated live refreshes share one hard quota");
		}
		check(!sources[0].data.placement.valid,"Continuously changed source stays on current pixels");
		for(i in 1...4)check(sources[i].data.placement.valid,"Stable dirty peer completes despite a hot first member");
		dispose(manager,sources);
		// Complete acknowledgements must still match the source generation after callbacks.
		opts=options();opts.maxPromotionBytesPerFrame=4096;manager=new ResidencyCoordinator(opts);context=new BudgetContext();context.instantPreparation=true;
		sources=[producer(64,"callback-a"),producer(64,"callback-b")];manager.advance(0,true,4096,context,context);
		for(source in sources)manager.observeTexture(source);manager.advance(.1,true,4096,context,context);
		context.onPrepareComplete=function(){@:privateAccess sources[0].data.__replacePixels(64,64,pixels,true);};
		manager.advance(.2,true,4096,context,context);
		manager.advance(.25,true,4096,context,context);
		check(manager.stats.promoted==0 && manager.stats.pendingPreparationBytes==0 && sources[0].data.placement==null,"Changed source during complete acknowledgement cancels publication");
		dispose(manager,sources);
		opts=options();opts.maxPromotionBytesPerFrame=4096;opts.adaptiveUploadBudget=false;manager=new ResidencyCoordinator(opts);context=new BudgetContext();context.instantPreparation=true;
		sources=[producer(64,"refresh-callback-a"),producer(64,"refresh-callback-b")];manager.advance(0,true,4096,context,context);
		for(source in sources)manager.observeTexture(source);manager.advance(.1,true,4096,context,context);manager.advance(.2,true,4096,context,context);
		manager.advance(.25,true,4096,context,context);
		@:privateAccess sources[0].data.__replacePixels(64,64,pixels,true);
		context.onRefreshComplete=function(){@:privateAccess sources[0].data.__replacePixels(64,64,pixels,true);};
		for(frame in 3...7)manager.advance(frame/10,true,4096,context,context);
		check(!sources[0].data.placement.valid && manager.stats.pendingRefreshes==1,"Changed source during refresh acknowledgement cannot become a valid stale alias");
		for(frame in 7...11)manager.advance(frame/10,true,4096,context,context);
		check(sources[0].data.placement.valid && manager.stats.pendingRefreshes==0,"Next refresh acknowledges the actual current generation");
		dispose(manager,sources);
		// Nested rotations must be independent: a slow live refresh and slow pending upload
		// must not phase-lock the owned-family retirement lane out of every first opportunity.
		opts=options();opts.maxPromotionBytesPerFrame=4096;manager=new ResidencyCoordinator(opts);context=new BudgetContext();context.instantPreparation=true;
		sources=[producer(64,"lane-a"),producer(64,"lane-b")];ordinary=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2)];
		manager.advance(0,true,4096,context,context);for(source in sources.concat(ordinary))manager.observeTexture(source);
		manager.advance(.1,true,4096,context,context);manager.advance(.2,true,4096,context,context);
		for(frame in 0...6)manager.advance(.21+frame*.01,true,4096,context,context);
		check(manager.stats.promoted==4,"Independent-lane fixture publishes producer and owned generations");
		var incoming=[producer(256,"lane-pending-a"),producer(256,"lane-pending-b")];for(source in incoming)manager.observeTexture(source);
		manager.advance(.3,true,4096,context,context);check(manager.stats.pendingPreparationBytes>0,"Independent-lane fixture keeps a pending generation");
		context.instantPreparation=false;context.delaySeconds=context.refreshDelaySeconds=.003;opts.maintenanceMilliseconds=.35;
		ordinary[0].data.automaticBatching=false;
		for(frame in 4...40) {
			@:privateAccess sources[0].data.__replacePixels(64,64,pixels,true);
			for(source in sources.concat(ordinary).concat(incoming))manager.observeTexture(source);
			manager.advance(frame/10,true,4096,context,context);
		}
		check(ordinary[0].data.placement==null && ordinary[1].data.placement!=null,"Managed-family retirement progresses between slow upload/refresh phases");
		check(manager.stats.lastPromotionBytes<=4096 && manager.stats.pendingPreparationBytes>0,"Nested fairness preserves hard limits and unpublished preparation");
		dispose(manager,sources.concat(incoming));for(source in ordinary)source.dispose();
		trace('AssetBudgetSmoke: $checks checks passed');
	}
}
private class BudgetContext implements ITextureArrayPreparationContext implements ITextureArrayRefreshContext {
	public var delaySeconds:Float=0;
	public var refreshDelaySeconds:Float=0;
	public var instantPreparation:Bool=false;
	public var onPrepareComplete:Void->Void;
	public var onRefreshComplete:Void->Void;
	var plans:haxe.ds.ObjectMap<TextureArrayFamily,TextureArrayPreparation>=new haxe.ds.ObjectMap();
	var refreshes:haxe.ds.ObjectMap<TextureData,TextureLayerPreparation>=new haxe.ds.ObjectMap();
	public function new() {}
	public function cancelTextureArrayPreparation(family:TextureArrayFamily):Void {plans.remove(family);}
	public function cancelTextureArrayLayerRefresh(data:TextureData):Void {refreshes.remove(data);}
	public function prepareTextureArray(family:TextureArrayFamily,maxBytes:Int,?deadline:Float):TextureArrayPreparationStep {
		TestClock.pass(delaySeconds);
		if(instantPreparation){if(onPrepareComplete!=null){var callback=onPrepareComplete;onPrepareComplete=null;callback();}return new TextureArrayPreparationStep(true,0,family.width*1.0*family.height*family.layerCount*4);}
		var plan=plans.get(family),allocated:Float=0;
		if(plan==null){plan=new TextureArrayPreparation(family);plans.set(family,plan);allocated=family.width*1.0*family.height*family.layerCount*4;}
		var bytes=0,region=plan.next(maxBytes);
		while(region!=null){bytes+=Std.int(region.rect.width*region.rect.height*4);plan.acknowledge(region);region=plan.next(maxBytes-bytes);}
		return new TextureArrayPreparationStep(plan.complete,bytes,allocated);
	}
	public function refreshTextureArrayLayer(data:TextureData,maxBytes:Int):TextureArrayPreparationStep {
		TestClock.pass(refreshDelaySeconds);
		var plan=refreshes.get(data);if(plan==null || !plan.matches()){plan=new TextureLayerPreparation(data,new gx.math.Rectangle(0,0,data.width,data.height));refreshes.set(data,plan);}
		var region=plan.next(maxBytes),bytes=0;if(region!=null){bytes=Std.int(region.width*region.height*4);plan.acknowledge(region);}
		if(plan.complete){refreshes.remove(data);if(onRefreshComplete!=null){var callback=onRefreshComplete;onRefreshComplete=null;callback();}}
		return new TextureArrayPreparationStep(plan.complete,bytes);
	}
}
