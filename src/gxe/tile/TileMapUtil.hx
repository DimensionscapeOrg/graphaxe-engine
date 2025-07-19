package gxe.tile;

import gx.display.TileMap;
import gx.display.TileMapLayer;
import gx.math.Point;
import gx.math.Rectangle;

/**
 * Utility helpers that fill the gameplay-side gaps around `gx.display.TileMap`
 * without duplicating its render-facing API.
 */
class TileMapUtil
{
	private static inline var EDGE_EPSILON:Float = 0.0001;

	public static function globalRectToLocalBounds(tileMap:TileMap, globalRect:Rectangle, ?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		if (tileMap == null || globalRect == null) return out.setTo(0.0, 0.0, 0.0, 0.0);

		var left = Math.min(globalRect.left, globalRect.right);
		var right = Math.max(globalRect.left, globalRect.right);
		var top = Math.min(globalRect.top, globalRect.bottom);
		var bottom = Math.max(globalRect.top, globalRect.bottom);
		if (left == right || top == bottom) return out.setTo(0.0, 0.0, 0.0, 0.0);

		var p0 = tileMap.globalToLocal(left, top);
		var p1 = tileMap.globalToLocal(right, top);
		var p2 = tileMap.globalToLocal(right, bottom);
		var p3 = tileMap.globalToLocal(left, bottom);

		var minX = Math.min(Math.min(p0.x, p1.x), Math.min(p2.x, p3.x));
		var maxX = Math.max(Math.max(p0.x, p1.x), Math.max(p2.x, p3.x));
		var minY = Math.min(Math.min(p0.y, p1.y), Math.min(p2.y, p3.y));
		var maxY = Math.max(Math.max(p0.y, p1.y), Math.max(p2.y, p3.y));

		return out.setTo(minX, minY, maxX - minX, maxY - minY);
	}

	public static inline function tileToLocalCenter(tileMap:TileMap, tileX:Float, tileY:Float, ?layer:TileMapLayer, ?out:Point):Point
	{
		if (tileMap == null)
		{
			if (out == null) out = new Point();
			return out.setTo(0.0, 0.0);
		}

		return tileMap.tileToLocal(tileX + 0.5, tileY + 0.5, layer, out);
	}

	public static inline function tileToGlobalCenter(tileMap:TileMap, tileX:Float, tileY:Float, ?layer:TileMapLayer, ?out:Point):Point
	{
		if (tileMap == null)
		{
			if (out == null) out = new Point();
			return out.setTo(0.0, 0.0);
		}

		return tileMap.tileToGlobal(tileX + 0.5, tileY + 0.5, layer, out);
	}

	public static function getTileRangeAtLocalRect(tileMap:TileMap, localRect:Rectangle, ?layer:TileMapLayer, ?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		if (tileMap == null || localRect == null) return out.setTo(0.0, 0.0, 0.0, 0.0);

		var left = Math.min(localRect.left, localRect.right);
		var right = Math.max(localRect.left, localRect.right);
		var top = Math.min(localRect.top, localRect.bottom);
		var bottom = Math.max(localRect.top, localRect.bottom);
		if (left == right || top == bottom) return out.setTo(0.0, 0.0, 0.0, 0.0);

		var start = tileMap.localToTile(left, top, layer, true);
		var end = tileMap.localToTile(right - EDGE_EPSILON, bottom - EDGE_EPSILON, layer, true);

		var startX = Std.int(start.x);
		var startY = Std.int(start.y);
		var endX = Std.int(end.x);
		var endY = Std.int(end.y);

		if (endX < startX || endY < startY) return out.setTo(0.0, 0.0, 0.0, 0.0);
		return out.setTo(startX, startY, endX - startX + 1, endY - startY + 1);
	}

	public static function getTileRangeAtGlobalRect(tileMap:TileMap, globalRect:Rectangle, ?layer:TileMapLayer, ?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		if (tileMap == null || globalRect == null) return out.setTo(0.0, 0.0, 0.0, 0.0);
		return getTileRangeAtLocalRect(tileMap, globalRectToLocalBounds(tileMap, globalRect), layer, out);
	}
}
