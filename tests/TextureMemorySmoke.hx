package;

import gx.rendering._internal.TextureMemoryLedger;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureReplica;
import gxe.assets._internal.ResidencyMemoryCollector;

class TextureMemorySmoke {
	static var checks=0;
	static function check(value:Bool,label:String):Void {checks++;if(!value)throw label;}
	static function main():Void {
		var ledger=new TextureMemoryLedger(),a={},b={},c={};
		ledger.set(a,0,256);ledger.set(b,1,512);ledger.set(c,2,4096);
		var stats=ledger.snapshot();
		check(stats.totalBytes==4864 && stats.peakBytes==4864,"Independent backing classes");
		check(stats.texture2DBytes==256 && stats.textureArrayBytes==512 && stats.renderTargetBytes==4096,"Raw categories");
		ledger.set(a,0,256);check(ledger.snapshot().allocatedBytes==4864,"Repeated upload is not a new allocation");
		ledger.set(a,0,128);check(ledger.totalBytes==4736 && ledger.snapshot().releasedBytes==256,"Captured old allocation used for resize");
		ledger.remove(b);ledger.remove(b);check(ledger.totalBytes==4224,"Release is idempotent");
		stats.totalBytes=99;check(ledger.totalBytes==4224,"Snapshot is detached");
		ledger.invalidate();stats=ledger.snapshot();
		check(stats.totalBytes==0 && stats.generation==1 && stats.peakBytes==4864,"Context generation clears live storage, preserves peak");
		check(stats.allocatedBytes==stats.releasedBytes,"Lifetime allocation balance after invalidation");
		ledger.set(a,0,256);check(ledger.totalBytes==256 && ledger.snapshot().generation==1,"Recovered storage accounted independently");
		for(bad in [-1.0,Math.NaN,Math.POSITIVE_INFINITY]) {
			var rejected=false;try ledger.set(a,0,bad)catch(_:Dynamic)rejected=true;
			check(rejected && ledger.totalBytes==256,"Invalid allocation cannot corrupt ledger");
		}
		var context=new MemoryContext(),source=Texture.fromColor(8,8,0),peer=Texture.fromColor(8,8,1);
		var family=new TextureArrayFamily("authored");family.addTexture(source);family.addTexture(peer);
		context.dataBytes.set(source.data,256);context.dataBytes.set(peer.data,256);context.familyBytes.set(family,512);
		var replica=new TextureReplica(source.data),replicas=new TextureArrayFamily("managed");replicas.addTexture(replica.texture);
		context.familyBytes.set(replicas,256);
		var page=Texture.fromColor(16,16,2);context.dataBytes.set(page.data,1024);
		var collector=new ResidencyMemoryCollector(context);collector.source(source.data);collector.source(peer.data);
		collector.sourcePixels(source.data.pixels);collector.backing(replica.texture.data,true);collector.backing(page.data,false);
		check(collector.result.originalGpuBytes==1024,"Authored family plus independent originals, each counted once");
		check(collector.result.sourceCpuBytes==512,"Source family and payload CPU buffers deduplicated");
		check(collector.result.managedGpuBytes==1280 && collector.result.pendingManagedGpuBytes==256,"Prepared storage is subset, not extra allocation");
		check(collector.result.managedCpuBytes==1024,"Replica borrows bytes; tree page allocates new bytes");
		collector.family(replicas,true);collector.backing(page.data,false);
		check(collector.result.managedGpuBytes==1280 && collector.result.managedCpuBytes==1024,"Repeated backing inspection does not double count");
		var detached=new ResidencyMemoryCollector(null);detached.source(source.data);detached.backing(replica.texture.data,false);
		check(detached.result.context==null && detached.result.originalGpuBytes==0 && detached.result.sourceCpuBytes==512,"Unavailable GPU accounting stays explicit");
		var oldPixels=source.data.pixels;
		@:privateAccess source.data.__replacePixels(8,8,haxe.io.Bytes.alloc(256),true);
		collector=new ResidencyMemoryCollector(context);collector.source(source.data);collector.backing(replica.texture.data,false);
		check(collector.result.sourceCpuBytes==512 && collector.result.managedCpuBytes==256,"Old borrowed revision retained by replica is still physical CPU memory");
		collector=new ResidencyMemoryCollector(context);collector.source(source.data);collector.sourcePixels(oldPixels);collector.backing(replica.texture.data,false);
		check(collector.result.sourceCpuBytes==768 && collector.result.managedCpuBytes==0,"Preparation source snapshots deduplicate old borrowed revisions");
		ledger.set(c,2,4294967296.0);check(ledger.bytes(c)==4294967296.0,"Raw byte counters do not truncate to signed Int");
		family.dispose();replicas.dispose();replica.dispose();source.dispose();peer.dispose();page.dispose();
		trace("TextureMemorySmoke: "+checks+" checks passed");
	}
}
private class MemoryContext extends gx._internal.lime.rendering.GLRenderContext {
	public var dataBytes=new haxe.ds.ObjectMap<gx.textures.TextureData,Float>();
	public var familyBytes=new haxe.ds.ObjectMap<TextureArrayFamily,Float>();
	public function new(){super();}
	override public function getTextureMemoryStats():gx.rendering.TextureMemoryStats return new gx.rendering.TextureMemoryStats();
	override public function getTextureDataMemoryBytes(data:gx.textures.TextureData):Float return dataBytes.exists(data) ? dataBytes.get(data) : 0;
	override public function getTextureArrayMemoryBytes(family:TextureArrayFamily):Float return familyBytes.exists(family) ? familyBytes.get(family) : 0;
}
