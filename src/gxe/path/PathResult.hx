package gxe.path;

/**
 * Reusable pathfinding result container.
 */
class PathResult
{
	/** Whether the search found a complete path to the goal. */
	public var found(default, null):Bool = false;
	/** Total traversal cost for the resolved path. */
	public var totalCost(default, null):Float = 0.0;
	/** Number of nodes expanded during the search. */
	public var visitedNodes(default, null):Int = 0;
	/** Ordered node ids from start to goal. */
	public var nodes(default, null):Array<Int>;

	public function new()
	{
		nodes = [];
	}

	public function reset():PathResult
	{
		found = false;
		totalCost = 0.0;
		visitedNodes = 0;
		nodes.resize(0);
		return this;
	}

	public function setTo(found:Bool, pathNodes:Array<Int>, totalCost:Float, visitedNodes:Int):PathResult
	{
		this.found = found;
		this.totalCost = totalCost;
		this.visitedNodes = visitedNodes;
		nodes.resize(0);
		if (pathNodes != null)
		{
			for (nodeId in pathNodes)
			{
				nodes.push(nodeId);
			}
		}
		return this;
	}
}
