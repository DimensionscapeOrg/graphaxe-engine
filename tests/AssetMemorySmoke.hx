package;

import gxe.assets.AssetMemoryCollector;
import gxe.assets.IAssetMemorySource;
import lime.utils.Float32Array;

class AssetMemorySmoke {
	static var checks=0;
	static function check(value:Bool,label:String):Void {checks++;if(!value)throw label;}
	static function main():Void {
		var collector=new AssetMemoryCollector(),buffer=new Float32Array(16),gpu={},program={};
		collector.cpuBuffer(buffer.buffer,false);
		collector.cpuBuffer(buffer.subarray(4,8).buffer,false);
		check(collector.result.stagingCpuBytes==64,"Subview retains one complete backing allocation");
		collector.cpuBuffer(buffer.buffer,true);collector.cpuBuffer(buffer.buffer,false);
		check(collector.result.stagingCpuBytes==0 && collector.result.sourceCpuBytes==64,"Source attribution wins independent of order");
		collector.gpuBuffer(gpu,256);collector.gpuBuffer(gpu,256);
		collector.program(program);collector.program(program);
		check(collector.result.gpuBufferBytes==256 && collector.result.gpuBuffers==1 && collector.result.programs==1,"Shared identities count once");
		collector.gpuBuffer({},128);
		collector.gpuBuffer({},0);
		check(collector.result.gpuBufferBytes==384 && collector.result.gpuBuffers==2,"Distinct GPU copies count independently");
		var source=new MemorySource();collector.collect(null,source);collector.collect(null,source);
		check(source.calls==1,"Repeated source inspection is deduplicated within one snapshot");
		new AssetMemoryCollector().collect(null,source);
		check(source.calls==2,"Fresh snapshots collect current values again");
		var invalid=false;try collector.gpuBuffer(gpu,255)catch(_:gx.errors.ArgumentError)invalid=true;
		check(invalid,"Conflicting allocation reports are not silently accepted");
		invalid=false;try collector.gpuBuffer(7,256)catch(_:gx.errors.ArgumentError)invalid=true;
		check(invalid,"Numeric native names cannot collide across contexts");
		invalid=false;try collector.program("7")catch(_:gx.errors.ArgumentError)invalid=true;
		check(invalid,"Program identities must be allocation objects");
		for(size in [-1.,Math.NaN,Math.POSITIVE_INFINITY]) {
			invalid=false;try collector.gpuBuffer({},size)catch(_:gx.errors.ArgumentError)invalid=true;
			check(invalid,"Invalid allocation sizes rejected");
		}
		collector.gpuBuffer(null,100);collector.program(null);collector.cpuBuffer(null,true);collector.collect(null,null);
		check(collector.result.gpuBufferBytes==384,"Missing allocations do not manufacture usage");
		var options=new gxe.assets.AssetResidencyOptions();options.maxMemorySources=0;
		invalid=false;try options.validate()catch(_:gx.errors.ArgumentError)invalid=true;
		check(invalid,"Registration bounds validated");
		trace('AssetMemorySmoke: $checks checks passed');
	}
}

private class MemorySource implements IAssetMemorySource {
	public var calls=0;
	public function new(){}
	public function collectMemory(runtime:gx.runtime.GraphaxeRuntime,collector:AssetMemoryCollector):Void calls++;
}
