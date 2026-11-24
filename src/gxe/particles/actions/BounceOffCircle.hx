package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Keeps particles out of a circle, bouncing off its edge.
 */
class BounceOffCircle extends ParticleAction
{
	/** The circle's middle, about the effect's source. */
	public var x:Float;
	public var y:Float;
	public var radius:Float;
	/** How much of their speed they keep: 1 all, 0 none. */
	public var bounce:Float;

	public function new(radius:Float, x:Float = 0.0, y:Float = 0.0, bounce:Float = 0.5)
	{
		super(ParticleStage.PLACE);
		this.radius = radius;
		this.x = x;
		this.y = y;
		this.bounce = bounce;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var middleX = simulation.effect.sourceX + x, middleY = simulation.effect.sourceY + y;
		var xs = simulation.x, ys = simulation.y, velocityX = simulation.velocityX, velocityY = simulation.velocityY;
		for (index in 0...simulation.count)
		{
			var dx = xs[index] - middleX, dy = ys[index] - middleY;
			var far = dx * dx + dy * dy;
			if (far >= radius * radius) continue;
			far = Math.sqrt(far);
			// One right on the middle goes up
			var outX = far > 0.0 ? dx / far : 0.0, outY = far > 0.0 ? dy / far : -1.0;
			xs[index] = middleX + outX * radius;
			ys[index] = middleY + outY * radius;
			var into = velocityX[index] * outX + velocityY[index] * outY;
			if (into >= 0.0) continue;
			velocityX[index] -= outX * into * (1.0 + bounce);
			velocityY[index] -= outY * into * (1.0 + bounce);
		}
	}
}
