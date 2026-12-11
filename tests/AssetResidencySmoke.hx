package;

import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureArrayFamily;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import gxe.game.Engine;
import gx.runtime.GraphaxeRuntime;
import gx.rendering.Painter;
import gx.rendering.ITextureUsageObserver;
import gx.rendering.RenderContext;
import gx._internal.lime.rendering.GLRenderContext;

@:access(gxe.assets._internal.ResidencyCoordinator)
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.assets.AssetResidency)
class AssetResidencySmoke {
	static var preparedContext=new ResidencyPreparationFixture();
	static var checks:Int = 0;
	static function check(value:Bool, message:String):Void { checks++; if (!value) throw message; }
	static function options():AssetResidencyOptions {
		var result = new AssetResidencyOptions(); result.maintenanceMilliseconds = 60000;
		result.requireBatchBenefitEvidence=false; // Isolated policy oracle; pressure scheduling has its own fixtures.
		result.minimumAgeSeconds = .2; result.minimumUsedFrames = 2; result.promotionMode=Immediate;return result;
	}
	static function warm(manager:ResidencyCoordinator, textures:Array<Texture>):Void {
		manager.advance(0, true, 4096,preparedContext,preparedContext,preparedContext);
		for (texture in textures) for (_ in 0...20) manager.observeTexture(texture);
		manager.advance(.1, true, 4096,preparedContext,preparedContext,preparedContext);
		check(manager.stats.totalPromotions == 0, "Burst observations cannot bypass warm-up");
		for (texture in textures) manager.observeTexture(texture);
		manager.advance(.3, true, 4096,preparedContext,preparedContext,preparedContext);
	}
	static function main():Void {
		var engine = new Engine(); check(engine.assets.enabled, "Engine defaults on"); engine.assets.enabled = false;
		check(!engine.assets.enabled, "Detached engine opt-out"); engine.destroy();
		var opts = options(), manager = new ResidencyCoordinator(opts);
		var a = Texture.fromColor(8,8,0xFF0000), b = Texture.fromColor(8,8,0x00FF00), c = Texture.fromColor(16,8,0x0000FF);
		var identity = a.data, pixels = a.data.pixels;
		warm(manager, [a,b,c]);
		check(a.data == identity && a.data.pixels == pixels, "No replacement or pixel copying");
		check(a.data.arrayFamily==null && a.data.placement!=null && a.data.placement.backing.data.arrayFamily==b.data.placement.backing.data.arrayFamily, "Compatible peers share prepared backing without changing original membership");
		check(c.data.arrayFamily == null, "Different dimensions do not mix");
		check(manager.stats.promoted == 2 && manager.stats.lastPromotionBytes == 512, "Bounded bytes counted");
		var family = a.data.placement.backing.data.arrayFamily, layer = a.data.placement.backing.data.arrayFamilyLayer;
		var late = Texture.fromColor(8,8,0xFFFFFF); manager.observeTexture(late); manager.advance(.4,true,4096,preparedContext,preparedContext,preparedContext); manager.observeTexture(late);
		manager.advance(.7,true,4096,preparedContext,preparedContext,preparedContext);
		check(late.data.placement==null && family.layerCount==2 && a.data.placement.backing.data.arrayFamilyLayer==layer, "Frozen family does not grow/reindex");
		a.data.automaticBatching = false; manager.advance(.8,true,4096,preparedContext,preparedContext,preparedContext);
		check(a.data.placement==null && b.data.placement.backing.data.arrayFamily==family && b.data.placement.backing.data.arrayFamilyLayer==1, "Per-payload opt-out preserves peers");
		manager.advance(20,true,4096,preparedContext,preparedContext,preparedContext);
		check(manager.stats.residentBytes == 0 && manager.stats.tracked == 0 && b.data.arrayFamily == null, "Idle cohorts and metadata reclaimed");
		check(!a.data.disposed && !b.data.disposed, "Never disposes caller textures");

		var limited = options(); limited.maxPromotionBytesPerFrame = 512; limited.maxResidentBytes = 512;
		var budgeted = new ResidencyCoordinator(limited);
		var pool = [for (i in 0...6) Texture.fromColor(8,8,i)]; warm(budgeted,pool);
		check(budgeted.stats.promoted == 2 && budgeted.stats.lastPromotionBytes == 512, "Byte and resident budgets enforced");
		budgeted.advance(.4,true,4096,preparedContext,preparedContext,preparedContext); check(budgeted.stats.promoted == 2, "Resident limit persists");
		budgeted.advance(.5,false,4096,preparedContext,preparedContext,preparedContext); check(budgeted.stats.promoted == 0 && pool[0].data.arrayFamily == null, "Capability loss restores standalone");

		var skipped = new ResidencyCoordinator(options());
		var repeat = Texture.fromColor(8,8,0);
		repeat.data.options.repeat = true;
		var mip = Texture.fromColor(8,8,0,1,new TextureOptions(1,true));
		var explicit = Texture.fromColor(8,8,0); var packed = new TextureArrayFamily("authored"); packed.addTexture(explicit);
		var optedOut = Texture.fromColor(8,8,0); optedOut.data.automaticBatching = false;
		warm(skipped,[repeat,mip,explicit,optedOut]);
		check(skipped.stats.tracked == 0 && explicit.data.arrayFamily == packed, "Unsupported and authored resources untouched");
		var cap = options(); cap.maxTrackedTextures=2; var capped=new ResidencyCoordinator(cap); capped.advance(0,true,4096,preparedContext,preparedContext,preparedContext);
		for (t in pool) capped.observeTexture(t);
		check(capped.stats.tracked == 2 && capped.stats.capacitySkips == 4, "Tracking capacity bounded");
		var transient = new ResidencyCoordinator(options()); transient.advance(0,true,4096,preparedContext,preparedContext,preparedContext); transient.observeTexture(a); transient.observeTexture(b);
		transient.advance(20,true,4096,preparedContext,preparedContext,preparedContext); check(transient.stats.totalPromotions == 0, "Transient usage not promoted");
		var invalid = options(); invalid.maxLayersPerFamily=1; var rejected=false;
		try invalid.validate() catch (_:Dynamic) rejected=true; check(rejected,"Invalid policy rejected");
		var atomic=new TextureArrayFamily("atomic"); rejected=false;
		try atomic.addTextureDataBatch([b.data,c.data]) catch (_:Dynamic) rejected=true;
		check(rejected && atomic.layerCount==0 && atomic.width == -1 && b.data.arrayFamily==null,"Batch publication validates atomically");
		rejected=false; try atomic.addTextureDataBatch([b.data,b.data]) catch (_:Dynamic) rejected=true;
		check(rejected && atomic.width == -1,"Duplicate cohort rejected before mutation"); atomic.dispose();
		var replay = new ResidencyCoordinator(options()), replayTextures=[Texture.fromColor(8,8,0),Texture.fromColor(8,8,1)];
		replay.advance(0,true,4096,preparedContext,preparedContext,preparedContext); for (t in replayTextures) replay.observeTexture(t);
		replay.advance(.1,true,4096,preparedContext,preparedContext,preparedContext); replay.replayRetainedFrame(); replay.advance(.3,true,4096,preparedContext,preparedContext,preparedContext);
		check(replay.stats.promoted==2,"Static retained frames count as continuing use");

		var context=new ResidencyContext(), runtime:GraphaxeRuntime=Type.createEmptyInstance(GraphaxeRuntime);
		runtime.context=context; runtime.painter=new Painter();
		var prior=new PriorObserver(); runtime.painter.textureUsageObserver=prior;
		var owner=new gxe.assets.AssetResidency(), peer=new gxe.assets.AssetResidency();
		owner.attach(runtime); peer.attach(runtime);
		check(owner.stats==peer.stats && owner.options==peer.options,"Runtime-scoped shared coordinator");
		var shared=owner.coordinator; shared.beforeRender(context); shared.observeTexture(replayTextures[0]);
		check(prior.frames==1 && prior.observations==1,"Existing observer preserved");
		owner.enabled=false; check(runtime.painter.textureUsageObserver==shared,"One opted-out engine cannot release peers");
		context.inFrame=true; peer.enabled=false;
		check(runtime.painter.textureUsageObserver==shared,"Last release deferred within nested rendering");
		shared.beforeRender(context); check(runtime.painter.textureUsageObserver==shared,"No maintenance inside rendering");
		context.inFrame=false; shared.beforeRender(context);
		check(runtime.painter.textureUsageObserver==prior,"Deferred last release restores observer");
		owner.enabled=true; check(runtime.painter.textureUsageObserver!=prior,"Re-enable automatically reattaches");
		var replacement=owner.coordinator;
		shared.beforeRender(context);shared.close();
		check(ResidencyCoordinator.runtimes.get(runtime)==replacement,"Stale observer teardown cannot unregister the replacement owner");
		check(runtime.painter.textureUsageObserver==replacement && runtime.workObserver==replacement,"Stale teardown preserves live hooks");
		var shadow=new ResidencyCoordinator(options());shadow.runtime=runtime;shadow.owners=1;shadow.close();
		check(ResidencyCoordinator.runtimes.get(runtime)==replacement && runtime.painter.textureUsageObserver==replacement
			&& runtime.workObserver==replacement,"Closing an unregistered owner cannot remove another owner's registration or hooks");
		var oldPasses=shared.stats.maintenancePasses,oldPressure=shared.stats.texturePressureEvents;
		shared.advance(.8,true,4096,preparedContext,preparedContext,preparedContext);
		shared.observeTexture(replayTextures[0]);shared.textureCapacityReached(replayTextures,1,1);
		shared.beginModelEvidence("retired",true,false,16);shared.observeModelTextureRun("retired",replayTextures,2,false,16);
		shared.renderStarting(0,120);shared.renderCompleted(12,true);shared.replayRetainedFrame();
		check(shared.stats.maintenancePasses==oldPasses && shared.stats.texturePressureEvents==oldPressure
			&& shared.stats.tracked==0 && shared.stats.benefitWindows==0 && !shared.frameBudget.sampled,"Closed coordinator callbacks cannot restart policy or collect evidence");
		// A caller can retain a forwarding hook across opt-out/rebind. The retired
		// owner must stay inert without swallowing the caller's earlier observer.
		var usageWrapper=new LifecycleUsageForwarder(replacement),workWrapper=new LifecycleWorkForwarder(replacement);
		runtime.painter.textureUsageObserver=usageWrapper;runtime.workObserver=workWrapper;
		owner.enabled=false;owner.enabled=true;var rebound=owner.coordinator;
		var priorFrames=prior.frames,priorObservations=prior.observations;
		rebound.beforeRender(context);rebound.observeTexture(replayTextures[0]);
		runtime.workObserver.renderStarting(0,120);runtime.workObserver.renderCompleted(1,true);
		check(ResidencyCoordinator.runtimes.get(runtime)==rebound && runtime.painter.textureUsageObserver==rebound
			&& runtime.workObserver==rebound,"Forwarding through retired hooks preserves the rebound coordinator");
		check(usageWrapper.frames==1 && usageWrapper.observations==1 && prior.frames==priorFrames+1
			&& prior.observations==priorObservations+1,"Retired hooks still forward earlier caller observations once");
		check(workWrapper.starts==1 && workWrapper.completions==1 && !replacement.frameBudget.sampled
			&& rebound.frameBudget.sampled,"Retired work hooks forward without recording their own frame policy");
		owner.enabled=false;
		check(runtime.painter.textureUsageObserver==usageWrapper && runtime.workObserver==workWrapper,"Final release preserves later caller wrappers");
		runtime.painter.textureUsageObserver=prior;runtime.workObserver=null;
		owner.detach(); peer.detach(); check(runtime.painter.textureUsageObserver==prior,"Detach cleanup");
		// This fixture bypasses runtime construction/disposal, so release its owned
		// upload service explicitly after the engine owners have detached.
		if (runtime.textureUploadQueue != null) runtime.textureUploadQueue.dispose();
		replay.close(); for (t in replayTextures) t.dispose();
		for (value in [manager,budgeted,skipped,capped,transient]) value.close();
		for (t in pool.concat([a,b,c,late,repeat,mip,explicit,optedOut])) t.dispose(); packed.dispose();
		var mixed=new ResidencyCoordinator(options()), mixedTextures=[Texture.fromColor(17,10,0x123456,.5),Texture.fromColor(10,17,0x654321,.5)];
		var source=mixedTextures[0].data, sourceBytes=source.pixels;
		warm(mixed,mixedTextures);
		check(mixed.stats.treePages==1 && mixed.stats.promoted==2 && mixed.stats.residentBytes==4096,"Mixed-size frozen tree charged as entire page");
		var placement=source.placement;
		check(placement!=null && placement.valid && source.pixels==sourceBytes && mixedTextures[0].data==source,"Stable source identity/UV domain");
		var page=placement.backing.data, px=Std.int(placement.offsetU*page.width), py=Std.int(placement.offsetV*page.height);
		var exact=true;
		for(y in 0...source.height) for(x in 0...source.width) for(c in 0...4)
			if(source.pixels.get((y*source.width+x)*4+c)!=page.pixels.get(((py+y)*page.width+px+x)*4+c)) exact=false;
		check(exact && source.premultipliedAlpha==page.premultipliedAlpha,"Raw bytes and alpha representation preserved");
		check(page.pixels.get(((py-1)*page.width+px-1)*4)==source.pixels.get(0),"Corners extruded without alpha conversion");
		@:privateAccess source.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("10203040"));
		check(!placement.valid,"Changed source immediately declines stale placement");
		mixed.advance(.4,true,4096,preparedContext,preparedContext,preparedContext);
		check(source.placement.valid && source.placement.backing!=placement.backing && source.placement!=placement,"Update atomically publishes an independent prepared page");
		page=source.placement.backing.data;px=Std.int(source.placement.offsetU*page.width);py=Std.int(source.placement.offsetV*page.height);
		check(page.pixels.get((py*page.width+px)*4)==0x10 && page.pixels.get(((py-1)*page.width+px-1)*4)==0x10,"Update includes extruded borders");
		var still=mixedTextures[1].data.placement;
		source.automaticBatching=false; mixed.advance(.5,true,4096,preparedContext,preparedContext,preparedContext);
		check(source.placement==null && mixedTextures[1].data.placement==still && still.valid,"Tree opt-out preserves pinned peers");
		mixed.close(); check(mixed.stats.residentBytes==0 && mixedTextures[1].data.placement==null && !source.disposed,"Tree retirement respects caller ownership");
		for(t in mixedTextures)t.dispose();
		var fallback=new ResidencyCoordinator(options()), fallbackTextures=[Texture.fromColor(17,10,0),Texture.fromColor(10,17,1)];
		fallback.advance(0,false,4096,preparedContext,preparedContext,preparedContext); for(t in fallbackTextures) fallback.observeTexture(t);
		fallback.advance(.1,false,4096,preparedContext,preparedContext,preparedContext); for(t in fallbackTextures) fallback.observeTexture(t); fallback.advance(.3,false,4096,preparedContext,preparedContext,preparedContext);
		check(fallback.stats.treePages==1 && fallback.stats.promoted==2,"Atlas fallback needs no array capability");
		fallbackTextures[0].dispose(); fallback.advance(.4,false,4096,preparedContext,preparedContext,preparedContext);
		check(fallback.stats.promoted==1 && fallbackTextures[1].data.placement.valid,"Disposal does not strand remaining tree entries");
		fallback.advance(20,false,4096,preparedContext,preparedContext,preparedContext);
		check(fallback.stats.residentBytes==0 && fallbackTextures[1].data.placement==null,"Idle tree releases page and leases");
		fallback.close(); fallbackTextures[1].dispose();
		var alphaOptions=new gx.textures.DynamicTextureAtlasOptions(16,16,1); alphaOptions.premultipliedAlpha=true;
		var alphaAtlas=new gx.textures.DynamicTextureAtlas(null,alphaOptions);
		var alphaBytes=haxe.io.Bytes.ofHex("10203080102030801020308010203080");
		var alphaView=alphaAtlas.addPixels("raw",2,2,alphaBytes,true);
		var alphaBitmap=gx.display.BitmapData.fromBytes(2,2,alphaBytes,true,true);
		alphaAtlas.updateBitmapData("raw",alphaBitmap);
		var alphaOffset=(Std.int(alphaView.v1*16)*16+Std.int(alphaView.u1*16))*4;
		check(alphaAtlas.texture.data.premultipliedAlpha && alphaAtlas.texture.data.pixels.get(alphaOffset)==0x10
			&& alphaAtlas.texture.data.pixels.get(alphaOffset+3)==0x80,"Legacy bitmap regional updates preserve configured PMA bytes");
		check(alphaOptions.clone().premultipliedAlpha,"Page alpha option survives cloning");
		alphaBitmap.dispose(); alphaAtlas.dispose();
		var borrowed=new ResidencyCoordinator(options()), producers=[Texture.fromColor(32,32,0x123456),Texture.fromColor(32,32,0x654321)];
		var producerFamilies=[new TextureArrayFamily("producer-a"),new TextureArrayFamily("producer-b")];
		for(i in 0...2) { producerFamilies[i].addTexture(producers[i]); producers[i].data.allowFamilyPlacement=true; }
		warm(borrowed,producers);
		check(borrowed.stats.promoted==2 && borrowed.stats.residentBytes==8192,"Producer aliases charged, independent of original allocations");
		check(producers[0].data.arrayFamily==producerFamilies[0] && producers[1].data.arrayFamily==producerFamilies[1],"Producer memberships never stolen");
		var borrowedPage=producers[0].data.placement.backing;
		check(borrowedPage.data.arrayFamily==producers[1].data.placement.backing.data.arrayFamily && borrowedPage.data.pixels==producers[0].data.pixels,"Producer pages share a borrowed family without CPU pixel copies");
		var oldPlacement=producers[0].data.placement;
		var aliasUpload=new gx.textures._internal.TextureArrayUploadState(borrowedPage.data.arrayFamily);
		@:privateAccess producers[0].data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("112233FF"));
		check(!oldPlacement.valid,"Producer pixel updates immediately decline stale aliases");
		borrowed.options.promotionMode=Paced;
		borrowed.options.maxPromotionBytesPerFrame=1; borrowed.advance(.4,true,4096,preparedContext,preparedContext,preparedContext);
		check(!producers[0].data.placement.valid && borrowed.stats.lastPromotionBytes==0,"Alias refresh obeys byte budget and retains current source fallback");
		borrowed.options.maxPromotionBytesPerFrame=4096; borrowed.advance(.5,true,4096,preparedContext,preparedContext,preparedContext);
		check(producers[0].data.placement.valid && producers[0].data.placement.backing==borrowedPage && borrowed.stats.lastPromotionBytes==4,"Alias refresh retains backing and charges journal-region bytes");
		var patches=aliasUpload.pending(borrowedPage.data.arrayFamily);
		check(patches!=null && patches.length==1 && patches[0].rect.width==1 && patches[0].rect.height==1,"Alias preserves regional array upload journal without a second CPU pixel copy");
		aliasUpload.acknowledge(patches);
		var replacedPixels=haxe.io.Bytes.alloc(4096);
		@:privateAccess producers[0].data.__replacePixels(32,32,replacedPixels,producers[0].data.premultipliedAlpha);
		borrowed.advance(.55,true,4096,preparedContext,preparedContext,preparedContext);patches=aliasUpload.pending(borrowedPage.data.arrayFamily);
		check(producers[0].data.placement.valid && borrowedPage.data.pixels==replacedPixels,"Full producer buffer replacement refreshes borrowed CPU storage");
		check(patches!=null && patches.length==1 && patches[0].rect.width==32 && patches[0].rect.height==32,"Missing regional history becomes a full-layer patch, not a membership change");
		producers[0].data.allowFamilyPlacement=false;
		check(!producers[0].data.placement.valid,"Producer can revoke consent immediately");
		borrowed.advance(.6,true,4096,preparedContext,preparedContext,preparedContext);
		check(producers[0].data.placement==null && producers[0].data.arrayFamily==producerFamilies[0] && producers[1].data.placement.valid,"Alias opt-out leaves original and peer membership intact");
		borrowed.advance(.7,false,4096,preparedContext,preparedContext,preparedContext);
		check(producers[1].data.placement==null && producers[1].data.arrayFamily==producerFamilies[1] && borrowed.stats.residentBytes==0,"Capability loss restores original producer backing");
		borrowed.close(); for(t in producers)t.dispose(); for(f in producerFamilies)f.dispose();
		var unified=new ResidencyCoordinator(options()), unifiedTextures=[Texture.fromColor(8,8,0),Texture.fromColor(8,8,1)], unifiedFamily=new TextureArrayFamily("unified");
		for(t in unifiedTextures){unifiedFamily.addTexture(t);t.data.allowFamilyPlacement=true;} warm(unified,unifiedTextures);
		check(unified.stats.promoted==0 && unifiedTextures[0].data.placement==null,"Already-unified producer families do not earn duplicate residency");
		unified.close(); for(t in unifiedTextures)t.dispose(); unifiedFamily.dispose();
		var large=new ResidencyCoordinator(options()), largeTextures=[Texture.fromColor(256,256,0),Texture.fromColor(256,256,1)];
		large.options.promotionMode=Paced;
		for(i in 0...2) { var f=new TextureArrayFamily("large-"+i); f.addTexture(largeTextures[i]); largeTextures[i].data.allowFamilyPlacement=true; }
		warm(large,largeTextures);
		check(large.stats.promoted==0 && large.stats.lastPromotionBytes==0,"Large producer cohorts remain original instead of bypassing publication budget");
		large.close(); for(t in largeTextures){t.data.arrayFamily.dispose();t.dispose();}
		trace('AssetResidencySmoke: $checks checks passed');
	}
}

