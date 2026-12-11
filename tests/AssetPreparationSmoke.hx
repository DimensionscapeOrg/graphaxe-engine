package;

import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureArrayPreparationStep;
import gx.textures._internal.TextureArrayPreparation;
import gx.rendering.ITextureArrayPreparationContext;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;

@:access(gxe.assets._internal.ResidencyCoordinator)
class AssetPreparationSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function options():AssetResidencyOptions {
		var opts=new AssetResidencyOptions();opts.maintenanceMilliseconds=60000;opts.minimumAgeSeconds=0;opts.minimumUsedFrames=2;
		opts.maxPromotionBytesPerFrame=65536;return opts;
	}
	static function sources():Array<Texture> {
		var result=[Texture.fromColor(256,256,0x123456),Texture.fromColor(256,256,0x654321)];
		for(i in 0...2){var family=new TextureArrayFamily("source-"+i);family.addTexture(result[i]);result[i].data.allowFamilyPlacement=true;}
		return result;
	}
	static function observe(manager:ResidencyCoordinator,textures:Array<Texture>,pressure:Bool):Void {
		for(texture in textures)manager.observeTexture(texture);
		if(pressure)manager.textureCapacityReached(textures,1,1);
	}
	static function dispose(textures:Array<Texture>):Void { for(texture in textures){texture.data.arrayFamily.dispose();texture.dispose();} }
	static function main():Void {
		var manager=new ResidencyCoordinator(options()),textures=sources(),context=new MockPreparation();
		manager.advance(0,true,4096,context);observe(manager,textures,false);manager.advance(.1,true,4096,context);observe(manager,textures,false);
		manager.advance(.2,true,4096,context);check(manager.pending==null && manager.stats.promoted==0,"Warm compatible resources without capacity pressure do not justify new backing");
		observe(manager,textures,true);for(_ in 0...20)observe(manager,textures,true);
		manager.advance(.3,true,4096,context);check(manager.pending==null,"Repeated events in one frame cannot bypass evidence warm-up");
		observe(manager,textures,true);manager.advance(.4,true,4096,context);
		check(manager.pending!=null && manager.stats.pendingPreparationBytes==524288 && manager.stats.residentBytes==524288,"Reserve the complete frozen allocation, not one frame's upload bytes");
		check(textures[0].data.placement==null && textures[1].data.placement==null,"Unprepared aliases are never published");
		var families=[for(texture in textures)texture.data.arrayFamily];
		for(i in 0...10) {
			observe(manager,textures,true);manager.advance(.5+i*.1,true,4096,context);
			check(manager.stats.lastPromotionBytes<=65536 && context.lastBytes<=65536,"Each upload step respects its byte budget");
			check(textures[0].data.arrayFamily==families[0] && textures[1].data.arrayFamily==families[1],"Preparation never changes producer membership");
			if(i<9)check(manager.stats.promoted==0 && textures[0].data.placement==null,"CPU build, allocation and partial rows remain invisible to callers");
		}
		check(manager.stats.promoted==2 && manager.stats.pendingPreparationBytes==0 && context.bytes==524288,"Publish all aliases once the complete family is prepared");
		check(textures[0].data.placement.valid && textures[1].data.placement.valid,"Prepared aliases valid atomically");
		check(context.lastDeadline!=null && Math.isFinite(context.lastDeadline),"Paced work forwards a finite caller-owned deadline");
		manager.close();check(manager.stats.residentBytes==0 && !textures[0].data.disposed,"Closing releases only managed resources");dispose(textures);
		// Dirty source, opt-out, capability/context loss, and failures cancel unpublished work.
		for(kind in 0...5) {
			manager=new ResidencyCoordinator(options());textures=sources();context=new MockPreparation();
			for(i in 0...3){manager.advance(i*.1,true,4096,context);observe(manager,textures,true);}
			manager.advance(.3,true,4096,context);check(manager.pending!=null,"Pending cancellation specimen starts");
			manager.advance(.35,true,4096,context); // Metadata step precedes the injected GPU failure.
			if(kind==0)@:privateAccess textures[0].data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("102030FF"));
			if(kind==1)textures[0].data.allowFamilyPlacement=false;
			if(kind==4)context.fail=true;
			manager.advance(.4,kind!=2,4096,kind==3 ? new MockPreparation() : context);
			check(manager.pending==null && manager.stats.residentBytes==0 && textures[0].data.placement==null && !textures[0].data.disposed,"Cancellation restores original resources and reservations");
			manager.advance(.5,true,4096,context);check(manager.pending==null,"Failure/cancellation retry is throttled");
			manager.close();dispose(textures);
		}
		var raw=[Texture.fromColor(8,8,0),Texture.fromColor(8,8,1)],family=new TextureArrayFamily("row-plan");family.addTextureDataBatch([for(texture in raw)texture.data]);
		var plan=new TextureArrayPreparation(family);check(plan.next(31)==null,"Rows smaller than one texel row are deferred without exceeding budget");
		var region=plan.next(64);check(region.rect.width==8 && region.rect.height==2,"Row planner quantizes requested bytes");plan.acknowledge(region);
		check(plan.rows[0]==2 && !plan.complete,"Acknowledgement advances only successful regions");
		@:privateAccess raw[0].data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("102030FF"));check(!plan.matches(),"Snapshot mismatch rejects stale preparation");
		family.dispose();for(texture in raw)texture.dispose();
		var retained=new ResidencyCoordinator(options()),retainedSources=sources();retained.advance(0,true,4096,context);
		observe(retained,retainedSources,true);retained.advance(.1,true,4096,context);retained.replayRetainedFrame();retained.advance(.2,true,4096,context);
		check(retained.pending!=null,"Exact retained frame replay preserves capacity-pressure evidence");retained.close();dispose(retainedSources);
		var instantOptions=options();instantOptions.promotionMode=Immediate;instantOptions.requireBatchBenefitEvidence=false;
		var instant=new ResidencyCoordinator(instantOptions),instantSources=sources();context=new MockPreparation();
		for(frame in 0...5){observe(instant,instantSources,false);instant.advance(frame*.1,true,4096,context);}
		check(instant.stats.promoted==2 && context.bytes>0 && context.lastDeadline==null,"Explicit immediate mode omits the time deadline while preparing complete backing");
		instant.close();dispose(instantSources);
		trace('AssetPreparationSmoke: $checks checks passed');
	}
}
private class MockPreparation implements ITextureArrayPreparationContext {
	public var bytes=0;
	public var lastBytes=0;
	public var fail=false;
	public var lastDeadline:Null<Float>;
	var plans:haxe.ds.ObjectMap<TextureArrayFamily,TextureArrayPreparation>=new haxe.ds.ObjectMap();
	public function new(){}
	public function cancelTextureArrayPreparation(family:TextureArrayFamily):Void {plans.remove(family);}
	public function prepareTextureArray(family:TextureArrayFamily,maxBytes:Int,?deadline:Float):TextureArrayPreparationStep {
		lastDeadline=deadline;
		if(fail)throw "Synthetic preparation failure";
		var plan=plans.get(family),allocated:Float=0;
		if(plan==null){plan=new TextureArrayPreparation(family);plans.set(family,plan);lastBytes=0;return new TextureArrayPreparationStep(false,0,family.width*1.0*family.height*family.layerCount*4);}
		lastBytes=0;var region=plan.next(maxBytes);
		while(region!=null){lastBytes+=Std.int(region.rect.width*region.rect.height*4);plan.acknowledge(region);region=plan.next(maxBytes-lastBytes);}
		bytes+=lastBytes;return new TextureArrayPreparationStep(plan.complete,lastBytes,allocated);
	}
}
