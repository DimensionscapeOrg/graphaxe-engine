package gxe.path;

/**
 * Compact integer-node graph contract for pathfinding.
 *
 * Nodes are expected to use contiguous ids in the range `0...numNodes` so the
 * search core can use array-backed bookkeeping instead of maps.
 */
interface IPathGraph
{
	/** Total number of addressable nodes in the graph. */
	public var numNodes(get, never):Int;

	/** Returns whether the node may be entered by the pathfinder. */
	public function isTraversable(nodeId:Int):Bool;

	/** Appends neighbors for one node into `out` and returns it for reuse. */
	public function collectNeighbors(nodeId:Int, out:Array<Int>):Array<Int>;

	/** Returns traversal cost between two connected nodes. */
	public function getTraversalCost(fromNodeId:Int, toNodeId:Int):Float;

	/** Returns the estimated remaining cost from a node to the goal node. */
	public function estimateTraversalCost(fromNodeId:Int, goalNodeId:Int):Float;
}
