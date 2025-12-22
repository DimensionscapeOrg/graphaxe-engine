package gxe.debug;

import gx.display.Stage;
import haxe.ds.ObjectMap;

class Object3DDebugTool
{
	private static var stageOverlays:ObjectMap<Stage, Object3DDebugOverlay> = new ObjectMap();

	public static function toggle(stage:Stage, anchorGlobalX:Float, anchorGlobalY:Float, binding:Object3DDebugBinding):Object3DDebugOverlay
	{
		if (stage == null || binding == null) return null;

		var existing = stageOverlays.get(stage);
		if (existing != null)
		{
			var sameBinding = existing.binding != null && existing.binding.id == binding.id;
			existing.onClosed = null;
			existing.close();
			existing.dispose();
			stageOverlays.remove(stage);
			if (sameBinding) return null;
		}

		var overlay = new Object3DDebugOverlay(binding);
		stageOverlays.set(stage, overlay);
		overlay.onClosed = function():Void
		{
			stageOverlays.remove(stage);
			overlay.onClosed = null;
			overlay.dispose();
		};
		overlay.show(stage, anchorGlobalX, anchorGlobalY);
		return overlay;
	}

	public static function close(stage:Stage):Void
	{
		if (stage == null) return;
		var existing = stageOverlays.get(stage);
		if (existing == null) return;
		existing.onClosed = null;
		existing.close();
		existing.dispose();
		stageOverlays.remove(stage);
	}

	public static function isOpen(stage:Stage, ?bindingId:String):Bool
	{
		if (stage == null) return false;
		var existing = stageOverlays.get(stage);
		if (existing == null || !existing.isOpen()) return false;
		return bindingId == null || (existing.binding != null && existing.binding.id == bindingId);
	}
}
