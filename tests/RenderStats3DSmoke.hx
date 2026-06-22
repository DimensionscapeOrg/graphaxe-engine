package;

import gx.runtime.GraphaxeRuntime;
import gxe.rendering.RenderStats3D;
import gxe.rendering.StatsProvider3D;

/** Collector policy without a GPU; native oracle exercises the actual render boundaries. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.rendering.RenderStats3D)
class RenderStats3DSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function main():Void {
		var runtime=Type.createEmptyInstance(GraphaxeRuntime);
		runtime.mainRenderWorkActive=false;runtime.explicitRenderDepth=0;runtime.renderFrameIndex=7;
		var provider=new StatsProvider3D(runtime),peer=new StatsProvider3D(runtime);
		check(provider.getRows()[0].value=="-" && !RenderStats3D.collectors.exists(runtime),"Inactive providers do not allocate collectors");
		provider.setActive(true);peer.setActive(true);provider.setActive(true);
		var stats=RenderStats3D.collectors.get(runtime);
		check(stats.users==2 && RenderStats3D.forRuntime(runtime)==null,"Shared activation is idempotent and out-of-frame work excluded");
		runtime.mainRenderWorkActive=true;
		check(RenderStats3D.forRuntime(runtime)==stats,"Preparation work can collect before GPU frame activation");
		stats.beginFrame(7);stats.recordDraw(6,3);stats.recordUpload(1024);stats.recordCpu(1500);
		stats.beginFrame(7);stats.recordDraw(3);
		check(provider.getRows()[0].value=="2" && peer.getRows()[1].value=="4" && provider.getRows()[2].value=="7","Views and instancing aggregate once per frame");
		check(provider.getRows()[3].value=="1.0" && provider.getRows()[4].value=="1.500","Actual upload and CPU measurements remain formatted");
		runtime.explicitRenderDepth=2;
		check(RenderStats3D.forRuntime(runtime)==null,"Nested explicit captures cannot add main-frame work");
		runtime.explicitRenderDepth=0;runtime.mainRenderWorkActive=false;
		check(provider.getRows()[0].value=="2","Completed frame remains available during the next update");
		runtime.renderFrameIndex=8;
		check(provider.getRows()[0].value=="0" && provider.getRows()[4].value=="0.000","No-draw frames do not replay stale totals");
		stats.beginFrame(8);check(stats.draws==0 && stats.uploadBytes==0 && stats.cpuUs==0,"New frame clears all counters");
		provider.setActive(false);check(stats.users==1 && RenderStats3D.collectors.exists(runtime),"One provider cannot deactivate its peer");
		peer.setActive(false);peer.setActive(false);
		check(!RenderStats3D.collectors.exists(runtime),"Last provider releases the collector without repeated release");
		trace('RenderStats3DSmoke: $checks checks passed');
	}
}
