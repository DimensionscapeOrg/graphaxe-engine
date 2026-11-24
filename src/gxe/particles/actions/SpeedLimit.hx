package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Keeps particles from going faster than a limit.
 */
class SpeedLimit extends ParticleAction
{
	/** The fastest they go, in pixels a second. */
	public var limit:Float;

	public function new(limit:Float)
	{
		super(ParticleStage.FORCE);
		this.limit = limit;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var velocityX = simulation.velocityX, velocityY = simulation.velocityY;
		var most = limit * limit;
		for (index in 0...simulation.count)
		{
			var vx = velocityX[index], vy = velocityY[index];
			var speed = vx * vx + vy * vy;
			if (speed <= most) continue;
			var kept = limit / Math.sqrt(speed);
			velocityX[index] = vx * kept;
			velocityY[index] = vy * kept;
		}
	}
}
