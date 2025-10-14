package gxe.rendering;

import gx.core.IStatsProvider;
import gx.core.StatsRow;
import gx.runtime.GraphaxeRuntime;

/** Append Basic3DRenderer frame counters to any core StatsDisplay; no tracing required. */
class StatsProvider3D implements IStatsProvider {
	private var runtime:GraphaxeRuntime;
	private var stats:RenderStats3D;
	private var rows:Array<StatsRow> = [new StatsRow("3D calls:"), new StatsRow("3D meshes:"),
		new StatsRow("3D tris:"), new StatsRow("3D upKB:"), new StatsRow("3D cpu ms:")];
	public function new(runtime:GraphaxeRuntime) {
		if (runtime == null) throw "StatsProvider3D requires a runtime";
		this.runtime = runtime;
	}
	public function setActive(active:Bool):Void {
		if (active == (stats != null)) return;
		if (active) stats = RenderStats3D.acquire(runtime);
		else { RenderStats3D.release(runtime); stats = null; }
	}
	public function getRows():Array<StatsRow> {
		if (stats == null) { for (row in rows) row.value = "-"; return rows; }
		var current = stats.frame == runtime.renderFrameIndex;
		rows[0].value = Std.string(current ? stats.draws : 0);
		rows[1].value = Std.string(current ? stats.meshes : 0);
		rows[2].value = Std.string(current ? stats.triangles : 0);
		rows[3].value = fixed(current ? stats.uploadBytes / 1024 : 0, 1);
		rows[4].value = fixed(current ? stats.cpuUs / 1000 : 0, 3);
		return rows;
	}
	private static function fixed(value:Float, decimals:Int):String {
		var text = Std.string(Math.round(value * Math.pow(10, decimals)) / Math.pow(10, decimals));
		if (text.indexOf(".") < 0) text += ".";
		while (text.length - text.indexOf(".") - 1 < decimals) text += "0";
		return text;
	}
}
