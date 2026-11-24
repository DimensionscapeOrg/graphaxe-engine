package gxe.particles.actions;

import gx.errors.ArgumentError;
import gx.math.Point;
import gxe.particles.ParticleSimulation;

/**
 * Steers each particle along a path, from one point to the next.
 */
class FollowPath extends ParticleAction
{
	/** The path's points, about the effect's source. */
	public var points:Array<Point>;
	/** How fast particles go along it, in pixels a second. */
	public var speed:Float;
	/** How hard they steer: low swings wide, high turns sharp. */
	public var steer:Float;
	/** How near a point they come before they turn for the next. */
	public var near:Float;
	/** Whether they go round again from the last point to the first. */
	public var loop:Bool;

	public function new(points:Array<Point>, speed:Float, steer:Float = 4.0, near:Float = 12.0, loop:Bool = false)
	{
		super(ParticleStage.FORCE);
		if (points == null || points.length == 0) throw new ArgumentError("A path needs at least one point.");
		this.points = points;
		this.speed = speed;
		this.steer = steer;
		this.near = near;
		this.loop = loop;
		// Which point each is making for
		memory = 1;
	}

	/** @inheritDoc */
	override public function born(simulation:ParticleSimulation, first:Int, end:Int):Void
	{
		var next = simulation.memory(this);
		for (index in first...end) next[index] = 0.0;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var x = simulation.x, y = simulation.y, velocityX = simulation.velocityX, velocityY = simulation.velocityY;
		var next = simulation.memory(this);
		var sourceX = simulation.effect.sourceX, sourceY = simulation.effect.sourceY;
		var turn = 1.0 - Math.exp(-steer * step);
		for (index in 0...simulation.count)
		{
			var making = Std.int(next[index]);
			// Past the end of the path, it goes on the way it was
			if (making >= points.length) continue;
			var dx = sourceX + points[making].x - x[index], dy = sourceY + points[making].y - y[index];
			var far = Math.sqrt(dx * dx + dy * dy);
			if (far <= near)
			{
				next[index] = loop ? (making + 1) % points.length : making + 1;
				continue;
			}
			velocityX[index] += (dx / far * speed - velocityX[index]) * turn;
			velocityY[index] += (dy / far * speed - velocityY[index]) * turn;
		}
	}
}
