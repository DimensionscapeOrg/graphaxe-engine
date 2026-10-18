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
class StreamedCompressedResidencySmoke {
	static var checks=0;
	static function check(value:Bool,label:String):Void {checks++;if(!value)throw label;}
	static function opts():AssetResidencyOptions {
		var result=new AssetResidencyOptions();result.minimumAgeSeconds=0;result.minimumUsedFrames=1;result.maintenanceMilliseconds=100;
		result.requireBatchBenefitEvidence=false;result.migrationEnabled=false;result.adaptiveUploadBudget=false;result.maxPromotionBytesPerFrame=64;return result;
	}
	static function main():Void {
		for(kind in ["mixed","revoked","read-failed","no-arrays","unsupported"]) {
			var owner=new StreamedOwner(),retained=Texture.fromKtx2Bytes(Ktx2Fixture.bc7Colors(16,16));
			var options=opts(),manager=new ResidencyCoordinator(options),context=new ResidencyPreparationFixture();
			if(kind=="unsupported")context.compressedSupported=false;
			owner.fail=kind=="read-failed";
			for(i in 0...18) {
				manager.observeTexture(owner.texture);manager.observeTexture(retained);
				manager.advance(i*.1,kind!="no-arrays",4096,context,context,context);
				check(manager.stats.lastPreparedUploadBytes<=64,"reload transfer shares the normal hard quota");
				if(kind=="revoked" && owner.payloadRead>0)owner.live=false;
			}
			if(kind=="mixed") {
				check(manager.stats.promoted==2 && manager.stats.residentBytes==512,"retained and streamed single-level blocks share compatible storage");
				check(owner.opens==1 && owner.closes==1 && owner.payloadRead==256,"one independent bounded reload without a retained payload");
				check(owner.texture.data.pixels==null && owner.texture.data.compressed==null,"original remains genuinely GPU-only");
				var memory=manager.inspectMemory(null);check(memory.sourceCpuBytes==256 && memory.managedCpuBytes==0,"only retained peer bytes count as CPU payload");
				owner.live=false;check(!owner.texture.data.placement.valid,"revocation declines a published placement immediately");
			} else {
				check(manager.stats.promoted==0 && manager.stats.pendingPreparationBytes==0,"failed/revoked/unsupported source cannot publish an array");
				if(kind=="no-arrays" || kind=="unsupported")check(owner.opens==0 && context.allocations==0,"unsupported capabilities cannot open inputs or allocate");
				if(kind=="revoked")check(owner.opens==1 && owner.closes==1,"revocation closes an in-progress reader");
				if(kind=="read-failed")check(manager.stats.preparationFailures>0 && owner.opens==owner.closes,"read failure retires every opened input, retaining originals");
			}
			manager.close();check(!owner.texture.data.disposed,"manager never owns streamed original storage");owner.texture.dispose();retained.dispose();
		}
		trace('StreamedCompressedResidencySmoke: $checks checks passed');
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
	public function new() {
		var spec=new TextureUploadSpec(16,16,new TextureOptions(1,false,false),gx.assets.PackedTextureVariantFamily.BC7,0x8E8C);
		var data=new TextureData(16,16,null,false);data.uploadOnly=true;data.uploadSpec=spec;
		data.rowSource=new Ktx2TextureRowSource(spec,0,function(ready,failed){opens++;ready(new StreamedInput(this));},function()return live);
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
	public function new(owner:StreamedOwner) {this.owner=owner;source=new BytesAssetSource(Ktx2Fixture.bc7Colors(16,16));offset=new gx.textures.Ktx2Reader(source).level(0).offset;}
	public function readAt(at:Int,destination:Bytes,destinationOffset:Int,count:Int):Void {
		if(at>=offset){if(owner.fail)throw "fixture payload read failed";owner.payloadRead+=count;}
		source.readAt(at,destination,destinationOffset,count);
	}
	public function close():Void {if(!closed){closed=true;owner.closes++;source.close();}}
}
