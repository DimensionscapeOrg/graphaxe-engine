package gxe.assets._internal;

import haxe.ds.ObjectMap;
import gx.rendering.ITextureUsageObserver;
import gx.rendering.ITextureBatchPressureObserver;
import gx.rendering.ITextureBatchCapabilityObserver;
import gx.rendering.TextureBatchCapabilities;
import gx.rendering.ITextureBindingObserver;
import gx.rendering.BatchTextureInfo;
import gx.rendering.ITextureArrayPreparationContext;
import gx.rendering.ITextureArrayRefreshContext;
import gx.rendering.ITexturePreparationContext;
import gx.rendering.RenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureData;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.textures.TextureTreeLease;
import gx.textures.TexturePlacement;
import gx.textures.TextureReplica;
import gx.textures.TexturePayloadSnapshot;
import gx.textures._internal.ShelfAtlasPacker;
import gx.math.Rectangle;
import gx.utils.TimeTools;

/** Runtime-scoped policy; textures stay caller-owned. Never mutates resources during observation. */
@:dox(hide)
class ResidencyCoordinator implements ITextureUsageObserver implements ITextureBatchCapabilityObserver implements ITextureBindingObserver implements gx.runtime.IRuntimeWorkObserver implements gxe.rendering.IModelTextureUsageObserver implements gxe.rendering.IModelShaderUsageObserver {
	private static var runtimes:ObjectMap<GraphaxeRuntime, ResidencyCoordinator> = new ObjectMap();
	private static var nextId:Int = 0;
	public var options(default, null):gxe.assets.AssetResidencyOptions;
	public var loadingOptions(default, null):gxe.assets.TextureLoadingOptions;
	private var loadingPolicy:TextureLoadingPolicy;
	public var stats(default, null) = new gxe.assets.AssetResidencyStats();
	private var runtime:GraphaxeRuntime;
	private var closed:Bool=false;
	private var previous:ITextureUsageObserver;
	private var previousPressure:ITextureBatchPressureObserver;
	private var previousCapabilities:ITextureBatchCapabilityObserver;
	private var previousBindings:ITextureBindingObserver;
	private var previousWork:gx.runtime.IRuntimeWorkObserver;
	private var previousModels:gxe.rendering.IModelTextureUsageObserver;
	private var previousModelShaders:gxe.rendering.IModelShaderUsageObserver;
	private var modelShaders:ResidencyModelShaders;
	public function observeModelShaderTexture(renderer:gxe.rendering.IModelShaderPreparation,texture:Texture,gpu:Bool,candidate:Bool):Void {
		if(previousModelShaders!=null)previousModelShaders.observeModelShaderTexture(renderer,texture,gpu,candidate);
		if(closed)return;
		if(options.shaderWarmupEnabled && renderer!=null && texture!=null && renderer.canPrepareModelShaders(runtime))modelShaders.observe(renderer,texture.data,gpu,candidate,time);
	}
	public static function forgetModelShaderEvidence(runtime:GraphaxeRuntime,renderer:gxe.rendering.IModelShaderPreparation):Void {
		var owner=runtime!=null ? runtimes.get(runtime) : null;if(owner!=null)owner.modelShaders.forget(renderer);
	}
	private var frameBudget=new ResidencyFrameBudget();
	private var renderStart:Float=0;
	private var updateWork:Float=0;
	private var targetFps:Float=0;
	private var maintenanceSpent:Float=0;
	private var discretionary:Bool=true;
	private var pressureCursor:Int=0;
	private var resumeAfter:Float=0;
	public var memoryPressureBytes(default,set):Null<Int>=null;
	private function set_memoryPressureBytes(value:Null<Int>):Null<Int> {
		if(value!=null && value<0)throw new gx.errors.ArgumentError("Memory pressure target must be non-negative.");
		if(memoryPressureBytes!=null && value==null)resumeAfter=time+options.preparationRetrySeconds;
		return memoryPressureBytes=value;
	}
	public function renderStarting(updateMilliseconds:Float,targetFrameRate:Float):Void {
		if(!closed){renderStart=TimeTools.nowSeconds();updateWork=updateMilliseconds;targetFps=targetFrameRate;maintenanceSpent=0;}
		if(previousWork!=null)previousWork.renderStarting(updateMilliseconds,targetFrameRate);
	}
	public function renderCompleted(cpuMilliseconds:Float,successful:Bool):Void {
		if(!closed)frameBudget.record(TimeTools.nowSeconds(),Math.max(0,cpuMilliseconds-maintenanceSpent),successful);
		if(previousWork!=null)previousWork.renderCompleted(cpuMilliseconds,successful);
	}
	private var bindingFamilies:ObjectMap<TextureArrayFamily,Array<ResidencyRecord>> = new ObjectMap();
	private var bindingPages:ObjectMap<TextureData,Array<ResidencyRecord>> = new ObjectMap();
	private var pending:ResidencyAliasFamily;
	private var preparationQueue:Array<ResidencyAliasFamily>=[];
	private var pendingContext:ITextureArrayPreparationContext;
	private var pendingTree:ResidencyTree;
	private var texturePreparer:ITexturePreparationContext;
	private var resourceContext:Dynamic;
	private var resourceGeneration:Int = 0;
	private var immediate:Bool=false;
	private var workSerial:Int=0;
	private var migration:ResidencyMigration;
	private var migrationCursor:Int = 0;
	private var nextMigrationTime:Float = 0;
	private var migrationArrayLane:Bool = false;
	private var costModel:ResidencyCostModel;
	private var uploadBudget=new ResidencyUploadBudget();
	private var phaseCursor:Int=0;
	private var cleanupCursor:Int=0;
	private var passDeadline:Float=0;
	private var shaderWarmup=new ShaderWarmupQueue();
	private var batchShaderContext:gx.rendering.IBatchShaderPreparationContext;
	private var batchShaderLink:BatchShaderObserverLink;
	private var observedBatchShaders:gxe.assets.BatchShaderWarmup;
	private var shaderRequests:Array<IShaderWarmupRequest>=[];
	public function requestShaderWarmup(task:IShaderWarmupRequest):Void {
		if(closed || shaderRequests.length>=options.maxShaderWarmupTasks)return;
		shaderRequests.push(task);
		if(options.shaderWarmupEnabled)task.setBackgroundScheduled(shaderWarmup.observe(task,TimeTools.nowSeconds(),frame,options.maxShaderWarmupTasks,true));
	}
	private function bindBatchShaderContext(context:RenderContext):Void {
		var next=options.shaderWarmupEnabled && owners>0 && Std.isOfType(context,gx.rendering.IBatchShaderPreparationContext)
			? (cast context:gx.rendering.IBatchShaderPreparationContext) : null;
		if(next==batchShaderContext)return;
		if(batchShaderLink!=null) {
			batchShaderLink.deactivate();
			if(batchShaderContext!=null && batchShaderContext.batchShaderObserver==batchShaderLink)
				batchShaderContext.batchShaderObserver=batchShaderLink.previous;
		}
		batchShaderContext=next;batchShaderLink=null;
		if(next!=null) {
			batchShaderLink=new BatchShaderObserverLink(this,next.batchShaderObserver);next.batchShaderObserver=batchShaderLink;
			if(observedBatchShaders==null)observedBatchShaders=new gxe.assets.BatchShaderWarmup(function()return batchShaderContext,runtime,options.maxBatchShaderVariants);
		}
	}
	public function batchShaderUsed(mode:gx.rendering.TextureBatchMode,samplers:Int):Void {
		if(owners<=0 || !options.shaderWarmupEnabled || observedBatchShaders==null)return;
		var key=(cast mode:Int)*257+samplers;
		if(!observedBatchShaders.contains(key) && !observedBatchShaders.add(new gx.rendering.BatchShaderVariant(mode,samplers)))return;
		shaderWarmup.observe(observedBatchShaders,TimeTools.nowSeconds(),frame,options.maxShaderWarmupTasks);
	}
	public function batchShaderCompiled(mode:gx.rendering.TextureBatchMode,samplers:Int,milliseconds:Float):Void {
		if(options.shaderWarmupEnabled && owners>0)shaderWarmup.record(milliseconds);
	}
	public function batchFastQuadUsed():Void {
		if(owners<=0 || !options.shaderWarmupEnabled || observedBatchShaders==null)return;
		var variant=new gx.rendering.BatchShaderVariant(gx.rendering.TextureBatchMode.SINGLE,1,true);
		if(!observedBatchShaders.contains(variant.key) && !observedBatchShaders.add(variant))return;
		shaderWarmup.observe(observedBatchShaders,TimeTools.nowSeconds(),frame,options.maxShaderWarmupTasks);
	}
	public function batchFastQuadCompiled(milliseconds:Float):Void {
		if(options.shaderWarmupEnabled && owners>0)shaderWarmup.record(milliseconds);
	}
	private function refreshShaderRequests():Void {
		var i=0;
		while(i<shaderRequests.length) {
			var task=shaderRequests[i];
			if(!task.canWarmShaders(runtime)){task.setBackgroundScheduled(false);shaderRequests.splice(i,1);continue;}
			task.setBackgroundScheduled(options.shaderWarmupEnabled && shaderWarmup.observe(task,TimeTools.nowSeconds(),frame,options.maxShaderWarmupTasks,true));i++;
		}
	}
	private var geometryMaintenance=new GeometryMaintenanceQueue();
	private var geometryBudget:GeometryBudget;
	public static function budgetGeometry(runtime:GraphaxeRuntime):GeometryBudget {
		var owner=runtime!=null ? runtimes.get(runtime) : null;
		return owner!=null && owner.owners>0 ? owner.geometryBudget : null;
	}
	private var memorySources:Array<gxe.assets.IAssetMemorySource>=[];
	private var memorySourceSet:ObjectMap<gxe.assets.IAssetMemorySource,Bool>=new ObjectMap();
	public static function observeMemory(runtime:GraphaxeRuntime,source:gxe.assets.IAssetMemorySource):Void {
		var owner=runtime!=null ? runtimes.get(runtime) : null;
		if(owner!=null && owner.owners>0 && source!=null && !owner.memorySourceSet.exists(source)
			&& owner.memorySources.length<owner.options.maxMemorySources) {
			owner.memorySources.push(source);owner.memorySourceSet.set(source,true);
		}
	}
	public static function forgetMemory(runtime:GraphaxeRuntime,source:gxe.assets.IAssetMemorySource):Void {
		var owner=runtime!=null ? runtimes.get(runtime) : null;
		if(owner!=null){owner.memorySources.remove(source);owner.memorySourceSet.remove(source);}
	}
	public static function observeGeometry(runtime:GraphaxeRuntime,task:IGeometryCacheMaintenance):Void {
		var owner=runtime!=null ? runtimes.get(runtime) : null;
		if(owner!=null && owner.owners>0)owner.geometryMaintenance.observe(task,owner.options.maxGeometryCaches);
	}
	public static function forgetGeometry(runtime:GraphaxeRuntime,task:IGeometryCacheMaintenance):Void {
		var owner=runtime!=null ? runtimes.get(runtime) : null;
		if(owner!=null)owner.geometryMaintenance.remove(task);
	}
	/** Register only with an existing engine owner, never create policy from a draw. */
	public static function observeShaders(runtime:GraphaxeRuntime,task:IShaderWarmupTask):Void {
		var owner=runtime!=null ? runtimes.get(runtime) : null;
		if(owner!=null && owner.owners>0 && owner.options.shaderWarmupEnabled)
			owner.shaderWarmup.observe(task,TimeTools.nowSeconds(),owner.frame,owner.options.maxShaderWarmupTasks);
	}
	public static function forgetShaders(runtime:GraphaxeRuntime,task:IShaderWarmupTask):Void {
		var owner=runtime!=null ? runtimes.get(runtime) : null;
		if(owner!=null){owner.shaderWarmup.remove(task);if(Std.isOfType(task,IShaderWarmupRequest))owner.shaderRequests.remove(cast task);}
	}
	public static function recordShaderCompilation(runtime:GraphaxeRuntime,milliseconds:Float):Void {
		var owner=runtime!=null ? runtimes.get(runtime) : null;
		if(owner!=null && owner.owners>0 && owner.options.shaderWarmupEnabled)owner.shaderWarmup.record(milliseconds);
	}
	private var treePreferred:Map<String,Bool> = new Map();
	private var treePreferredKeys:Array<String> = [];
	private var nextResourceId:Int = 0;
	private var evidenceScans:Int=0;
	private var owners:Int = 0;
	private var frame:Int = 0;
	private var time:Float = 0;
	private var cursor:Int = 0;
	private var familyCursor:Int = 0;
	private var candidateCursor:Int = 0;
	private var pendingCount:Int = 0;
	private var records:Array<ResidencyRecord> = [];
	private var byData:ObjectMap<TextureData, ResidencyRecord> = new ObjectMap();
	private var families:Array<ResidencyFamily> = [];
	private var trees:Array<ResidencyTree> = [];
	private var aliases:Array<ResidencyAliasFamily> = [];
	private var aliasCursor:Int = 0;
	private var treeCursor:Int = 0;
	private var treeCandidateCursor:Int = 0;
	private var treePma:Bool = false;
	private var admissionTurn:Int=0;
	private var candidates:Map<String, Array<ResidencyRecord>> = new Map();
	private var candidateKeys:Array<String> = [];
	private var arrayRejections:Map<String,AdmissionRejection> = new Map();
	private var treeRejections:Map<Int,AdmissionRejection> = new Map();
	private var treeSamplingTurn:Int = 0;
	private var admissionPolicy:AdmissionPolicy;
	private var admissionRevision:Int=0;

