package;

import gx.textures.Texture;
import gx.textures.TextureData;
import gx.textures.TextureOptions;
import gx.textures.Ktx2TextureRowSource;
import gx.rendering.TextureUploadSpec;
import gx.assets.BytesAssetSource;
import gx.assets.IAssetByteSource;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import support.Ktx2Fixture;
import haxe.io.Bytes;

@:access(gxe.assets._internal.ResidencyCoordinator)
class StreamedTextureResidencySmoke {
	static var checks=0;
	static function check(value:Bool,label:String):Void {checks++;if(!value)throw label;}
	static function opts():AssetResidencyOptions {
		var result=new AssetResidencyOptions();result.minimumAgeSeconds=0;result.minimumUsedFrames=1;result.maintenanceMilliseconds=60000;
		result.requireBatchBenefitEvidence=false;result.migrationEnabled=false;result.adaptiveUploadBudget=false;result.maxPromotionBytesPerFrame=64;return result;
	}
	static function main():Void {
		for(raw in [false,true])for(retainedFirst in [false,true])for(kind in ["mixed","revoked","read-failed","no-arrays","unsupported","legacy","no-recipe"]) {
			var owner=new StreamedOwner(raw,16,kind!="no-recipe"),retained=Texture.fromKtx2Bytes(raw ? Ktx2Fixture.rgbaColors(16,16) : Ktx2Fixture.bc7Colors(16,16));
			var layerBytes=raw ? 1024 : 256;
			var options=opts(),manager=new ResidencyCoordinator(options),context=new ResidencyPreparationFixture();
			if(kind=="unsupported"){context.compressedSupported=false;context.reloadSupported=false;}
			var legacy=new RetainedOnlyPreparation(),preparer:gx.rendering.ITextureArrayPreparationContext=kind=="legacy" ? cast legacy : cast context;
			owner.fail=kind=="read-failed";
			for(i in 0...80) {
				for(texture in (retainedFirst ? [retained,owner.texture] : [owner.texture,retained]))manager.observeTexture(texture);
				manager.advance(i*.1,kind!="no-arrays",4096,preparer,context,context);
				check(manager.stats.lastPreparedUploadBytes<=64,"reload transfer shares the normal hard quota");
				if(kind=="revoked" && owner.payloadRead>0)owner.live=false;
			}
			if(kind=="mixed") {
				check(manager.stats.promoted==2 && manager.stats.residentBytes==2*layerBytes,"retained and streamed payloads share compatible storage");
				check(owner.opens==1 && owner.closes==1 && owner.payloadRead==layerBytes,"one independent bounded reload without a retained payload");
				check(owner.texture.data.pixels==null && owner.texture.data.compressed==null,"original remains genuinely GPU-only");
				var memory=manager.inspectMemory(null);check(memory.sourceCpuBytes==layerBytes && memory.managedCpuBytes==0,"only retained peer bytes count as CPU payload");
				owner.live=false;check(!owner.texture.data.placement.valid,"revocation declines a published placement immediately");
			} else {
				// Failed inputs may already be in a legitimate paced retry at the final
				// sampled boundary. Revoke and drain before asserting cleanup, not retry timing.
				owner.live=false;manager.memoryPressureBytes=0;manager.advance(8,true,4096,preparer,context,context);
				check(manager.stats.promoted==0 && manager.stats.pendingPreparationBytes==0,"failed/revoked/unsupported source cannot publish an array: raw="+raw+", retainedFirst="+retainedFirst+", kind="+kind+", promoted="+manager.stats.promoted+", pending="+manager.stats.pendingPreparationBytes);
				if(kind=="no-arrays" || kind=="unsupported" || kind=="legacy" || kind=="no-recipe")check(owner.opens==0 && context.allocations==0 && legacy.calls==0,"unsupported mixed cohorts cannot open inputs or allocate, regardless of first member");
				if(kind=="revoked")check(owner.opens==1 && owner.closes==1,"revocation closes an in-progress reader");
				if(kind=="read-failed")check(manager.stats.preparationFailures>0 && owner.opens==owner.closes,"read failure retires every opened input, retaining originals");
			}
			manager.close();check(!owner.texture.data.disposed,"manager never owns streamed original storage");owner.texture.dispose();retained.dispose();
		}
		var first=new StreamedOwner(true),second=new StreamedOwner(true,8),options=opts(),manager=new ResidencyCoordinator(options),context=new ResidencyPreparationFixture();
		for(i in 0...20){manager.observeTexture(first.texture);manager.observeTexture(second.texture);manager.advance(i*.1,true,4096,context,context,context);}
		check(manager.stats.promoted==0 && manager.stats.lastCpuCopyBytes==0 && context.allocations==0 && first.opens==0 && second.opens==0,"mixed-size GPU-only RGBA streams never enter CPU tree packing");
		manager.close();first.texture.dispose();second.texture.dispose();
		var oversized=new StreamedOwner(true,16385);
		check(!context.supportsTextureArraySource(oversized.texture.data),"one reload row must fit the existing shared 64 KiB strip");oversized.texture.dispose();
		var evidenceOwners=[new StreamedOwner(true),new StreamedOwner(true)],model=new gxe.assets._internal.ResidencyCostModel(opts());
		var evidence=[for(owner in evidenceOwners)owner.texture.data];
		for(frame in 1...3){model.beginFrame(frame,frame*.1);check(model.observe("reload-evidence",evidence,1,1),"real ordered capacity evidence accepts reloadable raw sources");}
		check(model.hasBenefit(evidence[0]) && model.hasBenefit(evidence[1]),"confirmed reload evidence is useful before revocation");
		evidenceOwners[0].live=false;
		check(!model.hasBenefit(evidence[0]) && !model.hasBenefit(evidence[1]),"revoking one raw lease invalidates its complete witnessed window without waiting for a frame");
		for(owner in evidenceOwners)owner.texture.dispose();
		trace('StreamedTextureResidencySmoke: $checks checks passed');
	}
}

