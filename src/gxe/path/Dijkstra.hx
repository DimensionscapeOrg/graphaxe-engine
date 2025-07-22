package gxe.path;

/**
 * Dijkstra search convenience wrapper built on the shared A* core with a zero
 * heuristic.
 */
class Dijkstra
{
	public static inline function find(graph:IPathGraph, startNodeId:Int, goalNodeId:Int, ?out:PathResult):PathResult
	{
		return AStar.findDijkstra(graph, startNodeId, goalNodeId, out);
	}
}