	public static function acquire(runtime:GraphaxeRuntime, options:gxe.assets.AssetResidencyOptions, ?loadingOptions:gxe.assets.TextureLoadingOptions):ResidencyCoordinator {
		var result = runtimes.get(runtime);
		if (result == null) {
			result = new ResidencyCoordinator(options, loadingOptions); result.runtime = runtime;
			result.loadingPolicy.attach(runtime);
			result.previous = runtime.painter.textureUsageObserver;
			result.previousPressure=Std.isOfType(result.previous,ITextureBatchPressureObserver) ? cast result.previous : null;
			result.previousCapabilities=Std.isOfType(result.previous,ITextureBatchCapabilityObserver) ? cast result.previous : null;
			result.previousBindings=Std.isOfType(result.previous,ITextureBindingObserver) ? cast result.previous : null;
			result.previousModels=Std.isOfType(result.previous,gxe.rendering.IModelTextureUsageObserver) ? cast result.previous : null;
			result.previousModelShaders=Std.isOfType(result.previous,gxe.rendering.IModelShaderUsageObserver) ? cast result.previous : null;
			result.previousWork=runtime.workObserver;runtime.workObserver=result;
			runtime.painter.textureUsageObserver = result; runtimes.set(runtime, result);
		}
		result.owners++; return result;
	}
	public static function release(value:ResidencyCoordinator):Void {
		if (value == null || value.owners <= 0) return;
		value.owners--;
		if (value.owners == 0 && !value.runtime.isRenderScopeActive()) value.close();
	}
	public function new(options:gxe.assets.AssetResidencyOptions, ?loadingOptions:gxe.assets.TextureLoadingOptions) {
		this.options = options; options.validate(); costModel = new ResidencyCostModel(options);
		this.loadingOptions = loadingOptions != null ? loadingOptions : new gxe.assets.TextureLoadingOptions();
		this.loadingOptions.validate(); loadingPolicy = new TextureLoadingPolicy(this.loadingOptions);
		geometryBudget=new GeometryBudget(options,stats);
		modelShaders=new ResidencyModelShaders(options);
	}
	/** On-demand only. Includes current originals, authored families and unpublished work. */
	public function inspectMemory(context:RenderContext,?rendererCollector:gxe.assets.AssetMemoryCollector):gxe.assets.AssetResidencyMemoryStats {
		var collector=new ResidencyMemoryCollector(context);
		for(record in records) {collector.source(record.data);collector.sourcePixels(record.pixels);if(record.payload!=null)for(bytes in record.payload.bytes)collector.sourcePixels(bytes);}
		if(migration!=null)for(member in migration.members) {collector.sourcePixels(member.pixels);if(member.payload!=null)for(bytes in member.payload.bytes)collector.sourcePixels(bytes);}
		// Collect sources before replicas: sharing a Bytes object is not a CPU allocation.
		for(record in records)if(record.replica!=null && record.replica.texture!=null)
			collector.replica(record.replica,record.preparing);
		for(group in families)collector.family(group.family,false);
		for(group in aliases) {
			collector.family(group.family,false);
			for(replica in group.retiredReplicas)collector.replica(replica,false);
		}
		for(group in trees)collector.backing(group.backingData,false);
		if(pending!=null)collector.family(pending.family,true);
		for(group in preparationQueue)collector.family(group.family,true);
		if(pendingTree!=null) {
			collector.backing(pendingTree.backingData,true);
			for(record in pendingTree.members)if(record.lease!=null)collector.backing(record.lease.entry.page.texture.data,true);
		}
		if(migration!=null) {
			collector.family(migration.family,true);collector.backing(migration.backingData,true);
			for(member in migration.members) {
				if(member.lease!=null)collector.backing(member.lease.entry.page.texture.data,true);
				collector.replica(member.replica,true);
			}
		}
		collector.result.reservedManagedBytes=stats.residentBytes;
		collector.result.peakReservedManagedBytes=stats.peakReservedBytes;
		collector.result.reservedTemporaryBytes=stats.pendingPreparationBytes+stats.pendingTreePreparationBytes+stats.pendingMigrationBytes;
		if(rendererCollector==null)rendererCollector=new gxe.assets.AssetMemoryCollector();
		for(source in memorySources)rendererCollector.collect(runtime,source);
		collector.result.renderers=rendererCollector.result;
		return collector.result;
	}
	private function reserveBytes(bytes:Int):Void {
		stats.residentBytes+=bytes;
		if(stats.residentBytes>stats.peakReservedBytes)stats.peakReservedBytes=stats.residentBytes;
	}
	public function beforeRender(context:RenderContext):Void {
		if(closed){if(previous!=null)previous.beforeRender(context);return;}
		bindBatchShaderContext(context);
		if (!context.isFrameActive()) {
			if (costModel.windows > 0) {
				var sampling = Std.isOfType(context,gx.rendering.ITextureSamplingContext)
					&& (cast context:gx.rendering.ITextureSamplingContext).supportsTextureSamplingData();
				costModel.setContext(context.getMaxBatchTextureSlots() + ":" + context.supportsTextureArrays() + ":" + sampling);
			}
			if (runtime != null && owners == 0) close();
			else if(runtime==null || runtime.__isRenderFrameActive()) advance(TimeTools.nowSeconds(), context.supportsTextureArrays(), context.getMaxTextureSize(),
				Std.isOfType(context,ITextureArrayPreparationContext) ? cast context : null,
				Std.isOfType(context,ITextureArrayRefreshContext) ? cast context : null,
				Std.isOfType(context,ITexturePreparationContext) ? cast context : null);
		}
		if (previous != null) previous.beforeRender(context);
	}
	public function observeTexture(texture:Texture):Void {
		if (previous != null) previous.observeTexture(texture);
		if (closed || (runtime != null && owners == 0)) return;
		var data = texture != null ? texture.data : null;
		if (data == null || data.disposed) return;
		var record = byData.get(data);
		if (record == null) {
			// Only consenting producers may borrow a second backing. Their family stays intact.
			if (!unassigned(data)) return;
			if (records.length >= options.maxTrackedTextures) { stats.capacitySkips++; return; }
			record = new ResidencyRecord(data, time); record.resourceId = nextResourceId++;
			byData.set(data, record); records.push(record); stats.tracked = records.length;
		}
		record.lastSeen = time;
		if (record.lastFrame != frame) { record.lastFrame = frame; record.usedFrames++; }
	}
	public function getTextureEvidenceLimit():Int {
		var limit = Std.int(Math.min(options.maxScanPerFrame,options.maxBenefitEntries));
		return previousPressure != null ? Std.int(Math.min(limit,previousPressure.getTextureEvidenceLimit())) : limit;
	}
	public function getModelEvidenceLimit():Int {
		var limit=Std.int(Math.min(options.maxScanPerFrame-evidenceScans,options.maxBenefitEntries));
		return previousModels!=null ? Std.int(Math.min(limit,previousModels.getModelEvidenceLimit())) : limit;
	}
	public function beginModelEvidence(domain:String,enabled:Bool,arrays:Bool,maxInstances:Int):Void {
		if(previousModels!=null)previousModels.beginModelEvidence(domain,enabled,arrays,maxInstances);
		if(closed)return;
		costModel.beginInstances(domain,enabled,arrays,maxInstances);
		stats.benefitWindows=costModel.windows;stats.benefitEntries=costModel.entries;
	}
	public function observeModelTextureRun(domain:String,textures:Array<Texture>,draws:Int,arrays:Bool,maxInstances:Int):Void {
		if(previousModels!=null)previousModels.observeModelTextureRun(domain,textures,draws,arrays,maxInstances);
		if(closed)return;
		if(textures==null || textures.length>getModelEvidenceLimit()){stats.evidenceRejected++;return;}
		evidenceScans+=textures.length;
		var sources:Array<TextureData>=[],key=new StringBuf();
		for(index in 0...textures.length) {
			var data=textures[index]!=null ? textures[index].data : null;
			if(data==null || data.disposed){stats.evidenceRejected++;return;}
			var record=byData.get(data);sources.push(data);key.add(":");
			key.add(record!=null ? Std.string(record.resourceId) : "context-"+index);
		}
		if(!costModel.observeInstances(domain,key.toString(),sources,draws,arrays,maxInstances))stats.evidenceRejected++;
		stats.benefitWindows=costModel.windows;stats.benefitEntries=costModel.entries;
	}
	public function textureCapacityReached(textures:Array<Texture>,capacity:Int,breaks:Int):Void {
		if (previousPressure != null) previousPressure.textureCapacityReached(textures,capacity,breaks);
		observePressure(textures,capacity,breaks,null);
	}
	public function textureCapacityReachedWithCapabilities(textures:Array<Texture>,capacity:Int,breaks:Int,capabilities:TextureBatchCapabilities):Void {
		if (previousCapabilities != null) previousCapabilities.textureCapacityReachedWithCapabilities(textures,capacity,breaks,capabilities);
		else if (previousPressure != null && capabilities.allowsRegions) previousPressure.textureCapacityReached(textures,capacity,breaks);
		observePressure(textures,capacity,breaks,capabilities);
	}
	private function observePressure(textures:Array<Texture>,capacity:Int,breaks:Int,capabilities:TextureBatchCapabilities):Void {
		if(closed)return;
		stats.texturePressureEvents += breaks;
		if (textures == null || textures.length > options.maxScanPerFrame-evidenceScans) { stats.evidenceRejected++; return; }
		evidenceScans += textures.length;
		var sources:Array<TextureData> = [], key = new StringBuf(); key.add(capacity); key.add(":"); key.add(breaks);
		for (index in 0...textures.length) {
			var texture=textures[index];
			var data = texture != null ? texture.data : null, record = data != null ? byData.get(data) : null;
			if (data == null || data.disposed) { stats.evidenceRejected++; return; }
			// Non-candidates still consume actual slots. Keep them as immutable window
			// context, not discovery records or prospective replacement members. The cost
			// model verifies exact incoming identities before reusing a contextual key.
			if (record != null && capabilities != null) record.noteSampling(capabilities.samplingOf(index));
			sources.push(data); key.add(":");
			key.add(record != null ? Std.string(record.resourceId) : "context-"+index);
		}
		if (!costModel.observe(key.toString(),sources,capacity,breaks,capabilities)) stats.evidenceRejected++;
		stats.benefitWindows = costModel.windows; stats.benefitEntries = costModel.entries;
	}
	public function observeRawTextureBindings(info:BatchTextureInfo):Void {
		if(previousBindings!=null)previousBindings.observeRawTextureBindings(info);
		if(closed || info==null)return;
		observeBindingTexture(info.texture);if(info.textures!=null)for(value in info.textures)observeBindingTexture(value);
		observeBindingFamily(info.arrayFamily);if(info.arrayFamilies!=null)for(value in info.arrayFamilies)observeBindingFamily(value);
	}
	private function markBindingRecord(record:ResidencyRecord):Void {
		if(record==null || record.bindingFrame==frame)return;
		record.bindingFrame=frame;record.bindingUntil=time+options.idleSeconds;record.lastSeen=time;
		if(record.lastFrame!=frame){record.lastFrame=frame;record.usedFrames++;}
	}
	private function observeBindingTexture(value:Texture):Void {
		if(value==null || value.data==null)return;markBindingRecord(byData.get(value.data));
		var peers=bindingPages.get(value.data);if(peers!=null)for(record in peers)markBindingRecord(record);
	}
	private function observeBindingFamily(value:TextureArrayFamily):Void {
		if(value==null)return;var peers=bindingFamilies.get(value);if(peers!=null)for(record in peers)markBindingRecord(record);
	}
	private function indexTree(group:ResidencyTree):Void {
		group.backingData=group.members[0].lease.entry.page.texture.data;
		// Managed backing is not another discovery source. Recursive page placements would
		// invalidate the original source-relative placements that pin this page.
		group.backingData.automaticBatching=false;bindingPages.set(group.backingData,group.members);
	}
	private function hasBenefit(data:TextureData):Bool {
		return !options.requireBatchBenefitEvidence || costModel.hasBenefit(data);
	}
	private function estimate(members:Array<ResidencyRecord>,bytes:Int,copyBytes:Float,array:Bool):gxe.assets._internal.ResidencyCostModel.ResidencyEstimate {
		if (!options.requireBatchBenefitEvidence) return {accepted:true,savedDraws:0,ratio:0,bytes:bytes};
		var result = costModel.evaluate([for(record in members) record.data],bytes,copyBytes,array);
		stats.lastEstimatedSavedDraws = result.savedDraws; stats.lastBenefitCostRatio = result.ratio; stats.lastCandidateBytes = bytes;
		if (!result.accepted) stats.costRejected++;
		return result;
	}
	/** Safe-boundary scheduler separated for deterministic policy tests. */
	public function replayRetainedFrame():Void {
		if (previous != null) previous.replayRetainedFrame();
		if(closed)return;
		for (record in records) if (record.lastFrame == frame - 1) {
			record.lastFrame = frame; record.lastSeen = time; record.usedFrames++;
			if(record.bindingFrame==frame-1){record.bindingFrame=frame;record.bindingUntil=time+options.idleSeconds;}
		}
		costModel.replay(function(data) { var record = byData.get(data); return record != null && record.lastFrame == frame; });
	}

