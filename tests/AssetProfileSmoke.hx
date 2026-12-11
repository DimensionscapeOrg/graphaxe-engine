package;

import gx.textures.Texture;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;

@:access(gxe.assets._internal.ResidencyCoordinator)
class AssetProfileSmoke {
	static var preparedContext=new ResidencyPreparationFixture();
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function phases(s:gxe.assets.AssetResidencyStats):Float return s.historyMilliseconds+s.cleanupMilliseconds+s.preparationMilliseconds+s.discoveryMilliseconds+s.admissionMilliseconds+s.migrationMilliseconds;
	static function main():Void {
		var options=new AssetResidencyOptions(),manager=new ResidencyCoordinator(options);
		check(!options.profileTimings && options.maintenanceMilliseconds==.35,"Default policy and opt-in phase clocks");
		manager.advance(0,true,4096,preparedContext,preparedContext,preparedContext);check(manager.stats.maintenancePasses==1 && phases(manager.stats)==0,"Unprofiled pass has no phase readings");
		// The first pass has 0.35 ms, which a busy PC may overrun
		var overruns=manager.stats.deadlineExceededPasses;
		var sources=[for(i in 0...9)Texture.fromColor(8,8,i)];for(source in sources)manager.observeTexture(source);
		options.profileTimings=true;options.maxScanPerFrame=4;options.maintenanceMilliseconds=60000;
		manager.advance(.1,true,4096,preparedContext,preparedContext,preparedContext);
		var stats=manager.stats;
		check(stats.maintenancePasses==2 && stats.lastDiscoveryScans==4 && stats.lastCandidateScans==0,"Actual discovery scans obey the configured bound");
		check(phases(stats)>=0 && phases(stats)<=stats.maintenanceMilliseconds+.00001,"Phase clocks exclude final bookkeeping and do not double count");
		check(stats.maxMaintenanceMilliseconds>=stats.maintenanceMilliseconds && stats.deadlineExceededPasses==overruns,"Cumulative diagnostics without a changed CPU budget");
		options.requireBatchBenefitEvidence=false;options.minimumAgeSeconds=0;options.minimumUsedFrames=1;
		options.promotionMode=Immediate;
		manager.advance(.2,true,4096,preparedContext,preparedContext,preparedContext);
		check(stats.lastDiscoveryScans==4 && stats.promoted==4 && stats.queuedCandidates==0,"Instrumentation preserves admission and queue counts");
		var previousMax=stats.maxMaintenanceMilliseconds;
		options.promotionMode=Paced;
		options.profileTimings=false;manager.advance(.3,true,4096,preparedContext,preparedContext,preparedContext);
		check(phases(stats)==0 && stats.maxMaintenanceMilliseconds>=previousMax,"Disabling phase clocks clears stale readings, not high water marks");
		check(stats.lastPromotionBytes<=options.maxPromotionBytesPerFrame && stats.residentBytes<=options.maxResidentBytes,"Independent byte/memory ceilings remain intact");
		options.maintenanceMilliseconds=.000000001;var previousOverruns=stats.deadlineExceededPasses;
		manager.advance(.4,true,4096,preparedContext,preparedContext,preparedContext);
		// Coarse target clocks may report zero elapsed even though the deadline rounded to start.
		check(stats.deadlineExceededPasses==previousOverruns+(stats.maintenanceMilliseconds>options.maintenanceMilliseconds ? 1 : 0)
			&& stats.lastDiscoveryScans==0 && stats.lastCandidateScans==0,"Deadline accounting follows the target clock and declines later scans");
		manager.close();for(source in sources)source.dispose();
		trace('AssetProfileSmoke: $checks checks passed');
	}
}
