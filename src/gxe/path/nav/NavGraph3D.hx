package gxe.path.nav;

import haxe.ds.IntMap;
import gx.errors.ArgumentError;
import gx.math.Vector3D;
import gxe.path.IPathGraph;

/**
 * Lightweight 3D waypoint graph for A-star and Dijkstra searches.
 */
class NavGraph3D implements IPathGraph
{
	private var edgeCosts:Array<IntMap<Float>> = [];
	private var enabled:Array<Bool> = [];
	private var neighborIds:Array<Array<Int>> = [];
	private var positions:Array<Vector3D> = [];
	/** The least that a unit of distance costs on any connection that can be walked, or -1 while it isn't known. */
	private var leastUnitCost:Float = -1.0;

	public var numNodes(get, never):Int;

	public function new() {}

	public function addNode(x:Float = 0.0, y:Float = 0.0, z:Float = 0.0, w:Float = 0.0):Int
	{
		var nodeId = positions.length;
		positions.push(new Vector3D(x, y, z, w));
		neighborIds.push([]);
		edgeCosts.push(new IntMap());
		enabled.push(true);
		return nodeId;
	}

	public function setNodePosition(nodeId:Int, x:Float, y:Float, z:Float, w:Float = 0.0):Void
	{
		validateNodeId(nodeId);
		positions[nodeId].setTo(x, y, z, w);
		leastUnitCost = -1.0;
	}

	public function getNodePosition(nodeId:Int, ?out:Vector3D):Vector3D
	{
		validateNodeId(nodeId);
		if (out == null) out = new Vector3D();
		return out.copyFrom(positions[nodeId]);
	}

	public function setNodeEnabled(nodeId:Int, value:Bool):Bool
	{
		validateNodeId(nodeId);
		if (enabled[nodeId] != value) leastUnitCost = -1.0;
		enabled[nodeId] = value;
		return value;
	}

	public function connect(nodeA:Int, nodeB:Int, bidirectional:Bool = true, cost:Float = -1.0):Void
	{
		validateNodeId(nodeA);
		validateNodeId(nodeB);
		if (nodeA == nodeB) return;

		var resolvedCost = cost >= 0.0 ? cost : distanceBetween(nodeA, nodeB);
		connectOneWay(nodeA, nodeB, resolvedCost);
		if (bidirectional)
		{
			connectOneWay(nodeB, nodeA, resolvedCost);
		}
	}

	public function disconnect(nodeA:Int, nodeB:Int, bidirectional:Bool = true):Void
	{
		validateNodeId(nodeA);
		validateNodeId(nodeB);
		disconnectOneWay(nodeA, nodeB);
		if (bidirectional)
		{
			disconnectOneWay(nodeB, nodeA);
		}
	}

	public function buildPathPositions(nodeIds:Array<Int>, ?out:Array<Vector3D>):Array<Vector3D>
	{
		if (out == null) out = [];
		out.resize(0);
		if (nodeIds == null) return out;

		for (nodeId in nodeIds)
		{
			validateNodeId(nodeId);
			out.push(positions[nodeId].clone());
		}
		return out;
	}

	public function isTraversable(nodeId:Int):Bool
	{
		return nodeId >= 0 && nodeId < positions.length && enabled[nodeId];
	}

	public function collectNeighbors(nodeId:Int, out:Array<Int>):Array<Int>
	{
		if (out == null) out = [];
		validateNodeId(nodeId);
		for (neighborNodeId in neighborIds[nodeId])
		{
			out.push(neighborNodeId);
		}
		return out;
	}

	public function getTraversalCost(fromNodeId:Int, toNodeId:Int):Float
	{
		validateNodeId(fromNodeId);
		validateNodeId(toNodeId);
		var cost = edgeCosts[fromNodeId].get(toNodeId);
		return cost != null ? cost : distanceBetween(fromNodeId, toNodeId);
	}

	public function estimateTraversalCost(fromNodeId:Int, goalNodeId:Int):Float
	{
		validateNodeId(fromNodeId);
		validateNodeId(goalNodeId);
		// More than a path can cost would have A* pass over the cheapest one
		if (leastUnitCost < 0.0) leastUnitCost = findLeastUnitCost();
		return distanceBetween(fromNodeId, goalNodeId) * leastUnitCost;
	}

	private inline function get_numNodes():Int
	{
		return positions.length;
	}

	private function findLeastUnitCost():Float
	{
		var least = 1.0;
		for (nodeId in 0...positions.length)
		{
			if (!enabled[nodeId]) continue;
			for (neighborId in neighborIds[nodeId])
			{
				var distance = distanceBetween(nodeId, neighborId);
				if (!enabled[neighborId] || distance == 0.0) continue;
				var unitCost = edgeCosts[nodeId].get(neighborId) / distance;
				if (unitCost < least) least = unitCost;
			}
		}
		return least;
	}

	private function connectOneWay(fromNodeId:Int, toNodeId:Int, cost:Float):Void
	{
		if (neighborIds[fromNodeId].indexOf(toNodeId) < 0)
		{
			neighborIds[fromNodeId].push(toNodeId);
		}
		edgeCosts[fromNodeId].set(toNodeId, cost);
		leastUnitCost = -1.0;
	}

	private function disconnectOneWay(fromNodeId:Int, toNodeId:Int):Void
	{
		var neighbors = neighborIds[fromNodeId];
		var index = neighbors.indexOf(toNodeId);
		if (index >= 0)
		{
			neighbors.splice(index, 1);
		}
		edgeCosts[fromNodeId].remove(toNodeId);
		leastUnitCost = -1.0;
	}

	private inline function distanceBetween(nodeA:Int, nodeB:Int):Float
	{
		var a = positions[nodeA];
		var b = positions[nodeB];
		var dx = b.x - a.x;
		var dy = b.y - a.y;
		var dz = b.z - a.z;
		return Math.sqrt(dx * dx + dy * dy + dz * dz);
	}

	private inline function validateNodeId(nodeId:Int):Void
	{
		if (nodeId < 0 || nodeId >= positions.length)
		{
			throw new ArgumentError("NavGraph3D node id is out of range.");
		}
	}
}
