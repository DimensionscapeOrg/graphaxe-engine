package gxe.particles.clocks;

import gxe.particles.ParticleSimulation;

/**
 * When an emitter's particles are born. A clock keeps no time of its own, since every copy of an effect shares it:
 * it reads `simulation.time`.
 */
abstract class ParticleClock
{
	/** How many seconds it waits before it begins. */
	public var delay:Float = 0.0;

	/** Whether the particles born in a step are spread along it, rather than all born as it ends. */
	public var spreads(default, null):Bool = false;

	/** How many are born in the next `step` seconds, starting at `simulation.time`. */
	public abstract function births(simulation:ParticleSimulation, step:Float):Int;

	/** Whether no more will be born. */
	public abstract function finished(simulation:ParticleSimulation):Bool;

	/** The most alive at once, when each lives up to `life` seconds. */
	public abstract function most(life:Float):Int;
}
