package;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import gx.utils.TimeTools;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;

/** Opt-in native CPU workload profile. Real GL calls, synthetic 60 Hz lifetime clock.
 * Readbacks/checks/sample sorting are outside timed passes. Not GPU timing or live FPS.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.assets._internal.ResidencyCoordinator)
class AssetResidencyProfile {
	public static function run(runtime:GraphaxeRuntime,adaptive:Bool=true):Dynamic {
		if(runtime.isRenderScopeActive())throw "Residency profile requires a safe render boundary";
		var workloads:Array<Dynamic>=[];
		for(kind in ["ordinary", "mixed", "producer", "producer_refresh", "allocation_guard", "no_pressure", "transient"])
			workloads.push(runWorkload(runtime,kind,adaptive));
		var success=true;for(workload in workloads)if(!workload.success)success=false;
		return {success:success,clock:"synthetic 60 Hz lifetimes; native CPU wall timings",gpuTiming:false,phaseInstrumentation:true,adaptiveUploads:adaptive,
			cpuBudgetMilliseconds:.35,uploadBudgetBytes:262144,residentBudgetBytes:16777216,workloads:workloads};
	}
	static function runWorkload(runtime:GraphaxeRuntime,kind:String,adaptive:Bool):Dynamic {
		var options=new AssetResidencyOptions();options.profileTimings=true;
		options.adaptiveUploadBudget=adaptive;
		var manager=new ResidencyCoordinator(options),context=runtime.context,painter=new Painter(),root=new Sprite();
		painter.textureUsageObserver=manager;
		var target=runtime.createRenderTexture(128,128,true,false,1),transform=new Matrix();
		var sources:Array<Texture>=[],originals:Array<TextureArrayFamily>=[],errors:Array<String>=[];
		var producer=StringTools.startsWith(kind,"producer") || kind=="allocation_guard";
		// Keep the large-storage stress workloads explicit, rather than silently calling
		// a 16 MiB driver allocation an interactive default. The guard workload uses defaults.
		if(producer && kind!="allocation_guard")options.maxAllocationBytes=16777216;
		var count=kind=="transient" ? 2048 : kind=="mixed" ? 128 : 64;
		for(i in 0...count) {
			var w=producer ? 256 : kind=="mixed" ? 8+i%8 : 8;
			var h=producer ? 256 : kind=="mixed" ? 8+Std.int(i/8)%16 : 8;
			var texture=Texture.fromColor(w,h,(i*352971+0x123456)&0xFFFFFF);sources.push(texture);
			if(producer) {
				var family=new TextureArrayFamily("profile-producer-"+i);family.addTexture(texture);
				texture.data.allowFamilyPlacement=true;originals.push(family);
			}
			var image=new Image(texture);image.x=i%16*8;image.y=Std.int(i/16)%16*8;
			image.width=image.height=8;image.textureSmoothing=kind=="no_pressure" && i%2==0 ? TextureSmoothing.BILINEAR : TextureSmoothing.NONE;
			root.addChild(image);
		}
		function draw():Int return painter.renderToTarget(root,context,target.renderTarget,128,128,transform,1,0x101010,1,true).drawCalls;
		var timings=[for(i in 0...8)new ProfileSamples()],activeTimings=new ProfileSamples(),uploadTimings=new ProfileSamples(),before=0,after=0,firstPromotion=-1,settled=-1;
		var allocationMax=0.0;
		var initialDrawCpu=0.0,refreshCompletionFrame=-1;
		var maxBytes=0,peakBytes=0,starvedDiscovery=0,assertions=0,reference:gx.display.BitmapData=null;
		function check(ok:Bool,label:String):Void {assertions++;if(!ok && errors.length<15)errors.push(label);}
		try {
			manager.advance(0,context.supportsTextureArrays(),context.getMaxTextureSize(),cast context,cast context,cast context);
			var initialStart=TimeTools.nowSeconds();before=draw();initialDrawCpu=(TimeTools.nowSeconds()-initialStart)*1000;
			reference=context.captureRenderTarget(target.renderTarget);
			for(frame in 1...361) {
				// A one-frame burst stays tracked for idle grace, but cannot earn promotion.
				if(kind=="transient" && frame==1)root.removeChildren(0,-1,true);
				if(kind=="producer_refresh" && frame==140) {
					// Mutation and readback are excluded from phase/draw samples. Invalid aliases
					// immediately use current source pixels while eight full-page patches queue.
					var pixels=haxe.io.Bytes.alloc(256*256*4);for(i in 0...pixels.length)pixels.set(i,255);
					for(i in 0...8)@:privateAccess sources[i].data.__updatePixelRegion(0,0,256,256,pixels);
					draw();reference.dispose();reference=context.captureRenderTarget(target.renderTarget);
				}
				manager.advance(frame/60,context.supportsTextureArrays(),context.getMaxTextureSize(),cast context,cast context,cast context);
				var stats=manager.stats;
				if(stats.lastUploadMilliseconds>0)uploadTimings.add(stats.lastUploadMilliseconds);
				if(stats.lastAllocationMilliseconds>allocationMax)allocationMax=stats.lastAllocationMilliseconds;
				if(stats.lastPromotionBytes>0 || stats.queuedCandidates>0 || stats.pendingPreparationBytes>0 || stats.pendingMigrationBytes>0 || stats.pendingRefreshes>0)
					activeTimings.add(stats.maintenanceMilliseconds);
				timings[0].add(stats.maintenanceMilliseconds);timings[1].add(stats.historyMilliseconds);
				timings[2].add(stats.cleanupMilliseconds);timings[3].add(stats.preparationMilliseconds);
				timings[4].add(stats.discoveryMilliseconds);timings[5].add(stats.admissionMilliseconds);timings[6].add(stats.migrationMilliseconds);
				if(stats.lastDiscoveryScans==0 && stats.tracked>0)starvedDiscovery++;
				if(stats.lastPromotionBytes>maxBytes)maxBytes=stats.lastPromotionBytes;
				if(stats.residentBytes>peakBytes)peakBytes=stats.residentBytes;
				check(stats.lastPromotionBytes<=options.maxPromotionBytesPerFrame,"Publication/upload byte ceiling");
				check(stats.residentBytes<=options.maxResidentBytes,"Managed residency ceiling");
				if(firstPromotion<0 && stats.promoted>0)firstPromotion=frame;
				if(settled<0 && stats.promoted==count)settled=frame;
				if(kind=="producer_refresh" && frame>=140 && refreshCompletionFrame<0) {
					var complete=true;for(i in 0...8)if(sources[i].data.placement==null || !sources[i].data.placement.valid)complete=false;
					if(complete)refreshCompletionFrame=frame;
				}
				var start=TimeTools.nowSeconds();after=draw();timings[7].add((TimeTools.nowSeconds()-start)*1000);
			}
			if(kind=="transient") {
				manager.advance(20,true,context.getMaxTextureSize(),cast context,cast context,cast context);
				for(i in 0...20)manager.advance(20+i/60,true,context.getMaxTextureSize(),cast context,cast context,cast context);
				check(manager.stats.promoted==0 && manager.stats.residentBytes==0 && manager.stats.tracked==0,"Transient burst retires without allocation");
			} else {
				var actual=context.captureRenderTarget(target.renderTarget);
				for(y in 0...128)for(x in 0...128)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),"Final pixels");
				actual.dispose();
				if(kind=="no_pressure")check(manager.stats.promoted==0 && manager.stats.texturePressureEvents==0,"Sampling barriers do not earn promotion");
				else if(kind=="allocation_guard")check(manager.stats.promoted==0 && manager.stats.residentBytes==0 && manager.stats.allocationLimitSkips>0 && after==before,"Default allocation guard retains original producer families");
				else check(manager.stats.promoted>0 && after<before,"Default budgets converge to a witnessed batching benefit");
				if(producer)for(i in 0...count)check(sources[i].data.arrayFamily==originals[i],"Producer ownership unchanged");
				if(kind=="producer_refresh")check(refreshCompletionFrame>=140,"Burst refresh completes under normal shared budgets");
			}
		} catch(error:Dynamic)errors.push(Std.string(error));
		var stats=manager.stats;
		var result={kind:kind,success:errors.length==0,assertions:assertions,errors:errors,resources:count,samples:timings[0].values.length,
			beforeDraws:before,afterDraws:after,initialDrawCpuMilliseconds:initialDrawCpu,
			firstPromotionFrame:firstPromotion,allPromotedFrame:settled,refreshCompletionFrame:refreshCompletionFrame,
			promoted:stats.promoted,queuedCandidates:stats.queuedCandidates,pressureEvents:stats.texturePressureEvents,
			candidateBackoffSkips:stats.candidateBackoffSkips,firstAdmissionLane:stats.firstAdmissionLane,
			allocationBudgetBytes:options.maxAllocationBytes,allocationLimitSkips:stats.allocationLimitSkips,
			cpuCopyBudgetBytes:options.maxCpuCopyBytesPerFrame,maxPackingStepMilliseconds:stats.maxPackingStepMilliseconds,
			publicationMilliseconds:stats.publicationMilliseconds,
			uploadCostSamples:stats.uploadCostSamples,adaptiveUploadThrottles:stats.adaptiveUploadThrottles,
			estimatedUploadMillisecondsPerKiB:stats.estimatedUploadMillisecondsPerKiB,
			peakManagedBytes:peakBytes,maxChargedBytes:maxBytes,deadlineExceededPasses:stats.deadlineExceededPasses,
			noDiscoveryScanPasses:starvedDiscovery,maintenance:timings[0].summary(),activePasses:activeTimings.values.length,activeMaintenance:activeTimings.summary(),history:timings[1].summary(),
			cleanup:timings[2].summary(),preparation:timings[3].summary(),discovery:timings[4].summary(),
			admission:timings[5].summary(),migration:timings[6].summary(),drawCpu:timings[7].summary(),
			uploadCpu:uploadTimings.summary(),allocationMaxMilliseconds:allocationMax};
		manager.close();painter.textureUsageObserver=null;root.dispose();if(reference!=null)reference.dispose();
		for(source in sources)source.dispose();for(family in originals)family.dispose();target.dispose();runtime.invalidateRenderStateCache();
		return result;
	}
}
private class ProfileSamples {
	public var values:Array<Float>=[];
	public function new() {}
	public function add(value:Float):Void values.push(value);
	public function summary():Dynamic {
		if(values.length==0)return null;
		var sorted=values.copy();sorted.sort(function(a,b)return a<b ? -1 : a>b ? 1 : 0);
		var total=0.0;for(value in sorted)total+=value;
		return {mean:total/sorted.length,p50:sorted[Std.int((sorted.length-1)*.5)],p95:sorted[Std.int((sorted.length-1)*.95)],
			p99:sorted[Std.int((sorted.length-1)*.99)],max:sorted[sorted.length-1]};
	}
}
