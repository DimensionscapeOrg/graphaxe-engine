package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Pulls every particle the same way, whatever its mass.
 */
class Gravity extends ParticleAction
{
	/** How fast particles speed up, in pixels a second each second. */
	public var x:Float;
	public var y:Float;

	public function new(x:Float, y:Float)
	{
		super(ParticleStage.FORCE);
		this.x = x;
		this.y = y;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var velocityX = simulation.velocityX, velocityY = simulation.velocityY;
		var addX = x * step, addY = y * step;
		for (index in 0...simulation.count)
		{
			velocityX[index] += addX;
			velocityY[index] += addY;
		}
	}
}
