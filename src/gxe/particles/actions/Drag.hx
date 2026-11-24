package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Slows particles to a stop, or to the wind with a {@link Wind} action. With {@link Gravity}, they fall no faster than
 * gravity over drag.
 */
class Drag extends ParticleAction
{
	/** How hard: the higher, the sooner they stop. At 1 they lose about two thirds of their speed each second. */
	public var amount:Float;

	public function new(amount:Float)
	{
		super(ParticleStage.FORCE);
		this.amount = amount;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var velocityX = simulation.velocityX, velocityY = simulation.velocityY;
		var airX = simulation.airX, airY = simulation.airY;
		// The same however long the step
		var kept = Math.exp(-amount * step);
		for (index in 0...simulation.count)
		{
			velocityX[index] = airX + (velocityX[index] - airX) * kept;
			velocityY[index] = airY + (velocityY[index] - airY) * kept;
		}
	}
}
