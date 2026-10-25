package;

import gx.display.Animation;
import gx.display.BitmapData;
import gx.display.Image;
import gx.display.Sprite;
import gx.events.Event;
import gx.math.Matrix;
import gx.math.Vector3D;
import gx.rendering.Material;
import gx.runtime.GraphaxeRuntime;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.Texture;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.TextureUploadQueue;
import gx.textures.TextureTreeOptions;
import gx.ui.Theme;
import gx.ui.ThemeSkinSource;
import gx.utils.TimeTools;
import gxe.assets.AssetResidency;
import gxe.display3d.Mesh3D;
import gxe.display3d.Model3D;
import gxe.display3d.View3D;
import gxe.rendering.Basic3DRenderer;
import gxe.rendering.StatsProvider3D;
import gxe.utils.Model3DUtil;

/** Isolated native main-frame workload. Defaults are unchanged except optional phase timing.
 * Setup, checkpoint readbacks/scans and reporting are excluded from measured intervals.
 * Uses real producers and the existing engine scheduler, not injected draw/age evidence.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gxe.assets.AssetResidency)
@:access(gxe.assets._internal.ResidencyCoordinator)
@:access(gxe.rendering.StatsProvider3D)
class MixedAssetFrameProfile extends Sprite {
	#if (sys && !macro)
	var owner:GraphaxeRuntime;
	var assets:AssetResidency;
	var enabled:Bool;
	var previousEnabled:Bool;
	var previousProfiling:Bool;
	var previousPressure:Null<Int>;
	var renderer=new Basic3DRenderer();
	var view:View3D;
	var template:Model3D;
	var ships:Array<Model3D>=[];
	var modelTexture:Texture;
	var modelHash:String;
	var stats3D:StatsProvider3D;
	var themes:Array<MixedFrameTheme>=[];
	var skins:Array<Image>=[];
	var labels:Array<TextField>=[];
	var bullets:Array<Animation>=[];
	var bulletTextures:Array<Texture>=[];
	var projectiles:Array<Image>=[];
	var projectileTextures:Array<Texture>=[];
	var gallery=new Sprite();
	var chat:TextField;
	var icons:Array<Image>=[];
	var items:Array<Dynamic>;
	var provider:TextureWorkloadProfile.ProfileFileBackend;
	var sourceAssets:gx.assets.AssetManager;
	var queue:TextureUploadQueue;
	var stream:TextureStream;
	var textures:Array<Texture>=[];
	var target:gx.textures.RenderTexture;
	var start=0.;
	var excluded=0.;
	var previous=0.;
	var nextMutation=0.;
	var nextChat=0.;
	var phase="";
	var phaseStarted=0.;
	var frames=0;
	var checks=0;
	var mutations=0;
	var records:Map<String,MixedPhaseSamples>=[];
	var slow:Array<Dynamic>=[];
	var memory:Array<Dynamic>=[];
	var checkpoints:Array<Dynamic>=[];
	var operations:Array<Dynamic>=[];
	var errors:Array<String>=[];
	var result:Dynamic;
	var promoted=false;
	var recovered=false;
	var reloaded=false;
	var pressureCleared=false;
	var drained=false;
	var peakBytes=0;
	var maxPending=0;
	var modelFrames=0;
	var migrations=0;
	var allocationsYielded=0;
	var cleaned=false;
	var work:MixedFrameWork;
	var workOwner:gxe.assets._internal.ResidencyCoordinator;
	#if telemetry
	var tracing=false;
	var zoneNames:Map<Int,String>=[];
	var allocationPhases:Array<Dynamic>=[];
	#end
	public function new(owner:GraphaxeRuntime,assets:AssetResidency,enabled:Bool=true) {
		super();this.owner=owner;this.assets=assets;this.enabled=enabled;
		previousEnabled=assets.enabled;previousProfiling=assets.options.profileTimings;previousPressure=assets.memoryPressureBytes;
		try initialize()catch(error:Dynamic){cleanup();if(stats3D!=null)stats3D.setActive(false);if(target!=null)target.dispose();restore();throw error;}
	}
	function initialize():Void {
		assets.enabled=enabled;assets.options.profileTimings=true;assets.memoryPressureBytes=null;
		workOwner=assets.coordinator;work=new MixedFrameWork(workOwner!=null ? workOwner.previousWork : owner.workObserver);
		if(workOwner!=null)workOwner.previousWork=work;else owner.workObserver=work;
		var manifestPath=Sys.getEnv("GX_TEXTURE_BENCHMARK_MANIFEST"),modelPath=Sys.getEnv("GX_MIXED_MODEL"),texturePath=Sys.getEnv("GX_MIXED_MODEL_TEXTURE");
		var projectilePaths=Sys.getEnv("GX_MIXED_PROJECTILE_FILES");
		if(manifestPath==null || modelPath==null || texturePath==null || projectilePaths==null)throw "Set mixed workload manifest/model/texture/projectile paths.";
		var files:Array<String>=haxe.Json.parse(projectilePaths);require(files.length>0 && files.length<=64,"Expected bounded projectile file list.");
		for(path in files)projectileTextures.push(Texture.fromFile(path));
		var manifest:Dynamic=haxe.Json.parse(sys.io.File.getContent(manifestPath));
		for(dataset in (cast manifest.datasets:Array<Dynamic>)) {
			if(dataset.id=="equipment102")items=dataset.items;
			if(dataset.id=="combat32")for(i in 0...8)bulletTextures.push(Texture.fromFile(dataset.items[i].source));
		}
		require(items!=null && items.length==36 && bulletTextures.length==8,"Expected equipment and combat datasets.");
		for(item in items)require(haxe.crypto.Sha256.make(sys.io.File.getBytes(item.source)).toHex()==item.sha256,"Changed source asset.");
		modelTexture=Texture.fromFile(texturePath);var modelBytes=sys.io.File.getBytes(modelPath);modelHash=haxe.crypto.Sha256.make(modelBytes).toHex();
		template=Model3D.fromGlbBytes(modelBytes,modelTexture,0xFFFFFF,modelPath,function(_)return modelTexture);
		require(template.getMeshes().length>0,"Real ship must contain geometry.");Model3DUtil.centerGeometry(template);
		var min=new Vector3D(),max=new Vector3D();Model3DUtil.getGeometryBounds(template,min,max);
		var scale=45/Math.max(max.x-min.x,Math.max(max.y-min.y,max.z-min.z));
		view=new View3D(560,480,renderer);view.x=720;view.continuous=true;addChild(view);
		for(i in 0...6) {
			var ship=new Model3D();ship.x=i%3*60-60;ship.y=Std.int(i/3)*65-35;ship.z=230;
			ship.scaleX=ship.scaleY=ship.scaleZ=scale;ship.rotationX=-Math.PI*.5;
			for(source in template.getMeshes()){var material=new Material();material.texture=modelTexture;var mesh=new Mesh3D(source.vertexData,source.indexData,material);ship.addMesh(mesh);}
			view.add3DChild(ship);ships.push(ship);
		}
		stats3D=new StatsProvider3D(owner);stats3D.setActive(true);
		for(i in 0...48) {
			var theme=new MixedFrameTheme((0x193858+i*17191)&0xFFFFFF);themes.push(theme);
			var image=new Image(theme.getSkinTexture("card",owner));image.x=i%8*80;image.y=Std.int(i/8)*43;image.width=78;image.height=40;skins.push(image);addChild(image);
			var label=new TextField(76,38,"Pilot "+i,new TextFormat("Arial",13,0xD9F0FF,"left","top"));label.x=image.x+1;label.y=image.y+1;labels.push(label);addChild(label);
		}
		gallery.y=280;addChild(gallery);chat=new TextField(640,64,"Team: Ready / ΩЖλ",new TextFormat("Arial",16,0xB8E9D3,"left","top"));chat.y=575;addChild(chat);
		for(i in 0...24){var bullet=new Animation(bulletTextures,16);bullet.width=bullet.height=24;bullets.push(bullet);addChild(bullet);}
		for(i in 0...72){var image=new Image(projectileTextures[i%projectileTextures.length]);image.width=image.height=24;projectiles.push(image);addChild(image);}
		target=owner.createRenderTexture(1300,650,true,false,1);startStream();
		#if telemetry
		tracing=Sys.getEnv("GX_MIXED_PHASE_TRACE")=="1";
		if(tracing){require(!owner.telemetry.hasSinks() && !gx.telemetry._internal.ZoneRecorder.active,"Trace requires an isolated recorder.");gx.telemetry._internal.ZoneRecorder.setActive(true);}
		#end
		addEventListener(Event.ADDED_TO_STAGE,function(_:Event){start=previous=TimeTools.nowSeconds();});addEventListener(Event.ENTER_FRAME,tick);
	}
	function require(ok:Bool,message:String):Void {checks++;if(!ok)throw message;}
	function placed():Int {var count=0;for(texture in textures)if(!texture.data.disposed && texture.data.placement!=null && texture.data.placement.valid)count++;return count;}
	function startStream():Void {
		provider=new TextureWorkloadProfile.ProfileFileBackend();sourceAssets=new gx.assets.AssetManager(provider);
		queue=new TextureUploadQueue(function()return cast owner.context,function()return owner.isRenderScopeActive());
		var options=new TextureStreamOptions(0,0,MANUAL,false);options.uploadQueue=queue;stream=new TextureStream(sourceAssets,options,owner);
		for(i in 0...items.length)textures.push(stream.addKtx2Level("item"+i,items[i].bc7,0));
		for(i in 0...items.length){stream.request("item"+i);var image=new Image(textures[i]);image.x=i%9*68;image.y=Std.int(i/9)*68;image.width=image.height=64;icons.push(image);gallery.addChild(image);}
	}
	function stopStream():Void {
		gallery.removeChildren(0,-1,true);icons=[];textures=[];
		if(stream!=null){stream.dispose();stream=null;}if(queue!=null){queue.advance();queue.dispose();queue=null;}
		if(sourceAssets!=null){sourceAssets.dispose();sourceAssets=null;}
		if(provider!=null)require(provider.opens==provider.closes,"Independent file reader leaked.");
	}
	function phaseAt(t:Float):String {
		var elapsed=t-phaseStarted;
		return switch(phase) {
			case "": "warmup";
			case "warmup": elapsed>=2 ? "steady" : phase;
			case "steady": elapsed>=2 && (!enabled || promoted || elapsed>=8) ? "churn" : phase;
			case "churn": elapsed>=3 ? "sparse" : phase;
			case "sparse": elapsed>=3 && (!enabled || migrations>0 || elapsed>=6) ? "pressure" : phase;
			case "pressure": elapsed>=1.5 ? "recovery" : phase;
			case "recovery": elapsed>=3 && (!enabled || recovered || elapsed>=10) ? "reload" : phase;
			case "reload": elapsed>=3.5 && (!enabled || reloaded || elapsed>=10) ? "drain" : phase;
			default: phase;
		}
	}
	function transition(next:String,t:Float):Void {
		if(phase!="")checkpoint(phase,t);
		var began=TimeTools.nowSeconds();
		phase=next;phaseStarted=t;
		if(phase=="sparse"){for(i in 0...24){icons[i].removeFromParent(true);stream.remove("item"+i);}textures.splice(0,24);}
		if(phase=="pressure")assets.memoryPressureBytes=0;
		if(phase=="recovery"){
			// A normal panel-load drop supplies an actual headroom opportunity after the
			// deliberately busy phase. Keep the producer resources alive until teardown.
			for(i in 24...48){skins[i].visible=false;labels[i].visible=false;}
			stopStream();startStream();assets.memoryPressureBytes=null;
		}
		if(phase=="reload"){stopStream();startStream();}
		if(phase=="drain"){cleanup();assets.memoryPressureBytes=0;}
		operations.push({phase:next,elapsed:t,cpuMilliseconds:(TimeTools.nowSeconds()-began)*1000,visibleCards:next=="recovery" || next=="reload" ? 24 : next=="drain" ? 0 : 48});
	}
	function tick(_:Event):Void {
		var now=TimeTools.nowSeconds(),t=now-start-excluded,interval=(now-previous)*1000;previous=now;frames++;
		try {
			#if telemetry
			if(tracing) {
				var payload=gx.telemetry._internal.ZoneRecorder.takeFramePayload(),parts:Dynamic={};
				for(pair in (cast payload.names:Array<Array<Dynamic>>))zoneNames.set(pair[0],pair[1]);
				for(zone in (cast payload.zones:Array<Array<Int>>)){var name=zoneNames.get(zone[0]);if(name!=null && StringTools.startsWith(name,"texture.array.")){var key=name.substr(14),old:Null<Float>=Reflect.field(parts,key);Reflect.setField(parts,key,(old!=null ? old : 0)+zone[3]/1000.);}}
				if(Reflect.hasField(parts,"allocate")){Reflect.setField(parts,"phase",phase);Reflect.setField(parts,"elapsed",t);allocationPhases.push(parts);if(allocationPhases.length>64){allocationPhases.sort(function(a,b)return Reflect.compare(b.allocate,a.allocate));allocationPhases.pop();}}
			}
			#end
			var stats=assets.stats,samples=records.get(phase);
			if(samples!=null) {
				samples.residency.record(stats);
				samples.intervals.push(interval);samples.maintenance.push(stats.maintenanceMilliseconds);
				samples.updateCpu.push(work.update);samples.renderCpu.push(work.render);samples.renderWall.push(work.wall);
				samples.draws.push(owner.getDrawCallCount());var s=stats3D.stats;
				if(s!=null){var current=s.frame==owner.renderFrameIndex;samples.modelCpu.push(current ? s.cpuUs/1000 : 0);samples.modelDraws.push(current ? s.draws : 0);if(current && s.draws>0)modelFrames++;}
				if(interval>2 || stats.maintenanceMilliseconds>.35) {
					slow.push({phase:phase,elapsed:t,interval:interval,maintenance:stats.maintenanceMilliseconds,allocation:stats.lastAllocationMilliseconds,upload:stats.lastUploadMilliseconds,
						packing:stats.packingMilliseconds,publication:stats.publicationMilliseconds,discovery:stats.discoveryMilliseconds,admission:stats.admissionMilliseconds,cleanup:stats.cleanupMilliseconds,
						migration:stats.migrationMilliseconds,preparation:stats.preparationMilliseconds,shader:stats.shaderWarmupMilliseconds,model:s!=null ? s.cpuUs/1000 : 0,
						updateCpu:work.update,renderCpu:work.render,renderWall:work.wall});
					if(slow.length>128){slow.sort(function(a,b)return Reflect.compare(b.interval,a.interval));slow.pop();}
				}
			}
			require(stats.lastPreparedUploadBytes<=assets.options.maxPromotionBytesPerFrame && stats.lastCpuCopyBytes<=assets.options.maxCpuCopyBytesPerFrame,"Transfer/copy quota exceeded.");
			require(stats.residentBytes<=assets.options.maxResidentBytes,"Managed reservation exceeded.");
			require(stats.preparationFailures==0 && stats.migrationFailures==0 && stats.shaderWarmupFailures==0,"Preparation/migration/shader failure.");
			peakBytes=Std.int(Math.max(peakBytes,stats.residentBytes));maxPending=Std.int(Math.max(maxPending,stats.pendingMigrationBytes));
			migrations=stats.migrations;allocationsYielded=stats.allocationYields;
			if(phase=="steady" && placed()>0)promoted=true;
			if(phase=="pressure" && stats.residentBytes==0)pressureCleared=true;
			if(phase=="recovery" && placed()>0)recovered=true;
			if(phase=="reload" && placed()==36)reloaded=true;
			if(phase=="drain" && stats.residentBytes==0 && stats.pendingPreparationBytes==0 && stats.pendingTreePreparationBytes==0 && stats.pendingMigrationBytes==0)drained=true;
			var next=phaseAt(t);if(next!=phase){transition(next,t);records.set(phase,new MixedPhaseSamples(assets.stats));return;}
			if(queue!=null){queue.advance();require(queue.lastUploadedBytes<=262144,"Original queue quota exceeded.");}
			if(!cleaned) {
				if(phase=="churn" && mutations>0)for(i in 40...48)require(skins[i].texture.data.placement==null,"Short-lived skin inherited promotion age.");
				for(i in 0...bullets.length){var bullet=bullets[i];bullet.advanceTime(Math.max(0,interval/1000));bullet.x=(i*71+t*(100+i%7*20))%1250;bullet.y=540+i%3*9;}
				for(i in 0...projectiles.length){var image=projectiles[i];image.x=(i*79+t*(160+i%7*20))%1250;image.y=540+i%3*9;image.rotation=Math.sin(t+i)*.3;}
				for(i in 0...ships.length)ships[i].rotationZ=t*.3+i;
				view.invalidateScene();
				if(t>=nextChat){nextChat=t+.2;chat.text="Team "+Std.int(t*10)+": "+["Ready / ΩЖλ","Ελληνικά / Русский","שלום / مرحبا","AVATAR fi ffi e\u0301"][Std.int(t*5)%4];}
				if(phase=="churn" && t>=nextMutation) {
					nextMutation=t+.1;mutations++;
					for(i in 40...48){themes[i].tint=(0x413859+mutations*131+i*233)&0xFFFFFF;themes[i].invalidateTextureCache();skins[i].texture=themes[i].getSkinTexture("card",owner);skins[i].width=78;skins[i].height=40;labels[i].text="HP "+(1000-mutations)+"\nReady";}
				}
			}
			if(phase=="drain" && t-phaseStarted>=2)finish();
		} catch(error:Dynamic){errors.push(Std.string(error));finish();}
	}
	function checkpoint(label:String,t:Float):Void {
		var began=TimeTools.nowSeconds();
		memory.push({phase:label,elapsed:t,memory:assets.inspectMemory()});
		if(!cleaned) {
			var sources:Array<gx.textures.TextureData>=[],flags:Array<Bool>=[];
			if(assets.coordinator!=null)for(record in assets.coordinator.records)if(!record.data.disposed){sources.push(record.data);flags.push(record.data.automaticBatching);}
			view.invalidateScene();owner.renderToTexture(target,this,new Matrix(),1,true,0x08121C,1);var actual=owner.context.captureRenderTarget(target.renderTarget),reference:BitmapData=null;
			try {
				for(source in sources)source.automaticBatching=false;
				view.invalidateScene();owner.renderToTexture(target,this,new Matrix(),1,true,0x08121C,1);reference=owner.context.captureRenderTarget(target.renderTarget);
			} catch(error:Dynamic){for(i in 0...sources.length)sources[i].automaticBatching=flags[i];actual.dispose();throw error;}
			for(i in 0...sources.length)sources[i].automaticBatching=flags[i];
			var different=0,maxError=0;
			for(y in 0...650)for(x in 0...1300){var a=actual.getPixel32(x,y),b=reference.getPixel32(x,y),delta=0;for(shift in [0,8,16,24])delta=Std.int(Math.max(delta,Math.abs(((a>>>shift)&255)-((b>>>shift)&255))));if(delta>1)different++;maxError=Std.int(Math.max(maxError,delta));}
			actual.dispose();reference.dispose();checkpoints.push({phase:label,differentPixels:different,maxChannelError:maxError,placed:placed()});
			require(different==0,"Original-source checkpoint pixels differ: "+label+" / "+different);
		}
		var spent=TimeTools.nowSeconds()-began;excluded+=spent;previous+=spent;
	}
	function cleanup():Void {
		if(cleaned)return;cleaned=true;stopStream();
		removeChildren(0,-1,true);renderer.dispose();if(template!=null)template.dispose();if(modelTexture!=null)modelTexture.dispose();
		for(theme in themes)theme.invalidateTextureCache();for(texture in bulletTextures)texture.dispose();for(texture in projectileTextures)texture.dispose();
	}
	function finish():Void {
		removeEventListener(Event.ENTER_FRAME,tick);
		#if telemetry
		if(tracing)gx.telemetry._internal.ZoneRecorder.setActive(false);
		#end
		if(errors.length==0) {
			try {
				require(!enabled || (promoted && migrations>0 && pressureCleared && recovered && reloaded && drained),"Expected promotion/compaction/pressure/recovery/reload/drain milestones.");
				require(modelFrames>0 && mutations>0,"Expected concurrent model rendering and producer churn.");
				require(assets.inspectMemory().renderers.gpuBufferBytes==0,"Renderer buffers retained after disposal.");
			} catch(error:Dynamic)errors.push(Std.string(error));
		}
		var summaries:Array<Dynamic>=[];for(key in ["warmup","steady","churn","sparse","pressure","recovery","reload","drain"]){var samples=records.get(key);if(samples!=null)summaries.push(samples.summary(key));}
		memory.push({phase:phase+"-final",elapsed:TimeTools.nowSeconds()-start-excluded,memory:assets.inspectMemory()});
		var gl:gx._internal.lime.rendering.GLRenderContext=cast owner.context;
		result={complete:true,success:errors.length==0,errors:errors,checks:checks,frames:frames,enabled:enabled,renderer:gl.contextRendererSummary,version:gl.contextVersionSummary,
			targetFrameRate:owner.targetFrameRate,modelSha256:modelHash,budgets:haxe.Json.parse(haxe.Json.stringify(assets.options)),gpuTiming:false,
			clock:"Real frames; setup/checkpoint scans/readbacks/reporting excluded; native files warm; no GPU finish",excludedSeconds:excluded,
			promoted:promoted,pressureCleared:pressureCleared,recovered:recovered,reloaded:reloaded,drained:drained,mutations:mutations,modelFrames:modelFrames,
			peakReservedBytes:peakBytes,maxPendingMigrationBytes:maxPending,migrations:migrations,allocationYields:allocationsYielded,
			phases:summaries,slowFrames:slow,memory:memory,checkpoints:checkpoints,operations:operations};
		#if telemetry
		Reflect.setField(result,"allocationPhases",allocationPhases);Reflect.setField(result,"phaseTracing",tracing);
		#end
		cleanup();restore();var path=Sys.getEnv("GX_MIXED_FRAME_REPORT");if(path!=null)sys.io.File.saveContent(path,haxe.Json.stringify(result));
	}
	function restore():Void {
		if(work!=null){if(workOwner!=null && workOwner.previousWork==work)workOwner.previousWork=work.previous;
			if(owner.workObserver==work)owner.workObserver=work.previous;}
		assets.memoryPressureBytes=previousPressure;assets.options.profileTimings=previousProfiling;assets.enabled=previousEnabled;
	}
	public function snapshot():Dynamic return result!=null ? result : {complete:false,phase:phase,frames:frames,elapsed:TimeTools.nowSeconds()-start-excluded};
	override public function dispose():Void {
		#if telemetry
		if(tracing)gx.telemetry._internal.ZoneRecorder.setActive(false);
		#end
		removeEventListener(Event.ENTER_FRAME,tick);cleanup();stats3D.setActive(false);target.dispose();restore();super.dispose();
	}
	#else
	public function new(owner:GraphaxeRuntime,assets:AssetResidency,enabled:Bool=true){super();throw "Mixed asset profile requires native files.";}
	public function snapshot():Dynamic return null;
	#end
}

private class MixedPhaseSamples {
	public var residency:MixedResidencySamples;
	public var intervals:Array<Float>=[];
	public var maintenance:Array<Float>=[];
	public var draws:Array<Float>=[];
	public var modelDraws:Array<Float>=[];
	public var modelCpu:Array<Float>=[];
	public var updateCpu:Array<Float>=[];
	public var renderCpu:Array<Float>=[];
	public var renderWall:Array<Float>=[];
	public function new(stats:gxe.assets.AssetResidencyStats){residency=new MixedResidencySamples(stats);}
	public function summary(id:String):Dynamic return {phase:id,interval:distribution(intervals),maintenance:distribution(maintenance),draws2D:distribution(draws),draws3D:distribution(modelDraws),modelCpu:distribution(modelCpu),updateCpu:distribution(updateCpu),renderCpu:distribution(renderCpu),renderWall:distribution(renderWall),residency:residency.summary()};
	static function distribution(values:Array<Float>):Dynamic {
		var sorted=values.copy();sorted.sort(Reflect.compare);var total=0.;for(value in sorted)total+=value;
		function p(f:Float):Float return sorted.length==0 ? 0 : sorted[Std.int(Math.ceil(sorted.length*f))-1];
		return {count:sorted.length,median:p(.5),p95:p(.95),p99:p(.99),max:p(1),total:total};
	}
}

private class MixedFrameWork implements gx.runtime.IRuntimeWorkObserver {
	public var previous:gx.runtime.IRuntimeWorkObserver;
	public var update=0.;
	public var render=0.;
	public var wall=0.;
	var started=0.;
	public function new(previous:gx.runtime.IRuntimeWorkObserver){this.previous=previous;}
	public function renderStarting(updateMilliseconds:Float,targetFrameRate:Float):Void {update=updateMilliseconds;started=TimeTools.nowSeconds();if(previous!=null)previous.renderStarting(updateMilliseconds,targetFrameRate);}
	public function renderCompleted(cpuMilliseconds:Float,successful:Bool):Void {render=cpuMilliseconds;wall=(TimeTools.nowSeconds()-started)*1000;if(previous!=null)previous.renderCompleted(cpuMilliseconds,successful);}
}

private class MixedFrameTheme extends Theme {
	public var tint:Int;
	public function new(tint:Int){super();this.tint=tint;textureMode=PAGED_ATLAS;textureTreeOptions=new TextureTreeOptions(32,32,2,1,null,CPU,ADVANCED);}
	override public function buildTextureSkinSources():Array<ThemeSkinSource> return [ThemeSkinSource.fromBitmapData("card",function()return new BitmapData(24,24,true,0xFF000000|tint))];
}