	/** Safe-boundary scheduler separated for deterministic policy tests. */
	public function advance(now:Float, arraysSupported:Bool, maxTextureSize:Int,?preparer:ITextureArrayPreparationContext,?refresher:ITextureArrayRefreshContext,?texturePreparer:ITexturePreparationContext):Void {
		if(closed)return;
		var start = TimeTools.nowSeconds();
		shaderWarmup.beginPass();
		options.validate(); time = now; frame++;
		reconcileContext(preparer != null ? cast preparer : cast texturePreparer);
		refreshShaderRequests();
		immediate=options.promotionMode==gxe.assets.AssetPromotionMode.Immediate;
		stats.immediatePromotion=immediate;
		if(this.texturePreparer!=texturePreparer && pendingTree!=null)cancelTreePreparation();
		this.texturePreparer=texturePreparer;
		stats.lastCpuCopyBytes=0;stats.packingMilliseconds=stats.publicationMilliseconds=0;
		stats.lastPromotionBytes = 0; stats.lastPreparedUploadBytes=0; stats.lastRefreshUploadBytes=0; stats.arraysAvailable = arraysSupported;evidenceScans=0;
		stats.lastDiscoveryScans=0;stats.lastCandidateScans=0;
		stats.lastUploadMilliseconds=stats.lastAllocationMilliseconds=0;stats.lastUploadBudgetBytes=0;
		stats.firstCleanupLane=-1;
		stats.firstAdmissionLane=-1;
		stats.historyMilliseconds=stats.cleanupMilliseconds=stats.preparationMilliseconds=0;
		stats.discoveryMilliseconds=stats.admissionMilliseconds=stats.migrationMilliseconds=0;
		var cpuBudget=options.maintenanceMilliseconds;
		if(!immediate && runtime!=null && options.frameHeadroomBudget)cpuBudget=frameBudget.quote(start,cpuBudget,targetFps,updateWork,
			Math.max(0,(start-renderStart)*1000),options.frameReserveMilliseconds,options.frameHeadroomFraction);
		stats.frameWorkSampled=frameBudget.sampled;stats.estimatedRenderMilliseconds=frameBudget.renderMilliseconds;
		stats.lastCpuBudgetMilliseconds=cpuBudget;
		var shaderBudget=cpuBudget;
		if(immediate && runtime!=null && options.frameHeadroomBudget)
			shaderBudget=frameBudget.quote(start,options.maintenanceMilliseconds,targetFps,updateWork,
				Math.max(0,(start-renderStart)*1000),options.frameReserveMilliseconds,options.frameHeadroomFraction);
		discretionary=cpuBudget>0 && memoryPressureBytes==null && now>=resumeAfter;
		if(cpuBudget==0)stats.headroomDeferrals++;
		var activeBudget=Math.min(options.maintenanceMilliseconds,Math.max(cpuBudget,options.cleanupFloorMilliseconds));
		var profile=options.profileTimings, next=0.0, deadline = immediate ? Math.POSITIVE_INFINITY : start + activeBudget / 1000;
		passDeadline=deadline;
		costModel.beginFrame(frame,time);
		modelShaders.maintain(time);
		for (key in treePreferredKeys) treePreferred.remove(key); treePreferredKeys.resize(0);
		if(profile)stats.historyMilliseconds=(TimeTools.nowSeconds()-start)*1000;
		var changed=applyMemoryPressure(deadline),initialPending=pending,initialMigration=migration,initialTree=pendingTree;
		if(!options.shaderWarmupEnabled)shaderWarmup.clear();
		stats.firstPhase=phaseCursor;phaseCursor=(phaseCursor+1)%4;
		// Bounded rotating opportunities, not a hard operation-time guarantee. Unspent slices
		// are not permission to grow the configured CPU/byte/memory ceilings.
		for(slot in 0...4) {
			var phase=(stats.firstPhase+slot)%4,phaseStart=TimeTools.nowSeconds();
			if(phaseStart>=deadline)break;
			var phaseDeadline=immediate ? deadline : Math.min(deadline,phaseStart+activeBudget/3000);
			switch phase {
				case 0:
					stats.firstCleanupLane=cleanupCursor;cleanupCursor=(cleanupCursor+1)%4;
					for(lane in 0...4) {
						var laneDeadline=immediate ? deadline : Math.min(phaseDeadline,TimeTools.nowSeconds()+activeBudget/12000);
						switch (stats.firstCleanupLane+lane)%4 {
							case 0: if(maintainTrees(now,laneDeadline))changed=true;
							case 1: if(maintainAliases(now,arraysSupported,laneDeadline,refresher))changed=true;
							case 2: if(maintainFamilies(now,arraysSupported,laneDeadline))changed=true;
							case 3: geometryMaintenance.advance(runtime,now,Math.min(laneDeadline,start+activeBudget/1000));
						}
					}
					if(profile)stats.cleanupMilliseconds=(TimeTools.nowSeconds()-phaseStart)*1000;
				case 1:
					if(!discretionary)continue;
					queueCandidates(now,maxTextureSize,immediate ? deadline : Math.min(phaseDeadline,phaseStart+activeBudget/6000));
					if(profile){next=TimeTools.nowSeconds();stats.discoveryMilliseconds=(next-phaseStart)*1000;}
					if(admitCandidates(now,arraysSupported,maxTextureSize,preparer,phaseDeadline))changed=true;
					if(profile)stats.admissionMilliseconds=(TimeTools.nowSeconds()-next)*1000;
				case 2:
					if(!discretionary)continue;
					// New preparations started elsewhere this pass wait until the next boundary.
					if(migration!=null && migration==initialMigration && advanceMigration(arraysSupported,preparer,phaseDeadline))changed=true;
					if(pending!=null && pending==initialPending) {
						if(advancePreparation(arraysSupported,preparer,phaseDeadline))changed=true;
						if(!immediate && pending==initialPending && preparationQueue.length>0) {
							preparationQueue.push(pending);pending=preparationQueue.shift();pendingContext=pending.context;
						}
					}
					if(pendingTree!=null && pendingTree==initialTree && advanceTreePreparation(phaseDeadline))changed=true;
					if(profile){next=TimeTools.nowSeconds();stats.preparationMilliseconds=(next-phaseStart)*1000;}
					if(migration==null && pending==null && pendingTree==null && options.migrationEnabled && now>=nextMigrationTime && TimeTools.nowSeconds()<phaseDeadline)
						if(planMigration(arraysSupported,maxTextureSize,preparer,phaseDeadline))changed=true;
					if(profile)stats.migrationMilliseconds=(TimeTools.nowSeconds()-next)*1000;
				case 3:
					// Immediate texture promotion does not bypass shader/headroom pacing.
					shaderWarmup.advance(runtime,now,Math.min(deadline,start+shaderBudget/1000),options,
						discretionary && (runtime==null || !runtime.isRenderScopeActive()));
			}
		}
		// Explicit warm-up policy: drain already admitted work, but stop on a no-progress
		// acknowledgement. A broken/temporarily unavailable adapter cannot spin forever.
		var drainStart=profile ? TimeTools.nowSeconds() : 0;
		if(immediate && discretionary)for(_ in 0...options.maxTrackedTextures+3) {
			var before=workSerial;
			if(pending==null && pendingTree==null && migration==null)admitCandidates(now,arraysSupported,maxTextureSize,preparer,deadline);
			if(pending!=null && advancePreparation(arraysSupported,preparer,deadline))changed=true;
			if(pendingTree!=null && advanceTreePreparation(deadline))changed=true;
			if(migration!=null && advanceMigration(arraysSupported,preparer,deadline))changed=true;
			if(before==workSerial)break;
		}
		if(profile && immediate)stats.preparationMilliseconds+=(TimeTools.nowSeconds()-drainStart)*1000;
		stats.tracked=records.length;stats.families=families.length+aliases.length;stats.treePages=trees.length;
		stats.benefitWindows=costModel.windows;stats.benefitEntries=costModel.entries;
		if(changed && runtime!=null)runtime.painter.invalidateRetainedScene();
		stats.queuedCandidates=pendingCount;stats.maintenancePasses++;
		stats.geometryCaches=geometryMaintenance.length;
		stats.shaderWarmupTasks=shaderWarmup.length;stats.shaderWarmupCompilations=shaderWarmup.compilations;
		stats.shaderWarmupFailures=shaderWarmup.failures;stats.shaderWarmupDeferrals=shaderWarmup.deferrals;
		stats.shaderWarmupMilliseconds=shaderWarmup.lastMilliseconds;
		stats.estimatedShaderWarmupMilliseconds=shaderWarmup.estimatedMilliseconds;
		stats.lastShaderWarmupError=shaderWarmup.lastError;
		stats.maintenanceMilliseconds=(TimeTools.nowSeconds()-start)*1000;
		maintenanceSpent+=stats.maintenanceMilliseconds;
		if(!immediate && stats.maintenanceMilliseconds>activeBudget)stats.deadlineExceededPasses++;
		if(stats.maintenanceMilliseconds>stats.maxMaintenanceMilliseconds)stats.maxMaintenanceMilliseconds=stats.maintenanceMilliseconds;
	}
	/** Context resets are rare. Retire lost, unpinned generations before any draw can
	 * lazily recreate a whole managed backing. Existing builders handle re-admission;
	 * source ownership, warm-up, evidence and all preparation budgets still apply.
	 */
	private function reconcileContext(context:Dynamic):Void {
		if(context==null)return;
		var generation=Std.isOfType(context,gx.rendering.ITextureGenerationContext)
			? (cast context:gx.rendering.ITextureGenerationContext).getTextureGeneration() : 0;
		var reset=resourceContext!=null && (resourceContext!=context || resourceGeneration!=generation);
		resourceContext=context;resourceGeneration=generation;
		if(!reset)return;
		stats.contextResets++;
		arrayRejections=new Map();treeRejections=new Map();admissionPolicy=null;
		shaderWarmup.clear();
		if(observedBatchShaders!=null && observedBatchShaders.variantCount>0 && options.shaderWarmupEnabled)
			shaderWarmup.observe(observedBatchShaders,TimeTools.nowSeconds(),frame,options.maxShaderWarmupTasks,true);
		cancelMigration();cancelAllPreparations();cancelTreePreparation();
		costModel.clear();stats.benefitWindows=stats.benefitEntries=0;
		modelShaders.clear();
		for(group in aliases.copy()) {
			if(recoveryPinned(group.members))continue;
			bindingFamilies.remove(group.family);
			for(record in group.members.copy())retireAliasMember(group,record);
			disposeAliasGroup(group);aliases.remove(group);stats.residentBytes-=group.bytes;stats.recoveryRetirements++;
		}
		for(group in trees.copy()) {
			if(recoveryPinned(group.members))continue;
			bindingPages.remove(group.backingData);
			for(record in group.members.copy())retireTreeMember(group,record);
			group.tree.dispose();trees.remove(group);stats.residentBytes-=group.bytes;stats.recoveryRetirements++;
		}
		for(group in families.copy()) {
			if(recoveryPinned(group.members))continue;
			bindingFamilies.remove(group.family);group.family.dispose();families.remove(group);stats.residentBytes-=group.bytes;
			for(record in group.members){record.group=null;stats.promoted--;}
			stats.recoveryRetirements++;
		}
		if(runtime!=null)runtime.painter.invalidateRetainedScene();
	}
	private function recoveryPinned(members:Array<ResidencyRecord>):Bool {
		for(record in members)if(time<record.bindingUntil){stats.recoveryPinnedSkips++;return true;}
		return false;
	}
	/** Bounded cohort-LRU selection. Pinned raw bindings are never broken to meet a target. */
	private function applyMemoryPressure(deadline:Float):Bool {
		var target=memoryPressureBytes==null ? options.maxResidentBytes : Std.int(Math.min(memoryPressureBytes,options.maxResidentBytes));
		stats.memoryTargetBytes=target;stats.memoryPressureActive=memoryPressureBytes!=null;
		if(memoryPressureBytes!=null){cancelMigration();cancelAllPreparations();cancelTreePreparation();}
		if(stats.residentBytes<=target)return false;
		cancelMigration();cancelAllPreparations();cancelTreePreparation();
		var changed=false,scanned=0,seen=new ObjectMap<Dynamic,Bool>(),best:ResidencyCohort=null,oldest=Math.POSITIVE_INFINITY;
		while(stats.residentBytes>target && scanned<Math.min(records.length,options.maxScanPerFrame) && (scanned==0 || TimeTools.nowSeconds()<deadline)) {
			if(pressureCursor>=records.length)pressureCursor=0;
			var record=records[pressureCursor++];scanned++;
			var owner:Dynamic=record.group!=null ? cast record.group : record.aliasGroup!=null ? cast record.aliasGroup : cast record.treeGroup;
			if(owner==null || seen.exists(owner))continue;seen.set(owner,true);
			var cohort=new ResidencyCohort(record),pinned=false,lastSeen=0.0;
			for(member in cohort.members) {if(time<member.bindingUntil)pinned=true;lastSeen=Math.max(lastSeen,member.lastSeen);}
			if(pinned){stats.pressurePinnedSkips++;continue;}
			if(lastSeen<oldest){best=cohort;oldest=lastSeen;}
		}
		// One whole cohort per pass bounds retirement; repeated passes converge if unpinned.
		// Selection + one retirement is an indivisible urgent operation. Do not discard the
		// selected victim at the deadline forever under sustained pressure; diagnose overruns.
		if(best!=null && stats.residentBytes>target) {
			for(record in best.members)record.retryAfter=time+options.preparationRetrySeconds;
			if(best.family!=null) {
				bindingFamilies.remove(best.family.family);best.family.family.dispose();families.remove(best.family);
				for(record in best.members){record.group=null;stats.promoted--;}
			} else if(best.alias!=null) {
				bindingFamilies.remove(best.alias.family);for(record in best.members.copy())retireAliasMember(best.alias,record);
				disposeAliasGroup(best.alias);aliases.remove(best.alias);
			} else {
				bindingPages.remove(best.tree.backingData);for(record in best.members.copy())retireTreeMember(best.tree,record);
				best.tree.tree.dispose();trees.remove(best.tree);
			}
			stats.residentBytes-=best.bytes;stats.pressureEvictions++;changed=true;
		}
		return changed;
	}
	private function maintainFamilies(now:Float,arraysSupported:Bool,deadline:Float):Bool {
		var changed=false,scanned=0;
		var limit = Std.int(Math.min(families.length, options.maxScanPerFrame));
		while (scanned++ < limit && families.length > 0 && TimeTools.nowSeconds() < deadline) {
			if (familyCursor >= families.length) familyCursor = 0;
			var group = families[familyCursor];
			var idle = true;
			for (record in group.members) if (record.data.arrayFamily == group.family && compatible(record.data, group.family)
				&& now - record.lastSeen < options.idleSeconds) idle = false;
			if (idle || !arraysSupported) {
				bindingFamilies.remove(group.family);group.family.dispose(); families.splice(familyCursor, 1); stats.residentBytes -= group.bytes;
				for (record in group.members) { record.group = null; stats.promoted--; }
				changed = true;
			} else {
				for (record in group.members.copy()) if (record.data.arrayFamily != group.family || !compatible(record.data, group.family)) {
					if (record.data.arrayFamily == group.family) group.family.removeTextureData(record.data);
					group.members.remove(record); record.group = null; stats.promoted--; changed = true;
				}
				familyCursor++;
			}
		}
		return changed;
	}
	private function queueCandidates(now:Float,maxTextureSize:Int,deadline:Float):Void {
		var scanned=0,limit=Std.int(Math.min(records.length,options.maxScanPerFrame));
		while (scanned++ < limit && records.length > 0 && TimeTools.nowSeconds() < deadline) {
			stats.lastDiscoveryScans++;
			if (cursor >= records.length) cursor = 0;
			var record = records[cursor];
			if (!record.preparing && record.group == null && record.treeGroup == null && record.aliasGroup == null && (!unassigned(record.data) || now - record.lastSeen >= options.idleSeconds)) {
				byData.remove(record.data); records.splice(cursor, 1); record.queued = false; continue;
			}
			cursor++;
			if (record.preparing || record.group != null || record.treeGroup != null || record.aliasGroup != null || record.queued || pendingCount >= options.maxTrackedTextures
				|| now<record.retryAfter || !hasBenefit(record.data)
				|| record.data.width > maxTextureSize || record.data.height > maxTextureSize
				|| record.usedFrames < options.minimumUsedFrames || now - record.firstSeen < options.minimumAgeSeconds) continue;
			var key = record.poolKey(), peers = candidates.get(key);
			if (peers == null) {
				if (candidateKeys.length >= options.maxTrackedTextures) continue;
				peers = []; candidates.set(key, peers); candidateKeys.push(key);
			}
			record.queued = true; record.queuedIn = key; peers.push(record); pendingCount++;
		}
	}
	private function admitCandidates(now:Float,arraysSupported:Bool,maxTextureSize:Int,preparer:ITextureArrayPreparationContext,deadline:Float):Bool {
		// One scalar policy comparison per pass. Snapshot allocations occur only on change.
		if(admissionPolicy==null || !admissionPolicy.matches(this,arraysSupported,maxTextureSize,preparer)) {
			admissionPolicy=new AdmissionPolicy(this,arraysSupported,maxTextureSize,preparer);admissionRevision++;
		}
		var changed=false,scanned=0,limit=Std.int(Math.min(candidateKeys.length,options.maxScanPerFrame));
		// Array queue validation must not consume every admission slice before a
		// mixed-size pool gets a turn. Rotate who starts, without enlarging deadlines.
		// Two-pass pairs cover both premultiplied-alpha pools; a one-pass alternation
		// could consistently offer one pool only after the array lane spent its slice.
		var treeFirst=admissionTurn>=2;admissionTurn=(admissionTurn+1)%4;
		stats.firstAdmissionLane=treeFirst ? 1 : 0;
		if(treeFirst && TimeTools.nowSeconds()<deadline && promoteTree(arraysSupported,maxTextureSize,deadline))changed=true;
		while (scanned++ < limit && candidateKeys.length > 0 && TimeTools.nowSeconds() < deadline) {
			stats.lastCandidateScans++;
			if (candidateCursor >= candidateKeys.length) candidateCursor = 0;
			var key = candidateKeys[candidateCursor], peers = candidates.get(key);
			var cached=arrayRejections.get(key);
			// A whole unchanged negative cohort grants nothing. Avoid repeated evidence
			// walks as well as simulation; tree fallback still performs its own validation.
			if(arraysSupported && cached!=null && admissionPolicy.evidenceRevision==costModel.revision
				&& cached.matches(peers,peers.length,now,admissionRevision,true)) {
				var live=true;
				for(record in peers)if(!record.queued || record.preparing || now<record.retryAfter || record.group!=null
					|| record.treeGroup!=null || record.aliasGroup!=null || !unassigned(record.data)
					|| now-record.lastSeen>=options.idleSeconds){live=false;break;}
				if(live) {
					stats.candidateBackoffSkips++;
					if(cached.treeFallback){treePreferred.set(key,true);treePreferredKeys.push(key);}
					candidateCursor++;continue;
				}
			}
			var index = peers.length;
			while (index-- > 0) {
				var record = peers[index];
				if (!record.queued || record.preparing || now < record.retryAfter || record.group != null || record.treeGroup != null || record.aliasGroup != null || !unassigned(record.data) || !hasBenefit(record.data)
					|| record.poolKey() != key || now - record.lastSeen >= options.idleSeconds) {
					record.queued = false; peers.splice(index, 1); pendingCount--;
				}
			}
			if (arraysSupported && peers.length >= 2) {
				var bytes = TexturePayloadSnapshot.storageBytes(peers[0].data);
				var count = Std.int(Math.min(peers.length, options.maxLayersPerFamily));
				count = Std.int(Math.min(count, Math.floor((options.maxResidentBytes - stats.residentBytes) / bytes)));
				if (count >= 2 && peers[0].data.width <= maxTextureSize && peers[0].data.height <= maxTextureSize) {
					var rejected=arrayRejections.get(key),treeFallback=false;
					if(rejected!=null && admissionPolicy.evidenceRevision==costModel.revision && rejected.matches(peers,count,now,admissionRevision,true)) {
						stats.candidateBackoffSkips++;treeFallback=rejected.treeFallback;
					} else {
						arrayRejections.remove(key);
						var denied=false;
						if (!estimate(peers.slice(0,count),bytes*count,bytes*count,true).accepted) { treeFallback=true;denied=true; }
						else if(bytes*count>options.maxAllocationBytes){stats.allocationLimitSkips++;denied=true;}
						else if(!canPrepareMembers(peers,count,preparer)){stats.preparationCapabilitySkips++;denied=true;}
						else if(pendingTree==null && migration==null)startPreparation(peers,count,bytes,preparer);
						if(denied && options.rejectedCandidateRetrySeconds>0)
							arrayRejections.set(key,new AdmissionRejection(peers,count,now+options.rejectedCandidateRetrySeconds,admissionRevision,treeFallback));
					}
					if(treeFallback){treePreferred.set(key,true);treePreferredKeys.push(key);}
				}
			}
			if (peers.length == 0) { candidates.remove(key); arrayRejections.remove(key); candidateKeys.splice(candidateCursor, 1); }
			else candidateCursor++;
		}
		if (!treeFirst && TimeTools.nowSeconds() < deadline && promoteTree(arraysSupported,maxTextureSize,deadline)) changed=true;
		return changed;
	}
	private function stagedBudget(context:Dynamic,deadline:Float,rowBytes:Int):Int {
		uploadBudget.bind(context);stats.estimatedUploadMillisecondsPerKiB=uploadBudget.millisecondsPerByte*1024;
		var hard=immediate ? options.maxResidentBytes : options.maxPromotionBytesPerFrame-stats.lastPromotionBytes;
		var now=TimeTools.nowSeconds();
		// Phase slices decide when another operation may start. One adapter call is an
		// indivisible work unit: size it against remaining pass time, not an artificially
		// tiny slice that makes fixed driver overhead dominate progressively smaller chunks.
		var result=immediate ? hard : now>=deadline ? 0 : uploadBudget.quote(hard,(passDeadline-now)*1000*options.uploadTimeFraction,rowBytes,options.adaptiveUploadBudget);
		stats.lastUploadBudgetBytes=result;
		if(options.adaptiveUploadBudget && result>0 && result<hard)stats.adaptiveUploadThrottles++;
		return result;
	}
	private function recordUpload(step:gx.textures.TextureArrayPreparationStep,milliseconds:Float,requestedBytes:Int):Void {
		if(step.uploadedBytes>0 || step.allocatedBytes>0 || step.allocationPending)workSerial++;
		stats.uploadCalls++;
		if(step.allocatedBytes>0 || step.allocationPending) {
			if(step.allocationPending)stats.allocationYields++;
			stats.lastAllocationMilliseconds+=milliseconds;stats.maxAllocationMilliseconds=Math.max(stats.maxAllocationMilliseconds,milliseconds);
		} else {
			stats.lastUploadMilliseconds+=milliseconds;stats.maxUploadCallMilliseconds=Math.max(stats.maxUploadCallMilliseconds,milliseconds);
		}
		if(options.adaptiveUploadBudget && uploadBudget.record(step.uploadedBytes,milliseconds,step.allocatedBytes,requestedBytes))stats.uploadCostSamples++;
		stats.estimatedUploadMillisecondsPerKiB=uploadBudget.millisecondsPerByte*1024;
	}
	private function recordPacking(start:Float):Void {
		var milliseconds=(TimeTools.nowSeconds()-start)*1000;
		stats.packingMilliseconds+=milliseconds;stats.maxPackingStepMilliseconds=Math.max(stats.maxPackingStepMilliseconds,milliseconds);
	}
	private function startPreparation(peers:Array<ResidencyRecord>,count:Int,bytes:Int,preparer:ITextureArrayPreparationContext):Void {
		var first=peers[0].data.arrayFamily,different=first==null;
		for(i in 1...count)if(peers[i].data.arrayFamily!=first)different=true;
		if(!different)return;
		var members=peers.slice(0,count),family=new TextureArrayFamily("gxe-preparing-"+nextId++);
		var group=new ResidencyAliasFamily(family,members,bytes*count);
		group.context=preparer;
		for(record in members) {
			record.originalFamily=record.data.arrayFamily;record.originalLayer=record.data.arrayFamilyLayer;
			record.producerConsent=record.data.allowFamilyPlacement;record.revision=record.data.contentRevision;
			record.pixels=record.data.pixels;
			record.payload=record.data.isCompressed() || record.data.uploadOnly ? new TexturePayloadSnapshot(record.data) : null;
			record.width=record.data.width;record.height=record.data.height;
		}
		for(record in members){record.preparing=true;record.queued=false;}
		peers.splice(0,count);pendingCount-=count;
		if(pending==null){pending=group;pendingContext=preparer;}else preparationQueue.push(group);
		reserveBytes(group.bytes);stats.pendingPreparationBytes+=group.bytes;workSerial++;
	}
	private function cancelAllPreparations():Void {while(pending!=null)cancelPreparation();}
	private function nextPreparation():Void {pending=preparationQueue.shift();pendingContext=pending!=null ? pending.context : null;}
	private function cancelPreparation():Void {
		if(pending==null)return;
		if(pending.shaders!=null)pending.shaders.dispose(shaderWarmup);
		try pendingContext.cancelTextureArrayPreparation(pending.family) catch(_:Dynamic)stats.preparationFailures++;
		for(record in pending.members){if(record.placement!=null)record.placement.retire();record.placement=null;if(record.replica!=null)record.replica.dispose();record.replica=null;record.pixels=null;record.payload=null;record.preparing=false;record.retryAfter=time+options.preparationRetrySeconds;}
		pending.family.dispose();stats.residentBytes-=pending.bytes;stats.pendingPreparationBytes-=pending.bytes;nextPreparation();
	}
	private function advancePreparation(arrays:Bool,preparer:ITextureArrayPreparationContext,deadline:Float):Bool {
		if(!arrays || preparer!=pendingContext || pending.bytes>options.maxAllocationBytes || stats.residentBytes>options.maxResidentBytes) { cancelPreparation();return false; }
		for(record in pending.members) {
			var data=record.data;
			if(!unassigned(data) || data.width!=record.width || data.height!=record.height || data.premultipliedAlpha!=pending.members[0].data.premultipliedAlpha
				|| data.arrayFamily!=record.originalFamily || data.arrayFamilyLayer!=record.originalLayer
				|| data.allowFamilyPlacement!=record.producerConsent || data.contentRevision!=record.revision || data.pixels!=record.pixels
				|| (record.payload!=null && !record.payload.matches()) || time-record.lastSeen>=options.idleSeconds) {
				cancelPreparation();return false;
			}
		}
		if(TimeTools.nowSeconds()>=deadline)return false;
		try {
			if(pending.buildCursor<pending.members.length) {
				var begin=TimeTools.nowSeconds(),built=0;
				while(pending.buildCursor<pending.members.length && (immediate || built<options.maxScanPerFrame) && TimeTools.nowSeconds()<deadline) {
					var record=pending.members[pending.buildCursor++];record.replica=new TextureReplica(record.data);built++;workSerial++;
				}
				if(pending.buildCursor==pending.members.length)pending.family.addTextureDataBatch([for(record in pending.members)record.replica.texture.data]);
				recordPacking(begin);
				if(!immediate || pending.buildCursor<pending.members.length)return false;
			}
			if(pending.shaders==null)pending.shaders=new ResidencyPublicationShaders([for(record in pending.members)record.data],true);
			if(!pending.shaders.ready(runtime,preparer,costModel,shaderWarmup,options,stats,time,frame,modelShaders))return false;
			var budget=stagedBudget(preparer,deadline,TexturePayloadSnapshot.firstRowBytes(pending.members[0].data));
			if(budget<=0)return false;
			var uploadStart=TimeTools.nowSeconds();
			var step=preparer.prepareTextureArray(pending.family,budget,immediate ? null : passDeadline);
			var uploadMilliseconds=(TimeTools.nowSeconds()-uploadStart)*1000;
			if(step.uploadedBytes<0 || step.uploadedBytes>budget || !Math.isFinite(step.allocatedBytes) || step.allocatedBytes<0 || step.allocatedBytes>pending.bytes)
				throw new gx.errors.StateError("Array preparation violated its raw-byte contract.");
			recordUpload(step,uploadMilliseconds,budget);
			stats.lastPreparedUploadBytes+=step.uploadedBytes;stats.lastPromotionBytes+=step.uploadedBytes;
			if(!step.complete)return false;
			// Adapters may run caller code during acknowledgement. Do not bless a stale
			// replica with a fresh source snapshot when publishing after that callback.
			if(stats.residentBytes>options.maxResidentBytes || pending.bytes>options.maxAllocationBytes){cancelPreparation();return false;}
			for(record in pending.members)if(!unassigned(record.data) || !compatible(record.data,pending.family)
				|| record.data.arrayFamily!=record.originalFamily || record.data.arrayFamilyLayer!=record.originalLayer
				|| record.data.allowFamilyPlacement!=record.producerConsent || record.data.contentRevision!=record.replica.revision || record.data.pixels!=record.pixels
				|| (record.payload!=null && !record.payload.matches())) {
				cancelPreparation();return false;
			}
			// Publish only after all rows are prepared and all sources still match their snapshots.
			if(!pending.shaders.ready(runtime,preparer,costModel,shaderWarmup,options,stats,time,frame,modelShaders))return false;
			for(record in pending.members)record.placement=new TexturePlacement(record.data,record.replica.texture,new Rectangle(0,0,record.data.width,record.data.height),
				runtime!=null ? runtime.painter.invalidateRetainedScene : null);
			var publicationStart=TimeTools.nowSeconds();
			TexturePlacement.publishBatch([for(record in pending.members)record.placement]);
			for(record in pending.members){record.aliasGroup=pending;record.preparing=false;record.pixels=null;record.payload=null;record.placedAt=time;}
			stats.publicationMilliseconds+=(TimeTools.nowSeconds()-publicationStart)*1000;workSerial++;
			aliases.push(pending);bindingFamilies.set(pending.family,pending.members);stats.promoted+=pending.members.length;stats.totalPromotions+=pending.members.length;
			pending.shaders.dispose(shaderWarmup);stats.pendingPreparationBytes-=pending.bytes;nextPreparation();return true;
		} catch(error:Dynamic) { stats.preparationFailures++;cancelPreparation();return false; }
	}
	private function cancelAliasRefresh(record:ResidencyRecord):Void {
		if (record.refreshContext != null) {
			try record.refreshContext.cancelTextureArrayLayerRefresh(record.replica.texture.data)
			catch (_:Dynamic) stats.preparationFailures++;
		}
		if (record.refreshing) stats.pendingRefreshes--;
		record.refreshing = false; record.refreshContext = null;
	}
	private function publishAliasRefresh(record:ResidencyRecord):Void {
		record.placement.retire();
		record.placement = new TexturePlacement(record.data, record.replica.texture,
			new Rectangle(0,0,record.data.width,record.data.height), runtime != null ? runtime.painter.invalidateRetainedScene : null);
		record.data.setPlacement(record.placement);
		if (record.refreshing) stats.pendingRefreshes--;
		record.refreshing = false; record.refreshContext = null;
	}
	private function retireAliasMember(group:ResidencyAliasFamily, record:ResidencyRecord):Void {
		cancelAliasRefresh(record);
		record.placement.retire();group.retiredReplicas.push(record.replica);
		// Keep frozen family membership/storage intact. Clearing a layer here invalidates the
		// entire backend handle and would move a cohort-wide allocation back into the next draw.
		record.placement=null; record.replica=null; record.aliasGroup=null; group.members.remove(record); stats.promoted--;
	}
	private function disposeAliasGroup(group:ResidencyAliasFamily):Void {
		group.family.dispose();for(replica in group.retiredReplicas)replica.dispose();group.retiredReplicas.resize(0);
	}
	private function maintainAliases(now:Float, arrays:Bool, deadline:Float, refresher:ITextureArrayRefreshContext):Bool {
		var changed=false, scanned=0, limit=Std.int(Math.min(aliases.length,options.maxScanPerFrame));
		while(scanned++<limit && aliases.length>0 && TimeTools.nowSeconds()<deadline) {
			if(aliasCursor>=aliases.length)aliasCursor=0;
			var group=aliases[aliasCursor], idle=true;
			var members=group.members.copy(),offset=group.maintenanceCursor;
			group.maintenanceCursor=(offset+1)%Std.int(Math.max(1,members.length));
			for(i in 0...members.length) {
				var record=members[(offset+i)%members.length];
				var data=record.data;
				if (!arrays || !compatible(data,group.family) || data.multiBatchPriority!=0
					|| ((data.isCompressed() || data.uploadOnly) && !record.replica.matchesSource())
					|| data.placement!=record.placement || data.arrayFamily!=record.originalFamily || data.arrayFamilyLayer!=record.originalLayer
					|| (record.producerConsent && !data.allowFamilyPlacement)) {
					retireAliasMember(group,record); changed=true; continue;
				}
				if(now-record.lastSeen<options.idleSeconds)idle=false;
				if(!record.placement.valid && discretionary) {
					changed=true;
					var bytes=record.replica.pendingBytes;
					if (now < record.retryAfter || TimeTools.nowSeconds() >= deadline) continue;
					{ // Every refresh is acknowledged before publication, including tiny dirty regions.
						if (record.refreshContext != null && record.refreshContext != refresher) {
							try record.refreshContext.cancelTextureArrayLayerRefresh(record.replica.texture.data)
							catch (_:Dynamic) stats.preparationFailures++;
							record.refreshContext = null; // Still unpublished; a new context must acknowledge readiness.
						}
						if (refresher == null) continue; // Keep the current source active, never publish partial GPU pixels.
						try {
							var budget=stagedBudget(refresher,deadline,data.width*4);
							if(budget<=0)continue;
							record.replica.refresh();
							if (!record.refreshing) { record.refreshing = true; stats.pendingRefreshes++; }
							record.refreshContext = refresher;
							var uploadStart=TimeTools.nowSeconds();
							var step = refresher.refreshTextureArrayLayer(record.replica.texture.data, budget);
							var uploadMilliseconds=(TimeTools.nowSeconds()-uploadStart)*1000;
							if (step.uploadedBytes < 0 || step.uploadedBytes > budget || step.allocatedBytes != 0)
								throw new gx.errors.StateError("Layer refresh violated its bounded in-place contract.");
							recordUpload(step,uploadMilliseconds,budget);
							stats.lastPromotionBytes += step.uploadedBytes;
							stats.lastPreparedUploadBytes += step.uploadedBytes;
							stats.lastRefreshUploadBytes += step.uploadedBytes;
							if (step.complete && compatible(data,group.family) && data.placement==record.placement
								&& data.arrayFamily==record.originalFamily && data.arrayFamilyLayer==record.originalLayer
								&& (!record.producerConsent || data.allowFamilyPlacement) && data.contentRevision==record.replica.revision)
								publishAliasRefresh(record);
						} catch (_:Dynamic) {
							// Keep the backend's pending marker: peer draws must not finish failed work
							// implicitly. Retry later; opt-out/retirement cancels it explicitly.
							stats.preparationFailures++; record.retryAfter = now + options.preparationRetrySeconds;
						}
					}
				}
			}
			if(idle) {
				for(record in group.members.copy())retireAliasMember(group,record);
				bindingFamilies.remove(group.family);disposeAliasGroup(group); aliases.splice(aliasCursor,1); stats.residentBytes-=group.bytes; changed=true;
			} else aliasCursor++;
		}
		return changed;
	}
	private function retireTreeMember(group:ResidencyTree, record:ResidencyRecord):Void {
		if (record.placement != null) record.placement.retire();
		if (record.lease != null) record.lease.release();
		record.lease=null; record.placement=null; record.treeGroup=null;
		group.members.remove(record); stats.promoted--;
	}
	private function maintainTrees(now:Float, deadline:Float):Bool {
		var changed=false, scanned=0, limit=Std.int(Math.min(trees.length,options.maxScanPerFrame));
		while (scanned++<limit && trees.length>0 && TimeTools.nowSeconds()<deadline) {
			if (treeCursor>=trees.length) treeCursor=0;
			var group=trees[treeCursor], idle=true;
			var members=group.members.copy(),offset=group.maintenanceCursor;
			group.maintenanceCursor=(offset+1)%Std.int(Math.max(1,members.length));
			for(i in 0...members.length) {
				var record=members[(offset+i)%members.length];
				var data=record.data;
				if (!eligible(data) || data.arrayFamily != record.originalFamily || data.arrayFamilyLayer != record.originalLayer
					|| data.allowFamilyPlacement != record.producerConsent || (data.arrayFamily != null && !data.allowFamilyPlacement)
					|| data.width != record.width || data.height != record.height
					|| data.premultipliedAlpha != group.pma || data.placement != record.placement) {
					retireTreeMember(group,record); changed=true; continue;
				}
				if (now-record.lastSeen < options.idleSeconds) idle=false;
				if(!record.placement.valid)changed=true;
				if(discretionary && !record.placement.valid && TimeTools.nowSeconds()<deadline)startTreeRefresh(group);
			}
			if (idle) {
				for (record in group.members.copy()) retireTreeMember(group,record);
				bindingPages.remove(group.backingData);group.tree.dispose(); trees.splice(treeCursor,1); stats.residentBytes-=group.bytes; changed=true;
			} else treeCursor++;
		}
		return changed;
	}
	private function startTreeRefresh(group:ResidencyTree):Void {
		if(pending!=null || pendingTree!=null || migration!=null || texturePreparer==null || group.bytes>options.maxAllocationBytes
			|| stats.residentBytes*1.0+group.bytes>options.maxResidentBytes || group.members.length==0)return;
		for(record in group.members)if(!migrationEligible(record,true) || record.data.width!=record.width || record.data.height!=record.height || record.data.premultipliedAlpha!=group.pma)return;
		var value=new ResidencyMigration([new ResidencyCohort(group.members[0])],[for(record in group.members)new ResidencyMigrationMember(record)],
			false,group.bytes,group.backingData.width,0);
		value.refresh=true;value.textureContext=texturePreparer;migration=value;
		reserveBytes(value.bytes);stats.pendingMigrationBytes=value.bytes;
	}
	private function promoteTree(arrays:Bool,maxSize:Int,deadline:Float):Bool {
		if(pending!=null || pendingTree!=null || migration!=null)return false;
		var pool:Array<ResidencyRecord>=[], scanned=0;
		treePma=!treePma;
		var limit=Std.int(Math.min(candidateKeys.length,options.maxScanPerFrame));
		var maxPage=Std.int(Math.min(maxSize,options.maxTreePageSize));
		// Array-compatible queues get first refusal. Mixed dimensions (or no arrays) use a tree.
		while(scanned++<limit && candidateKeys.length>0 && TimeTools.nowSeconds()<deadline) {
			if(treeCandidateCursor>=candidateKeys.length)treeCandidateCursor=0;
			var key=candidateKeys[treeCandidateCursor++];
			var peers=candidates.get(key); if (arrays && peers.length>=2 && !treePreferred.exists(key)) continue;
			for (record in peers) {
				if (pool.length>=options.maxScanPerFrame) break;
				if (record.queued && !record.preparing && record.group==null && record.treeGroup==null && record.aliasGroup==null && record.data.placement==null
					&& unassigned(record.data) && !record.data.isCompressed() && !record.data.uploadOnly && time-record.lastSeen<options.idleSeconds
					&& record.data.multiBatchPriority==0 && record.data.premultipliedAlpha==treePma
					&& record.data.width+2<=maxPage && record.data.height+2<=maxPage) pool.push(record);
			}
		}
		if(options.requireBatchBenefitEvidence && pool.length>0) {
			// Peers commonly share the same ordered window. Rewalking that entire
			// window for every source can exhaust the slice before packing even starts.
			var mask=costModel.benefitMask([for(record in pool)record.data]),kept=0;
			for(i in 0...pool.length)if(mask[i])pool[kept++]=pool[i];
			pool.resize(kept);
		}
		// A page is sampled one way in a draw, so those sampled in different ways take turns for a page of their own.
		// One that was in no crowded draw yet can go with either.
		var samplings:Array<Int>=[];
		for(record in pool)if(record.sampling!=ResidencyRecord.SAMPLING_UNKNOWN && !samplings.contains(record.sampling))samplings.push(record.sampling);
		var sampling=samplings.length>1 ? samplings[treeSamplingTurn++%samplings.length] : samplings.length==1 ? samplings[0] : ResidencyRecord.SAMPLING_UNKNOWN;
		if(samplings.length>1)pool=pool.filter(function(record)return record.sampling==sampling || record.sampling==ResidencyRecord.SAMPLING_UNKNOWN);
		var lane=sampling*2+(treePma ? 1 : 0),rejected=treeRejections[lane];
		if (pool.length<2) {treeRejections.remove(lane);return false;}
		var resumeSize=32;
		if(rejected!=null && admissionPolicy.evidenceRevision==costModel.revision && rejected.matches(pool,pool.length,time,admissionRevision,false)) {
			stats.candidateBackoffSkips++;
			if(rejected.treeComplete)return false;
			resumeSize=rejected.nextTreeSize;
		} else {
			rejected=null;treeRejections.remove(lane);
		}
		if(texturePreparer==null){
			stats.preparationCapabilitySkips++;
			if(options.rejectedCandidateRetrySeconds>0)treeRejections[lane]=new AdmissionRejection(pool,pool.length,
				time+options.rejectedCandidateRetrySeconds,admissionRevision,false);
			return false;
		}
		pool.sort(function(a,b) return b.data.height-a.data.height);
		var pma=treePma;
		var size=resumeSize, selected:Array<ResidencyRecord>=[];
		var budget=Std.int(Math.min(options.maxAllocationBytes,options.maxResidentBytes-stats.residentBytes));
		while(size<=options.maxTreePageSize && size<=maxSize && size*size*4<=budget && TimeTools.nowSeconds()<deadline) {
			var packer=new ShelfAtlasPacker(size,size); selected=[]; var area=0;
			for(record in pool) {
				if (record.data.width+2>size || record.data.height+2>size || !packer.canFit(record.data.width,record.data.height,1)) continue;
				packer.reserve(record.data.width,record.data.height,1); selected.push(record); area+=record.data.width*record.data.height;
			}
			if(selected.length>=2 && area/(size*size)>=options.minimumTreeOccupancy) {
				var sourceBytes = area*4.0;
				// A small page may fit but save no calls. Try a larger complete cohort
				// before abandoning the fallback after a partial array was rejected.
				if (estimate(selected,size*size*4,size*size*4+sourceBytes,false).accepted) break;
			}
			selected=[]; size*=2;
		}
		if(selected.length<2) {
			var complete=size>options.maxTreePageSize || size>maxSize || size*size*4>budget;
			// Preserve only fully evaluated negative page sizes. An interrupted search
			// resumes at the first unchecked size instead of restarting or rejecting it.
			if(options.rejectedCandidateRetrySeconds>0 && (size>resumeSize || complete)) {
				if(rejected==null)rejected=new AdmissionRejection(pool,pool.length,time+options.rejectedCandidateRetrySeconds,admissionRevision,false);
				rejected.nextTreeSize=size;rejected.treeComplete=complete;
				if(complete)rejected.retryAt=time+options.rejectedCandidateRetrySeconds;
				treeRejections[lane]=rejected;
			}
			return false;
		}
		treeRejections.remove(lane);
		var group=new ResidencyTree(null,size*size*4,pma);group.members=selected;group.size=size;group.context=texturePreparer;
		for(record in selected) {
			record.width=record.data.width;record.height=record.data.height;record.revision=record.data.contentRevision;record.pixels=record.data.pixels;
			record.originalFamily=record.data.arrayFamily;record.originalLayer=record.data.arrayFamilyLayer;
			record.producerConsent=record.data.allowFamilyPlacement;
			record.preparing=true;record.queued=false;candidates.get(record.queuedIn).remove(record);pendingCount--;
		}
		pendingTree=group;reserveBytes(group.bytes);stats.pendingTreePreparationBytes=group.bytes;workSerial++;return false;
	}
	private function cancelTreePreparation():Void {
		if(pendingTree==null)return;
		var group=pendingTree;
		if(group.shaders!=null)group.shaders.dispose(shaderWarmup);
		if(group.backingData!=null)try group.context.cancelTexturePreparation(group.backingData) catch(_:Dynamic)stats.preparationFailures++;
		for(record in group.members) {
			if(record.lease!=null)record.lease.release();if(record.placement!=null)record.placement.retire();
			record.lease=null;record.placement=null;record.pixels=null;record.preparing=false;record.retryAfter=time+options.preparationRetrySeconds;
		}
		if(group.tree!=null)group.tree.dispose();
		stats.residentBytes-=group.bytes;stats.pendingTreePreparationBytes=0;pendingTree=null;
	}
	private function advanceTreePreparation(deadline:Float):Bool {
		var group=pendingTree;
		if(group.context!=texturePreparer || group.bytes>options.maxAllocationBytes || stats.residentBytes>options.maxResidentBytes) {cancelTreePreparation();return false;}
		for(record in group.members)if(!treeSourceMatches(record,group.pma)) {cancelTreePreparation();return false;}
		if(TimeTools.nowSeconds()>=deadline)return false;
		try {
			if(group.buildCursor<group.members.length) {
				var begin=TimeTools.nowSeconds();
				if(group.tree==null){var opts=new TextureTreeOptions(group.size,group.size,1);opts.premultipliedAlpha=group.pma;group.tree=new TextureTree(null,opts);workSerial++;}
				var quota=immediate ? options.maxResidentBytes : options.maxCpuCopyBytesPerFrame-stats.lastCpuCopyBytes;
				while(group.buildCursor<group.members.length && TimeTools.nowSeconds()<deadline && quota>0) {
					var record=group.members[group.buildCursor];
					if(group.pixelPlan==null) {
						record.id="resident-"+nextId++;group.pixelPlan=group.tree.beginPixels(record.id,record.width,record.height,record.data.pixels,group.pma);
						workSerial++;
					}
					var copied=group.pixelPlan.advance(quota);quota-=copied;stats.lastCpuCopyBytes+=copied;if(copied>0)workSerial++;
					if(!group.pixelPlan.complete)break;
					record.lease=group.tree.retain(record.id);var packed=record.lease.texture;
					record.region=new Rectangle(packed.u1*group.size,packed.v1*group.size,record.width,record.height);
					group.pixelPlan=null;group.buildCursor++;
				}
				recordPacking(begin);
				if(group.buildCursor==group.members.length) {
					if(group.tree.pageCount!=1)throw "Residency tree preflight/page mismatch";
					group.backingData=group.members[0].lease.entry.page.texture.data;group.backingData.automaticBatching=false;
				}
				if(!immediate || group.buildCursor<group.members.length)return false;
			}
			if(group.shaders==null)group.shaders=new ResidencyPublicationShaders([for(record in group.members)record.data],false);
			if(!group.shaders.ready(runtime,group.context,costModel,shaderWarmup,options,stats,time,frame,modelShaders))return false;
			var budget=stagedBudget(group.context,deadline,group.size*4);if(budget<=0)return false;
			var uploadStart=TimeTools.nowSeconds(),step=group.context.prepareTextureData(group.backingData,budget);
			if(step.uploadedBytes<0 || step.uploadedBytes>budget || !Math.isFinite(step.allocatedBytes) || step.allocatedBytes<0 || step.allocatedBytes>group.bytes)
				throw "Tree preparation violated its raw-byte contract";
			recordUpload(step,(TimeTools.nowSeconds()-uploadStart)*1000,budget);stats.lastPromotionBytes+=step.uploadedBytes;stats.lastPreparedUploadBytes+=step.uploadedBytes;
			if(!step.complete)return false;
			for(record in group.members)if(!treeSourceMatches(record,group.pma))throw "Tree sources changed during preparation";
			if(stats.residentBytes>options.maxResidentBytes || group.bytes>options.maxAllocationBytes)throw "Tree reservation allowance changed during preparation";
			if(!group.shaders.ready(runtime,group.context,costModel,shaderWarmup,options,stats,time,frame,modelShaders))return false;
			for(record in group.members)record.placement=new TexturePlacement(record.data,record.lease.entry.page.texture,record.region,
				runtime!=null ? runtime.painter.invalidateRetainedScene : null);
			var publicationStart=TimeTools.nowSeconds();TexturePlacement.publishBatch([for(record in group.members)record.placement]);
			stats.publicationMilliseconds+=(TimeTools.nowSeconds()-publicationStart)*1000;workSerial++;
		} catch(_:Dynamic) {stats.preparationFailures++;cancelTreePreparation();return false;}
		for(record in group.members){record.preparing=false;record.treeGroup=group;record.pixels=null;record.placedAt=time;}
		trees.push(group);indexTree(group);stats.promoted+=group.members.length;stats.totalPromotions+=group.members.length;
		group.shaders.dispose(shaderWarmup);stats.pendingTreePreparationBytes=0;pendingTree=null;return true;
	}
	private function treeSourceMatches(record:ResidencyRecord,pma:Bool):Bool return unassigned(record.data)
		&& record.data.arrayFamily==record.originalFamily && record.data.arrayFamilyLayer==record.originalLayer
		&& record.data.allowFamilyPlacement==record.producerConsent
		&& record.data.width==record.width && record.data.height==record.height && record.data.premultipliedAlpha==pma
		&& record.data.contentRevision==record.revision && record.data.pixels==record.pixels && time-record.lastSeen<options.idleSeconds;
	/** Plan whole managed cohorts only: never free a backing still used by an unselected member. */
	private function planMigration(arrays:Bool,maxSize:Int,preparer:ITextureArrayPreparationContext,deadline:Float):Bool {
		nextMigrationTime=time+options.migrationIntervalSeconds;
		if(records.length==0 || (families.length==0 && aliases.length==0 && trees.length==0))return false;
		migrationArrayLane=!migrationArrayLane;
		var cohorts:Array<ResidencyCohort>=[], seen=new ObjectMap<Dynamic,Bool>(), count=0, scanned=0;
		var first:ResidencyRecord=null,seedCursor=-1,sampling=ResidencyRecord.SAMPLING_UNKNOWN;
		while(scanned++<Math.min(records.length,options.maxScanPerFrame) && TimeTools.nowSeconds()<deadline) {
			if(migrationCursor>=records.length)migrationCursor=0;
			var record=records[migrationCursor++];
			var owner:Dynamic=record.group!=null ? cast record.group : record.aliasGroup!=null ? cast record.aliasGroup : cast record.treeGroup;
			if(owner==null || seen.exists(owner))continue;seen.set(owner,true);
			var group=new ResidencyCohort(record);
			if(count+group.members.length>options.maxMigrationMembers)continue;
			var usable=group.members.length>0;
			for(member in group.members)if(!migrationEligible(member) || time-member.placedAt<options.minimumMigrationAgeSeconds) { usable=false;break; }
			if(!usable)continue;
			var member=group.members[0],sampled=ResidencyRecord.samplingOfAll(group.members);
			if(first!=null && (member.data.premultipliedAlpha!=first.data.premultipliedAlpha
				|| (sampled!=sampling && sampled!=ResidencyRecord.SAMPLING_UNKNOWN && sampling!=ResidencyRecord.SAMPLING_UNKNOWN)
				|| (migrationArrayLane && keyFor(member.data)!=keyFor(first.data))))continue;
			if(first==null){first=member;seedCursor=migrationCursor;}
			// A memory-only single-cohort compaction needs no capacity evidence. Cross-cohort
			// changes do: unrelated stable storage must not subsidize an arbitrary regrouping.
			if(cohorts.length>0) { for(member in group.members)if(!hasBenefit(member.data)){usable=false;break;} if(!usable)continue; }
			cohorts.push(group);count+=group.members.length;
			if(sampling==ResidencyRecord.SAMPLING_UNKNOWN)sampling=sampled;
		}
		// A full bounded scan must not reset to the same anchor every planning interval.
		// Skip consecutive members of that cohort when selecting the next anchor.
		if(seedCursor>=0) {
			migrationCursor=seedCursor%records.length;
			var skipped=0;
			while(skipped++<options.maxMigrationMembers && records[migrationCursor].group==first.group
				&& records[migrationCursor].aliasGroup==first.aliasGroup && records[migrationCursor].treeGroup==first.treeGroup) {
				migrationCursor=(migrationCursor+1)%records.length;if(migrationCursor==seedCursor%records.length)break;
			}
		}
		if(cohorts.length==0)return false;
		var best=migrationProposal([cohorts[0]],arrays,maxSize,preparer,deadline);
		var witnessed=true;for(member in cohorts[0].members)if(!hasBenefit(member.data)){witnessed=false;break;}
		if(witnessed && cohorts.length>1 && TimeTools.nowSeconds()<deadline) {
			var union=migrationProposal(cohorts,arrays,maxSize,preparer,deadline);
			if(union!=null && (best==null || union.score>best.score))best=union;
		}
		if(best==null)return false;
		if(best.bytes>options.maxAllocationBytes){stats.allocationLimitSkips++;return false;}
		if(stats.residentBytes*1.0+best.bytes>options.maxResidentBytes){stats.migrationPeakSkips++;return false;}
		best.context=preparer;best.textureContext=texturePreparer;
		migration=best;stats.pendingMigrationBytes=best.bytes;reserveBytes(best.bytes);
		return false;
	}
	private function migrationEligible(record:ResidencyRecord,allowInvalid:Bool=false):Bool {
		var data=record.data;
		if(!eligible(data) || data.multiBatchPriority!=0 || record.preparing || record.refreshing || time<record.retryAfter
			|| time<record.bindingUntil
			|| time-record.lastSeen>=options.idleSeconds)return false;
		if(record.group!=null)return data.arrayFamily==record.group.family && data.placement==null;
		return record.placement!=null && (record.placement.valid || allowInvalid) && data.placement==record.placement
			&& (data.arrayFamily==null || data.allowFamilyPlacement);
	}
	private function migrationProposal(cohorts:Array<ResidencyCohort>,arrays:Bool,maxSize:Int,preparer:ITextureArrayPreparationContext,deadline:Float):ResidencyMigration {
		var members:Array<ResidencyMigrationMember>=[], released=0;
		for(group in cohorts) { released+=group.bytes;for(record in group.members)members.push(new ResidencyMigrationMember(record)); }
		if(members.length==0)return null;
		var sources=[for(member in members)member.record.data],same=true,treeAllowed=true,area=0.0;
		for(member in members) {
			if(keyFor(member.record.data)!=keyFor(members[0].record.data) || !canPrepare(member.record.data,preparer))same=false;
			if(member.record.data.isCompressed() || member.record.data.uploadOnly)treeAllowed=false;
			// Borrow consenting producer regions, never release their original membership.
			// Authored families without consent still cannot be packed or migrated.
			if(member.record.data.arrayFamily!=null && member.record.group==null && !member.consent)treeAllowed=false;
			area+=TexturePayloadSnapshot.storageBytes(member.record.data);
		}
		var best:ResidencyMigration=null;
		if(arrays && preparer!=null && same && area<=options.maxResidentBytes && area<=options.maxAllocationBytes && members.length<=options.maxLayersPerFamily && members[0].width<=maxSize && members[0].height<=maxSize) {
			var bytes=Std.int(area),stable=cohorts.length==1 && cohorts[0].tree==null;
			var estimate=costModel.evaluate(sources,bytes,bytes,true,released,stable);
			if(estimate.accepted)best=new ResidencyMigration(cohorts,members,true,bytes,0,migrationScore(estimate,released,bytes,bytes));
		}
		if(treeAllowed && texturePreparer!=null && TimeTools.nowSeconds()<deadline) {
			members.sort(function(a,b)return b.height-a.height);
			var size=32,budget=options.maxAllocationBytes;
			while(size<=options.maxTreePageSize && size<=maxSize && size*size*4<=budget && TimeTools.nowSeconds()<deadline) {
				var packer=new ShelfAtlasPacker(size,size),fits=true;
				for(member in members) {
					if(member.width+2>size || member.height+2>size || !packer.canFit(member.width,member.height,1)){fits=false;break;}packer.reserve(member.width,member.height,1);
				}
				if(fits && area/4/(size*size)>=options.minimumTreeOccupancy) {
					var bytes=size*size*4,copy=bytes+area,stable=cohorts.length==1 && cohorts[0].tree!=null;
					var estimate=costModel.evaluate(sources,bytes,copy,false,released,stable);
					var score=migrationScore(estimate,released,bytes,copy);
					if(estimate.accepted && (best==null || score>best.score))best=new ResidencyMigration(cohorts,members,false,bytes,size,score);
					break; // All old members fit; a larger page only adds cost/waste.
				}size*=2;
			}
		}
		return best;
	}
	private static function migrationScore(estimate:gxe.assets._internal.ResidencyCostModel.ResidencyEstimate,released:Int,bytes:Int,copy:Float):Float
		return Math.max(estimate.ratio,Math.max(0,released-bytes)/Math.max(1,bytes+copy));
	private function migrationPlacement(member:ResidencyMigrationMember,backing:Texture,region:Rectangle):TexturePlacement {
		var invalidate=runtime!=null ? runtime.painter.invalidateRetainedScene : null;
		return member.record.group!=null ? TexturePlacement.afterFamilyRelease(member.record.data,backing,region,member.family,invalidate)
			: new TexturePlacement(member.record.data,backing,region,invalidate);
	}
	private function cancelMigration():Void {
		if(migration!=null && migration.shaders!=null)migration.shaders.dispose(shaderWarmup);
		if(migration==null)return;
		disposeMigration(migration);stats.residentBytes-=migration.bytes;stats.pendingMigrationBytes=0;stats.migrationCancellations++;
		for(member in migration.members)member.record.retryAfter=time+options.preparationRetrySeconds;
		migration=null;nextMigrationTime=time+options.migrationIntervalSeconds;
	}
	private function disposeMigration(value:ResidencyMigration):Void {
		if(value.family!=null && value.context!=null)try value.context.cancelTextureArrayPreparation(value.family) catch(_:Dynamic)stats.migrationFailures++;
		if(value.backingData!=null && value.textureContext!=null)try value.textureContext.cancelTexturePreparation(value.backingData) catch(_:Dynamic)stats.migrationFailures++;
		for(member in value.members) { if(member.placement!=null)member.placement.retire();if(member.replica!=null)member.replica.dispose();if(member.lease!=null)member.lease.release(); }
		if(value.family!=null)value.family.dispose();if(value.tree!=null)value.tree.dispose();
	}
	private function advanceMigration(arrays:Bool,preparer:ITextureArrayPreparationContext,deadline:Float):Bool {
		if((!options.migrationEnabled && !migration.refresh) || migration.bytes>options.maxAllocationBytes || stats.residentBytes>options.maxResidentBytes
			|| (migration.array ? (!arrays || preparer!=migration.context) : texturePreparer!=migration.textureContext)) { cancelMigration();return false; }
		for(member in migration.members)if(!member.matches() || !migrationEligible(member.record,migration.refresh)) { cancelMigration();return false; }
		if(TimeTools.nowSeconds()>=deadline)return false;
		try {
			if(migration.buildCursor<migration.members.length) {
				var begin=TimeTools.nowSeconds(),built=0,quota=immediate ? options.maxResidentBytes : options.maxCpuCopyBytesPerFrame-stats.lastCpuCopyBytes;
				if(migration.array && migration.family==null)migration.family=new TextureArrayFamily("gxe-migrating-"+nextId++);
				if(!migration.array && migration.tree==null){var opts=new TextureTreeOptions(migration.size,migration.size,1);opts.premultipliedAlpha=migration.members[0].pma;migration.tree=new TextureTree(null,opts);}
				while(migration.buildCursor<migration.members.length && TimeTools.nowSeconds()<deadline && (immediate || built<options.maxScanPerFrame)) {
					var member=migration.members[migration.buildCursor];
					if(migration.array) {member.replica=new TextureReplica(member.record.data);migration.buildCursor++;built++;workSerial++;}
					else {
						if(quota<=0)break;
						if(migration.pixelPlan==null){member.id="migrated-"+nextId++;migration.pixelPlan=migration.tree.beginPixels(member.id,member.width,member.height,member.record.data.pixels,member.pma);workSerial++;}
						var copied=migration.pixelPlan.advance(quota);stats.lastCpuCopyBytes+=copied;quota-=copied;if(copied>0)workSerial++;
						if(!migration.pixelPlan.complete)break;
						member.lease=migration.tree.retain(member.id);var packed=member.lease.texture;
						member.region=new Rectangle(packed.u1*migration.size,packed.v1*migration.size,member.width,member.height);
						migration.pixelPlan=null;migration.buildCursor++;built++;
					}
				}
				if(migration.buildCursor==migration.members.length) {
					if(migration.array)migration.family.addTextureDataBatch([for(member in migration.members)member.replica.texture.data]);
					else {if(migration.tree.pageCount!=1)throw "Migration page preflight mismatch";migration.backingData=migration.members[0].lease.entry.page.texture.data;migration.backingData.automaticBatching=false;}
				}
				recordPacking(begin);
				if(!immediate || migration.buildCursor<migration.members.length)return false;
			}
			if(migration.shaders==null)migration.shaders=new ResidencyPublicationShaders([for(member in migration.members)member.record.data],migration.array);
			var shaderContext:Dynamic=migration.array ? cast migration.context : cast migration.textureContext;
			if(!migration.shaders.ready(runtime,shaderContext,costModel,shaderWarmup,options,stats,time,frame,modelShaders))return false;
			if(migration.array) {
				var budget=stagedBudget(preparer,deadline,TexturePayloadSnapshot.firstRowBytes(migration.members[0].record.data));
				if(budget<=0)return false;
				var uploadStart=TimeTools.nowSeconds();
				var step=preparer.prepareTextureArray(migration.family,budget,immediate ? null : passDeadline);
				var uploadMilliseconds=(TimeTools.nowSeconds()-uploadStart)*1000;
				if(step.uploadedBytes<0 || step.uploadedBytes>budget || !Math.isFinite(step.allocatedBytes) || step.allocatedBytes<0 || step.allocatedBytes>migration.bytes)throw "Migration preparation violated raw-byte budget";
				recordUpload(step,uploadMilliseconds,budget);
				stats.lastPromotionBytes+=step.uploadedBytes;stats.lastPreparedUploadBytes+=step.uploadedBytes;
				if(!step.complete)return false;
			} else {
				var budget=stagedBudget(migration.textureContext,deadline,migration.size*4);if(budget<=0)return false;
				var begin=TimeTools.nowSeconds(),step=migration.textureContext.prepareTextureData(migration.backingData,budget);
				if(step.uploadedBytes<0 || step.uploadedBytes>budget || !Math.isFinite(step.allocatedBytes) || step.allocatedBytes<0 || step.allocatedBytes>migration.bytes)throw "Tree migration preparation violated raw-byte budget";
				recordUpload(step,(TimeTools.nowSeconds()-begin)*1000,budget);stats.lastPromotionBytes+=step.uploadedBytes;stats.lastPreparedUploadBytes+=step.uploadedBytes;
				if(!step.complete)return false;
			}
			// Optional adapters may execute arbitrary code. Recheck after acknowledgement,
			// not just before upload, so publication cannot overwrite a changed caller binding.
			for(member in migration.members)if(!member.matches() || !migrationEligible(member.record,migration.refresh))throw "Migration sources changed during preparation";
			if(stats.residentBytes>options.maxResidentBytes || migration.bytes>options.maxAllocationBytes)throw "Migration peak allowance changed during preparation";
			if(!migration.shaders.ready(runtime,shaderContext,costModel,shaderWarmup,options,stats,time,frame,modelShaders))return false;
			var value=migration, releases=[for(group in value.cohorts)if(group.family!=null)group.family.family];
			for(member in value.members)member.placement=migrationPlacement(member,value.array ? member.replica.texture : member.lease.entry.page.texture,
				value.array ? new Rectangle(0,0,member.width,member.height) : member.region);
			// GX preflights all placements and every live member of owned families first.
			// There is no render or application callback between membership release and publication.
			var publicationStart=TimeTools.nowSeconds();TexturePlacement.publishBatch([for(member in value.members)member.placement],releases);
			stats.publicationMilliseconds+=(TimeTools.nowSeconds()-publicationStart)*1000;workSerial++;
		} catch(_:Dynamic) { stats.migrationFailures++;cancelMigration();return false; }
		// Publication succeeded: never roll back by disposing the now-visible generation.
		var value=migration;
		for(group in value.cohorts) {
			if(group.family!=null) { bindingFamilies.remove(group.family.family);for(record in group.members){record.group=null;stats.promoted--;}families.remove(group.family); }
			else if(group.alias!=null) { bindingFamilies.remove(group.alias.family);for(record in group.members.copy())retireAliasMember(group.alias,record);disposeAliasGroup(group.alias);aliases.remove(group.alias); }
			else { bindingPages.remove(group.tree.backingData);for(record in group.members.copy())retireTreeMember(group.tree,record);group.tree.tree.dispose();trees.remove(group.tree); }
			stats.residentBytes-=group.bytes;
		}
		var records=[for(member in value.members)member.record];
		if(value.array) {
			var group=new ResidencyAliasFamily(value.family,records,value.bytes);aliases.push(group);bindingFamilies.set(value.family,records);
			for(member in value.members) {
				var record=member.record;record.replica=member.replica;record.aliasGroup=group;record.originalFamily=record.data.arrayFamily;
				record.originalLayer=record.data.arrayFamilyLayer;record.producerConsent=record.data.allowFamilyPlacement;
			}
		} else {
			var group=new ResidencyTree(value.tree,value.bytes,records[0].data.premultipliedAlpha);group.members=records;trees.push(group);
			for(member in value.members) {
				var record=member.record;record.treeGroup=group;record.lease=member.lease;record.region=member.region;record.id=member.id;
				record.width=member.width;record.height=member.height;
				record.originalFamily=record.data.arrayFamily;record.originalLayer=record.data.arrayFamilyLayer;
				record.producerConsent=record.data.allowFamilyPlacement;
			}
			indexTree(group);
		}
		for(member in value.members) { member.record.placement=member.placement;member.record.placedAt=time; }
		stats.promoted+=records.length;stats.lastMigrationReclaimedBytes=value.releasedBytes-value.bytes;
		if(value.refresh)stats.treeRefreshes++;else stats.migrations++;
		value.shaders.dispose(shaderWarmup);stats.pendingMigrationBytes=0;migration=null;costModel.clear();nextMigrationTime=time+options.migrationIntervalSeconds;
		return true;
	}
	private static function keyFor(data:TextureData):String return TexturePayloadSnapshot.layoutKey(data);
	private static function canPrepareMembers(peers:Array<ResidencyRecord>,count:Int,preparer:ITextureArrayPreparationContext):Bool {
		for(i in 0...count)if(!canPrepare(peers[i].data,preparer))return false;
		return true;
	}
	private static function canPrepare(data:TextureData,preparer:ITextureArrayPreparationContext):Bool return preparer!=null
		&& ((!data.isCompressed() && !data.uploadOnly) || (Std.isOfType(preparer,gx.rendering.ITextureArraySourcePreparationContext)
			&& (cast preparer:gx.rendering.ITextureArraySourcePreparationContext).supportsTextureArraySource(data)));
	private static function unassigned(data:TextureData):Bool return eligible(data) && data.placement==null
		&& (data.arrayFamily==null || data.allowFamilyPlacement) && data.multiBatchPriority==0;
	private static function eligible(data:TextureData):Bool {
		return data!=null && data.automaticBatching && TexturePayloadSnapshot.canBorrow(data)
			&& data.width > 0 && data.height > 0 && data.width <= 4096 && data.height <= 4096
			&& (data.options == null || (!data.options.repeat && !data.options.forcePotTexture && !data.options.optimizeForRenderToTexture));
	}
	private static function compatible(data:TextureData, family:TextureArrayFamily):Bool {
		return eligible(data) && data.width == family.width && data.height == family.height && data.premultipliedAlpha == family.premultipliedAlpha
			&& data.isCompressed()==family.isCompressedFamily() && data.usesMipMapping()==family.mipMapping
			&& (!data.isCompressed() || (data.uploadOnly ? data.uploadSpec.family==family.compressedFamily && data.uploadSpec.internalFormat==family.compressedInternalFormat
				&& family.compressedMipLevelCount==1 && data.uploadSpec.byteLength==family.compressedBytesPerLayer
				: data.compressed.family==family.compressedFamily && data.compressed.internalFormat==family.compressedInternalFormat
				&& data.compressed.levels.length==family.compressedMipLevelCount && data.compressed.totalBytes==family.compressedBytesPerLayer));
	}
	private function close():Void {
		if(closed)return;
		closed=true;owners=0;
		// Relinquish only our registration, before cleanup can invoke caller code.
		// A retained observer may outlive this owner and a replacement may already exist.
		if(runtime!=null && runtimes.get(runtime)==this)runtimes.remove(runtime);
		loadingPolicy.detach();
		modelShaders.clear();
		// Restore only our own observer; never replace a later caller's override.
		if(batchShaderLink!=null) {
			batchShaderLink.deactivate();
			if(batchShaderContext!=null && batchShaderContext.batchShaderObserver==batchShaderLink)
				batchShaderContext.batchShaderObserver=batchShaderLink.previous;
		}
		batchShaderContext=null;batchShaderLink=null;
		if(observedBatchShaders!=null){observedBatchShaders.dispose();observedBatchShaders=null;}
		for(task in shaderRequests)task.setBackgroundScheduled(false);
		shaderRequests.resize(0);
		geometryBudget.close();
		memorySources.resize(0);memorySourceSet=new ObjectMap();
		geometryMaintenance.clear();stats.geometryCaches=0;
		shaderWarmup.clear();stats.shaderWarmupTasks=0;
		cancelMigration();cancelAllPreparations();cancelTreePreparation();costModel.clear(); stats.benefitWindows = stats.benefitEntries = 0;
		for (group in aliases) { for(record in group.members.copy())retireAliasMember(group,record); disposeAliasGroup(group); }
		aliases=[];
		for (group in trees) { for(record in group.members.copy()) retireTreeMember(group,record); group.tree.dispose(); }
		trees=[];
		for (group in families) group.family.dispose();
		families = []; records = []; byData = new ObjectMap(); candidates = new Map(); candidateKeys = [];
		arrayRejections=new Map();treeRejections=new Map();admissionPolicy=null;
		bindingFamilies=new ObjectMap();bindingPages=new ObjectMap();
		resourceContext=null;resourceGeneration=0;
		pendingCount = 0;
		stats.tracked = stats.promoted = stats.families = stats.residentBytes = 0;
		stats.treePages=0;
		if (runtime != null) {
			runtime.painter.invalidateRetainedScene();
			if (runtime.painter.textureUsageObserver == this) runtime.painter.textureUsageObserver = previous;
			if(runtime.workObserver==this)runtime.workObserver=previousWork;
		}
	}
}

