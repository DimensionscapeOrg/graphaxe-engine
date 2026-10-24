package gxe.assets;

/** Scheduler accounting and explicitly labeled policy estimates; not measured GPU savings or total GPU memory. */
class AssetResidencyStats {
	public var tracked:Int = 0;
	public var promoted:Int = 0;
	public var families:Int = 0;
	public var treePages:Int = 0;
	public var treeRefreshes:Int = 0;
	public var residentBytes:Int = 0;
	/** High-water managed reservation, including simultaneous old/new generations; not GPU VRAM. */
	public var peakReservedBytes:Int=0;
	public var lastPromotionBytes:Int = 0;
	public var totalPromotions:Int = 0;
	public var capacitySkips:Int = 0;
	public var maintenanceMilliseconds:Float = 0;
	/** Measured CPU policy; not GPU frame headroom or an OS/VRAM measurement. */
	public var frameWorkSampled:Bool=false;
	public var estimatedRenderMilliseconds:Float=0;
	public var lastCpuBudgetMilliseconds:Float=0;
	public var headroomDeferrals:Int=0;
	/** True when CPU/headroom and per-pass copy/upload quotas were explicitly bypassed. */
	public var immediatePromotion:Bool=false;
	public var memoryTargetBytes:Int=0;
	public var pressureEvictions:Int=0;
	public var pressurePinnedSkips:Int=0;
	public var memoryPressureActive:Bool=false;
	/** Cooperative deadline diagnostics, not a hard CPU/GPU frame bound. */
	public var maintenancePasses:Int = 0;
	public var deadlineExceededPasses:Int = 0;
	public var maxMaintenanceMilliseconds:Float = 0;
	/** Runtime queue size, successful warmup steps and CPU wall time; not GPU readiness timings. */
	public var shaderWarmupTasks:Int=0;
	public var shaderWarmupCompilations:Int=0;
	public var shaderWarmupFailures:Int=0;
	public var shaderWarmupDeferrals:Int=0;
	public var shaderWarmupMilliseconds:Float=0;
	public var estimatedShaderWarmupMilliseconds:Float=0;
	public var lastShaderWarmupError:String;
	public var geometryCaches:Int=0;
	/** Shared retained vertex/index reservations, not total GPU memory or temporary buffers. */
	public var geometryRetainedBytes:Float=0;
	public var geometryRetainedBuffers:Int=0;
	public var peakGeometryRetainedBytes:Float=0;
	public var geometryBudgetDeferrals:Int=0;
	/** Admission rotation: 0 array queues, 1 mixed trees; -1 when admission is skipped. */
	public var firstAdmissionLane:Int=-1;
	public var lastCpuCopyBytes:Int=0;
	public var packingMilliseconds:Float=0;
	public var publicationMilliseconds:Float=0;
	public var maxPackingStepMilliseconds:Float=0;
	public var maxAllocationMilliseconds:Float=0;
	/** Name/setup work yielded before verified storage; includes no uploaded or allocated bytes. */
	public var allocationYields:Int=0;
	public var maxUploadCallMilliseconds:Float=0;
	public var pendingTreePreparationBytes:Int=0;
	public var preparationCapabilitySkips:Int=0;
	public var allocationLimitSkips:Int=0;
	/** Unchanged rejected array/tree plans skipped before simulation or page packing. */
	public var candidateBackoffSkips:Int=0;
	public var queuedCandidates:Int = 0;
	public var lastDiscoveryScans:Int = 0;
	public var lastCandidateScans:Int = 0;
	/** Last-pass phase wall times; zero unless options.profileTimings is enabled.
	 * Maintenance includes live refresh/retirement; preparation includes pending migrations.
	 * These exclude submission observation, ordinary lazy uploads and GPU execution.
	 */
	public var historyMilliseconds:Float = 0;
	public var cleanupMilliseconds:Float = 0;
	public var preparationMilliseconds:Float = 0;
	public var discoveryMilliseconds:Float = 0;
	public var admissionMilliseconds:Float = 0;
	public var migrationMilliseconds:Float = 0;
	/** Staged adapter-call CPU wall time, not publication/retirement or GPU execution. */
	public var lastUploadMilliseconds:Float = 0;
	public var lastAllocationMilliseconds:Float = 0;
	public var uploadCalls:Int = 0;
	public var uploadCostSamples:Int = 0;
	public var adaptiveUploadThrottles:Int = 0;
	public var lastUploadBudgetBytes:Int = 0;
	public var estimatedUploadMillisecondsPerKiB:Float = 0;
	/** First scheduler phase: 0 cleanup, 1 discovery/admission, 2 staged work/planning, 3 shader warmup. */
	public var firstPhase:Int = 0;
	/** Cleanup rotation: 0 trees, 1 aliases, 2 owned families, 3 geometry caches; -1 if skipped. */
	public var firstCleanupLane:Int = -1;
	public var arraysAvailable:Bool = false;
	public var texturePressureEvents:Int = 0;
	public var pendingPreparationBytes:Int = 0;
	public var lastPreparedUploadBytes:Int = 0;
	public var preparationFailures:Int = 0;
	/** Publication checks held for forecast standard shaders; not stalled frames or milliseconds. */
	public var shaderPublicationDeferrals:Int=0;
	/** Lost managed generations return to original sources and the normal staged admission path. */
	public var contextResets:Int = 0;
	public var recoveryRetirements:Int = 0;
	/** Raw-binding cohorts retain their backing identity and use the backend's lazy recovery. */
	public var recoveryPinnedSkips:Int = 0;
	/** Count of invalid aliases whose GPU layer refresh has not completed; no extra storage. */
	public var pendingRefreshes:Int = 0;
	public var lastRefreshUploadBytes:Int = 0;
	public var benefitWindows:Int = 0;
	public var benefitEntries:Int = 0;
	public var evidenceRejected:Int = 0;
	public var costRejected:Int = 0;
	public var lastEstimatedSavedDraws:Float = 0;
	public var lastBenefitCostRatio:Float = 0;
	public var lastCandidateBytes:Int = 0;
	/** Temporary new-generation storage; included in residentBytes, never additive. */
	public var pendingMigrationBytes:Int = 0;
	public var migrations:Int = 0;
	public var migrationCancellations:Int = 0;
	public var migrationFailures:Int = 0;
	public var migrationPeakSkips:Int = 0;
	public var lastMigrationReclaimedBytes:Int = 0;
	public function new() {}
}
