package;

import gx.textures.TextureArrayFamily;
import gx.textures.TextureData;
import gx.textures.TextureArrayPreparationStep;
import gx.textures._internal.TextureArrayPreparation;
import gx.textures._internal.TexturePixelPreparation;
import gx.textures._internal.TextureLayerPreparation;

/** Test adapter only: real row plans and allocation-only acknowledgements, no graphics device. */
class ResidencyPreparationFixture implements gx.rendering.ITextureArraySourcePreparationContext implements gx.rendering.ITexturePreparationContext implements gx.rendering.ITextureArrayRefreshContext implements gx.rendering.ITextureGenerationContext {
	public var compressedSupported:Bool=true;
	public var reloadSupported:Bool=true;
	public function supportsTextureArraySource(data:TextureData):Bool return (!data.isCompressed() || compressedSupported)
		&& (!data.uploadOnly || reloadSupported) && gx.textures.TexturePayloadSnapshot.canBorrow(data)
		&& (!data.uploadOnly || data.uploadSpec.rowBytes<=TextureArrayPreparation.RELOAD_STAGING_BYTES);
	var generation=0;
	public function getTextureGeneration():Int return generation;
	public function invalidate():Void {
		for(plan in arrays)plan.dispose();
		generation++;arrays=new haxe.ds.ObjectMap();pages=new haxe.ds.ObjectMap();
		layers=new haxe.ds.ObjectMap();acknowledged=new haxe.ds.ObjectMap();
	}
	public var calls=0;
	public var allocations=0;
	public var uploads=0;
	public var stalled=false;
	public var onReady:Void->Void;
	var arrays=new haxe.ds.ObjectMap<TextureArrayFamily,TextureArrayPreparation>();
	var pages=new haxe.ds.ObjectMap<TextureData,TexturePixelPreparation>();
	var layers=new haxe.ds.ObjectMap<TextureData,TextureLayerPreparation>();
	var acknowledged=new haxe.ds.ObjectMap<TextureData,Int>();
	var reloadBuffer=haxe.io.Bytes.alloc(TextureArrayPreparation.RELOAD_STAGING_BYTES);
	public function new(){}
	function ready():Void {if(onReady!=null){var callback=onReady;onReady=null;callback();}}
	public function prepareTextureArray(family:TextureArrayFamily,budget:Int,?deadline:Float):TextureArrayPreparationStep {
		calls++;if(stalled)return new TextureArrayPreparationStep(false);
		var plan=arrays.get(family);
		if(plan==null){plan=new TextureArrayPreparation(family);arrays.set(family,plan);allocations++;return new TextureArrayPreparationStep(false,0,plan.byteLength);}
		if(!plan.matches())throw "Fixture array changed";
		var bytes=0,part=plan.next(budget,reloadBuffer,deadline);
		while(part!=null){bytes+=part.byteLength;plan.acknowledge(part);part=plan.next(budget-bytes,reloadBuffer,deadline);}
		if(bytes>0)uploads++;if(plan.complete){for(i in 0...plan.sources.length)if(plan.sources[i]!=null)acknowledged.set(plan.sources[i],plan.revisions[i]);ready();}return new TextureArrayPreparationStep(plan.complete,bytes);
	}
	public function cancelTextureArrayPreparation(family:TextureArrayFamily):Void {var plan=arrays.get(family);if(plan!=null)plan.dispose();arrays.remove(family);}
	public function prepareTextureData(data:TextureData,budget:Int):TextureArrayPreparationStep {
		calls++;if(stalled)return new TextureArrayPreparationStep(false);
		var plan=pages.get(data);
		if(plan==null){pages.set(data,new TexturePixelPreparation(data));allocations++;return new TextureArrayPreparationStep(false,0,data.width*1.0*data.height*4);}
		if(!plan.matches())throw "Fixture page changed";
		var bytes=0,part=plan.next(budget);
		while(part!=null){bytes+=Std.int(part.width*part.height*4);plan.acknowledge(part);part=plan.next(budget-bytes);}
		if(bytes>0)uploads++;if(plan.complete)ready();return new TextureArrayPreparationStep(plan.complete,bytes);
	}
	public function cancelTexturePreparation(data:TextureData):Void {pages.remove(data);}
	public function cancelTextureArrayLayerRefresh(data:TextureData):Void {layers.remove(data);}
	public function refreshTextureArrayLayer(data:TextureData,budget:Int):TextureArrayPreparationStep {
		var plan=layers.get(data);if(plan==null || !plan.matches()){
			var dirty=acknowledged.exists(data) ? @:privateAccess data.__dirtyPixelsSince(acknowledged.get(data)) : null;
			plan=new TextureLayerPreparation(data,dirty!=null ? dirty : new gx.math.Rectangle(0,0,data.width,data.height));layers.set(data,plan);
		}
		var bytes=0,part=plan.next(budget);
		while(part!=null){bytes+=Std.int(part.width*part.height*4);plan.acknowledge(part);part=plan.next(budget-bytes);}
		if(plan.complete){acknowledged.set(data,plan.revision);layers.remove(data);ready();}return new TextureArrayPreparationStep(plan.complete,bytes);
	}
}
