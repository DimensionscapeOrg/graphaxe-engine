package gxe.assets;

/** Conservative starting budgets; not GPU timing guarantees. */
class AssetResidencyOptions {
	public var promotionMode:AssetPromotionMode = Paced;
	public var minimumAgeSeconds:Float = 0.25;
	public var minimumUsedFrames:Int = 3;
	public var idleSeconds:Float = 15;
	public var maxTrackedTextures:Int = 2048;
	public var maxScanPerFrame:Int = 128;
	public var maxLayersPerFamily:Int = 256;
	/** Require repeated compatible texture-capacity pressure, not just texture existence. */
	public var requireBatchBenefitEvidence:Bool = true;
	public var minimumBenefitFrames:Int = 2;
	public var benefitEvidenceSeconds:Float = 5;
	/** Bounded ordered workload history, including repeated entries within a run. */
	public var maxBenefitWindows:Int = 32;
	public var maxBenefitEntries:Int = 2048;
	/** Heuristic amortization, not measured GPU time or a guaranteed future lifetime. */
	public var benefitHorizonFrames:Int = 240;
	public var benefitBytesPerDraw:Int = 262144;
	public var minimumBenefitCostRatio:Float = 1;
	/** Opportunistic replacement generations; old backing stays live until atomic publication. */
	public var migrationEnabled:Bool = true;
	public var migrationIntervalSeconds:Float = 1;
	public var minimumMigrationAgeSeconds:Float = 2;
	public var maxMigrationMembers:Int = 256;
	/** Memory-only compaction must reclaim this much and pay for its preparation. */
	public var minimumCompactionBytes:Int = 65536;
	public var minimumCompactionCostRatio:Float = 0.5;
	/** Retry failed/cancelled opportunistic preparation without a per-frame allocation storm. */
	public var preparationRetrySeconds:Float = 1;
	/** Recheck unchanged rejected admission plans at most once per interval; zero disables backoff.
	 * Relevant source/evidence/capability/budget changes bypass the interval.
	 */
	public var rejectedCandidateRetrySeconds:Float = 1;
	/** Frozen mixed-size CPU tree pages; tiny/low-occupancy cohorts remain standalone. */
	public var maxTreePageSize:Int = 256;
	public var minimumTreeOccupancy:Float = 0.25;
	/** Raw publication/prepared-upload bytes and charged refresh work per stage pass.
	 * A pending staged allocation reserves its full size separately in maxResidentBytes.
	 */
	public var maxPromotionBytesPerFrame:Int = 262144;
	/** Bound indivisible driver allocations; larger proposals remain on their original backing.
	 * Independent of pacing. Raising this for loading screens explicitly accepts larger stalls.
	 */
	public var maxAllocationBytes:Int = 4194304;
	/** CPU destination bytes copied/extruded per paced pass. Page zero-allocation is separate. */
	public var maxCpuCopyBytesPerFrame:Int = 65536;
	/** Managed array/page bytes only, excluding originals, CPU shadows and driver overhead. */
	public var maxResidentBytes:Int = 16777216;
	/** Cooperative CPU deadline, checked between indivisible operations. */
	public var maintenanceMilliseconds:Float = 0.35;
	/** Optional phase clock reads for diagnosis; no sample arrays or logging in the scheduler. */
	public var profileTimings:Bool = false;
	/** Default-on staged upload feedback; false uses the configured byte ceiling without feedback. */
	public var adaptiveUploadBudget:Bool = true;
	/** Fraction of the remaining cooperative pass time offered to one staged adapter call. */
	public var uploadTimeFraction:Float = 0.75;
	/** Default-on measured main-frame work policy. Unknown/uncapped frames retain the hard cap. */
	public var frameHeadroomBudget:Bool=true;
	/** Maximum reserve; capped at 10% of the explicit frame interval for high-refresh targets. */
	public var frameReserveMilliseconds:Float=1;
	public var frameHeadroomFraction:Float=.25;
	/** Small correctness/pressure cleanup opportunity when discretionary headroom is zero. */
	public var cleanupFloorMilliseconds:Float=.05;
	/** Prepare observed/requested 2D and 3D variants in maintenance; false keeps lazy/manual compilation. */
	public var shaderWarmupEnabled:Bool=true;
	public var maxShaderWarmupTasks:Int=32;
	/** Exact standard-batch or UI variant descriptions retained per readiness job. */
	public var maxBatchShaderVariants:Int=64;
	/** Bound participating retained geometry caches; overflow draws uncached. */
	public var maxGeometryCaches:Int=32;
	/** Shared runtime retained vertex/index capacities, independent of texture budgets. */
	public var maxGeometryBytes:Int=67108864;
	public var maxGeometryBuffers:Int=1024;
	/** Bound renderer memory inspection registrations; no per-frame resource scans. */
	public var maxMemorySources:Int=32;
	/** Cold-start CPU admission estimate, not a compile/link time guarantee. */
	public var shaderWarmupEstimateMilliseconds:Float=.05;
	public function new() {}
	public function validate():Void {
		if ((promotionMode != Paced && promotionMode != Immediate)
			|| !Math.isFinite(minimumAgeSeconds) || minimumAgeSeconds < 0 || minimumUsedFrames < 1
			|| !Math.isFinite(idleSeconds) || idleSeconds <= minimumAgeSeconds || maxTrackedTextures < 1
			|| maxScanPerFrame < 1 || maxLayersPerFamily < 2 || maxLayersPerFamily > 256
			|| minimumBenefitFrames<1 || !Math.isFinite(benefitEvidenceSeconds) || benefitEvidenceSeconds<=0
			|| maxBenefitWindows < 1 || maxBenefitEntries < 2 || benefitHorizonFrames < 1 || benefitBytesPerDraw < 1
			|| !Math.isFinite(minimumBenefitCostRatio) || minimumBenefitCostRatio <= 0
			|| !Math.isFinite(migrationIntervalSeconds) || migrationIntervalSeconds<=0
			|| !Math.isFinite(minimumMigrationAgeSeconds) || minimumMigrationAgeSeconds<0 || maxMigrationMembers<1 || maxMigrationMembers>2048 || minimumCompactionBytes<1
			|| !Math.isFinite(minimumCompactionCostRatio) || minimumCompactionCostRatio<=0
			|| !Math.isFinite(preparationRetrySeconds) || preparationRetrySeconds<=0
			|| !Math.isFinite(rejectedCandidateRetrySeconds) || rejectedCandidateRetrySeconds<0
			|| maxTreePageSize < 32 || maxTreePageSize > 4096 || (maxTreePageSize & (maxTreePageSize-1)) != 0
			|| !Math.isFinite(minimumTreeOccupancy) || minimumTreeOccupancy <= 0 || minimumTreeOccupancy > 1
			|| maxPromotionBytesPerFrame < 1 || maxResidentBytes < 1 || maxAllocationBytes < 1 || maxCpuCopyBytesPerFrame < 1
			|| !Math.isFinite(maintenanceMilliseconds) || maintenanceMilliseconds <= 0
			|| !Math.isFinite(uploadTimeFraction) || uploadTimeFraction<=0 || uploadTimeFraction>1
			|| !Math.isFinite(frameReserveMilliseconds) || frameReserveMilliseconds<0
			|| !Math.isFinite(frameHeadroomFraction) || frameHeadroomFraction<=0 || frameHeadroomFraction>1
			|| !Math.isFinite(cleanupFloorMilliseconds) || cleanupFloorMilliseconds<0
			|| maxShaderWarmupTasks<1 || maxShaderWarmupTasks>2048
			|| maxBatchShaderVariants<1 || maxBatchShaderVariants>1024
			|| maxGeometryCaches<1 || maxGeometryCaches>2048
			|| maxGeometryBytes<0 || maxGeometryBuffers<0 || maxGeometryBuffers>65536
			|| maxMemorySources<1 || maxMemorySources>2048
			|| !Math.isFinite(shaderWarmupEstimateMilliseconds) || shaderWarmupEstimateMilliseconds<=0)
			throw new gx.errors.ArgumentError("Invalid engine asset residency budgets.");
	}
}
