package;

import gxe.assets.AssetResidencyStats;

/** Constant-size fixture accounting. Reads existing counters, not resources or profiler zones. */
class MixedResidencySamples {
	var frames=0;
	var positiveBudgetFrames=0;
	var admissionFrames=0;
	var pendingFrames=0;
	var budgetTotal=0.;
	var budgetMax=0.;
	var queuedPeak=0;
	var pendingPeak=0;
	var firstPhases=[0,0,0,0];
	var firstAdmissions=[0,0];
	var initial:Array<Int>;
	var latest:Array<Int>;
	static final names=["headroomDeferrals","discoveryScans","candidateScans","uploadCalls",
		"shaderPublicationDeferrals","candidateBackoffSkips","evidenceRejected","costRejected",
		"preparationCapabilitySkips","allocationLimitSkips","migrationPeakSkips"];
	public function new(stats:AssetResidencyStats) {
		initial=counters(stats);latest=initial.copy();
	}
	static function counters(s:AssetResidencyStats):Array<Int> return [s.headroomDeferrals,0,0,s.uploadCalls,
		s.shaderPublicationDeferrals,s.candidateBackoffSkips,s.evidenceRejected,s.costRejected,
		s.preparationCapabilitySkips,s.allocationLimitSkips,s.migrationPeakSkips];
	public function record(s:AssetResidencyStats):Void {
		frames++;
		if(s.lastCpuBudgetMilliseconds>0)positiveBudgetFrames++;
		budgetTotal+=s.lastCpuBudgetMilliseconds;budgetMax=Math.max(budgetMax,s.lastCpuBudgetMilliseconds);
		if(s.firstPhase>=0 && s.firstPhase<4)firstPhases[s.firstPhase]++;
		if(s.firstAdmissionLane>=0 && s.firstAdmissionLane<2){admissionFrames++;firstAdmissions[s.firstAdmissionLane]++;}
		var pending=s.pendingPreparationBytes+s.pendingTreePreparationBytes+s.pendingMigrationBytes;
		if(pending>0)pendingFrames++;
		queuedPeak=Std.int(Math.max(queuedPeak,s.queuedCandidates));pendingPeak=Std.int(Math.max(pendingPeak,pending));
		// Keep cumulative counters separate from the scheduler's last-pass scan counts.
		latest[0]=s.headroomDeferrals;latest[1]+=s.lastDiscoveryScans;latest[2]+=s.lastCandidateScans;
		latest[3]=s.uploadCalls;latest[4]=s.shaderPublicationDeferrals;latest[5]=s.candidateBackoffSkips;
		latest[6]=s.evidenceRejected;latest[7]=s.costRejected;latest[8]=s.preparationCapabilitySkips;
		latest[9]=s.allocationLimitSkips;latest[10]=s.migrationPeakSkips;
	}
	public function summary():Dynamic {
		var changes:Dynamic={};for(i in 0...names.length)Reflect.setField(changes,names[i],latest[i]-initial[i]);
		return {frames:frames,positiveBudgetFrames:positiveBudgetFrames,admissionFrames:admissionFrames,
			pendingFrames:pendingFrames,meanBudgetMilliseconds:frames==0 ? 0 : budgetTotal/frames,
			maxBudgetMilliseconds:budgetMax,queuedPeak:queuedPeak,pendingPeakBytes:pendingPeak,
			firstPhases:firstPhases.copy(),firstAdmissions:firstAdmissions.copy(),counters:changes};
	}
}
