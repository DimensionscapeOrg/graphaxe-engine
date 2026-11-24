package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Bounces particles off a line, from either side: a floor, a wall.
 */
class BounceOffLine extends ParticleAction
{
	/** How far off the line a particle at rest is kept, in pixels. */
	private static inline var SKIN:Float = 0.01;

	/** The line's ends, about the effect's source. */
	public var x1:Float;
	public var y1:Float;
	public var x2:Float;
	public var y2:Float;
	/** How much of their speed they keep off it: 1 all, 0 none. */
	public var bounce:Float;
	/** How much of their speed along it they lose each time: 0 none, 1 all. */
	public var friction:Float;

	public function new(x1:Float, y1:Float, x2:Float, y2:Float, bounce:Float = 0.5, friction:Float = 0.0)
	{
		super(ParticleStage.PLACE);
		this.x1 = x1;
		this.y1 = y1;
		this.x2 = x2;
		this.y2 = y2;
		this.bounce = bounce;
		this.friction = friction;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var alongX = x2 - x1, alongY = y2 - y1;
		var length = Math.sqrt(alongX * alongX + alongY * alongY);
		if (length <= 0.0) return;
		alongX /= length;
		alongY /= length;
		var fromX = simulation.effect.sourceX + x1, fromY = simulation.effect.sourceY + y1;
		var x = simulation.x, y = simulation.y, velocityX = simulation.velocityX, velocityY = simulation.velocityY;
		for (index in 0...simulation.count)
		{
			// How far off the line it is, to one side or the other, now and at the start of the step
			var dx = x[index] - fromX, dy = y[index] - fromY;
			var vx = velocityX[index], vy = velocityY[index];
			var into = vy * alongX - vx * alongY;
			var off = dy * alongX - dx * alongY;
			var was = off - into * step;
			if (off * was >= 0.0) continue;
			var along = dx * alongX + dy * alongY;
			if (along < 0.0 || along > length) continue;

			// Back to the side it came from, and just off the line, so one at rest doesn't fall through
			var rebound = Math.max(Math.abs(off) * bounce, SKIN);
			var back = off - (was < 0.0 ? -rebound : rebound);
			x[index] += alongY * back;
			y[index] -= alongX * back;
			var slide = (vx * alongX + vy * alongY) * (1.0 - friction);
			into *= -bounce;
			velocityX[index] = alongX * slide - alongY * into;
			velocityY[index] = alongY * slide + alongX * into;
		}
	}
}