@:access(gx.textures.TextureData)
private class StreamedOwner {
	public var live=true;
	public var fail=false;
	public var texture:Texture;
	public var opens=0;
	public var closes=0;
	public var payloadRead=0;
	public var raw:Bool;
	public var width:Int;
	public function new(raw:Bool=false,width:Int=16,withRecipe:Bool=true) {
		this.raw=raw;this.width=width;
		var spec=new TextureUploadSpec(width,16,new TextureOptions(1,false,false),raw ? gx.assets.PackedTextureVariantFamily.RAW : gx.assets.PackedTextureVariantFamily.BC7,raw ? 0 : 0x8E8C);
		var data=new TextureData(width,16,null,false);data.uploadOnly=true;data.uploadSpec=spec;
		if(withRecipe)data.rowSource=new Ktx2TextureRowSource(spec,0,function(ready,failed){opens++;ready(new StreamedInput(this));},function()return live);
		texture=new Texture(data);
	}
}
private class StreamedInput implements IAssetByteSource {
	var owner:StreamedOwner;
	var source:BytesAssetSource;
	var offset:Int;
	var closed=false;
	public var length(get,never):Int;
	function get_length():Int return source.length;
	public var streaming(get,never):Bool;
	function get_streaming():Bool return true;
	public function new(owner:StreamedOwner) {this.owner=owner;source=new BytesAssetSource(owner.raw ? Ktx2Fixture.rgbaColors(owner.width,16) : Ktx2Fixture.bc7Colors(owner.width,16));offset=new gx.textures.Ktx2Reader(source).level(0).offset;}
	public function readAt(at:Int,destination:Bytes,destinationOffset:Int,count:Int):Void {
		if(at>=offset){if(owner.fail)throw "fixture payload read failed";owner.payloadRead+=count;}
		source.readAt(at,destination,destinationOffset,count);
	}
	public function close():Void {if(!closed){closed=true;owner.closes++;source.close();}}
}

private class RetainedOnlyPreparation implements gx.rendering.ITextureArrayPreparationContext {
	public var calls=0;
	public function new(){}
	public function prepareTextureArray(family:gx.textures.TextureArrayFamily,budget:Int,?deadline:Float):gx.textures.TextureArrayPreparationStep {calls++;throw "Legacy CPU-only adapter must not receive GPU-only mixed cohorts.";}
	public function cancelTextureArrayPreparation(family:gx.textures.TextureArrayFamily):Void {}
}
