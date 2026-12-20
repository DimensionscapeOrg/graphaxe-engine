package;

import gxe.path.AStar;
import gxe.path.Dijkstra;
import gxe.path.nav.NavGraph3D;
import gxe.utils.Random;

/**
	A* finds a cheapest path, as Dijkstra's search does, whatever the connections of a graph cost. Run with
	`-cp tests -lib graphaxe-engine -main PathSmoke` on Neko.
**/
class PathSmoke
{
	public static function main():Void
	{
		aShortcut();
		aGraphThatChanges();
		anyGraph();
		Sys.println("PathSmoke: passed");
	}

	/** A detour over a conveyor, say, that costs less than its length. **/
	static function aShortcut():Void
	{
		var graph = new NavGraph3D();
		var start = graph.addNode(0.0, 0.0, 0.0);
		var goal = graph.addNode(100.0, 0.0, 0.0);
		var conveyor = graph.addNode(0.0, 50.0, 0.0);
		graph.connect(start, goal);
		check(graph.estimateTraversalCost(start, goal) == 100.0, "costs that are distances are estimated as such");
		graph.connect(start, conveyor, true, 1.0);
		graph.connect(conveyor, goal, true, 1.0);
		var path = AStar.find(graph, start, goal);
		check(path.found && path.totalCost == 2.0 && path.nodes.length == 3, "the detour is cheaper: " + path.totalCost);
	}

	static function aGraphThatChanges():Void
	{
		var graph = new NavGraph3D();
		var start = graph.addNode(0.0, 0.0, 0.0);
		var goal = graph.addNode(100.0, 0.0, 0.0);
		var other = graph.addNode(0.0, 10.0, 0.0);
		graph.connect(start, goal, true, 110.0);
		graph.connect(start, other, true, 50.0);
		graph.connect(other, goal, true, 50.0 + 1.0);
		// Costs stay what they were set to, so moving a node away makes its connections cheap for their length
		graph.setNodePosition(other, 0.0, 5000.0, 0.0);
		check(AStar.find(graph, start, goal).totalCost == 101.0, "moving a node: " + AStar.find(graph, start, goal).totalCost);

		graph.connect(start, goal, true, 0.0);
		check(AStar.find(graph, start, goal).totalCost == 0.0, "a connection for nothing");
		graph.disconnect(start, goal);
		graph.setNodeEnabled(other, false);
		check(graph.estimateTraversalCost(start, goal) == 100.0, "what can't be walked doesn't count: " + graph.estimateTraversalCost(start, goal));
		graph.setNodeEnabled(other, true);
		check(AStar.find(graph, start, goal).totalCost == 101.0, "until it can: " + AStar.find(graph, start, goal).totalCost);
	}

	static function anyGraph():Void
	{
		var random = new Random(3);
		for (round in 0...200)
		{
			var graph = new NavGraph3D();
			var count = random.int(3, 14);
			for (_ in 0...count) graph.addNode(random.float(-50.0, 50.0), random.float(-50.0, 50.0), random.float(-50.0, 50.0));
			for (_ in 0...count * 2)
			{
				graph.connect(random.int(0, count - 1), random.int(0, count - 1), random.bool(), random.bool() ? -1.0 : random.float(0.0, 100.0));
			}
			var cheapest = Dijkstra.find(graph, 0, count - 1);
			var found = AStar.find(graph, 0, count - 1);
			check(found.found == cheapest.found && Math.abs(found.totalCost - cheapest.totalCost) < 1e-6,
				'graph $round: ${found.totalCost}, not ${cheapest.totalCost}');
		}
	}

	static function check(condition:Bool, label:String):Void
	{
		if (!condition) throw label;
	}
}
