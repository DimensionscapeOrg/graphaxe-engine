package gxe.assets;

import gx.core.IStatsProvider;
import gx.core.StatsRow;

/** Engine residency counters in the existing GX stats panel. No tracing required. */
class StatsProviderAssets implements IStatsProvider {
	private var assets:AssetResidency;
	private var active:Bool = false;
	private var rows = [new StatsRow("Auto assets:"),new StatsRow("Packed KB:"),new StatsRow("Promote KB:"),new StatsRow("Manage ms:")];
	public function new(assets:AssetResidency) { this.assets = assets; }
	public function setActive(value:Bool):Void { active = value; }
	public function getRows():Array<StatsRow> {
		if (!active || assets == null || !assets.enabled) { for (row in rows) row.value = "-"; return rows; }
		var stats = assets.stats;
		rows[0].value = stats.promoted + "/" + stats.tracked;
		rows[1].value = Std.string(Math.round(stats.residentBytes/1024));
		rows[2].value = Std.string(Math.round(stats.lastPromotionBytes/1024));
		rows[3].value = Std.string(Math.round(stats.maintenanceMilliseconds*1000)/1000);
		return rows;
	}
}
