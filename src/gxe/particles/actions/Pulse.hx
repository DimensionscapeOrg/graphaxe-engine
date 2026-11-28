package gxe.particles.actions;

import gxe.particles.ParticleRange;
import gxe.particles.ParticleSimulation;

/**
 * Brightens and dims particles over and over, each in its own time: fireflies, stars, embers.
 */
class Pulse extends ParticleAction
{
	/** How many pulses a second, each particle its own from between the two. */
	public var rate:ParticleRange;
	/** How solid they are at their dimmest, of how solid they were born. Below 0, they are out for part of each pulse: at -1, half of it. */
	public var least:Float;

	public function new(rate:ParticleRange, least:Float = 0.0)
	{
		super(ParticleStage.LOOK);
		this.rate = rate;
		this.least = least;
		changesAlpha = true;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var alpha = simulation.quads.alpha, age = simulation.age, chance = simulation.chance;
		var slowest = rate.min * Math.PI * 2.0, between = (rate.max - rate.min) * Math.PI * 2.0, half = (1.0 - least) * 0.5;
		for (index in 0...simulation.count)
		{
			// The same chance says where in a pulse it begins, many times over, so that two as fast as each other needn't begin together
			var own = chance[index];
			var bright = least + half + half * Math.sin(age[index] * (slowest + between * own) + own * 400.0);
			alpha[index] *= bright > 0.0 ? bright : 0.0;
		}
	}
}
