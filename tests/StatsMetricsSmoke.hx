package;

import gx.core.IStatsProvider;
import gx.core.StatsDisplay;
import gx.core.StatsRow;
import gx.display.Sprite;
import gx.display.Stage;
import gx.runtime.GraphaxeRuntime;
import gxe.rendering.RenderStats3D;
import gxe.rendering.StatsProvider3D;

private class SampleStatsProvider implements IStatsProvider {
	public var active:Bool = false;
	public var changes:Int = 0;
	public var rows:Array<StatsRow> = [new StatsRow("extra:", "42")];
	public function new() {}
	public function setActive(value:Bool):Void { if (active != value) changes++; active = value; }
	public function getRows():Array<StatsRow> return rows;
}

@:access(gx.core.StatsDisplay)
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.rendering.StatsProvider3D)
class StatsMetricsSmoke {
	static function check(ok:Bool, message:String):Void { if (!ok) throw message; }
	static function tick(stage:Stage):Void { stage.advanceEnterFrame(.001); stage.advanceRender(); }
	static function runtime():GraphaxeRuntime {
		var result:GraphaxeRuntime = Type.createEmptyInstance(GraphaxeRuntime);
		result.renderFrameIndex = 10; result.mainRenderWorkActive = true; result.explicitRenderDepth = 0;
		return result;
	}
	static function main():Void {
		var display = new StatsDisplay(), provider = new SampleStatsProvider();
		var originalHeight = display.height;
		display.addProvider(provider); display.addProvider(provider);
		check(display.providers.length == 1 && !provider.active, "Detached panel and duplicate registration");
		check(display.height == originalHeight + 10 && display.labels.text.indexOf("extra:") >= 0 && display.values.text.indexOf("42") >= 0, "Rows and panel expand together");
		var stage = new Stage(800,600), parent = new Sprite(); stage.addChild(parent); parent.addChild(display);
		check(provider.active, "Attachment starts counters");
		display.visible = false; tick(stage); check(!provider.active, "Hidden panel releases counters");
		display.visible = true; tick(stage); check(provider.active, "Showing restarts counters");
		parent.visible = false; tick(stage); check(!provider.active, "Hidden ancestor releases counters");
		parent.visible = true; tick(stage);
		parent.removeChild(display); check(!provider.active, "Detaching releases counters immediately");
		display.removeProvider(provider); check(display.height == originalHeight, "Removing rows restores panel size");
		parent.addChild(display); display.addProvider(provider); display.dispose(); check(!provider.active, "Dispose releases provider"); stage.dispose();

		var firstRuntime = runtime(), secondRuntime = runtime();
		var first = new StatsProvider3D(firstRuntime), observer = new StatsProvider3D(firstRuntime), second = new StatsProvider3D(secondRuntime);
		check(first.getRows()[0].value == "-" && RenderStats3D.forRuntime(firstRuntime) == null, "Inactive collection is absent");
		first.setActive(true); first.setActive(true); observer.setActive(true); second.setActive(true);
		var counters = RenderStats3D.forRuntime(firstRuntime), isolated = RenderStats3D.forRuntime(secondRuntime);
		check(counters != isolated && first.stats == observer.stats, "Runtime isolation and shared collector");
		counters.beginFrame(10); counters.recordDraw(6); counters.recordUpload(1024); counters.recordCpu(125);
		counters.beginFrame(10); counters.recordDraw(9); counters.recordCpu(75);
		check(counters.draws == 2 && counters.meshes == 2 && counters.triangles == 5 && counters.uploadBytes == 1024 && counters.cpuUs == 200, "Multiple views accumulate without resetting frame");
		check(first.getRows()[3].value == "1.0" && first.getRows()[4].value == "0.200", "Explicit units and formatted CPU time");
		firstRuntime.renderFrameIndex++;
		check(first.getRows()[0].value == "0", "Cached/hidden views never report stale draws");
		counters.beginFrame(11); check(counters.draws == 0 && counters.uploadBytes == 0 && counters.cpuUs == 0, "Next frame resets all counts");
		firstRuntime.explicitRenderDepth = 1; check(RenderStats3D.forRuntime(firstRuntime) == null, "Explicit offscreen capture excluded"); firstRuntime.explicitRenderDepth = 0;
		first.setActive(false); first.setActive(false); check(RenderStats3D.forRuntime(firstRuntime) == counters, "One observer keeps counters alive");
		observer.setActive(false); check(RenderStats3D.forRuntime(firstRuntime) == null, "Final observer removes collector"); second.setActive(false);
		first.setActive(true); check(first.stats != counters, "Reactivation cannot leak old frame statistics"); first.setActive(false);
		#if sys Sys.println("PASS stats provider rows, lifecycle, runtime isolation, frame aggregation and release"); #else trace("PASS stats providers"); #end
	}
}
