package;

import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureArrayPreparationStep;
import gx.runtime.GraphaxeRuntime;
import gx.rendering.Painter;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import gxe.assets._internal.ResidencyFrameBudget;

@:access(gxe.assets._internal.ResidencyCoordinator)
@:access(gx.runtime.GraphaxeRuntime)
class AssetHeadroomSmoke {
	static var preparedContext=new ResidencyPreparationFixture();
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function options():AssetResidencyOptions {
		var opts=new AssetResidencyOptions();opts.minimumAgeSeconds=0;opts.minimumUsedFrames=1;opts.maintenanceMilliseconds=60000;
		opts.requireBatchBenefitEvidence=false;opts.migrationEnabled=false;opts.idleSeconds=100;opts.promotionMode=Immediate;return opts;
	}
	static function main():Void {
		var budget=new ResidencyFrameBudget();
		check(budget.quote(0,.35,120,0,0,1,.25)==.35,"Cold frame has bounded fallback, not invented headroom");
		budget.record(0,7,true);
		check(budget.quote(.01,.35,120,1,1,1,.25)==0,"Current update and pre-maintenance work consume headroom");
		check(budget.quote(.01,.35,60,1,1,1,.25)==.35,"Headroom never grows hard maintenance cap");
		check(budget.quote(.01,.35,100,0,1,1,.25)==.25,"Available CPU opportunity is shared conservatively");
		check(budget.quote(.01,.35,0,2000,0,1,.25)==.35,"Unknown frame target does not use callback timing");
		check(budget.quote(10,.35,120,100,0,1,.25)==0,"Stale estimates do not hide currently expensive update work");
		check(budget.quote(10,.35,120,0,0,1,.25)==.35,"Sleep or stale samples cannot grow the hard cap");
		budget.record(.1,1,true);check(budget.renderMilliseconds==7*31/32,"Fast sample recovers cautiously");
		budget.record(.2,20,true);check(budget.renderMilliseconds==20,"Cost spike updates immediately");
		budget.record(.3,0,false);check(!budget.sampled,"Failed frame invalidates estimate");
		budget.record(.4,Math.NaN,true);check(!budget.sampled,"Invalid sample stays unknown");
		budget.record(2,2,true);check(budget.renderMilliseconds==2,"Resume starts a fresh estimate");
		budget.record(3,.2,true);
		check(Math.abs(budget.quote(3.01,.35,1000,.2,0,1,.25)-.125)<.000001,"Reserve scales to high-refresh intervals instead of suppressing every optimization");
		var opts=options(),manager=new ResidencyCoordinator(opts);
		var sources=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2),Texture.fromColor(16,16,3),Texture.fromColor(16,16,4)];
		manager.advance(0,true,4096,preparedContext,preparedContext,preparedContext);for(source in sources)manager.observeTexture(source);manager.advance(.1,true,4096,preparedContext,preparedContext,preparedContext);
		check(manager.stats.promoted==4 && manager.stats.residentBytes==2560,"Two independent managed cohorts");
		manager.time=.2;manager.observeTexture(sources[2]);manager.observeTexture(sources[3]);
		manager.memoryPressureBytes=2048;manager.advance(.3,true,4096,preparedContext,preparedContext,preparedContext);
		check(manager.stats.residentBytes==2048 && sources[0].data.placement==null && sources[2].data.placement!=null,"Pressure selects oldest eligible whole cohort");
		check(manager.stats.pressureEvictions==1 && manager.stats.memoryTargetBytes==2048,"Pressure accounting reflects actual backing release");
		var binding=new gx.rendering.BatchTextureInfo(gx.rendering.TextureBatchMode.TEXTURE_ARRAY);binding.arrayFamily=sources[2].data.placement.backing.data.arrayFamily;
		manager.observeRawTextureBindings(binding);manager.memoryPressureBytes=0;manager.advance(.4,true,4096,preparedContext,preparedContext,preparedContext);
		check(manager.stats.residentBytes==2048 && manager.stats.pressurePinnedSkips>0,"Pinned raw family is not freed to pretend target is met");
		for(source in sources)manager.observeTexture(source);manager.advance(.5,true,4096,preparedContext,preparedContext,preparedContext);
		check(manager.stats.promoted==2 && manager.stats.lastPromotionBytes==0,"Pressure does not repromote live fallback sources");
		for(record in manager.records)record.bindingUntil=0;manager.advance(.6,true,4096,preparedContext,preparedContext,preparedContext);
		check(manager.stats.residentBytes==0 && manager.stats.promoted==0,"Unpinned cohort converges to zero target");
		for(source in sources)check(!source.data.disposed && source.data.pixels!=null,"Original payload remains owned and usable");
		manager.memoryPressureBytes=null;for(source in sources)manager.observeTexture(source);manager.advance(.7,true,4096,preparedContext,preparedContext,preparedContext);
		check(manager.stats.promoted==0,"Cleared pressure retains retry hysteresis");
		manager.advance(2,true,4096,preparedContext,preparedContext,preparedContext);check(manager.stats.promoted==4,"Steady sources can repromote after recovery");
		opts.maxResidentBytes=512;for(i in 0...3)manager.advance(2.1+i*.1,true,4096,preparedContext,preparedContext,preparedContext);
		check(manager.stats.residentBytes<=512,"Lowered hard ceiling retires already-published storage");
		manager.close();for(source in sources)source.dispose();
		// Pending producer allocations are cancelled first, without touching authored ownership.
		opts=options();opts.promotionMode=Paced;opts.maxPromotionBytesPerFrame=4096;manager=new ResidencyCoordinator(opts);var context=new HeadroomPreparation();
		sources=[Texture.fromColor(64,64,1),Texture.fromColor(64,64,2)];
		for(i in 0...2){var family=new TextureArrayFamily('headroom-source-$i');family.addTexture(sources[i]);sources[i].data.allowFamilyPlacement=true;}
		manager.advance(0,true,4096,context);for(source in sources)manager.observeTexture(source);manager.advance(.1,true,4096,context);
		check(manager.stats.pendingPreparationBytes>0,"Pending fixture reserves storage");
		manager.memoryPressureBytes=0;manager.advance(.2,true,4096,context);
		check(manager.stats.pendingPreparationBytes==0 && manager.stats.residentBytes==0 && context.cancels==1,"Pressure cancels pending allocation before retiring published cohorts");
		for(source in sources)check(source.data.arrayFamily!=null && source.data.placement==null,"Producer original family untouched");
		manager.close();for(source in sources){source.data.arrayFamily.dispose();source.dispose();}
		// Synthetic runtime only for policy plumbing: no real-time workload sleeps in this test.
		opts=options();manager=new ResidencyCoordinator(opts);
		sources=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2)];
		manager.advance(0,true,4096,preparedContext,preparedContext,preparedContext);for(source in sources)manager.observeTexture(source);manager.advance(.1,true,4096,preparedContext,preparedContext,preparedContext);
		opts.promotionMode=Paced;opts.maintenanceMilliseconds=.35;
		manager.runtime=Type.createEmptyInstance(gx.runtime.GraphaxeRuntime);manager.runtime.painter=new gx.rendering.Painter();
		manager.renderStarting(50,120);manager.frameBudget.record(gx.utils.TimeTools.nowSeconds(),1,true);
		manager.advance(0,true,4096,preparedContext,preparedContext,preparedContext);check(manager.stats.lastCpuBudgetMilliseconds==0 && !manager.discretionary,"Busy main frame defers optimization but allows bounded cleanup");
		opts.maintenanceMilliseconds=.000001;manager.memoryPressureBytes=0;manager.advance(.2,true,4096,preparedContext,preparedContext,preparedContext);
		check(manager.stats.residentBytes==0 && manager.stats.pressureEvictions==1,"Urgent bounded retirement still progresses when setup exhausts a tiny CPU budget");
		manager.maintenanceSpent=4;manager.renderCompleted(10,true);
		check(manager.frameBudget.renderMilliseconds==6,"Residency work is not fed back as ordinary rendering cost");
		manager.runtime=null;manager.close();for(source in sources)source.dispose();
		// Busy main frames must preserve queued and already-admitted work. Once real
		// CPU opportunity returns, the same records resume without a new observation identity.
		opts=options();opts.promotionMode=Paced;opts.shaderWarmupEnabled=false;
		manager=new ResidencyCoordinator(opts);var resumeContext=new ResidencyPreparationFixture();
		sources=[Texture.fromColor(8,8,1),Texture.fromColor(8,8,2)];
		manager.advance(0,true,4096,resumeContext,resumeContext,resumeContext);
		for(source in sources)manager.observeTexture(source);
		manager.runtime=Type.createEmptyInstance(GraphaxeRuntime);manager.runtime.painter=new Painter();
		for(frame in 1...33) {
			manager.renderStarting(50,120);manager.frameBudget.record(gx.utils.TimeTools.nowSeconds(),1,true);
			manager.advance(frame*.01,true,4096,resumeContext,resumeContext,resumeContext);
			for(source in sources)manager.observeTexture(source);
		}
		check(manager.stats.headroomDeferrals==32 && resumeContext.calls==0,"Saturated main frames never start discretionary uploads");
		check(manager.records.length==2 && manager.stats.residentBytes==0,"Observed records survive prolonged lack of opportunity");
		// One frame in a thousand seconds leaves headroom that no pause of a busy PC takes up
		manager.renderStarting(0,.001);manager.frameBudget.record(gx.utils.TimeTools.nowSeconds(),1,true);
		manager.advance(.33,true,4096,resumeContext,resumeContext,resumeContext);
		check(manager.stats.pendingPreparationBytes==512 && manager.stats.promoted==0,"Returning opportunity admits the original records without early publication");
		var calls=resumeContext.calls;
		for(frame in 34...66) {
			manager.renderStarting(50,120);manager.frameBudget.record(gx.utils.TimeTools.nowSeconds(),1,true);
			manager.advance(frame*.01,true,4096,resumeContext,resumeContext,resumeContext);
			for(source in sources)manager.observeTexture(source);
		}
		check(manager.stats.pendingPreparationBytes==512 && resumeContext.calls==calls,"Admitted generation stays reserved and unpublished while headroom is absent");
		for(frame in 66...74) {
			manager.renderStarting(0,.001);manager.frameBudget.record(gx.utils.TimeTools.nowSeconds(),1,true);
			manager.advance(frame*.01,true,4096,resumeContext,resumeContext,resumeContext);
			for(source in sources)manager.observeTexture(source);
		}
		check(manager.stats.promoted==2 && manager.stats.pendingPreparationBytes==0,"Pending generation resumes and publishes once opportunity returns");
		manager.runtime=null;manager.close();for(source in sources)source.dispose();
		var invalid=[-1.0,Math.NaN,Math.POSITIVE_INFINITY];
		for(value in invalid){opts=options();opts.frameReserveMilliseconds=value;var threw=false;try opts.validate()catch(_:Dynamic)threw=true;check(threw,"Invalid frame reserve rejected");}
		var threw=false;try manager.memoryPressureBytes=-1 catch(_:Dynamic)threw=true;check(threw,"Negative memory target rejected");
		trace('AssetHeadroomSmoke: $checks checks passed');
	}
}
private class HeadroomPreparation implements gx.rendering.ITextureArrayPreparationContext {
	public var cancels=0;
	public function new() {}
	public function prepareTextureArray(family:TextureArrayFamily,maxBytes:Int,?deadline:Float):TextureArrayPreparationStep return new TextureArrayPreparationStep(false,0,0);
	public function cancelTextureArrayPreparation(family:TextureArrayFamily):Void {cancels++;}
}