/** Each installation keeps its own immutable chain. A caller may wrap a previous
 * hook across opt-out/rebind without forwarding back into the new owner hook.
 */
private class BatchShaderObserverLink implements gx.rendering.IBatchShaderObserver {
	public final previous:gx.rendering.IBatchShaderObserver;
	private var owner:ResidencyCoordinator;
	public function new(owner:ResidencyCoordinator,previous:gx.rendering.IBatchShaderObserver) {this.owner=owner;this.previous=previous;}
	public function deactivate():Void owner=null;
	public function batchShaderUsed(mode:gx.rendering.TextureBatchMode,samplers:Int):Void {
		if(previous!=null)previous.batchShaderUsed(mode,samplers);
		if(owner!=null)owner.batchShaderUsed(mode,samplers);
	}
	public function batchShaderCompiled(mode:gx.rendering.TextureBatchMode,samplers:Int,milliseconds:Float):Void {
		if(previous!=null)previous.batchShaderCompiled(mode,samplers,milliseconds);
		if(owner!=null)owner.batchShaderCompiled(mode,samplers,milliseconds);
	}
	public function batchFastQuadUsed():Void {
		if(previous!=null)previous.batchFastQuadUsed();
		if(owner!=null)owner.batchFastQuadUsed();
	}
	public function batchFastQuadCompiled(milliseconds:Float):Void {
		if(previous!=null)previous.batchFastQuadCompiled(milliseconds);
		if(owner!=null)owner.batchFastQuadCompiled(milliseconds);
	}
}

