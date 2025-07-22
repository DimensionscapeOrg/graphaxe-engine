package gxe.path;

/**
 * Array-backed A* search for compact integer-node graphs.
 */
class AStar
{
	public static function find(graph:IPathGraph, startNodeId:Int, goalNodeId:Int, ?out:PathResult):PathResult
	{
		return run(graph, startNodeId, goalNodeId, true, out);
	}

	public static function findDijkstra(graph:IPathGraph, startNodeId:Int, goalNodeId:Int, ?out:PathResult):PathResult
	{
		return run(graph, startNodeId, goalNodeId, false, out);
	}

	private static function run(graph:IPathGraph, startNodeId:Int, goalNodeId:Int, useHeuristic:Bool, ?out:PathResult):PathResult
	{
		var result = out != null ? out.reset() : new PathResult();
		if (graph == null) return result;

		var numNodes = graph.numNodes;
		if (numNodes <= 0) return result;
		if (startNodeId < 0 || startNodeId >= numNodes || goalNodeId < 0 || goalNodeId >= numNodes) return result;
		if (!graph.isTraversable(startNodeId) || !graph.isTraversable(goalNodeId)) return result;

		var gScore = createFloatArray(numNodes, Math.POSITIVE_INFINITY);
		var fScore = createFloatArray(numNodes, Math.POSITIVE_INFINITY);
		var cameFrom = createIntArray(numNodes, -1);
		var closed = createBoolArray(numNodes, false);
		var openSet = new AStarOpenSet();
		var neighborIds:Array<Int> = [];
		var visitedNodes = 0;

		gScore[startNodeId] = 0.0;
		fScore[startNodeId] = useHeuristic ? graph.estimateTraversalCost(startNodeId, goalNodeId) : 0.0;
		openSet.push(startNodeId, fScore[startNodeId]);

		while (!openSet.isEmpty())
		{
			var current = openSet.pop();
			var currentNodeId = current.nodeId;
			if (currentNodeId < 0) break;
			if (closed[currentNodeId]) continue;
			if (current.priority > fScore[currentNodeId]) continue;

			visitedNodes++;
			if (currentNodeId == goalNodeId)
			{
				return result.setTo(true, reconstructPath(cameFrom, startNodeId, goalNodeId), gScore[goalNodeId], visitedNodes);
			}

			closed[currentNodeId] = true;
			neighborIds.resize(0);
			graph.collectNeighbors(currentNodeId, neighborIds);

			for (neighborNodeId in neighborIds)
			{
				if (neighborNodeId < 0 || neighborNodeId >= numNodes) continue;
				if (closed[neighborNodeId] || !graph.isTraversable(neighborNodeId)) continue;

				var traversalCost = graph.getTraversalCost(currentNodeId, neighborNodeId);
				if (traversalCost < 0.0) continue;

				var tentativeCost = gScore[currentNodeId] + traversalCost;
				if (tentativeCost >= gScore[neighborNodeId]) continue;

				cameFrom[neighborNodeId] = currentNodeId;
				gScore[neighborNodeId] = tentativeCost;
				var priority = tentativeCost + (useHeuristic ? graph.estimateTraversalCost(neighborNodeId, goalNodeId) : 0.0);
				fScore[neighborNodeId] = priority;
				openSet.push(neighborNodeId, priority);
			}
		}

		return result.setTo(false, null, 0.0, visitedNodes);
	}

	private static function reconstructPath(cameFrom:Array<Int>, startNodeId:Int, goalNodeId:Int):Array<Int>
	{
		var nodes:Array<Int> = [];
		var currentNodeId = goalNodeId;

		while (currentNodeId >= 0)
		{
			nodes.push(currentNodeId);
			if (currentNodeId == startNodeId) break;
			currentNodeId = cameFrom[currentNodeId];
		}

		nodes.reverse();
		return nodes;
	}

	private static function createFloatArray(length:Int, initialValue:Float):Array<Float>
	{
		var values:Array<Float> = [];
		for (_ in 0...length)
		{
			values.push(initialValue);
		}
		return values;
	}

	private static function createIntArray(length:Int, initialValue:Int):Array<Int>
	{
		var values:Array<Int> = [];
		for (_ in 0...length)
		{
			values.push(initialValue);
		}
		return values;
	}

	private static function createBoolArray(length:Int, initialValue:Bool):Array<Bool>
	{
		var values:Array<Bool> = [];
		for (_ in 0...length)
		{
			values.push(initialValue);
		}
		return values;
	}
}

private typedef AStarOpenEntry =
{
	var nodeId:Int;
	var priority:Float;
}

private class AStarOpenSet
{
	private var nodeIds:Array<Int> = [];
	private var priorities:Array<Float> = [];

	public function new() {}

	public inline function isEmpty():Bool
	{
		return nodeIds.length == 0;
	}

	public function push(nodeId:Int, priority:Float):Void
	{
		var index = nodeIds.length;
		nodeIds.push(nodeId);
		priorities.push(priority);

		while (index > 0)
		{
			var parentIndex = (index - 1) >> 1;
			if (priorities[parentIndex] <= priority) break;
			swap(index, parentIndex);
			index = parentIndex;
		}
	}

	public function pop():AStarOpenEntry
	{
		if (nodeIds.length == 0)
		{
			return { nodeId: -1, priority: 0.0 };
		}

		var firstNodeId = nodeIds[0];
		var firstPriority = priorities[0];
		var lastIndex = nodeIds.length - 1;

		if (lastIndex == 0)
		{
			nodeIds.pop();
			priorities.pop();
			return { nodeId: firstNodeId, priority: firstPriority };
		}

		nodeIds[0] = nodeIds[lastIndex];
		priorities[0] = priorities[lastIndex];
		nodeIds.pop();
		priorities.pop();

		var index = 0;
		while (true)
		{
			var leftIndex = index * 2 + 1;
			var rightIndex = leftIndex + 1;
			var smallestIndex = index;

			if (leftIndex < nodeIds.length && priorities[leftIndex] < priorities[smallestIndex])
			{
				smallestIndex = leftIndex;
			}
			if (rightIndex < nodeIds.length && priorities[rightIndex] < priorities[smallestIndex])
			{
				smallestIndex = rightIndex;
			}
			if (smallestIndex == index) break;

			swap(index, smallestIndex);
			index = smallestIndex;
		}

		return { nodeId: firstNodeId, priority: firstPriority };
	}

	private inline function swap(a:Int, b:Int):Void
	{
		var nodeId = nodeIds[a];
		nodeIds[a] = nodeIds[b];
		nodeIds[b] = nodeId;

		var priority = priorities[a];
		priorities[a] = priorities[b];
		priorities[b] = priority;
	}
}
