package;

import gx.assets.AssetManager;
import gx.display.Image;
import gx.display.Sprite;
import gx.events.Event;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.TextureUploadQueue;
import gx.utils.TimeTools;
import gxe.assets.AssetResidency;
#if (sys && !macro)
import TextureWorkloadProfile.ProfileFileBackend;
import TextureWorkloadProfile.ProfileRowSource;
import TextureWorkloadProfile.ProfileRowTimings;
#end

/** Isolated native fixture. Actual engine observer/preparation/render hooks, wall-clock age and
 * ENTER_FRAME intervals. Alternating same-source trials; readbacks/setup/cleanup are not measured.
 * Owns the supplied engine facade temporarily: do not attach to an application with other workloads.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.textures.TextureData)
class CompressedTextureFrameProfile extends Sprite {
	#if (sys && !macro)
	var owner:GraphaxeRuntime;
	var residency:AssetResidency;
	var gl:gx._internal.lime.rendering.GLRenderContext;
	var previousCopies:Bool;
	var previousProfiling:Bool;
	var previousPressure:Null<Int>;
	var items:Array<Dynamic>;
	var dataset:String;
	var provider:ProfileFileBackend;
	var sources:AssetManager;
	var queue:TextureUploadQueue;
	var stream:TextureStream;
	var textures:Array<Texture> = [];
	var scene = new Sprite();
	var reference:gx.display.BitmapData;
	var target:gx.textures.RenderTexture;
	var painter = new Painter();
	var rowTimes = new ProfileRowTimings();
	var order = [true,false,false,true,true,false,false,true,true,false];
	var trial = 0;
	var phase = "begin";
	var lifecycle = "";
	var started = 0.;
	var measuringAt = 0.;
	var previous = 0.;
	var settledAt = 0.;
	var registration = 0.;
	var initialLoad = 0.;
	var transferBefore = 0.;
	var copiesBefore = 0;
	var opensBefore = 0;
	var readBefore = 0.;
	var lastOpens = 0;
	var lastReads = 0.;
	var beforeDraws = 0;
	var intervals:Array<Float> = [];
	var records:Array<Dynamic> = [];
	var trials:Array<Dynamic> = [];
	var errors:Array<String> = [];
	var result:Dynamic;
	var liveFrames = 0;
	var oldData:gx.textures.TextureData;
	var oldRecipe:gx.textures.ITextureRowSource;
	var initialX:Float;
	public function new(owner:GraphaxeRuntime,residency:AssetResidency,dataset:String="reticles256_stress") {
		super();this.owner=owner;this.residency=residency;this.dataset=dataset;gl=cast owner.context;
		if(!residency.enabled)throw "Live copy fixture requires an attached enabled facade.";
		gl.prepareTextureUploads();if(!gl.supportsCompressedTextureCopy())throw "Live copy fixture requires native image-copy support.";
		previousCopies=gl.compressedTextureCopiesEnabled;previousProfiling=residency.options.profileTimings;previousPressure=residency.memoryPressureBytes;
		var path=Sys.getEnv("GX_TEXTURE_BENCHMARK_MANIFEST");if(path==null)throw "Set GX_TEXTURE_BENCHMARK_MANIFEST.";
		var manifest:Dynamic=haxe.Json.parse(sys.io.File.getContent(path));
		for(entry in (cast manifest.datasets:Array<Dynamic>))if(entry.id==dataset)items=entry.items;
		if(items==null || items.length<2)throw "Unknown or undersized frame-profile dataset.";
		// Validate and warm native files before any measurement; not a cold-storage experiment.
		for(item in items)if(haxe.crypto.Sha256.make(sys.io.File.getBytes(item.source)).toHex()!=item.sha256)throw "Source asset changed: "+item.source;
		target=owner.createRenderTexture(512,Std.int(Math.ceil(items.length/8))*64,true,false,1);
		addChild(scene);addEventListener(Event.ADDED_TO_STAGE,function(_:Event){initialX=x;});addEventListener(Event.ENTER_FRAME,tick);
	}
	function require(value:Bool,message:String):Void {if(!value)throw message;}
	function placed():Int {var count=0;for(texture in textures)if(texture.data.placement!=null && texture.data.placement.valid)count++;return count;}
	function tick(_:Event):Void {
		liveFrames++;x=initialX+(liveFrames%2)*.125; // Ordinary animation keeps the host rendering; no frame-cap/idle-policy override.
		try {
			if(phase=="begin"){begin();return;}
			var now=TimeTools.nowSeconds();if(now-started>12)throw "Live texture trial timed out: "+phase+"/"+lifecycle;
			if(phase=="load" || phase=="reload") {
				queue.advance();require(queue.lastUploadedBytes<=262144,"Original upload quota exceeded.");
				if(stream.loadingCount>0)return;
				require(stream.residentCount==items.length,"Original stream failed.");
				for(texture in textures){require(texture.data.uploadOnly && texture.data.rowSource!=null,"Expected recoverable GPU-only stream.");texture.data.rowSource=new ProfileRowSource(texture.data.rowSource,rowTimes);}
				if(phase=="reload") {
					require(textures[0].data!=oldData && !oldRecipe.valid,"Context recovery failed to revoke/replace the source generation.");
					scene.visible=true;lifecycle="repromote";phase="lifecycle";return;
				}
				initialLoad=(now-started)*1000;
				for(i in 0...textures.length){var image=new Image(textures[i]);image.x=i%8*64;image.y=Std.int(i/8)*64;image.width=image.height=64;scene.addChild(image);}
				beforeDraws=captureReference();
				residency.enabled=true;residency.options.profileTimings=true;
				measuringAt=previous=TimeTools.nowSeconds();rowTimes.reset();lastOpens=opensBefore=provider.opens;lastReads=readBefore=provider.readBytes;
				copiesBefore=gl.getTextureCopyCount();transferBefore=gl.getTextureCopiedBytes();
				phase=trial>=8 ? "lifecycle" : "measure";lifecycle=trial>=8 ? "cancel" : "";return;
			}
			if(phase=="finish"){finishTrial();return;}
			if(phase=="lifecycle"){checkLifecycle();return;}
			var stats=residency.stats,interval=(now-previous)*1000;previous=now;intervals.push(interval);
			require(stats.lastPreparedUploadBytes<=residency.options.maxPromotionBytesPerFrame && stats.lastCpuCopyBytes<=residency.options.maxCpuCopyBytesPerFrame,"Promotion transfer quota exceeded.");
			require(stats.residentBytes<=residency.options.maxResidentBytes,"Managed reservation exceeded.");
			require(stats.preparationFailures==0 && stats.shaderWarmupFailures==0,"Preparation failed.");
			records.push({frame:records.length,elapsed:(now-measuringAt)*1000,interval:interval,maintenance:stats.maintenanceMilliseconds,
				allocation:stats.lastAllocationMilliseconds,adapter:stats.lastUploadMilliseconds,packing:stats.packingMilliseconds,
				allocationYields:stats.allocationYields,
				publication:stats.publicationMilliseconds,discovery:stats.discoveryMilliseconds,history:stats.historyMilliseconds,
				cleanup:stats.cleanupMilliseconds,admission:stats.admissionMilliseconds,preparation:stats.preparationMilliseconds,
				migration:stats.migrationMilliseconds,uploaded:stats.lastPreparedUploadBytes,promoted:placed(),
				transferBudget:stats.lastUploadBudgetBytes,cpuBudget:stats.lastCpuBudgetMilliseconds,estimatedMsPerKiB:stats.estimatedUploadMillisecondsPerKiB,
				open:rowTimes.open,ready:rowTimes.ready,read:rowTimes.read,close:rowTimes.close,
				opens:provider.opens-lastOpens,readBytes:provider.readBytes-lastReads});
			rowTimes.reset();lastOpens=provider.opens;lastReads=provider.readBytes;
			if(placed()==textures.length && settledAt==0)settledAt=now;
			if(now-measuringAt>=.8 && settledAt>0 && now-settledAt>=.2)phase="finish";
		} catch(error:Dynamic){errors.push(Std.string(error));finish();}
	}
	function begin():Void {
		residency.enabled=false;residency.memoryPressureBytes=null;
		gl.compressedTextureCopiesEnabled=order[trial];residency.options.profileTimings=true;
		provider=new ProfileFileBackend();sources=new AssetManager(provider);rowTimes.reset();
		queue=new TextureUploadQueue(function()return gl,gl.isFrameActive);
		var options=new TextureStreamOptions(0,0,MANUAL,false);options.uploadQueue=queue;options.defaultTextureOptions=new TextureOptions(1,false,false);
		stream=new TextureStream(sources,options,owner);textures=[];started=TimeTools.nowSeconds();
		for(i in 0...items.length){textures.push(stream.addKtx2Level("item"+i,items[i].bc7,0));stream.request("item"+i);}
		registration=(TimeTools.nowSeconds()-started)*1000;intervals=[];records=[];settledAt=0;phase="load";
	}
	// Detached mirror uses the same actual source/placement sampling, but never supplies engine evidence.
	function mirror():Int {
		var root=new Sprite();for(i in 0...textures.length){var image=new Image(textures[i]);image.x=i%8*64;image.y=Std.int(i/8)*64;image.width=image.height=64;root.addChild(image);}
		var calls=painter.renderToTarget(root,gl,target.renderTarget,512,Std.int(target.height),new Matrix(),1,0x193547,1,true).drawCalls;
		root.dispose();return calls;
	}
	function captureReference():Int {var calls=mirror();reference=gl.captureRenderTarget(target.renderTarget);return calls;}
	function parity():Int {
		var calls=mirror(),actual=gl.captureRenderTarget(target.renderTarget),same=true;
		for(y in 0...actual.height)for(x in 0...actual.width)if(actual.getPixel32(x,y)!=reference.getPixel32(x,y))same=false;
		actual.dispose();require(same,"Promotion/recovery changed pixels.");return calls;
	}
	function checkLifecycle():Void {
		var stats=residency.stats;
		require(stats.preparationFailures==0,"Lifecycle preparation failed.");
		if(lifecycle=="cancel" && stats.pendingPreparationBytes>0 && stats.lastPreparedUploadBytes>0 && placed()==0) {
			residency.memoryPressureBytes=0;lifecycle="drain";
		} else if(lifecycle=="drain" && stats.residentBytes==0 && stats.pendingPreparationBytes==0) {
			for(texture in textures)require(!texture.data.disposed && texture.data.rowSource.valid,"Cancellation touched producer ownership.");
			parity();residency.memoryPressureBytes=null;lifecycle="resume";
		} else if(lifecycle=="resume" && placed()==textures.length) {
			parity();oldData=textures[0].data;oldRecipe=oldData.rowSource;scene.visible=false;gl.invalidate();queue.advance();phase="reload";
		} else if(lifecycle=="repromote" && placed()==textures.length) {
			require(stats.contextResets==1,"Engine did not retire lost managed generation.");
			var after=parity();require(after<beforeDraws,"Recovered sources did not batch.");
			trials.push({copies:order[trial],lifecycle:true,cancelled:true,resumed:true,recovered:true,pixelParity:true,beforeDraws:beforeDraws,afterDraws:after});
			retire();trial++;if(trial==order.length)finish();else phase="begin";
		}
	}
	function finishTrial():Void {
		var after=parity(),copied=gl.getTextureCopiedBytes()-transferBefore,bytes=0.;
		for(texture in textures)bytes+=texture.data.uploadSpec.byteLength;
		require(placed()==textures.length && beforeDraws>after && after==1,"Expected witnessed draw-call reduction.");
		require(order[trial] ? copied==bytes && provider.opens==opensBefore : copied==0 && provider.opens-opensBefore==items.length,"Wrong copy/reload path.");
		trials.push({copies:order[trial],warmup:trial<2,lifecycle:false,frames:records.length,registrationMilliseconds:registration,initialLoadMilliseconds:initialLoad,
			settledMilliseconds:(settledAt-measuringAt)*1000,frameIntervals:distribution(intervals),maintenance:distribution([for(row in records)(row.maintenance:Float)]),
			promotionOpens:provider.opens-opensBefore,promotionReadBytes:provider.readBytes-readBefore,copiedBytes:copied,copyCalls:gl.getTextureCopyCount()-copiesBefore,
			beforeDraws:beforeDraws,afterDraws:after,pixelParity:true,boundaries:records,allocationYields:residency.stats.allocationYields});
		retire();trial++;phase="begin";
	}
	function retire():Void {
		residency.enabled=false;residency.memoryPressureBytes=null;scene.removeChildren(0,-1,true);scene.visible=true;
		if(stream!=null){stream.dispose();stream=null;}if(queue!=null){queue.advance();queue.dispose();queue=null;}
		if(sources!=null){sources.dispose();sources=null;}
		if(provider!=null)require(provider.opens==provider.closes,"Source reader leaked.");
		if(reference!=null){reference.dispose();reference=null;}textures=[];
	}
	function finish():Void {
		removeEventListener(Event.ENTER_FRAME,tick);
		result={complete:true,success:errors.length==0 && trial==order.length,errors:errors,dataset:dataset,items:items.length,
			liveFrames:liveFrames,renderer:gl.contextRendererSummary,version:gl.contextVersionSummary,
			targetFrameRate:owner.targetFrameRate,budgets:haxe.Json.parse(haxe.Json.stringify(residency.options)),
			clock:"Actual ENTER_FRAME intervals and normal engine observer/maintenance/render hooks; unchanged frame cap",
			attribution:"Each ENTER_FRAME interval is paired with the preceding main-render maintenance sample; other frame work is not timed here",
			cache:"Warm native files; reference validation/setup/cleanup excluded",gpuTiming:false,readbacksDuringMeasuredFrames:false,
			warmupTrials:2,measuredTrials:6,lifecycleTrials:2,trials:trials};
		retire();restore();
		var reportPath=Sys.getEnv("GX_TEXTURE_FRAME_REPORT");
		if(reportPath!=null)sys.io.File.saveContent(reportPath,haxe.Json.stringify(result));
	}
	function restore():Void {
		residency.options.profileTimings=previousProfiling;residency.memoryPressureBytes=previousPressure;residency.enabled=true;
		gl.compressedTextureCopiesEnabled=previousCopies;
	}
	static function distribution(values:Array<Float>):Dynamic {
		var sorted=values.copy();sorted.sort(Reflect.compare);var total=0.;for(value in sorted)total+=value;
		function p(f:Float):Float return sorted.length==0 ? 0 : sorted[Std.int(Math.ceil(sorted.length*f))-1];
		return {count:sorted.length,total:total,median:p(.5),p95:p(.95),p99:p(.99),max:p(1)};
	}
	public function snapshot():Dynamic return result!=null ? result : {complete:false,trial:trial,phase:phase,lifecycle:lifecycle,frames:liveFrames};
	override public function dispose():Void {
		removeEventListener(Event.ENTER_FRAME,tick);retire();restore();super.dispose();target.dispose();
	}
	#else
	public function new(owner:GraphaxeRuntime,residency:AssetResidency,dataset:String="reticles256_stress") {super();throw "Native copy frame fixture unavailable.";}
	public function snapshot():Dynamic return null;
	#end
}
