package;

import gx.textures.Texture;
import gx.rendering.TextureBatchCapabilities;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;

@:access(gxe.assets._internal.ResidencyCoordinator)
class AdmissionBackoffSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function options():AssetResidencyOptions {
		var value=new AssetResidencyOptions();value.minimumAgeSeconds=0;value.minimumUsedFrames=1;
		value.minimumBenefitFrames=1;value.requireBatchBenefitEvidence=false;
		value.promotionMode=Immediate;value.maintenanceMilliseconds=60000;return value;
	}
	static function main():Void {
		var rotation=new ResidencyCoordinator(options()),fixture=new ResidencyPreparationFixture();
		for(expected in [0,0,1,1,0,0,1,1]) {
			rotation.admitCandidates(0,true,4096,fixture,Math.POSITIVE_INFINITY);
			check(rotation.stats.firstAdmissionLane==expected,"Admission rotation gives both alpha pools first opportunities");
		}
		rotation.close();
		run();
		// Run the surrounding deterministic policy regressions with the same native fixture.
		@:privateAccess ResidencyCostSmoke.main();
		@:privateAccess ResidencyModelCostSmoke.main();
		@:privateAccess AssetResidencySmoke.main();
		@:privateAccess AssetPreparationSmoke.main();
		@:privateAccess AssetStagingSmoke.main();
		@:privateAccess AssetRefreshSmoke.main();
		@:privateAccess AssetMigrationSmoke.main();
		@:privateAccess AssetRecoverySmoke.main();
		@:privateAccess ProducerTreeResidencySmoke.main();
		@:privateAccess AssetBudgetSmoke.main();
		@:privateAccess AssetHeadroomSmoke.main();
	}
	public static function run():Void {
		var opts=options(),context=new ResidencyPreparationFixture(),manager=new ResidencyCoordinator(opts);
		var sources=[for(i in 0...2)Texture.fromColor(8,8,i)];opts.maxAllocationBytes=256;
		function advance(now:Float):Void {
			for(source in sources)manager.observeTexture(source);
			manager.advance(now,true,4096,context,context,context);
		}
		advance(0);check(manager.stats.allocationLimitSkips==1,"Initial oversized proposal is checked once");
		for(i in 1...61)advance(i*.001);
		check(manager.stats.allocationLimitSkips==1 && manager.stats.candidateBackoffSkips>=60,"Repeated oversized proposals avoid simulation/allocation");
		advance(1.001);check(manager.stats.allocationLimitSkips==2,"Finite interval retries an unchanged rejected candidate");
		@:privateAccess sources[0].data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("112233FF"));
		advance(1.002);check(manager.stats.allocationLimitSkips==3,"Source revision invalidates before the interval");
		sources.push(Texture.fromColor(8,8,3));advance(1.003);
		check(manager.stats.allocationLimitSkips==4,"Changing cohort membership invalidates admission");
		context.invalidate();advance(1.004);
		check(manager.stats.allocationLimitSkips==5,"Context generation invalidates admission");
		var nextContext=new ResidencyPreparationFixture();context=nextContext;advance(1.005);
		check(manager.stats.allocationLimitSkips==6,"Adapter identity invalidates admission");
		manager.stats.residentBytes=64;advance(1.006);
		check(manager.stats.allocationLimitSkips==7,"Available managed memory invalidates admission");
		manager.stats.residentBytes=0;opts.maxAllocationBytes=768;advance(1.007);
		check(manager.stats.promoted==3 && context.allocations==1,"Raised allocation cap admits immediately without bypassing limits");
		manager.close();check(manager.arrayRejections.keys().hasNext()==false && manager.treeRejections[0]==null && manager.treeRejections[1]==null,
			"Close drops rejected source references");
		for(source in sources)source.dispose();

		// Both backoff lanes are independent; changing array support enables the tree path.
		opts=options();opts.maxAllocationBytes=256;manager=new ResidencyCoordinator(opts);
		sources=[for(i in 0...4)Texture.fromColor(8,8,i)];advance(0);
		opts.maxAllocationBytes=4096;
		for(source in sources)manager.observeTexture(source);
		manager.advance(.01,false,4096,context,context,context);
		check(manager.stats.treePages==1 && manager.stats.promoted==4,"Capability change can immediately use a compatible tree");
		manager.close();for(source in sources)source.dispose();

		// Deliberately unaffordable draw benefit: the repeated tree search must not repack.
		opts=options();opts.requireBatchBenefitEvidence=true;opts.minimumBenefitCostRatio=1e9;
		manager=new ResidencyCoordinator(opts);sources=[for(i in 0...4)Texture.fromColor(8,8,i)];
		var caps=new TextureBatchCapabilities(1,0,true,"backoff-tree");
		function treeAdvance(now:Float,key:String="run"):Void {
			for(source in sources)manager.observeTexture(source);
			manager.textureCapacityReachedWithCapabilities(sources,1,3,caps);
			if(key!="run")manager.textureCapacityReachedWithCapabilities([sources[3],sources[2],sources[1],sources[0]],1,3,caps);
			manager.advance(now,false,4096,context,context,context);
		}
		treeAdvance(0);var rejected=manager.stats.costRejected;
		for(i in 1...61)treeAdvance(i*.001);
		check(rejected>0 && manager.stats.costRejected==rejected && manager.stats.candidateBackoffSkips>0,"Repeated unchanged tree pools skip packing and cost simulation");
		// Emulate a boundary after rejecting the smaller sizes, before testing larger ones.
		var partial=manager.treeRejections[sources[0].data.premultipliedAlpha ? 1 : 0];
		partial.treeComplete=false;partial.nextTreeSize=128;treeAdvance(.0605);
		check(partial.treeComplete && partial.nextTreeSize==512,"An interrupted tree search continues unchecked larger sizes instead of rejecting the pool");
		rejected=manager.stats.costRejected;
		treeAdvance(.061,"new-order");check(manager.stats.costRejected>rejected,"New ordered usage invalidates a rejected tree");
		rejected=manager.stats.costRejected;treeAdvance(1.062);
		check(manager.stats.costRejected>rejected,"Frequency drift is reconsidered by bounded periodic retry");
		opts.minimumBenefitCostRatio=1;treeAdvance(1.063);
		check(manager.stats.treePages==1 && manager.stats.promoted==4,"Changed cost policy immediately admits profitable tree");
		manager.close();for(source in sources)source.dispose();

		// A missing adapter is not a permanent rejection; no driver work before it appears.
		opts=options();manager=new ResidencyCoordinator(opts);sources=[for(i in 0...4)Texture.fromColor(8,8,i)];
		for(source in sources)manager.observeTexture(source);manager.advance(0,false,4096);
		check(manager.stats.preparationCapabilitySkips==1,"Missing tree adapter is diagnosed once");
		for(source in sources)manager.observeTexture(source);manager.advance(.01,false,4096,context,context,context);
		check(manager.stats.promoted==4,"New adapter bypasses unavailable-plan backoff");
		manager.close();for(source in sources)source.dispose();

		// Zero is an explicit baseline/opt-out, not an unbounded reject-cache allocation.
		opts=options();opts.maxAllocationBytes=256;opts.rejectedCandidateRetrySeconds=0;
		manager=new ResidencyCoordinator(opts);sources=[for(i in 0...2)Texture.fromColor(8,8,i)];
		for(i in 0...3)advance(i*.01);
		check(manager.stats.allocationLimitSkips>=3 && manager.stats.candidateBackoffSkips==0 && !manager.arrayRejections.keys().hasNext(),"Zero interval disables negative caching");
		manager.close();for(source in sources)source.dispose();
		for(invalid in [-1.0,Math.NaN,Math.POSITIVE_INFINITY]) {
			opts=options();opts.rejectedCandidateRetrySeconds=invalid;var threw=false;
			try opts.validate() catch(_:Dynamic)threw=true;
			check(threw,"Invalid retry intervals are rejected");
		}
		trace('AdmissionBackoffSmoke: $checks checks passed');
	}
}
