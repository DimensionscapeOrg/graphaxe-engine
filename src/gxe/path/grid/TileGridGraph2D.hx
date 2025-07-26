package gxe.path.grid;

import gx.display.TileMap;
import gx.display.TileMapLayer;
import gx.errors.ArgumentError;
import gx.math.Point;
import gxe.path.IPathGraph;
import gxe.tile.TileMapUtil;

/**
 * Compact tile-grid graph on top of one `gx.display.TileMapLayer`.
 *
 * The graph assumes a fixed rectangular grid window. By default tiles with id
 * `< 0` are considered walkable.
 */
class TileGridGraph2D implements IPathGraph
{
	private static inline var DIAGONAL_COST:Float = 1.4142135623730951;

	public var allowCornerCutting:Bool = false;
	public var allowDiagonals:Bool = false;
	public var firstTileX(default, null):Int;
	public var firstTileY(default, null):Int;
	public var gridHeight(default, null):Int;
	public var gridWidth(default, null):Int;
	public var layer(default, null):TileMapLayer;
	public var numNodes(get, never):Int;
	public var tileMap(default, null):TileMap;
	public var walkableTileTest:Int->Bool;

	public function new(tileMap:TileMap, layer:TileMapLayer, gridWidth:Int, gridHeight:Int, firstTileX:Int = 0, firstTileY:Int = 0)
	{
		if (tileMap == null) throw new ArgumentError("TileGridGraph2D requires a TileMap.");
		if (layer == null) throw new ArgumentError("TileGridGraph2D requires a TileMapLayer.");
		if (gridWidth <= 0 || gridHeight <= 0) throw new ArgumentError("TileGridGraph2D dimensions must be positive.");

		this.tileMap = tileMap;
		this.layer = layer;
		this.gridWidth = gridWidth;
		this.gridHeight = gridHeight;
		this.firstTileX = firstTileX;
		this.firstTileY = firstTileY;
		walkableTileTest = isWalkableTileId;
	}

	public static inline function isWalkableTileId(tileId:Int):Bool
	{
		return tileId < 0;
	}

	public inline function toNodeId(tileX:Int, tileY:Int):Int
	{
		var localX = tileX - firstTileX;
		var localY = tileY - firstTileY;
		if (localX < 0 || localY < 0 || localX >= gridWidth || localY >= gridHeight) return -1;
		return localY * gridWidth + localX;
	}

	public inline function getTileX(nodeId:Int):Int
	{
		return firstTileX + (nodeId % gridWidth);
	}

	public inline function getTileY(nodeId:Int):Int
	{
		return firstTileY + Std.int(nodeId / gridWidth);
	}

	public inline function getTileCenterLocal(nodeId:Int, ?out:Point):Point
	{
		return TileMapUtil.tileToLocalCenter(tileMap, getTileX(nodeId), getTileY(nodeId), layer, out);
	}

	public inline function getTileCenterGlobal(nodeId:Int, ?out:Point):Point
	{
		return TileMapUtil.tileToGlobalCenter(tileMap, getTileX(nodeId), getTileY(nodeId), layer, out);
	}

	public function isTraversable(nodeId:Int):Bool
	{
		if (nodeId < 0 || nodeId >= numNodes) return false;
		return isLocalTileWalkable(nodeId % gridWidth, Std.int(nodeId / gridWidth));
	}

	public function collectNeighbors(nodeId:Int, out:Array<Int>):Array<Int>
	{
		if (out == null) out = [];
		var localX = nodeId % gridWidth;
		var localY = Std.int(nodeId / gridWidth);

		appendCardinalNeighbor(localX - 1, localY, out);
		appendCardinalNeighbor(localX + 1, localY, out);
		appendCardinalNeighbor(localX, localY - 1, out);
		appendCardinalNeighbor(localX, localY + 1, out);

		if (!allowDiagonals) return out;

		appendDiagonalNeighbor(localX - 1, localY - 1, localX - 1, localY, localX, localY - 1, out);
		appendDiagonalNeighbor(localX + 1, localY - 1, localX + 1, localY, localX, localY - 1, out);
		appendDiagonalNeighbor(localX - 1, localY + 1, localX - 1, localY, localX, localY + 1, out);
		appendDiagonalNeighbor(localX + 1, localY + 1, localX + 1, localY, localX, localY + 1, out);
		return out;
	}

	public function getTraversalCost(fromNodeId:Int, toNodeId:Int):Float
	{
		var fromTileX = fromNodeId % gridWidth;
		var fromTileY = Std.int(fromNodeId / gridWidth);
		var toTileX = toNodeId % gridWidth;
		var toTileY = Std.int(toNodeId / gridWidth);
		return fromTileX != toTileX && fromTileY != toTileY ? DIAGONAL_COST : 1.0;
	}

	public function estimateTraversalCost(fromNodeId:Int, goalNodeId:Int):Float
	{
		var dx = Math.abs((fromNodeId % gridWidth) - (goalNodeId % gridWidth));
		var dy = Math.abs(Std.int(fromNodeId / gridWidth) - Std.int(goalNodeId / gridWidth));
		if (!allowDiagonals) return dx + dy;

		var diagonalSteps = Math.min(dx, dy);
		var straightSteps = Math.max(dx, dy) - diagonalSteps;
		return diagonalSteps * DIAGONAL_COST + straightSteps;
	}

	private inline function get_numNodes():Int
	{
		return gridWidth * gridHeight;
	}

	private inline function appendCardinalNeighbor(localX:Int, localY:Int, out:Array<Int>):Void
	{
		if (!isLocalTileWalkable(localX, localY)) return;
		out.push(localY * gridWidth + localX);
	}

	private inline function appendDiagonalNeighbor(localX:Int, localY:Int, adjacentAX:Int, adjacentAY:Int, adjacentBX:Int, adjacentBY:Int, out:Array<Int>):Void
	{
		if (!isLocalTileWalkable(localX, localY)) return;
		if (!allowCornerCutting && (!isLocalTileWalkable(adjacentAX, adjacentAY) || !isLocalTileWalkable(adjacentBX, adjacentBY))) return;
		out.push(localY * gridWidth + localX);
	}

	private inline function isLocalTileWalkable(localX:Int, localY:Int):Bool
	{
		if (localX < 0 || localY < 0 || localX >= gridWidth || localY >= gridHeight) return false;
		return walkableTileTest(layer.getTile(firstTileX + localX, firstTileY + localY));
	}
}
