package;

import gx.assets.AssetManager;
import gx.assets.IAssetBackend;
import gx.assets.IAssetByteSourceBackend;
import gx.assets.IAssetByteSource;
import gx.assets._internal.FileAssetSource;
import gx.audio.ISound;
import gx.display.BitmapData;
import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.TextureUploadQueue;
import gx.utils.TimeTools;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import haxe.io.Bytes;

/** Opt-in real-asset CPU profile. Native files and real GL; synthetic 60 Hz residency age.
 * Never a GPU timer, cold-disk benchmark, live-match FPS, or total native/driver memory estimate.
 * Supply GX_TEXTURE_BENCHMARK_MANIFEST with source/rgba/bc7 paths and source SHA-256 per item.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gxe.assets._internal.ResidencyCoordinator)
@:access(gx.textures.TextureData)
class TextureWorkloadProfile {
	static final modes=["png","rgba_eager","rgba_stream","bc7_eager","bc7_stream"];
	public static function run(runtime:GraphaxeRuntime,index:Int,samples:Int=7):Dynamic {
		#if sys
		if(runtime.isRenderScopeActive())throw "Texture profile requires a safe boundary.";
		var path=Sys.getEnv("GX_TEXTURE_BENCHMARK_MANIFEST");if(path==null)throw "Set GX_TEXTURE_BENCHMARK_MANIFEST.";
		var manifest:Dynamic=haxe.Json.parse(sys.io.File.getContent(path)),datasets:Array<Dynamic>=manifest.datasets;
		var datasetIndex=Std.int(index/modes.length),modeIndex=index%modes.length;
		if(index<0 || datasetIndex>=datasets.length || samples<1 || samples>32)throw "Invalid texture workload selection.";
		var dataset=datasets[datasetIndex],mode=modes[modeIndex],items:Array<Dynamic>=dataset.items;
		// Source verification and reference rendering intentionally warm the OS/process caches.
		for(item in items)if(haxe.crypto.Sha256.make(sys.io.File.getBytes(item.source)).toHex()!=item.sha256)throw "Source changed: "+item.source;
		var expected=pngReference(runtime,items),validation:Dynamic=null,trials:Array<Dynamic>=[],errors:Array<String>=[];
		try {
			validation=trial(runtime,items,mode,expected);
			if(!validation.correctness.stablePixels)errors.push("Promotion changed rendered pixels.");
			if(mode.indexOf("bc7")<0 && validation.correctness.vsPng.maxChannelError>1)errors.push("Uncompressed path differs from PNG beyond rounding tolerance.");
			trial(runtime,items,mode,null); // Second unmeasured warm-up; no readback.
			for(i in 0...samples)trials.push(trial(runtime,items,mode,null));
		} catch(error:Dynamic)errors.push(Std.string(error));
		expected.dispose();
		var gl:gx._internal.lime.rendering.GLRenderContext=cast runtime.context;
		return {success:errors.length==0,errors:errors,dataset:dataset.id,mode:mode,items:items.length,encoder:manifest.encoder,
			renderer:gl.contextRendererSummary,version:gl.contextVersionSummary,profile:gl.getGraphicsProfileSummary(),
			cache:"Warm OS/process; one correctness pass and one unmeasured warm-up before "+samples+" samples; no cache flush or GPU finish",
			clock:"360 synthetic 60 Hz maintenance boundaries; native CPU wall submission times",gpuTiming:false,
			sourcePhaseTracing:Sys.getEnv("GX_TEXTURE_BENCHMARK_TRACE")=="1",
			budgets:new AssetResidencyOptions(),heapMeasurement:"Sampled hxcpp CURRENT after loading and every 16 maintenance boundaries; includes garbage, excludes native decoder/driver memory; not a peak-RAM claim",
			readbacksInMeasuredTrials:false,validation:validation,trials:trials,summary:summarize(trials)};
		#else
		throw "Real-file profile requires sys.";
		#end
	}
	static function sourceOptions():TextureOptions return new TextureOptions(1,false,false);
	static function images(textures:Array<Texture>,root:Sprite,tile:Int):Void {
		var columns=textures.length==1 ? 1 : 8;
		for(i in 0...textures.length){var image=new Image(textures[i]);image.width=image.height=tile;image.x=(i%columns)*tile;image.y=Std.int(i/columns)*tile;root.addChild(image);}
	}
	static function pngReference(runtime:GraphaxeRuntime,items:Array<Dynamic>):BitmapData {
		#if sys
		var textures=[for(item in items)Texture.fromFile(item.source,sourceOptions())],root=new Sprite(),painter=new Painter(),tile=items.length==1 ? 512 : 64;
		images(textures,root,tile);var width=items.length==1 ? 512 : 512,height=items.length==1 ? 512 : Std.int(Math.ceil(items.length/8))*tile;
		var target=runtime.createRenderTexture(width,height,true,false,1);
		painter.renderToTarget(root,runtime.context,target.renderTarget,width,height,new Matrix(),1,0x193547,1,true);
		var result=runtime.context.captureRenderTarget(target.renderTarget);root.dispose();for(texture in textures)texture.dispose();target.dispose();return result;
		#else
		return null;
		#end
	}
	static function trial(runtime:GraphaxeRuntime,items:Array<Dynamic>,mode:String,reference:BitmapData):Dynamic {
		#if sys
		var gl:gx._internal.lime.rendering.GLRenderContext=cast runtime.context,root=new Sprite(),painter=new Painter(),matrix=new Matrix();
		var options=new AssetResidencyOptions();options.profileTimings=true;
		var manager=new ResidencyCoordinator(options);painter.textureUsageObserver=manager;
		var provider=new ProfileFileBackend(),assets=new AssetManager(provider);
		var trace=Sys.getEnv("GX_TEXTURE_BENCHMARK_TRACE")=="1",rowTrace=trace ? new ProfileRowTimings() : null;
		var boundaries:Array<Dynamic>=[];
		var queue=new TextureUploadQueue(function()return gl,gl.isFrameActive),streamOptions=new TextureStreamOptions(0,0,MANUAL,false);
		streamOptions.uploadQueue=queue;streamOptions.defaultTextureOptions=sourceOptions();
		var stream=new TextureStream(assets,streamOptions,runtime),textures:Array<Texture>=[];
		var width=512,tile=items.length==1 ? 512 : 64,height=items.length==1 ? 512 : Std.int(Math.ceil(items.length/8))*tile;
		var target=runtime.createRenderTexture(width,height,true,false,1),readyCPU=0.0,setupCPU=0.0,prepareCPU=0.0,firstDrawCPU=0.0;
		var maintenance:Array<Float>=[],draws:Array<Float>=[],activeMaintenance:Array<Float>=[];
		var before=0,after=0,firstPromotion=-1,settled=-1,maxUpload=0,totalPromotion=0.0,peakManaged=0,peakGpu=0.0,heapBase=heap(),heapMax=heapBase;
		var originalBytes=0.0,encodedBytes=0.0,originalGpu=0.0,retainedCpu=0.0,correctness:Dynamic=null,baseline:BitmapData=null;
		var last:Dynamic=null,originalUploadCalls=0,drawShaderCompiles=0;
		function draw():Int return painter.renderToTarget(root,gl,target.renderTarget,width,height,matrix,1,0x193547,1,true).drawCalls;
		try {
			gl.prepareTextureUploads();draw();var baselineGpu=gl.getVideoMemoryBytes(),uploadCalls=gl.getTextureUploadCount();
			var copiesBefore=gl.getTextureCopyCount(),copiedBytesBefore=gl.getTextureCopiedBytes();
			var start=TimeTools.nowSeconds();
			for(i in 0...items.length) {
				var item=items[i],path:String=mode=="png" ? item.source : StringTools.startsWith(mode,"rgba") ? item.rgba : item.bc7;
				encodedBytes+=sys.FileSystem.stat(path).size;
				if(StringTools.endsWith(mode,"stream")){textures.push(stream.addKtx2Level("asset"+i,path,0,null,null,sourceOptions()));stream.request("asset"+i);}
				else textures.push(mode=="png" ? Texture.fromFile(path,sourceOptions()) : Texture.fromKtx2Bytes(sys.io.File.getBytes(path),sourceOptions()));
			}
			for(step in 0...4096) {if(stream.loadingCount==0)break;queue.advance();}
			if(stream.loadingCount>0)throw "Profile load did not complete.";
			for(i in 0...textures.length)if(StringTools.endsWith(mode,"stream") && !stream.getEntry("asset"+i).resident)throw "Profile source failed to load.";
			setupCPU=(TimeTools.nowSeconds()-start)*1000;
			if(trace)for(texture in textures)if(texture.data.rowSource!=null)
				texture.data.rowSource=new ProfileRowSource(texture.data.rowSource,rowTrace);
			heapMax=Math.max(heapMax,heap());start=TimeTools.nowSeconds();
			if(!StringTools.endsWith(mode,"stream"))for(texture in textures)gl.prepareTexture(texture);
			prepareCPU=(TimeTools.nowSeconds()-start)*1000;originalUploadCalls=gl.getTextureUploadCount()-uploadCalls;
			originalGpu=gl.getVideoMemoryBytes()-baselineGpu;peakGpu=originalGpu;
			for(texture in textures){originalBytes+=texture.data.uploadSpec!=null ? texture.data.uploadSpec.byteLength : gx.textures.TexturePayloadSnapshot.storageBytes(texture.data);
				if(texture.data.pixels!=null)retainedCpu+=texture.data.pixels.length;if(texture.data.compressed!=null)retainedCpu+=texture.data.compressed.totalBytes;}
			images(textures,root,tile);manager.advance(0,gl.supportsTextureArrays(),gl.getMaxTextureSize(),gl,gl,gl);
			var programs=gl.shaderProgramCompilations;start=TimeTools.nowSeconds();before=draw();firstDrawCPU=(TimeTools.nowSeconds()-start)*1000;
			drawShaderCompiles+=gl.shaderProgramCompilations-programs;readyCPU=setupCPU+prepareCPU+firstDrawCPU;
			if(reference!=null)baseline=gl.captureRenderTarget(target.renderTarget);
			for(frame in 1...361) {
				if(trace)rowTrace.reset();
				var opensBefore=provider.opens,readsBefore=provider.readCalls,bytesBefore=provider.readBytes;
				manager.advance(frame/60,gl.supportsTextureArrays(),gl.getMaxTextureSize(),gl,gl,gl);
				var stats=manager.stats;maintenance.push(stats.maintenanceMilliseconds);
				if(trace)boundaries.push({frame:frame,total:stats.maintenanceMilliseconds,allocation:stats.lastAllocationMilliseconds,
					adapter:stats.lastUploadMilliseconds,packing:stats.packingMilliseconds,publication:stats.publicationMilliseconds,
					history:stats.historyMilliseconds,cleanup:stats.cleanupMilliseconds,discovery:stats.discoveryMilliseconds,
					admission:stats.admissionMilliseconds,preparation:stats.preparationMilliseconds,migration:stats.migrationMilliseconds,
					open:rowTrace.open,ready:rowTrace.ready,read:rowTrace.read,close:rowTrace.close,
					opens:provider.opens-opensBefore,reads:provider.readCalls-readsBefore,bytes:provider.readBytes-bytesBefore,
					uploaded:stats.lastPreparedUploadBytes});
				if(stats.queuedCandidates>0 || stats.pendingPreparationBytes>0 || stats.lastPromotionBytes>0)activeMaintenance.push(stats.maintenanceMilliseconds);
				maxUpload=Std.int(Math.max(maxUpload,stats.lastPromotionBytes));totalPromotion+=stats.lastPreparedUploadBytes;
				peakManaged=Std.int(Math.max(peakManaged,stats.residentBytes));peakGpu=Math.max(peakGpu,gl.getVideoMemoryBytes()-baselineGpu);
				if(stats.lastPromotionBytes>options.maxPromotionBytesPerFrame || stats.lastCpuCopyBytes>options.maxCpuCopyBytesPerFrame || stats.residentBytes>options.maxResidentBytes)throw "Profile exceeded configured quota.";
				if(firstPromotion<0 && stats.promoted>0)firstPromotion=frame;if(settled<0 && stats.promoted==textures.length)settled=frame;
				programs=gl.shaderProgramCompilations;start=TimeTools.nowSeconds();after=draw();draws.push((TimeTools.nowSeconds()-start)*1000);
				drawShaderCompiles+=gl.shaderProgramCompilations-programs;if(frame%16==0)heapMax=Math.max(heapMax,heap());
			}
			if(reference!=null){var actual=gl.captureRenderTarget(target.renderTarget),stable=compare(baseline,actual);correctness={stablePixels:stable.maxChannelError==0,afterVsBefore:stable,vsPng:compare(reference,baseline)};actual.dispose();}
			var stats=manager.stats,memory=manager.inspectMemory(gl);
			last={mode:mode,encodedBytes:encodedBytes,originalUploadBytes:originalBytes,originalUploadCalls:originalUploadCalls,
				readySubmitCPU:readyCPU,loadAndQueueCPU:setupCPU,eagerPrepareCPU:prepareCPU,firstDrawCPU:firstDrawCPU,
				maintenance:samples(maintenance),activeMaintenance:samples(activeMaintenance),tailDrawCPU:samples(draws.slice(240)),
				beforeDraws:before,afterDraws:after,firstPromotionFrame:firstPromotion,allPromotedFrame:settled,promoted:stats.promoted,
				allocationSkips:stats.allocationLimitSkips,preparationFailures:stats.preparationFailures,shaderWarmupFailures:stats.shaderWarmupFailures,
				originalGpuBytes:originalGpu,peakTrackedGpuBytes:peakGpu,retainedSourceCPUBytes:retainedCpu,managedCpuBytes:memory.managedCpuBytes,
				peakManagedReservationBytes:peakManaged,managedGpuBytes:memory.managedGpuBytes,promotionUploadBytes:totalPromotion,maxPromotionStepBytes:maxUpload,
				originalUploadPeakScratchBytes:queue.peakStagingBytes,contextReloadScratchBytes:gl.getTextureMemoryStats().stagingCpuBytes,
				promotionCopyCalls:gl.getTextureCopyCount()-copiesBefore,promotionCopiedBytes:gl.getTextureCopiedBytes()-copiedBytesBefore,
				decoderScratchBytes:null,maxSampledHeapDelta:Math.max(0,heapMax-heapBase),
				boundedReadBytes:provider.readBytes,boundedReadCalls:provider.readCalls,largestReadBytes:provider.largestReadBytes,
				drawShaderCompiles:drawShaderCompiles,deadlineExceededPasses:stats.deadlineExceededPasses,maxAllocationCPU:stats.maxAllocationMilliseconds,
				correctness:correctness};
			if(trace)Reflect.setField(last,"boundaries",boundaries);
		} catch(error:Dynamic) {
			manager.close();root.dispose();stream.dispose();queue.dispose();assets.dispose();for(texture in textures)if(!texture.data.disposed && !StringTools.endsWith(mode,"stream"))texture.dispose();target.dispose();
			if(baseline!=null)baseline.dispose();throw error;
		}
		manager.close();root.dispose();stream.dispose();queue.advance();queue.dispose();assets.dispose();
		if(!StringTools.endsWith(mode,"stream"))for(texture in textures)texture.dispose();target.dispose();if(baseline!=null)baseline.dispose();
		if(provider.opens!=provider.closes)throw "Profile leaked an independent source reader.";
		return last;
		#else
		return null;
		#end
	}
	static function heap():Float {
		#if cpp
		return cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_CURRENT);
		#else
		return 0;
		#end
	}
	static function compare(a:BitmapData,b:BitmapData):Dynamic {
		var max=0,squared=0.0,channels=a.width*1.0*a.height*4;
		for(y in 0...a.height)for(x in 0...a.width){var left=a.getPixel32(x,y),right=b.getPixel32(x,y);for(shift in [0,8,16,24]){var d=((left>>>shift)&255)-((right>>>shift)&255);max=Std.int(Math.max(max,Math.abs(d)));squared+=d*d;}}
		return {maxChannelError:max,rgbaRMSE:Math.sqrt(squared/channels),renderedPixels:a.width*a.height};
	}
	static function samples(values:Array<Float>):Dynamic {
		if(values.length==0)return {count:0,total:0.0,p50:0.0,p95:0.0,p99:0.0,max:0.0};
		var sorted=values.copy(),total=0.0;for(value in values)total+=value;sorted.sort(Reflect.compare);
		return {count:sorted.length,total:total,p50:sorted[Std.int((sorted.length-1)*.5)],p95:sorted[Std.int((sorted.length-1)*.95)],p99:sorted[Std.int((sorted.length-1)*.99)],max:sorted[sorted.length-1]};
	}
	static function summarize(trials:Array<Dynamic>):Dynamic {
		var ready:Array<Float>=[],maintenance:Array<Float>=[],tail:Array<Float>=[],peaks:Array<Float>=[];
		for(trial in trials){ready.push(trial.readySubmitCPU);maintenance.push(trial.maintenance.total);tail.push(trial.tailDrawCPU.p50);peaks.push(trial.maintenance.max);}
		return {readySubmitCPU:samples(ready),maintenanceTotalCPU:samples(maintenance),tailDrawMedianCPU:samples(tail),maintenanceMaxCPU:samples(peaks)};
	}
}

/** Opt-in attribution only. Disabled during ordinary benchmark measurements. */
private class ProfileRowTimings {
	public var open=0.0;
	public var ready=0.0;
	public var read=0.0;
	public var close=0.0;
	public function new(){}
	public function reset():Void {open=ready=read=close=0;}
}
private class ProfileRowSource implements gx.textures.ITextureRowSource {
	var source:gx.textures.ITextureRowSource;
	var timings:ProfileRowTimings;
	public var spec(get,never):gx.rendering.TextureUploadSpec;
	function get_spec():gx.rendering.TextureUploadSpec return source.spec;
	public var valid(get,never):Bool;
	function get_valid():Bool return source.valid;
	public function new(source:gx.textures.ITextureRowSource,timings:ProfileRowTimings){this.source=source;this.timings=timings;}
	public function open():gx.textures.ITextureRowReader {
		var start=TimeTools.nowSeconds();
		var reader=source.open();timings.open+=(TimeTools.nowSeconds()-start)*1000;
		return new ProfileRowReader(reader,timings);
	}
}
private class ProfileRowReader implements gx.textures.ITextureRowReader {
	var reader:gx.textures.ITextureRowReader;
	var timings:ProfileRowTimings;
	public var ready(get,never):Bool;
	function get_ready():Bool {var start=TimeTools.nowSeconds(),value=reader.ready;timings.ready+=(TimeTools.nowSeconds()-start)*1000;return value;}
	public var error(get,never):Dynamic;
	function get_error():Dynamic return reader.error;
	public function new(reader:gx.textures.ITextureRowReader,timings:ProfileRowTimings){this.reader=reader;this.timings=timings;}
	public function readRows(row:Int,count:Int,destination:Bytes):Void {var start=TimeTools.nowSeconds();reader.readRows(row,count,destination);timings.read+=(TimeTools.nowSeconds()-start)*1000;}
	public function close():Void {var start=TimeTools.nowSeconds();reader.close();timings.close+=(TimeTools.nowSeconds()-start)*1000;}
}

