package gxe.tile;

import gx.display.TileMap;
import gx.display.TileMapHit;
import gx.display.TileMapLayer;
import gx.math.Rectangle;

/**
 * Gameplay-facing collision helpers for `gx.display.TileMap`.
 *
 * By default a tile is considered solid when its tile id is non-negative. For
 * authored maps with decorative layers, callers should usually pass the
 * collision layer explicitly or provide a custom test.
 */
class TileCollisionUtil
{
	public static inline function isSolidTile(tileId:Int):Bool
	{
		return tileId >= 0;
	}

	public static inline function overlapsGlobalPoint(tileMap:TileMap, globalX:Float, globalY:Float, ?layer:TileMapLayer, ?test:Int->Bool):Bool
	{
		return pickSolidTileAtGlobal(tileMap, globalX, globalY, layer, test) != null;
	}

	public static inline function overlapsLocalPoint(tileMap:TileMap, localX:Float, localY:Float, ?layer:TileMapLayer, ?test:Int->Bool):Bool
	{
		return pickSolidTileAtLocal(tileMap, localX, localY, layer, test) != null;
	}

	public static inline function overlapsGlobalRect(tileMap:TileMap, globalRect:Rectangle, ?layer:TileMapLayer, ?test:Int->Bool):Bool
	{
		return findSolidTileInGlobalRect(tileMap, globalRect, layer, test) != null;
	}

	public static inline function overlapsLocalRect(tileMap:TileMap, localRect:Rectangle, ?layer:TileMapLayer, ?test:Int->Bool):Bool
	{
		return findSolidTileInLocalRect(tileMap, localRect, layer, test) != null;
	}

	public static function pickSolidTileAtGlobal(
		tileMap:TileMap,
		globalX:Float,
		globalY:Float,
		?layer:TileMapLayer,
		?test:Int->Bool,
		?out:TileMapHit
	):TileMapHit
	{
		if (tileMap == null) return null;
		var local = tileMap.globalToLocal(globalX, globalY);
		return pickSolidTileAtLocal(tileMap, local.x, local.y, layer, test, out);
	}

	public static function pickSolidTileAtLocal(
		tileMap:TileMap,
		localX:Float,
		localY:Float,
		?layer:TileMapLayer,
		?test:Int->Bool,
		?out:TileMapHit
	):TileMapHit
	{
		if (tileMap == null) return null;
		var resolvedTest = test != null ? test : isSolidTile;
		var hit = out != null ? out.reset() : new TileMapHit();

		if (layer != null)
		{
			return resolveLayerPointHit(tileMap, layer, localX, localY, resolvedTest, hit);
		}

		var index = tileMap.numLayers - 1;
		while (index >= 0)
		{
			var candidate = tileMap.getLayerAt(index);
			if (candidate != null)
			{
				var result = resolveLayerPointHit(tileMap, candidate, localX, localY, resolvedTest, hit);
				if (result != null) return result;
			}
			index--;
		}

		return null;
	}

	public static function findSolidTileInGlobalRect(
		tileMap:TileMap,
		globalRect:Rectangle,
		?layer:TileMapLayer,
		?test:Int->Bool,
		?out:TileMapHit
	):TileMapHit
	{
		if (tileMap == null || globalRect == null) return null;
		return findSolidTileInLocalRect(tileMap, TileMapUtil.globalRectToLocalBounds(tileMap, globalRect), layer, test, out);
	}

	public static function findSolidTileInLocalRect(
		tileMap:TileMap,
		localRect:Rectangle,
		?layer:TileMapLayer,
		?test:Int->Bool,
		?out:TileMapHit
	):TileMapHit
	{
		if (tileMap == null || localRect == null) return null;
		var resolvedTest = test != null ? test : isSolidTile;
		var hit = out != null ? out.reset() : new TileMapHit();

		if (layer != null)
		{
			return resolveLayerRectHit(tileMap, layer, localRect, resolvedTest, hit);
		}

		var index = tileMap.numLayers - 1;
		while (index >= 0)
		{
			var candidate = tileMap.getLayerAt(index);
			if (candidate != null)
			{
				var result = resolveLayerRectHit(tileMap, candidate, localRect, resolvedTest, hit);
				if (result != null) return result;
			}
			index--;
		}

		return null;
	}

	private static function resolveLayerPointHit(
		tileMap:TileMap,
		layer:TileMapLayer,
		localX:Float,
		localY:Float,
		test:Int->Bool,
		hit:TileMapHit
	):TileMapHit
	{
		var tile = tileMap.localToTile(localX, localY, layer, true);
		var tileX = Std.int(tile.x);
		var tileY = Std.int(tile.y);
		var tileId = layer.getTile(tileX, tileY);
		return test(tileId) ? hit.setTo(layer, tileX, tileY, tileId) : null;
	}

	private static function resolveLayerRectHit(
		tileMap:TileMap,
		layer:TileMapLayer,
		localRect:Rectangle,
		test:Int->Bool,
		hit:TileMapHit
	):TileMapHit
	{
		var tileRange = TileMapUtil.getTileRangeAtLocalRect(tileMap, localRect, layer);
		var startX = Std.int(tileRange.x);
		var startY = Std.int(tileRange.y);
		var endX = startX + Std.int(tileRange.width);
		var endY = startY + Std.int(tileRange.height);

		for (tileY in startY...endY)
		{
			for (tileX in startX...endX)
			{
				var tileId = layer.getTile(tileX, tileY);
				if (test(tileId))
				{
					return hit.setTo(layer, tileX, tileY, tileId);
				}
			}
		}

		return null;
	}
}
