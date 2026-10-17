package;

import gx.rendering.BatchShaderVariant;
import gx.rendering.TextureBatchCapabilities;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gxe.assets.AssetResidencyOptions;
import gxe.assets.AssetResidencyStats;
import gxe.assets._internal.ResidencyCostModel;
import gxe.assets._internal.ResidencyPublicationShaders;
import gxe.assets._internal.ShaderWarmupQueue;
import gxe.assets._internal.ResidencyCoordinator;

@:access(gxe.assets._internal.ResidencyCoordinator)
class PublicationShaderSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function main():Void {
		var options=new AssetResidencyOptions();options.minimumBenefitFrames=1;
		var model=new ResidencyCostModel(options),sources=[for(i in 0...6)Texture.fromColor(8,8,i)],data=[for(t in sources)t.data];
		var caps=new TextureBatchCapabilities(2,2,true,"standard",true);
		model.beginFrame(1,0);model.observe("ordered",data,2,2,caps);
		var variants=model.replacementBatchShaders(data,true,64);
		check(variants.length==1 && variants[0].mode==TEXTURE_ARRAY,"Complete array replacement forecasts one standard array shader");
		var partialModel=new ResidencyCostModel(options);partialModel.beginFrame(2,.1);partialModel.observe("partial-array-fallback",data,2,2,caps);
		variants=partialModel.replacementBatchShaders(data.slice(0,5),true,64);
		var fastQuad=false;for(variant in variants)if(variant.fastQuad)fastQuad=variant.mode==SINGLE && variant.samplers==1;
		check(fastQuad,"Partial array replacement prepares the single-quad fallback left by its 2D segment");
		partialModel.clear();partialModel.beginFrame(3,.2);partialModel.observe("partial-tree-fallback",data,2,2,caps);
		variants=partialModel.replacementBatchShaders(data.slice(0,2),false,64);
		var single=false,multi=false;fastQuad=false;for(variant in variants){if(!variant.fastQuad && variant.mode==SINGLE)single=true;if(!variant.fastQuad && variant.mode==MULTI_SAMPLER && variant.samplers==2)multi=true;if(variant.fastQuad)fastQuad=true;}
		check(variants.length==3 && single && multi && fastQuad,"Partial tree replacement forecasts its 2D segments and fast-quad fallback");
		check(partialModel.replacementBatchShaders(data.slice(0,2),false,1)==null,"Forecast bound overflow cannot masquerade as empty readiness");
		partialModel.clear();
		var queue=new ShaderWarmupQueue(),stats=new AssetResidencyStats(),context=new PublicationShaderFixture();
		var gate=new ResidencyPublicationShaders(data,true);
		check(!gate.ready(null,context,model,queue,options,stats,0,1) && context.compiles==0 && queue.length==1,"Cold publication queues descriptions, never compiles synchronously");
		queue.advance(null,0,gx.utils.TimeTools.nowSeconds()+1,options,true);
		var gateReady=gate.ready(null,context,model,queue,options,stats,0,1);
		check(context.compiles==1 && gateReady,"Safe shader lane unlocks the publication dependency compiles="+context.compiles+" ready="+gateReady);
		gate.dispose(queue);check(queue.length==0 && context.compiles==1,"Cancellation removes queue entries without deleting programs");
		context.invalidate();check(!gate.ready(null,context,model,queue,options,stats,0,1),"Generation invalidation cannot reuse old readiness");
		options.shaderWarmupEnabled=false;
		check(gate.ready(null,context,model,queue,options,stats,0,1) && queue.length==0,"Warmup opt-out removes dependencies and preserves lazy behavior");
		options.shaderWarmupEnabled=true;
		check(gate.ready(null,{},model,queue,options,stats,0,1),"Backends without the optional capability preserve existing publication");
		model.clear();model.observe("unknown",data,2,2,new TextureBatchCapabilities(2,2,true,"unknown"));
		check(model.replacementBatchShaders(data,true,64).length==0,"Legacy/custom evidence does not invent standard shader requirements");
		check(gate.ready(null,context,model,queue,options,stats,0,1),"Uncovered evidence keeps its existing lazy rendering path");
		model.clear();model.observeInstances("3d","instances",data,6,true,16);
		check(model.replacementBatchShaders(data,true,64).length==0,"3D instance evidence cannot prepare a 2D program");
		model.clear();var families:Array<TextureArrayFamily>=[];
		for(i in 0...6){var family=new TextureArrayFamily("forecast-"+i);family.addTexture(sources[i]);families.push(family);}
		model.observe("array-order",data,2,2,caps);
		variants=model.replacementBatchShaders(data.slice(0,2),true,64);
		check(variants.length==2 && variants[0].mode==TEXTURE_ARRAY && variants[1].mode==MULTI_ARRAY_SAMPLER && variants[1].samplers==2,"Array family counts are forecast independently of layer count");
		gate.dispose(queue);gate=new ResidencyPublicationShaders(data.slice(0,2),true);
		options.maxBatchShaderVariants=1;
		check(!gate.ready(null,context,model,queue,options,stats,0,1) && queue.length==0,"Overflow holds originals without a partial false-ready task");
		options.maxBatchShaderVariants=64;context.fail=true;
		check(!gate.ready(null,context,model,queue,options,stats,0,1),"Relaxed bound creates the complete cold dependency");
		queue.advance(null,0,gx.utils.TimeTools.nowSeconds()+1,options,true);
		queue.advance(null,0,gx.utils.TimeTools.nowSeconds()+1,options,true);
		check(queue.failures==1 && !gate.ready(null,context,model,queue,options,stats,0,1),"Failed shader preparation never publishes or retries each frame");
		for(i in 0...3) {
			model.observe("new-window-"+i,data,2,2,caps);
			gate.ready(null,context,model,queue,options,stats,0,1);
			queue.advance(null,0,gx.utils.TimeTools.nowSeconds()+1,options,true);
		}
		check(queue.failures==1,"Unchanged shader requirements retain failure suppression across evidence churn");
		context.fail=false;context.invalidate();
		check(!gate.ready(null,context,model,queue,options,stats,0,1),"A new generation replaces the failed task");
		for(_ in 0...2)queue.advance(null,0,gx.utils.TimeTools.nowSeconds()+1,options,true);
		check(gate.ready(null,context,model,queue,options,stats,0,1),"Replacement generation recovers both exact variants");
		gate.dispose(queue);model.clear();for(f in families)f.dispose();for(t in sources)t.dispose();
		integrationChecks();
		costFallbackChecks();
		migrationChecks();
		trace('PublicationShaderSmoke: $checks checks passed');
	}
	static function integrationChecks():Void {
		for(tree in [false,true]) {
			var options=new AssetResidencyOptions();options.promotionMode=Immediate;options.minimumBenefitFrames=1;
			options.minimumAgeSeconds=0;options.minimumUsedFrames=1;options.maintenanceMilliseconds=100;
			var manager=new ResidencyCoordinator(options),context=new PublicationShaderFixture();
			var sources=[for(i in 0...4)Texture.fromColor(8,8,i)],caps=new TextureBatchCapabilities(2,2,true,"integration",true);
			manager.advance(0,!tree,4096,context,context,context);
			for(t in sources)manager.observeTexture(t);
			manager.textureCapacityReachedWithCapabilities(sources,2,1,caps);
			// Deliberately exhaust shader pacing, without blocking the immediate texture lane.
			manager.shaderWarmup.record(1000);
			manager.advance(.1,!tree,4096,context,context,context);
			check(manager.stats.promoted==0 && manager.stats.shaderPublicationDeferrals>0 && context.compiles==0,"Cold shader defers automatic "+(tree ? "tree" : "array")+" publication");
			check(context.uploads==0 && sources[0].data.placement==null,"Waiting does not upload or overwrite the original sources");
			// Controlled loading interval; automatic production budgets were not enlarged.
			for(_ in 0...2)manager.shaderWarmup.advance(null,.1,gx.utils.TimeTools.nowSeconds()+2,options,true);
			manager.advance(.2,!tree,4096,context,context,context);
			check(manager.stats.promoted==4 && sources[0].data.placement.valid && context.compiles==(tree ? 2 : 1),"Ready programs permit complete automatic publication with the declared fast-quad fallback tree="+tree+" promoted="+manager.stats.promoted+" compiles="+context.compiles+" placement="+(sources[0].data.placement!=null));
			manager.close();for(t in sources)t.dispose();
		}
		// Opt-out/dirty source while waiting cancels the dependency and reservation.
		for(dirty in [false,true]) {
			var options=new AssetResidencyOptions();options.promotionMode=Immediate;options.minimumBenefitFrames=1;
			options.minimumAgeSeconds=0;options.minimumUsedFrames=1;options.maintenanceMilliseconds=100;
			var manager=new ResidencyCoordinator(options),context=new PublicationShaderFixture(),sources=[for(i in 0...4)Texture.fromColor(8,8,i)];
			manager.advance(0,true,4096,context,context,context);for(t in sources)manager.observeTexture(t);
			manager.textureCapacityReachedWithCapabilities(sources,2,1,new TextureBatchCapabilities(2,2,true,"cancel",true));
			manager.shaderWarmup.record(1000);manager.advance(.1,true,4096,context,context,context);
			if(dirty)@:privateAccess sources[0].data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("102030FF"));
			else sources[0].data.automaticBatching=false;
			manager.advance(.2,true,4096,context,context,context);
			check(manager.stats.residentBytes==0 && manager.shaderWarmup.length==0 && context.compiles==0 && sources[0].data.placement==null,"Source change cancels waiting work and shader registration");
			manager.close();for(t in sources)t.dispose();
		}
		var options=new AssetResidencyOptions();options.promotionMode=Immediate;options.minimumBenefitFrames=1;
		options.minimumAgeSeconds=0;options.minimumUsedFrames=1;options.maintenanceMilliseconds=100;
		var manager=new ResidencyCoordinator(options),context=new PublicationShaderFixture(),sources=[for(i in 0...4)Texture.fromColor(8,8,i)];
		manager.advance(0,true,4096,context,context,context);for(t in sources)manager.observeTexture(t);
		manager.textureCapacityReachedWithCapabilities(sources,2,1,new TextureBatchCapabilities(2,2,true,"acknowledgement",true));
		context.prepareBatchShader(new BatchShaderVariant(TEXTURE_ARRAY));manager.shaderWarmup.record(1000);
		context.onReady=function()context.invalidate();
		manager.advance(.1,true,4096,context,context,context);
		check(manager.stats.promoted==0 && sources[0].data.placement==null,"Generation changes during adapter acknowledgement cannot publish stale shader readiness");
		manager.advance(.2,true,4096,context,context,context);
		check(manager.stats.residentBytes==0 && manager.shaderWarmup.length==0,"Recovery cancels acknowledged-but-unpublished work and its shader dependency");
		manager.close();for(t in sources)t.dispose();
	}
	/** Rejected partial arrays still yield to a tree, but never skip its shader gate. */
	static function costFallbackChecks():Void {
		var options=new AssetResidencyOptions();options.promotionMode=Immediate;
		options.minimumAgeSeconds=0;options.minimumUsedFrames=2;options.maintenanceMilliseconds=100;options.maxLayersPerFamily=16;
		var manager=new ResidencyCoordinator(options),context=new PublicationShaderFixture();
		var sources=[for(i in 0...64)Texture.fromColor(8,8,i)],outsider=Texture.fromColor(8,8,0);
		var caps=new TextureBatchCapabilities(32,32,true,"cost-fallback",true);
		for(frame in 0...2) {
			manager.advance(frame*.1,true,4096,context,context,context);
			for(t in sources)manager.observeTexture(t);manager.observeTexture(outsider);
			manager.textureCapacityReachedWithCapabilities(sources,32,1,caps);
		}
		// Deny the speculative lane deterministically, even on a fast host.
		manager.shaderWarmup.record(1000);manager.advance(.2,true,4096,context,context,context);
		check(manager.stats.costRejected>0 && manager.pendingTree!=null && manager.stats.promoted==0,
			"Cost-rejected partial array admits an unpublished profitable tree");
		check(manager.stats.shaderPublicationDeferrals>0 && manager.shaderWarmup.length==1 && context.compiles==0,
			"Immediate cost fallback respects the existing shader lane");
		check(context.uploads==0 && manager.stats.pendingTreePreparationBytes>0,"Shader wait retains reservation without uploading the tree");
		for(t in sources)check(t.data.placement==null,"Cost fallback cannot publish partial placements");
		check(outsider.data.placement==null && !manager.byData.get(outsider.data).queued,"Unwitnessed same-size source remains excluded");
		manager.advance(.3,true,4096,context,context,context);
		check(manager.stats.promoted==0 && context.compiles==0 && manager.shaderWarmup.length==1,"Another denied boundary cannot bypass or duplicate the dependency");
		// Explicit controlled loading allowance, not a change to automatic policy.
		manager.shaderWarmup.advance(null,.3,gx.utils.TimeTools.nowSeconds()+2,options,true);
		manager.advance(.4,true,4096,context,context,context);
		check(manager.stats.treePages==1 && manager.stats.families==0 && manager.stats.promoted>=33 && manager.stats.promoted<=64,
			"Prepared shader releases the complete profitable tree without enabling the rejected array");
		check(context.compiles==1 && context.uploads==1 && manager.stats.pendingTreePreparationBytes==0 && manager.shaderWarmup.length==0,
			"One dependency and one page upload, with no waiting reservation after publication");
		check(outsider.data.placement==null && outsider.data.arrayFamily==null,"Tree fallback cannot recruit an unrelated warm source");
		for(t in sources)if(t.data.placement!=null)check(t.data.placement.valid,"Published cost-fallback placement is complete and valid");
		manager.close();for(t in sources)t.dispose();outsider.dispose();
	}
	static function migrationChecks():Void {
		for(cancel in [false,true]) {
			var options=new AssetResidencyOptions();options.promotionMode=Immediate;options.minimumBenefitFrames=1;
			options.minimumAgeSeconds=0;options.minimumUsedFrames=1;options.maintenanceMilliseconds=100;
			options.requireBatchBenefitEvidence=false;options.shaderWarmupEnabled=false;options.migrationEnabled=false;
			options.minimumMigrationAgeSeconds=0;options.migrationIntervalSeconds=.01;
			var manager=new ResidencyCoordinator(options),context=new PublicationShaderFixture();
			var sources=[for(i in 0...4)Texture.fromColor(8,8,i)];
			manager.advance(0,true,4096,context,context,context);for(i in 0...2)manager.observeTexture(sources[i]);
			manager.advance(.1,true,4096,context,context,context);for(i in 2...4)manager.observeTexture(sources[i]);
			manager.advance(.2,true,4096,context,context,context);
			check(manager.stats.families==2,"Migration fixture starts with two published generations");
			options.shaderWarmupEnabled=true;options.requireBatchBenefitEvidence=true;options.migrationEnabled=true;
			for(t in sources)manager.observeTexture(t);
			manager.textureCapacityReachedWithCapabilities(sources,1,1,new TextureBatchCapabilities(1,1,true,"migration",true));
			manager.shaderWarmup.record(1000);var old=sources[0].data.placement;
			manager.advance(.3,true,4096,context,context,context);
			check(manager.migration!=null && manager.stats.shaderPublicationDeferrals>0 && sources[0].data.placement==old && old.valid,"Cold migration shaders hold the complete old generation");
			if(cancel) {
				options.migrationEnabled=false;manager.advance(.4,true,4096,context,context,context);
				check(manager.migration==null && manager.shaderWarmup.length==0 && old.valid,"Cancelling shader-waiting migration preserves old placement and removes its job");
			} else {
				manager.shaderWarmup.advance(null,.3,gx.utils.TimeTools.nowSeconds()+2,options,true);
				manager.advance(.4,true,4096,context,context,context);
				check(manager.stats.migrations==1 && sources[0].data.placement!=old && !old.valid && sources[0].data.placement.valid,"Prepared migration swaps atomically then retires the old generation");
			}
			manager.close();for(t in sources)t.dispose();
		}
	}
}

private class PublicationShaderFixture extends ResidencyPreparationFixture implements gx.rendering.IBatchShaderPreparationContext {
	public var batchShaderObserver:gx.rendering.IBatchShaderObserver;
	public var compiles=0;
	public var fail=false;
	var shaderReady=new haxe.ds.IntMap<Bool>();
	public function isBatchShaderPreparationAvailable():Bool return true;
	override public function invalidate():Void {super.invalidate();shaderReady=new haxe.ds.IntMap();}
	public function supportsBatchShader(v:BatchShaderVariant):Bool return true;
	public function isBatchShaderReady(v:BatchShaderVariant):Bool return shaderReady.exists(v.key);
	public function prepareBatchShader(v:BatchShaderVariant):Bool {
		if(fail)throw "Fixture shader failure";
		if(!shaderReady.exists(v.key)){compiles++;shaderReady.set(v.key,true);}return true;
	}
}
