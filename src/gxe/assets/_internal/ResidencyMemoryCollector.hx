package gxe.assets._internal;

import haxe.ds.ObjectMap;
import haxe.io.Bytes;
import gx.rendering.ITextureMemoryContext;
import gx.rendering.RenderContext;
import gx.textures.TextureData;
import gx.textures.TextureArrayFamily;
import gxe.assets.AssetResidencyMemoryStats;

/** Explicit O(related resources) inspection; never invoked by normal maintenance. */
@:dox(hide)
class ResidencyMemoryCollector {
	public var result(default,null)=new AssetResidencyMemoryStats();
	private var memory:ITextureMemoryContext;
	private var sources:ObjectMap<TextureData,Bool>=new ObjectMap();
	private var sourceFamilies:ObjectMap<TextureArrayFamily,Bool>=new ObjectMap();
	private var backings:ObjectMap<TextureData,Bool>=new ObjectMap();
	private var backingFamilies:ObjectMap<TextureArrayFamily,Bool>=new ObjectMap();
	private var pixels:ObjectMap<Bytes,Bool>=new ObjectMap();
	public function new(context:RenderContext) {
		if(Std.isOfType(context,ITextureMemoryContext)) {
			memory=cast context;result.context=memory.getTextureMemoryStats();
		}
	}
	public function sourcePixels(value:Bytes):Void {
		if(value!=null && !pixels.exists(value)){pixels.set(value,true);result.sourceCpuBytes+=value.length;}
	}
	public function source(data:TextureData):Void {
		if(data==null || sources.exists(data))return;sources.set(data,true);
		sourcePixels(data.pixels);
		if(data.compressed!=null)for(level in data.compressed.levels)if(level!=null)sourcePixels(level.bytes);
		if(memory!=null)result.originalGpuBytes+=memory.getTextureDataMemoryBytes(data);
		var family=data.arrayFamily;
		if(family!=null && !sourceFamilies.exists(family)) {
			sourceFamilies.set(family,true);
			if(memory!=null)result.originalGpuBytes+=memory.getTextureArrayMemoryBytes(family);
			for(i in 0...family.layerCount)source(family.getTextureDataAt(i));
		}
	}
	/** Call after all source buffers have been collected, so borrowed pixels are excluded. */
	public function backing(data:TextureData,pending:Bool):Void {
		if(data==null || backings.exists(data))return;backings.set(data,true);
		if(data.pixels!=null && !pixels.exists(data.pixels)) {
			pixels.set(data.pixels,true);result.managedCpuBytes+=data.pixels.length;
		}
		if(data.compressed!=null)for(level in data.compressed.levels)if(level!=null && level.bytes!=null && !pixels.exists(level.bytes)) {
			pixels.set(level.bytes,true);result.managedCpuBytes+=level.bytes.length;
		}
		if(memory!=null) {
			var bytes=memory.getTextureDataMemoryBytes(data);
			result.managedGpuBytes+=bytes;if(pending)result.pendingManagedGpuBytes+=bytes;
		}
		var family=data.arrayFamily;
		if(family!=null && !backingFamilies.exists(family)) {
			backingFamilies.set(family,true);
			if(memory!=null) {
				var bytes=memory.getTextureArrayMemoryBytes(family);
				result.managedGpuBytes+=bytes;if(pending)result.pendingManagedGpuBytes+=bytes;
			}
			for(i in 0...family.layerCount)backing(family.getTextureDataAt(i),pending);
		}
	}
	public function family(value:TextureArrayFamily,pending:Bool):Void {
		if(value!=null)for(i in 0...value.layerCount)backing(value.getTextureDataAt(i),pending);
	}
	public function replica(value:gx.textures.TextureReplica,pending:Bool):Void {
		if(value==null || value.texture==null)return;
		backing(value.texture.data,pending);
		for(bytes in value.snapshot.bytes)if(bytes!=null && !pixels.exists(bytes)) {
			pixels.set(bytes,true);result.managedCpuBytes+=bytes.length;
		}
	}
}
