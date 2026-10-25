package;

class MixedResidencySamplesSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function main():Void {
		var stats=new gxe.assets.AssetResidencyStats();
		stats.headroomDeferrals=12;stats.uploadCalls=7;
		var samples=new MixedResidencySamples(stats),empty=samples.summary();
		check(empty.frames==0 && empty.meanBudgetMilliseconds==0,"Empty phase has no invented opportunity");
		check(empty.counters.uploadCalls==0 && empty.counters.headroomDeferrals==0,"Counters start at phase boundary");
		stats.headroomDeferrals++;stats.lastDiscoveryScans=0;stats.firstPhase=2;samples.record(stats);
		stats.lastCpuBudgetMilliseconds=.1;stats.firstPhase=3;stats.firstAdmissionLane=1;
		stats.lastDiscoveryScans=4;stats.lastCandidateScans=2;stats.uploadCalls+=2;
		stats.queuedCandidates=8;stats.pendingPreparationBytes=1024;samples.record(stats);
		stats.firstAdmissionLane=-1;stats.firstPhase=0;stats.lastCpuBudgetMilliseconds=0;
		stats.lastDiscoveryScans=1;stats.lastCandidateScans=0;stats.pendingPreparationBytes=0;samples.record(stats);
		var result=samples.summary();
		check(result.frames==3 && result.positiveBudgetFrames==1 && result.admissionFrames==1,"Budget and admission are distinct opportunities");
		check(result.counters.headroomDeferrals==1 && result.counters.uploadCalls==2,"Cumulative counters report phase deltas");
		check(result.counters.discoveryScans==5 && result.counters.candidateScans==2,"Last-pass scan counters are summed");
		check(result.pendingFrames==1 && result.pendingPeakBytes==1024 && result.queuedPeak==8,"Pending and queued work retain bounded peaks");
		check(result.meanBudgetMilliseconds==.1/3 && result.maxBudgetMilliseconds==.1,"Quoted CPU budget is not measured frame time");
		check(result.firstPhases[0]==1 && result.firstPhases[2]==1 && result.firstPhases[3]==1 && result.firstAdmissions[1]==1,"Scheduler rotations remain visible");
		result.firstPhases[0]=99;check(samples.summary().firstPhases[0]==1,"Report does not alias live counters");
		var next=new MixedResidencySamples(stats);check(next.summary().counters.uploadCalls==0,"Later phase does not inherit earlier activity");
		trace('MixedResidencySamplesSmoke: $checks checks passed');
	}
}
