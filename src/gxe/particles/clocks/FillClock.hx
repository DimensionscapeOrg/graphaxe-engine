package gxe.particles.clocks;

import gxe.particles.ParticleSimulation;

/**
 * Keeps so many particles alive, another born as each ends: weather.
 */
class FillClock extends ParticleClock
{
	/** How many it keeps alive. */
	public var count:Int;

	/**
	 * Creates a clock that keeps so many alive.
	 *
	 * @param count How many.
	 */
	public function new(count:Int)
	{
		this.count = count;
	}

	/** @inheritDoc */
	public function births(simulation:ParticleSimulation, step:Float):Int
	{
		if (simulation.time + step <= delay) return 0;
		var missing = Math.round(count * simulation.density) - simulation.count;
		return missing > 0 ? missing : 0;
	}

	/** @inheritDoc */
	public function finished(simulation:ParticleSimulation):Bool
	{
		return false;
	}

	/** @inheritDoc */
	public function most(life:Float):Int
	{
		return count;
	}
}