/** Instrumented native source provider; never loads a full file to service a row read. */
private class ProfileFileBackend implements IAssetBackend implements IAssetByteSourceBackend {
	public var readBytes:Float=0;
	public var readCalls=0;
	public var largestReadBytes=0;
	public var opens=0;
	public var closes=0;
	public function new(){}
	public function openByteSource(path:String,complete:IAssetByteSource->Void,error:Dynamic->Void):Void {
		try {var input=new ProfileFileInput(path,this);opens++;complete(input);}catch(e:Dynamic)error(e);
	}
	public function loadBytes(path:String,complete:Bytes->Void,error:Dynamic->Void):Void error("Unexpected whole-file asset fallback.");
	public function loadBitmapData(path:String,complete:BitmapData->Void,error:Dynamic->Void):Void error("Unexpected bitmap fallback.");
	public function loadTexture(path:String,complete:Texture->Void,error:Dynamic->Void):Void error("Unexpected texture fallback.");
	public function loadText(path:String,complete:String->Void,error:Dynamic->Void):Void error("Unexpected text load.");
	public function loadSound(path:String,complete:ISound->Void,error:Dynamic->Void):Void error("Unexpected sound load.");
}
private class ProfileFileInput implements IAssetByteSource {
	var input:FileAssetSource;
	var owner:ProfileFileBackend;
	var closed=false;
	public var length(get,never):Int;
	function get_length():Int return input.length;
	public var streaming(get,never):Bool;
	function get_streaming():Bool return true;
	public function new(path:String,owner:ProfileFileBackend){input=new FileAssetSource(path);this.owner=owner;}
	public function readAt(offset:Int,destination:Bytes,destinationOffset:Int,count:Int):Void {input.readAt(offset,destination,destinationOffset,count);owner.readBytes+=count;owner.readCalls++;owner.largestReadBytes=Std.int(Math.max(owner.largestReadBytes,count));}
	public function close():Void {if(!closed){closed=true;input.close();owner.closes++;}}
}
