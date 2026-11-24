package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Jostles each particle at random, each its own way.
 */
class Drift extends ParticleAction
{
	/** How hard, in pixels a second. */
	public var strength:Float;

	public function new(strength:Float)
	{
		super(ParticleStage.FORCE);
		this.strength = strength;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var velocityX = simulation.velocityX, velocityY = simulation.velocityY, mass = simulation.mass, random = simulation.random;
		// Jostling adds up by its square, so this is the same however long the step
		var add = strength * Math.sqrt(step) * 2.0;
		for (index in 0...simulation.count)
		{
			var push = add / mass[index];
			velocityX[index] += (random.float() - 0.5) * push;
			velocityY[index] += (random.float() - 0.5) * push;
		}
	}
}
