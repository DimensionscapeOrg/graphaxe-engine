package;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.TextureUploadQueue;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import support.Ktx2Fixture;

/** Native PNG/KTX2 files -> bounded GPU-only streams -> bounded arrays. No GPU-copy dependency. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gxe.assets._internal.ResidencyCoordinator)
class StreamedTextureResidencyGpuOracle {
	public static function runCopies(runtime:GraphaxeRuntime):Dynamic {
		var cases:Array<Dynamic>=[],errors:Array<String>=[],checks=0;
		for(kind in ["bc7-linear","bc7-srgb"]) {
			var result=runCase(runtime,kind,false,true);cases.push(result);checks+=result.assertions;
			for(error in (cast result.errors:Array<String>))errors.push(error);
		}
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		var cases:Array<Dynamic>=[],errors:Array<String>=[],checks=0;
		for(kind in ["png-rgba","png-rgb","rgba-straight","rgba-pma","bc7-linear","bc7-srgb"]) {
			// Where a PNG can't be read by rows, it's loaded whole and nothing here is so
			if(StringTools.startsWith(kind,"png") && !gx.textures.PngRowDecoder.supported)continue;
			var result=runCase(runtime,kind);cases.push(result);checks+=result.assertions;
			for(error in (cast result.errors:Array<String>))errors.push(error);
		}
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
	public static function runBackground(runtime:GraphaxeRuntime):Dynamic {
		var cases:Array<Dynamic>=[],errors:Array<String>=[],checks=0;
		for(kind in ["png-rgba","png-rgb"]) {
			var result=runCase(runtime,kind,true);cases.push(result);checks+=result.assertions;
			for(error in (cast result.errors:Array<String>))errors.push(error);
		}
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
	static function runCase(runtime:GraphaxeRuntime,kind:String,background:Bool=false,copies:Bool=false):Dynamic {
		var png=StringTools.startsWith(kind,"png"),raw=png || StringTools.startsWith(kind,"rgba"),srgb=kind=="bc7-srgb",pma=kind=="rgba-pma",layerBytes=raw ? 16384 : 4096;
		var gl:gx._internal.lime.rendering.GLRenderContext=cast runtime.context;
		var previousCopies=gl.compressedTextureCopiesEnabled;gl.compressedTextureCopiesEnabled=copies;
		var copiesBefore=gl.getTextureCopyCount(),bytesBefore=gl.getTextureCopiedBytes();
		var stagingBefore=gl.getTextureMemoryStats().stagingCpuBytes;
		gl.getMaxBatchTextureSlots();var count=gl.getMaxBatchTextureSlots()+4,height=Std.int(Math.ceil(count/8))*16;
		var checks=0,errors:Array<String>=[],before=0,after=0,largestStep=0,now=0.0;
		function check(value:Bool,label:String):Void {checks++;if(!value)throw label;}
		var options=new AssetResidencyOptions();options.minimumAgeSeconds=0;options.minimumUsedFrames=2;options.maintenanceMilliseconds=100;
		options.maxPromotionBytesPerFrame=512;options.adaptiveUploadBudget=false;options.migrationEnabled=false;
		var manager=new ResidencyCoordinator(options),painter=new Painter(),root=new Sprite();painter.textureUsageObserver=manager;
		// All PNG requests arrive together; the shared allowance can hold only one 64x64 decoder.
		var executor=background ? new gx.textures.TextureWorkExecutor(1,4) : null;
		var queue=new TextureUploadQueue(function()return gl,gl.isFrameActive,null,256,512,1048576,256,65536,147983+(background ? 16384 : 0),null,1,executor,16384);
		var streamOptions=new TextureStreamOptions(0,0,MANUAL,false);streamOptions.uploadQueue=queue;streamOptions.pngRowUploads=png;
		var peakReloadDecoderBytes:Float=0;
		var peakInitialDecoderBytes=0,maxDecoderStarts=0;
		var blocker:gx.textures.TextureDecoderBudget.TextureDecoderReservation=null;
		var stream=new TextureStream(runtime.assets,streamOptions,runtime),sources:Array<Texture>=[],paths:Array<String>=[];
		var target=runtime.createRenderTexture(128,height,true,false,1),reference:gx.display.BitmapData=null,expected:haxe.io.Bytes=null;
		function draw():Int return painter.renderToTarget(root,gl,target.renderTarget,128,height,new Matrix(),1,0x193547,1,true).drawCalls;
		function compare():Void {
			var actual=gl.captureRenderTarget(target.renderTarget),all=new gx.math.Rectangle(0,0,128,height);
			// After every step, so all at once
			if(expected==null)expected=reference.getPixels(all);
			check(actual.getPixels(all).compare(expected)==0,"streamed/reloaded pixel parity");
			actual.dispose();
		}
		function step():Void {
			now+=.02;manager.advance(now,gl.supportsTextureArrays(),gl.getMaxTextureSize(),gl,gl,gl);
			#if sys
			if(background && executor.pending>0)Sys.sleep(.001); // Correctness oracle only; the frame profile never sleeps.
			#end
			largestStep=Std.int(Math.max(largestStep,manager.stats.lastPreparedUploadBytes));
			check(manager.stats.lastPreparedUploadBytes<=512 && manager.stats.lastCpuCopyBytes==0,"reload shares existing transfer quota without CPU atlas copies");
			if(png) {
				var decoderBytes=gl.getTextureMemoryStats().decoderReservedBytes;
				peakReloadDecoderBytes=Math.max(peakReloadDecoderBytes,decoderBytes);
				check(decoderBytes<=queue.maxDecoderBytes,"array decoder reservations obey the producer's aggregate allowance");
				if(blocker==null && stream.residentCount==count)check(decoderBytes==queue.decoderAllocatedBytes,
					"completed originals and context report the same active reload reservation, not two pools");
			}
		}
		function load():Void {
			// A single decoder with a 256-byte staging strip advances one row per visit;
			// reserve enough synthetic boundaries for all 36 sixty-four-row originals.
			for(i in 0...(background ? 12000 : 4096)) {
				check(queue.advance()<=512,"original stream quota");
				#if sys
				if(background && executor.pending>0)Sys.sleep(.001);
				#end
				if(png) {
					peakInitialDecoderBytes=Std.int(Math.max(peakInitialDecoderBytes,queue.decoderAllocatedBytes));
					maxDecoderStarts=Std.int(Math.max(maxDecoderStarts,queue.lastDecoderStarts));
					check(queue.lastDecoderStarts<=1 && queue.decoderAllocatedBytes<=queue.maxDecoderBytes,"burst startup and decoder-memory limits");
				}
				if(stream.residentCount==count)break;
			}
			check(stream.residentCount==count,"all original streams complete: resident="+stream.residentCount+", waiting="+queue.waitingDecoderCount);
			if(png)for(i in 0...count)check(stream.getEntry("item"+i).loadPath=="png-rows" && stream.getEntry("item"+i).fallbackReason==null,"busy memory never chooses a whole-image fallback");
		}
		try {
			#if sys
			for(phase in 0...3) {
				var path=haxe.io.Path.join([Sys.getCwd(),".tmp-residency-"+kind+"-"+phase+"-"+Date.now().getTime()+(png ? ".png" : ".ktx2")]);
				paths.push(path);sys.io.File.saveBytes(path,png ? support.PngFixture.encode(64,64,kind=="png-rgb" ? 3 : 4,17,null,phase)
					: raw ? Ktx2Fixture.rgbaColors(64,64,pma,phase) : Ktx2Fixture.bc7Colors(64,64,1,srgb,phase));
			}
			for(i in 0...count) {sources.push(png ? stream.addPath("item"+i,paths[i%3]) : stream.addKtx2Level("item"+i,paths[i%3],0));stream.request("item"+i);}
			if(png) {
				check(queue.waitingDecoderCount==count && queue.decoderAllocatedBytes==0,"registration probes only headers, not decoder state");
				blocker=queue.decoderBudget.tryReserve(queue.maxDecoderBytes);var gpuBefore=gl.getVideoMemoryBytes();
				for(i in 0...3){check(queue.advance()==0 && queue.lastDecoderStarts==0,"busy initial memory waits without startup");}
				check(gl.getVideoMemoryBytes()==gpuBefore && stream.residentCount==0,"waiting decoder allocates no GPU storage");
				blocker.release();blocker=null;
			}
			load();
			for(i in 0...count) {
				var source=sources[i];check(source.data.uploadOnly && source.data.compressed==null && source.data.pixels==null,"original has no CPU pixel/block payload");
				check(gl.supportsTextureArraySource(source.data) && source.data.rowSource.valid,"actual stream exposes compatible reload recipe");
				var image=new Image(source);image.width=image.height=16;image.x=(i%8)*16;image.y=Std.int(i/8)*16;root.addChild(image);
			}
			step();before=draw();reference=gl.captureRenderTarget(target.renderTarget);
			if(png) {
				blocker=queue.decoderBudget.tryReserve(queue.decoderBudget.availableBytes);check(blocker!=null,"hold shared decoder allowance");
				for(i in 0...10){step();draw();compare();}
				check(manager.stats.promoted==0 && manager.stats.pendingPreparationBytes>0,"busy decoder budget yields without publishing");
				check(manager.stats.preparationFailures==0 && gl.getTextureMemoryStats().decoderReservedBytes==0,"waiting opens no decoder and is not a failure/retry");
				blocker.release();blocker=null;
			}
			for(i in 0...(background ? 12000 : 2000)){step();after=draw();compare();if(manager.stats.promoted==count)break;}
			check(before==2 && after==1 && manager.stats.promoted==count,"GPU-only streams batch from two submissions to one");
			check(manager.stats.residentBytes==count*layerBytes && queue.residentBytes==count*layerBytes,"original and managed GPU allocations remain separately accounted");
			if(copies) {
				check(gl.supportsCompressedTextureCopy(),"native copy capability available");
				check(gl.getTextureCopyCount()>copiesBefore && gl.getTextureCopiedBytes()-bytesBefore==count*layerBytes,"resident compressed sources copy exactly once within the shared quota");
				check(gl.getTextureMemoryStats().stagingCpuBytes==stagingBefore,"GPU copies allocate no CPU reload strip");
			} else check(gl.getTextureMemoryStats().stagingCpuBytes==65536,"one renderer-owned bounded reload strip");
			if(png)check(peakReloadDecoderBytes>0 && peakReloadDecoderBytes<=queue.maxDecoderBytes,"one active row decoder and optional mailbox, independent of array layer count");
			var memory=manager.inspectMemory(gl);check(memory.sourceCpuBytes==0 && memory.managedCpuBytes==0,"no hidden complete source or replica pixel/block buffers");
			var oldData=sources[0].data,oldRecipe=oldData.rowSource;
			gl.invalidate();queue.advance();check(!oldRecipe.valid,"context recovery revokes the old producer lease");step();
			check(manager.stats.promoted==0,"lost arrays retire before replacement source sampling");load();
			check(sources[0].data!=oldData && sources[0].data.rowSource.valid,"stable stream handle receives a new recoverable source generation");
			for(i in 0...(background ? 12000 : 2000)){step();draw();compare();if(manager.stats.promoted==count)break;}
			check(manager.stats.promoted==count && manager.stats.contextResets==1,"normal discovery republishes recovered GPU-only sources");
			for(i in 2...count)sources[i].data.automaticBatching=false;step();
			options.migrationEnabled=true;options.minimumCompactionBytes=1;options.minimumMigrationAgeSeconds=0;options.migrationIntervalSeconds=.01;
			for(i in 0...(background ? 400 : 160)){step();draw();compare();if(manager.stats.migrations>0)break;}
			check(manager.stats.migrations>0 && manager.stats.residentBytes==2*layerBytes,"GPU-only sparse array compacts through the same bounded reload path");
			check(manager.stats.peakReservedBytes>=count*layerBytes+2*layerBytes,"old/new generation overlap is reserved");
			manager.close();draw();compare();
			options.migrationEnabled=false;options.requireBatchBenefitEvidence=false;options.minimumUsedFrames=1;
			manager=new ResidencyCoordinator(options);painter.textureUsageObserver=manager;
			for(source in sources)source.data.automaticBatching=true;
			for(i in 0...5){step();draw();}
			check(manager.stats.promoted==0 && manager.stats.pendingPreparationBytes>0,"cancellation fixture has an incomplete array");
			var cancelled=sources[0].data;stream.remove("item0");options.maxResidentBytes=1;step();
			check(!cancelled.rowSource.valid && manager.stats.pendingPreparationBytes==0,"producer release cancels the unpublished generation");
			manager.close();queue.advance();check(cancelled.disposed,"only the original stream owner retires released storage");
			#if sys
			if(background){var deadline=Sys.time()+3;while(queue.decoderAllocatedBytes>0 && Sys.time()<deadline)Sys.sleep(.001);}
			#end
			check(queue.decoderAllocatedBytes==0 && gl.getTextureMemoryStats().decoderReservedBytes==0,"cancellation releases all decoder reservations");
			check(lime.graphics.opengl.GL.getError()==lime.graphics.opengl.GL.NO_ERROR,"no GL errors through reload lifecycle");
			#else
			throw "Native streaming file oracle requires sys.";
			#end
		} catch(error:Dynamic)errors.push(kind+": "+Std.string(error));
		if(blocker!=null)blocker.release();
		manager.close();root.dispose();stream.dispose();queue.advance();queue.dispose();
		if(executor!=null)executor.shutdown();
		if(reference!=null)reference.dispose();target.dispose();
		#if sys
		for(path in paths)if(sys.FileSystem.exists(path))sys.FileSystem.deleteFile(path);
		#end
		runtime.invalidateRenderStateCache();
		gl.compressedTextureCopiesEnabled=previousCopies;
		return {success:errors.length==0,assertions:checks,errors:errors,kind:kind,background:background,beforeDraws:before,afterDraws:after,
			gpuCopies:gl.getTextureCopyCount()-copiesBefore,gpuCopiedBytes:gl.getTextureCopiedBytes()-bytesBefore,
			largestUploadStep:largestStep,peakReloadDecoderBytes:peakReloadDecoderBytes,
			peakInitialDecoderBytes:peakInitialDecoderBytes,maxDecoderStarts:maxDecoderStarts,decoderLimit:queue.maxDecoderBytes};
	}
}
