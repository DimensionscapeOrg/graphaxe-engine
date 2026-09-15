package;

import gx.display.Animation;
import gx.display.BitmapData;
import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureData;
import gx.textures.TextureSmoothing;
import gx.textures.TextureTreeOptions;
import gx.ui.Theme;
import gx.ui.ThemeSkinSource;
import gx.utils.TimeTools;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;

/** Opt-in native workload: actual text composition/rasterization and theme cache churn.
 * Defaults are unchanged except phase instrumentation. Lifetimes advance at synthetic
 * 60 Hz; wall timings are CPU measurements, not GPU timing or an engine FPS claim.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.assets._internal.ResidencyCoordinator)
class DynamicProducerProfile {
	public static function run(runtime:GraphaxeRuntime,backoff:Bool=true):Dynamic {
		if(runtime.isRenderScopeActive())throw "Dynamic producer profile requires a safe render boundary";
		var workloads:Array<Dynamic>=[];
		for(kind in ["hud_chat", "gallery_arrays", "gallery_cpu_tree", "gallery_lifetimes_pressure"])
			workloads.push(runWorkload(runtime,kind,backoff));
		var success=true;for(workload in workloads)if(!workload.success)success=false;
		return {success:success,clock:"synthetic 60 Hz lifetimes; native CPU wall timings",
			gpuTiming:false,liveFrameHeadroom:false,sharedGlyphCache:true,
			cpuTreePolicyOnly:true,candidateBackoffEnabled:backoff,workloads:workloads};
	}
	static function runWorkload(runtime:GraphaxeRuntime,kind:String,backoff:Bool):Dynamic {
		var options=new AssetResidencyOptions();options.profileTimings=true;
		if(!backoff)options.rejectedCandidateRetrySeconds=0;
		var manager=new ResidencyCoordinator(options),context=runtime.context,painter=new Painter(),root=new Sprite();
		painter.textureUsageObserver=manager;
		var width=384,height=256,target=runtime.createRenderTexture(width,height,true,false,1),transform=new Matrix();
		var gallery=kind!="hud_chat",arrays=kind!="gallery_cpu_tree" && context.supportsTextureArrays();
		var lifetimes=kind=="gallery_lifetimes_pressure",pressureCleared=false,recoveredPromotion=-1,transientRebuilds=0;
		var pressureSamples:Array<Dynamic>=[];
		var count=gallery ? 48 : 4,themes:Array<DynamicProfileTheme>=[],skins:Array<Image>=[],labels:Array<TextField>=[];
		var errors:Array<String>=[],assertions=0,snapshots=0;
		var maintenance=new DynamicProfileSamples(),drawCpu=new DynamicProfileSamples(),mutationCpu=new DynamicProfileSamples();
		var active=new DynamicProfileSamples(),initialDraws=0,lastDraws=0,firstPromotion=-1,peakBytes=0,maxUpload=0,maxCopy=0;
		var rebuilds=0,buildStart=TimeTools.nowSeconds();
		function check(ok:Bool,label:String):Void {assertions++;if(!ok && errors.length<15)errors.push(label);}
		for(i in 0...count) {
			// A gallery has independently generated cosmetic skins. The ordinary HUD
			// deliberately shares one theme, so incidental UI churn is not admission evidence.
			if(gallery || i==0)themes.push(new DynamicProfileTheme((0x193858+i*17191)&0xFFFFFF));
			var skin=new Image(themes[gallery ? i : 0].getSkinTexture("card",runtime));
			skin.textureSmoothing=TextureSmoothing.BILINEAR;
			skin.x=i%8*48;skin.y=Std.int(i/8)*32;skin.width=46;skin.height=30;root.addChild(skin);skins.push(skin);
			var label=new TextField(46,28,"Ship "+i,new TextFormat("Arial",gallery ? 9+i%4 : 12,0xD9F0FF,"left","top"));
			label.textureSmoothing=TextureSmoothing.BILINEAR;label.x=skin.x+2;label.y=skin.y+1;root.addChild(label);labels.push(label);
		}
		var chat=new TextField(380,54,"Team: Ready / ΩЖλ",new TextFormat("Arial",12,0xB8E9D3,"left","top"));
		chat.textureSmoothing=TextureSmoothing.BILINEAR;chat.y=196;root.addChild(chat);
		var frames=[for(i in 0...4)Texture.fromColor(16,16,0xFF8000+i*0x1920)];
		var authored=new TextureArrayFamily("dynamic-profile-animation");for(frame in frames)authored.addTexture(frame);
		var animation=new Animation(frames,12);animation.textureSmoothing=TextureSmoothing.BILINEAR;animation.x=360;animation.y=176;root.addChild(animation);
		var setupMilliseconds=(TimeTools.nowSeconds()-buildStart)*1000;
		function draw():Int return painter.renderToTarget(root,context,target.renderTarget,width,height,transform,1,0x08121C,1,true).drawCalls;
		function advance(now:Float):Void manager.advance(now,arrays,context.getMaxTextureSize(),cast context,cast context,cast context);
		function compare(label:String):Void {
			draw();var actual=context.captureRenderTarget(target.renderTarget);
			// Test-only reference draw. Disable placements without running the scheduler;
			// always restore flags on the globally shared real glyph pages, even on error.
			var data:Array<TextureData>=[],flags:Array<Bool>=[];
			for(record in manager.records)if(!record.data.disposed){data.push(record.data);flags.push(record.data.automaticBatching);}
			var reference:BitmapData=null;
			painter.textureUsageObserver=null;
			try {
				for(source in data)source.automaticBatching=false;
				draw();reference=context.captureRenderTarget(target.renderTarget);
			} catch(error:Dynamic) {
				for(i in 0...data.length)data[i].automaticBatching=flags[i];
				painter.textureUsageObserver=manager;actual.dispose();throw error;
			}
			for(i in 0...data.length)data[i].automaticBatching=flags[i];
			painter.textureUsageObserver=manager;
			for(y in 0...height)for(x in 0...width)check(actual.getPixel32(x,y)==reference.getPixel32(x,y),label+" pixels");
			actual.dispose();reference.dispose();snapshots++;
		}
		try {
			advance(0);initialDraws=draw();compare("initial");
			for(frame in 1...481) {
				var start=TimeTools.nowSeconds();
				animation.advanceTime(1/60);
				// Updates are natural text setters, not direct glyph-page mutation.
				if(frame%6==0)labels[frame%labels.length].text="HP "+(1000-frame)+"\n"+(frame%12==0 ? "Ready" : "Fire");
				if(frame%30==0)chat.text="Team "+frame+": "+["Ready / ΩЖλ", "Ελληνικά / Русский", "שלום / مرحبا", "AVATAR fi ffi e\u0301"][Std.int(frame/30)%4]+"\nPilot: heading "+frame;
				if(gallery && (frame==180 || frame==300)) {
					var changed=frame==180 ? 8 : count;
					for(i in 0...changed) {
						themes[i].tint=(0x375062+frame*191+i*1721)&0xFFFFFF;
						themes[i].invalidateTextureCache();skins[i].texture=themes[i].getSkinTexture("card",runtime);
						skins[i].width=46;skins[i].height=30;rebuilds++;
					}
				}
				// Eight short-lived visible cosmetics are replaced every 100 ms. The other
				// forty sources remain reusable; replacements must not borrow their age.
				if(lifetimes && frame%6==0)for(i in count-8...count) {
					themes[i].tint=(0x413859+frame*131+i*233)&0xFFFFFF;
					themes[i].invalidateTextureCache();skins[i].texture=themes[i].getSkinTexture("card",runtime);
					skins[i].width=46;skins[i].height=30;transientRebuilds++;
				}
				if(lifetimes && frame==180)manager.memoryPressureBytes=0;
				if(lifetimes && frame==240)manager.memoryPressureBytes=null;
				mutationCpu.add((TimeTools.nowSeconds()-start)*1000);
				advance(frame/60);var stats=manager.stats;
				maintenance.add(stats.maintenanceMilliseconds);
				if(stats.lastPromotionBytes>0 || stats.queuedCandidates>0 || stats.pendingPreparationBytes>0 || stats.pendingTreePreparationBytes>0 || stats.pendingRefreshes>0)
					active.add(stats.maintenanceMilliseconds);
				if(stats.promoted>0 && firstPromotion<0)firstPromotion=frame;
				peakBytes=Std.int(Math.max(peakBytes,stats.residentBytes));maxUpload=Std.int(Math.max(maxUpload,stats.lastPromotionBytes));maxCopy=Std.int(Math.max(maxCopy,stats.lastCpuCopyBytes));
				check(stats.lastPromotionBytes<=options.maxPromotionBytesPerFrame,"Upload ceiling");
				check(stats.lastCpuCopyBytes<=options.maxCpuCopyBytesPerFrame,"CPU copy ceiling");
				check(stats.residentBytes<=options.maxResidentBytes,"Resident ceiling");
				if(lifetimes) {
					for(i in count-8...count)check(skins[i].texture.data.placement==null,"Short-lived replacements do not inherit promotion age");
					if(frame==239){pressureCleared=stats.residentBytes==0;check(pressureCleared,"Sustained pressure retires all eligible managed backing");}
					if(frame>240 && stats.promoted>0 && recoveredPromotion<0)recoveredPromotion=frame;
					if(frame==179 || frame==239 || frame==300 || frame==480)pressureSamples.push({frame:frame,
						reservedBytes:stats.residentBytes,promoted:stats.promoted,tracked:stats.tracked,
						pressureEvictions:stats.pressureEvictions,pendingBytes:stats.pendingPreparationBytes+stats.pendingTreePreparationBytes+stats.pendingMigrationBytes});
				}
				start=TimeTools.nowSeconds();lastDraws=draw();drawCpu.add((TimeTools.nowSeconds()-start)*1000);
				if(frame%120==0 || frame==180 || frame==181 || frame==300 || frame==301 || (lifetimes && (frame==179 || frame==239 || frame==241)))compare("frame "+frame);
			}
			if(!gallery)check(manager.stats.promoted==0 && manager.stats.texturePressureEvents==0,"Ordinary HUD/chat does not earn unrelated promotion");
			else if(arrays)check(firstPromotion>=0 && lastDraws<initialDraws,"Real gallery earns a witnessed batching benefit");
			else check(manager.stats.promoted==0 && manager.stats.residentBytes==0 && manager.stats.costRejected>0 && lastDraws==initialDraws,
				"CPU tree policy declines a gallery whose authored array transitions erase the saving");
			if(lifetimes && arrays) {
				check(firstPromotion>=0 && firstPromotion<180,"Stable peers earn benefit before memory pressure");
				check(pressureCleared && manager.stats.pressureEvictions>0,"Pressure release was exercised, not an empty-cache success");
				check(recoveredPromotion>=300 && recoveredPromotion<480,"Reusable peers recover after pressure retry grace");
			}
			for(frame in frames)check(!frame.data.disposed && frame.data.arrayFamily==authored && frame.data.placement==null,"Authored animation membership remains owned and unchanged");
			check(manager.stats.preparationFailures==0 && manager.stats.migrationFailures==0,"Producer churn completes without preparation failures");
		} catch(error:Dynamic)errors.push(Std.string(error));
		var stats=manager.stats;
		var result:Dynamic={kind:kind,success:false,assertions:assertions,errors:errors,samples:maintenance.values.length,
			pixelSnapshots:snapshots,themeCaches:themes.length,themeRebuilds:rebuilds,setupMilliseconds:setupMilliseconds,
			initialDraws:initialDraws,finalDraws:lastDraws,firstPromotionFrame:firstPromotion,promoted:stats.promoted,
			peakManagedBytes:peakBytes,peakReservedBytes:stats.peakReservedBytes,maxUploadBytes:maxUpload,maxCopyBytes:maxCopy,
			pressureEvents:stats.texturePressureEvents,pendingRefreshes:stats.pendingRefreshes,
			tracked:stats.tracked,benefitWindows:stats.benefitWindows,evidenceRejected:stats.evidenceRejected,costRejected:stats.costRejected,
			allocationLimitSkips:stats.allocationLimitSkips,deadlineExceededPasses:stats.deadlineExceededPasses,
			candidateBackoffSkips:stats.candidateBackoffSkips,
			transientThemeRebuilds:transientRebuilds,pressureCleared:pressureCleared,recoveredPromotionFrame:recoveredPromotion,
			pressureSamples:pressureSamples,
			maxAllocationMilliseconds:stats.maxAllocationMilliseconds,maxUploadMilliseconds:stats.maxUploadCallMilliseconds,
			maintenance:maintenance.summary(),activeMaintenance:active.summary(),drawCpu:drawCpu.summary(),mutations:mutationCpu.summary()};
		root.removeChildren(0,-1,true);
		for(i in 0...80)advance(30+i/60);
		check(manager.stats.residentBytes==0 && manager.stats.tracked==0,"Idle managed resources retire after scene disposal");
		manager.close();painter.textureUsageObserver=null;root.dispose();
		for(theme in themes)theme.invalidateTextureCache();for(frame in frames)frame.dispose();authored.dispose();target.dispose();runtime.invalidateRenderStateCache();
		result.assertions=assertions;result.success=errors.length==0;return result;
	}
}
private class DynamicProfileTheme extends Theme {
	public var tint:Int;
	public function new(tint:Int) {
		super();this.tint=tint;textureMode=PAGED_ATLAS;
		textureTreeOptions=new TextureTreeOptions(32,32,2,1,null,CPU,ADVANCED);
	}
	override public function buildTextureSkinSources():Array<ThemeSkinSource>
		return [ThemeSkinSource.fromBitmapData("card",function()return new BitmapData(24,24,true,0xFF000000|tint))];
}
private class DynamicProfileSamples {
	public var values:Array<Float>=[];
	public function new() {}
	public function add(value:Float):Void values.push(value);
	public function summary():Dynamic {
		if(values.length==0)return null;
		var sorted=values.copy();sorted.sort(function(a,b)return a<b ? -1 : a>b ? 1 : 0);
		var total=0.0;for(value in sorted)total+=value;
		return {samples:sorted.length,mean:total/sorted.length,p50:sorted[Std.int((sorted.length-1)*.5)],p95:sorted[Std.int((sorted.length-1)*.95)],
			p99:sorted[Std.int((sorted.length-1)*.99)],max:sorted[sorted.length-1]};
	}
}