private class LifecycleUsageForwarder implements ITextureUsageObserver {
	var previous:ITextureUsageObserver;
	public var frames=0;
	public var observations=0;
	public function new(previous:ITextureUsageObserver)this.previous=previous;
	public function beforeRender(context:RenderContext):Void {frames++;previous.beforeRender(context);}
	public function observeTexture(texture:Texture):Void {observations++;previous.observeTexture(texture);}
	public function replayRetainedFrame():Void previous.replayRetainedFrame();
}

private class LifecycleWorkForwarder implements gx.runtime.IRuntimeWorkObserver {
	var previous:gx.runtime.IRuntimeWorkObserver;
	public var starts=0;
	public var completions=0;
	public function new(previous:gx.runtime.IRuntimeWorkObserver)this.previous=previous;
	public function renderStarting(update:Float,fps:Float):Void {starts++;previous.renderStarting(update,fps);}
	public function renderCompleted(milliseconds:Float,successful:Bool):Void {completions++;previous.renderCompleted(milliseconds,successful);}
}

@:access(gx._internal.lime.rendering.GLRenderContext)
private class ResidencyContext extends GLRenderContext {
	public var inFrame(get,set):Bool;
	private function get_inFrame():Bool return frameActive;
	private function set_inFrame(value:Bool):Bool { frameActive=value; return value; }
	public function new() { super(); }
	override public function supportsTextureArrays():Bool return true;
	override public function getMaxTextureSize():Int return 4096;
	override public function getMaxBatchTextureSlots():Int return 32;
}
private class PriorObserver implements ITextureUsageObserver {
	public var frames=0;
	public var observations=0;
	public function new() {}
	public function beforeRender(context:RenderContext):Void frames++;
	public function observeTexture(texture:Texture):Void observations++;
	public function replayRetainedFrame():Void {}
}
