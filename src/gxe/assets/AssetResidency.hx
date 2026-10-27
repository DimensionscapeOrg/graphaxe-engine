package gxe.assets;

import gx.runtime.GraphaxeRuntime;
import gxe.assets._internal.ResidencyCoordinator;

/** Engine-owned facade; normal rendering discovers resources regardless of loader.
 * Opt out with enabled=false, or texture.data.automaticBatching=false for a shared payload.
 */
@:access(gx.runtime.GraphaxeRuntime)
class AssetResidency {
	public var enabled(get, set):Bool;
	public var options(get, never):AssetResidencyOptions;
	/** Stream defaults and CPU execution policy. Configure before first attachment;
	 * explicit stream options, existing runtime defaults and existing queues win.
	 */
	public var loadingOptions(get, never):TextureLoadingOptions;
	public var stats(get, never):AssetResidencyStats;
	/** Runtime-shared scheduling mode. Changes take effect at the next safe render boundary.
	 * Immediate may hitch; eligibility, memory targets and atomic publication still apply.
	 */
	public var promotionMode(get,set):AssetPromotionMode;
	private function get_promotionMode():AssetPromotionMode return options.promotionMode;
	private function set_promotionMode(value:AssetPromotionMode):AssetPromotionMode {
		if(value!=AssetPromotionMode.Paced && value!=AssetPromotionMode.Immediate)
			throw new gx.errors.ArgumentError("Invalid asset promotion mode.");
		return options.promotionMode=value;
	}
	/** Host-supplied managed backing target; null clears pressure, zero requests full release.
	 * Shared per runtime. Not a total-memory/VRAM limit; never disposes original textures.
	 */
	public var memoryPressureBytes(get,set):Null<Int>;
	private var localPressure:Null<Int>=null;
	private function get_memoryPressureBytes():Null<Int> return coordinator!=null ? coordinator.memoryPressureBytes : localPressure;
	private function set_memoryPressureBytes(value:Null<Int>):Null<Int> {
		if(value!=null && value<0)throw new gx.errors.ArgumentError("Memory pressure target must be non-negative.");
		localPressure=value;if(coordinator!=null)coordinator.memoryPressureBytes=value;return value;
	}
	private var active:Bool = true;
	private var runtime:GraphaxeRuntime;
	private var coordinator:ResidencyCoordinator;
	private var localOptions = new AssetResidencyOptions();
	private var localLoadingOptions = new TextureLoadingOptions();
	private var emptyStats = new AssetResidencyStats();
	public function new() {}
	/** Declare standard batch requirements before scene reveal. Enqueues only CPU
	 * descriptions; preparation runs at safe engine maintenance boundaries. With
	 * automatic residency/warmup disabled, the ticket still supports explicit prepare().
	 */
	public function requestBatchShaders(variants:Array<gx.rendering.BatchShaderVariant>):BatchShaderWarmup {
		if(runtime==null || variants==null)throw new gx.errors.ArgumentError("Batch shader requests need an attached runtime and variants.");
		options.validate();
		var requestedRuntime=runtime;
		var task=new BatchShaderWarmup(function() {
			var context=!requestedRuntime.disposed ? requestedRuntime.context : null;
			return Std.isOfType(context,gx.rendering.IBatchShaderPreparationContext) ? cast context : null;
		},runtime,options.maxBatchShaderVariants);
		for(variant in variants)if(!task.add(variant)) {
			task.dispose();throw new gx.errors.ArgumentError("Batch shader request exceeds its variant bound.");
		}
		if(coordinator!=null && task.variantCount>0)coordinator.requestShaderWarmup(task);
		return task;
	}
	/** Declare SDF and actual filter-pass descriptions before scene reveal. Shares
	 * batch/3D scheduling limits; explicit prepare() remains available when opted out.
	 */
	public function requestUiShaders(variants:Array<gx.rendering.UiShaderVariant>):UiShaderWarmup
	{
		if (runtime == null || variants == null) throw new gx.errors.ArgumentError("UI shader requests need an attached runtime and variants.");
		options.validate();
		var requestedRuntime = runtime;
		var task = new UiShaderWarmup(function() {
			var context = !requestedRuntime.disposed ? requestedRuntime.context : null;
			return Std.isOfType(context, gx.rendering.IUiShaderPreparationContext) ? cast context : null;
		}, runtime, options.maxBatchShaderVariants);
		try
		{
			for (variant in variants) if (!task.add(variant)) throw new gx.errors.ArgumentError("UI shader request exceeds its variant bound.");
		}
		catch (error:Dynamic) { task.dispose(); throw error; }
		if (coordinator != null && task.variantCount > 0) coordinator.requestShaderWarmup(task);
		return task;
	}
	private function get_enabled():Bool return active;
	private function set_enabled(value:Bool):Bool {
		if (active == value) return value;
		active = value; bind(); return value;
	}
	private function get_options():AssetResidencyOptions return coordinator != null ? coordinator.options : localOptions;
	private function get_loadingOptions():TextureLoadingOptions return coordinator != null ? coordinator.loadingOptions : localLoadingOptions;
	private function get_stats():AssetResidencyStats return coordinator != null ? coordinator.stats : emptyStats;
	/** Explicit resource scan for diagnostics, not intended as a per-frame HUD getter.
	 * This context's raw allocations are available even when automatic promotion is disabled.
	 */
	public function inspectMemory(?sources:Array<IAssetMemorySource>):AssetResidencyMemoryStats {
		var context=runtime!=null ? runtime.context : null;
		var collector=new AssetMemoryCollector();
		var result=coordinator!=null ? coordinator.inspectMemory(context,collector) : new gxe.assets._internal.ResidencyMemoryCollector(context).result;
		if(sources!=null)for(source in sources)collector.collect(runtime,source);
		result.renderers=collector.result;return result;
	}
	@:allow(gxe.game.Engine)
	@:allow(gxe.game.GameApplication)
	private function attach(runtime:GraphaxeRuntime):Void {
		if (this.runtime == runtime) return;
		detach(); this.runtime = runtime; bind();
	}
	@:allow(gxe.game.Engine)
	@:allow(gxe.game.GameApplication)
	private function detach():Void {
		if (coordinator != null) { localOptions = coordinator.options; localLoadingOptions = coordinator.loadingOptions; ResidencyCoordinator.release(coordinator); coordinator = null; }
		runtime = null;
	}
	private function bind():Void {
		if (coordinator != null && (!active || runtime == null)) {
			localOptions = coordinator.options; localLoadingOptions = coordinator.loadingOptions; ResidencyCoordinator.release(coordinator); coordinator = null;
		}
		if (coordinator == null && active && runtime != null) {
			coordinator = ResidencyCoordinator.acquire(runtime, localOptions, localLoadingOptions);
			if(localPressure!=null)coordinator.memoryPressureBytes=localPressure;
		}
	}
}
