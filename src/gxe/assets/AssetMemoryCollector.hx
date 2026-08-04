package gxe.assets;

import haxe.ds.ObjectMap;
import lime.utils.ArrayBuffer;

/** Collector for one explicit inspection. Object identities deduplicate shared resources.
 * Identities must identify allocations, not names reused between contexts/generations.
 * No GL queries or resource mutations are performed by this collector.
 */
class AssetMemoryCollector {
	public var result(default,null)=new AssetMemoryStats();
	private var sources:ObjectMap<IAssetMemorySource,Bool>=new ObjectMap();
	private var gpu:ObjectMap<Dynamic,Float>=new ObjectMap();
	private var programs:ObjectMap<Dynamic,Bool>=new ObjectMap();
	private var cpu:ObjectMap<Dynamic,Bool>=new ObjectMap();
	public function new(){}
	private static function validateIdentity(identity:Dynamic):Void {
		if(Std.isOfType(identity,String))throw new gx.errors.ArgumentError("Memory allocation identities cannot be strings.");
		switch(Type.typeof(identity)) {
			case TObject,TClass(_):
			default: throw new gx.errors.ArgumentError("Memory allocation identities must be objects, not native numeric names.");
		}
	}
	public function collect(runtime:gx.runtime.GraphaxeRuntime,source:IAssetMemorySource):Void {
		if(source==null || sources.exists(source))return;
		sources.set(source,true);source.collectMemory(runtime,this);
	}
	public function gpuBuffer(identity:Dynamic,allocatedBytes:Float):Void {
		if(identity==null)return;
		validateIdentity(identity);
		if(!Math.isFinite(allocatedBytes) || allocatedBytes<0)
			throw new gx.errors.ArgumentError("Invalid allocated buffer size.");
		if(allocatedBytes==0)return;
		if(gpu.exists(identity)) {
			if(gpu.get(identity)!=allocatedBytes)throw new gx.errors.ArgumentError("Conflicting buffer sizes in memory snapshot.");
			return;
		}
		gpu.set(identity,allocatedBytes);result.gpuBuffers++;result.gpuBufferBytes+=allocatedBytes;
	}
	public function program(identity:Dynamic):Void {
		if(identity==null)return;
		validateIdentity(identity);
		if(programs.exists(identity))return;
		programs.set(identity,true);result.programs++;
	}
	/** Charge the whole backing buffer, not a subview. Source wins over staging attribution. */
	public function cpuBuffer(buffer:ArrayBuffer,source:Bool):Void {
		if(buffer==null || buffer.byteLength==0)return;
		var identity:Dynamic=buffer;
		if(cpu.exists(identity)) {
			if(source && !cpu.get(identity)) {
				cpu.set(identity,true);result.stagingCpuBytes-=buffer.byteLength;result.sourceCpuBytes+=buffer.byteLength;
			}
			return;
		}
		cpu.set(identity,source);
		if(source)result.sourceCpuBytes+=buffer.byteLength;else result.stagingCpuBytes+=buffer.byteLength;
	}
}