/** One last rejected proposal per live candidate key, plus two mixed-tree PMA pools.
 * No accepted decisions are cached. Source snapshots are allocated only on rejection.
 */
private class AdmissionRejection {
	public var treeFallback(default,null):Bool;
	public var retryAt:Float;
	public var nextTreeSize:Int=32;
	public var treeComplete:Bool=true;
	final revision:Int;
	final members:Array<ResidencyRecord>;
	final sources=new ObjectMap<TextureData,AdmissionSource>();
	public function new(peers:Array<ResidencyRecord>,count:Int,retryAt:Float,revision:Int,treeFallback:Bool) {
		this.retryAt=retryAt;this.revision=revision;this.treeFallback=treeFallback;members=peers.slice(0,count);
		for(record in members)sources.set(record.data,new AdmissionSource(record.data));
	}
	public function matches(peers:Array<ResidencyRecord>,count:Int,now:Float,revision:Int,ordered:Bool):Bool {
		if(now>=retryAt || this.revision!=revision || count!=members.length)return false;
		for(i in 0...count) {
			var record=peers[i];
			if(ordered && members[i]!=record)return false;
			var source=sources.get(record.data);
			if(source==null || !source.matches(record.data))return false;
		}
		return true;
	}
}
private class AdmissionSource {
	final width:Int;final height:Int;final revision:Int;final pma:Bool;
	final family:TextureArrayFamily;final layer:Int;final consent:Bool;final automatic:Bool;
	final pixels:haxe.io.Bytes;
	final payload:TexturePayloadSnapshot;
	public function new(data:TextureData) {
		width=data.width;height=data.height;revision=data.contentRevision;pma=data.premultipliedAlpha;
		family=data.arrayFamily;layer=data.arrayFamilyLayer;consent=data.allowFamilyPlacement;
		automatic=data.automaticBatching;pixels=data.pixels;
		payload=data.isCompressed() || data.uploadOnly ? new TexturePayloadSnapshot(data) : null;
	}
	public function matches(data:TextureData):Bool return !data.disposed && width==data.width && height==data.height
		&& revision==data.contentRevision && pma==data.premultipliedAlpha && family==data.arrayFamily && layer==data.arrayFamilyLayer
		&& consent==data.allowFamilyPlacement && automatic==data.automaticBatching && pixels==data.pixels && (payload==null || payload.matches());
}
/** Shared invalidation stamp; comparisons allocate no per-pass option keys or member lists. */
@:access(gxe.assets._internal.ResidencyCoordinator)
private class AdmissionPolicy {
	final options:gxe.assets.AssetResidencyOptions=new gxe.assets.AssetResidencyOptions();
	final arrays:Bool;final maxSize:Int;final preparer:Dynamic;final treePreparer:Dynamic;
	final context:Dynamic;final generation:Int;final residentBytes:Int;
	public final evidenceRevision:Int;
	final pressure:Null<Int>;
	public function new(owner:ResidencyCoordinator,arrays:Bool,maxSize:Int,preparer:Dynamic) {
		this.arrays=arrays;this.maxSize=maxSize;this.preparer=preparer;treePreparer=owner.texturePreparer;
		context=owner.resourceContext;generation=owner.resourceGeneration;residentBytes=owner.stats.residentBytes;
		evidenceRevision=owner.costModel.revision;pressure=owner.memoryPressureBytes;
		var value=owner.options;
		options.maxLayersPerFamily=value.maxLayersPerFamily;options.maxAllocationBytes=value.maxAllocationBytes;
		options.maxResidentBytes=value.maxResidentBytes;options.maxTreePageSize=value.maxTreePageSize;
		options.minimumTreeOccupancy=value.minimumTreeOccupancy;options.requireBatchBenefitEvidence=value.requireBatchBenefitEvidence;
		options.minimumBenefitFrames=value.minimumBenefitFrames;options.benefitEvidenceSeconds=value.benefitEvidenceSeconds;
		options.benefitHorizonFrames=value.benefitHorizonFrames;options.benefitBytesPerDraw=value.benefitBytesPerDraw;
		options.minimumBenefitCostRatio=value.minimumBenefitCostRatio;options.rejectedCandidateRetrySeconds=value.rejectedCandidateRetrySeconds;
		options.minimumAgeSeconds=value.minimumAgeSeconds;options.minimumUsedFrames=value.minimumUsedFrames;
	}
	public function matches(owner:ResidencyCoordinator,arrays:Bool,maxSize:Int,preparer:Dynamic):Bool {
		var value=owner.options;
		return this.arrays==arrays && this.maxSize==maxSize && this.preparer==preparer && treePreparer==owner.texturePreparer
			&& context==owner.resourceContext && generation==owner.resourceGeneration && residentBytes==owner.stats.residentBytes
			&& evidenceRevision==owner.costModel.revision && pressure==owner.memoryPressureBytes
			&& options.maxLayersPerFamily==value.maxLayersPerFamily && options.maxAllocationBytes==value.maxAllocationBytes
			&& options.maxResidentBytes==value.maxResidentBytes && options.maxTreePageSize==value.maxTreePageSize
			&& options.minimumTreeOccupancy==value.minimumTreeOccupancy && options.requireBatchBenefitEvidence==value.requireBatchBenefitEvidence
			&& options.minimumBenefitFrames==value.minimumBenefitFrames && options.benefitEvidenceSeconds==value.benefitEvidenceSeconds
			&& options.benefitHorizonFrames==value.benefitHorizonFrames && options.benefitBytesPerDraw==value.benefitBytesPerDraw
			&& options.minimumBenefitCostRatio==value.minimumBenefitCostRatio && options.rejectedCandidateRetrySeconds==value.rejectedCandidateRetrySeconds
			&& options.minimumAgeSeconds==value.minimumAgeSeconds && options.minimumUsedFrames==value.minimumUsedFrames;
	}
}

private class ResidencyRecord {
	public var resourceId:Int;
	public var placedAt:Float = 0;
	public var bindingFrame:Int = -1;
	public var bindingUntil:Float = 0;
	public var data:TextureData;
	public var firstSeen:Float;
	public var lastSeen:Float;
	public var lastFrame:Int = -1;
	public var usedFrames:Int = 0;
	public var group:ResidencyFamily;
	public var aliasGroup:ResidencyAliasFamily;
	public var replica:TextureReplica;
	public var refreshing:Bool = false;
	public var refreshContext:ITextureArrayRefreshContext;
	public var originalFamily:TextureArrayFamily;
	public var originalLayer:Int;
	public var producerConsent:Bool;
	public var treeGroup:ResidencyTree;
	public var placement:TexturePlacement;
	public var lease:TextureTreeLease;
	public var region:Rectangle;
	public var id:String;
	public var width:Int;
	public var height:Int;
	public var revision:Int;
	public var pixels:haxe.io.Bytes;
	public var payload:TexturePayloadSnapshot;
	public var queued:Bool = false;
	/** The pool it was queued in, which may not be the one it belongs in any more. */
	public var queuedIn:String;
	public static inline var SAMPLING_UNKNOWN:Int = -1;
	public static inline var SAMPLING_MIXED:Int = -2;
	/** How it was seen to be sampled in every draw it was in. One seen both ways is packed with others that were. */
	public var sampling(default,null):Int = SAMPLING_UNKNOWN;
	public function noteSampling(value:Int):Void {
		if(sampling==value || value==gx.rendering.TextureBatchCapabilities.SAMPLED_ANY_WAY)return;
		sampling=sampling==SAMPLING_UNKNOWN ? value : SAMPLING_MIXED;
	}
	/** How all of them are sampled, as far as that is known of each. */
	public static function samplingOfAll(records:Array<ResidencyRecord>):Int {
		var all=SAMPLING_UNKNOWN;
		for(record in records)if(record.sampling!=SAMPLING_UNKNOWN) {
			if(all==SAMPLING_UNKNOWN)all=record.sampling;
			else if(all!=record.sampling)return SAMPLING_MIXED;
		}
		return all;
	}
	/** Of the same layout and sampled alike: what can be in one array, and be drawn from it together. */
	public function poolKey():String return TexturePayloadSnapshot.layoutKey(data)+":"+sampling;
	public var preparing:Bool = false;
	public var retryAfter:Float = 0;
	public function new(data:TextureData, time:Float) { this.data = data; firstSeen = lastSeen = time; }
}
private class ResidencyTree {
	public var shaders:ResidencyPublicationShaders;
	public var size:Int;
	public var buildCursor:Int=0;
	public var pixelPlan:gx.textures.TextureAtlasPixelPreparation;
	public var context:ITexturePreparationContext;
	public var maintenanceCursor:Int=0;
	public var backingData:TextureData;
	public var tree:TextureTree;
	public var members:Array<ResidencyRecord>=[];
	public var bytes:Int;
	public var pma:Bool;
	public function new(tree:TextureTree,bytes:Int,pma:Bool) { this.tree=tree; this.bytes=bytes; this.pma=pma; }
}
private class ResidencyFamily {
	public var maintenanceCursor:Int=0;
	public var family:TextureArrayFamily;
	public var members:Array<ResidencyRecord>;
	public var bytes:Int;
	public function new(family:TextureArrayFamily, members:Array<ResidencyRecord>, bytes:Int) {
		this.family = family; this.members = members; this.bytes = bytes;
	}
}
private class ResidencyAliasFamily extends ResidencyFamily {
	public var shaders:ResidencyPublicationShaders;
	public var retiredReplicas:Array<TextureReplica>=[];
	public var buildCursor:Int=0;
	public var context:ITextureArrayPreparationContext;
	public function new(family:TextureArrayFamily,members:Array<ResidencyRecord>,bytes:Int) { super(family,members,bytes); }
}
private class ResidencyCohort {
	public var family:ResidencyFamily;
	public var alias:ResidencyAliasFamily;
	public var tree:ResidencyTree;
	public var members:Array<ResidencyRecord>;
	public var bytes:Int;
	public function new(record:ResidencyRecord) {
		family=record.group;alias=record.aliasGroup;tree=record.treeGroup;
		members=family!=null ? family.members : alias!=null ? alias.members : tree.members;
		bytes=family!=null ? family.bytes : alias!=null ? alias.bytes : tree.bytes;
	}
}
private class ResidencyMigrationMember {
	public var pixels:haxe.io.Bytes;
	public var payload:TexturePayloadSnapshot;
	public var record:ResidencyRecord;
	public var family:TextureArrayFamily;
	public var layer:Int;
	public var revision:Int;
	public var width:Int;
	public var height:Int;
	public var consent:Bool;
	public var pma:Bool;
	public var oldPlacement:TexturePlacement;
	public var owner:Dynamic;
	public var replica:TextureReplica;
	public var placement:TexturePlacement;
	public var lease:TextureTreeLease;
	public var region:Rectangle;
	public var id:String;
	public function new(record:ResidencyRecord) {
		this.record=record;var data=record.data;family=data.arrayFamily;layer=data.arrayFamilyLayer;revision=data.contentRevision;
		width=data.width;height=data.height;consent=data.allowFamilyPlacement;pma=data.premultipliedAlpha;oldPlacement=data.placement;
		pixels=data.pixels;
		payload=data.isCompressed() || data.uploadOnly ? new TexturePayloadSnapshot(data) : null;
		owner=record.group!=null ? cast record.group : record.aliasGroup!=null ? cast record.aliasGroup : cast record.treeGroup;
	}
	public function matches():Bool {
		var data=record.data,current:Dynamic=record.group!=null ? cast record.group : record.aliasGroup!=null ? cast record.aliasGroup : cast record.treeGroup;
		return !data.disposed && data.arrayFamily==family && data.arrayFamilyLayer==layer && data.contentRevision==revision
			&& data.width==width && data.height==height && data.pixels==pixels && (payload==null || payload.matches())
			&& data.premultipliedAlpha==pma && data.allowFamilyPlacement==consent && data.placement==oldPlacement && current==owner;
	}
}
private class ResidencyMigration {
	public var shaders:ResidencyPublicationShaders;
	public var refresh:Bool=false;
	public var buildCursor:Int=0;
	public var pixelPlan:gx.textures.TextureAtlasPixelPreparation;
	public var backingData:TextureData;
	public var textureContext:ITexturePreparationContext;
	public var cohorts:Array<ResidencyCohort>;
	public var members:Array<ResidencyMigrationMember>;
	public var array:Bool;
	public var bytes:Int;
	public var size:Int;
	public var score:Float;
	public var releasedBytes:Int=0;
	public var family:TextureArrayFamily;
	public var tree:TextureTree;
	public var context:ITextureArrayPreparationContext;
	public function new(cohorts:Array<ResidencyCohort>,members:Array<ResidencyMigrationMember>,array:Bool,bytes:Int,size:Int,score:Float) {
		this.cohorts=cohorts;this.members=members.copy();this.array=array;this.bytes=bytes;this.size=size;this.score=score;
		for(group in cohorts)releasedBytes+=group.bytes;
	}
}
