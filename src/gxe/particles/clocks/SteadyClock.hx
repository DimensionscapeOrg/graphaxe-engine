package gxe.particles.clocks;

import gxe.particles.ParticleSimulation;

/**
 * So many particles a second.
 */
class SteadyClock extends ParticleClock
{
	/** How many a second. */
	public var rate:Float;
	/** How many seconds it goes on for; 0 is until the effect is stopped. */
	public var duration:Float;

	/**
	 * Creates a steady clock.
	 *
	 * @param rate How many a second.
	 * @param duration How many seconds it goes on for; 0 is until the effect is stopped.
	 */
	public function new(rate:Float, duration:Float = 0.0)
	{
		this.rate = rate;
		this.duration = duration;
		spreads = true;
	}

	/** @inheritDoc */
	public function births(simulation:ParticleSimulation, step:Float):Int
	{
		var from = Math.max(simulation.time, delay), to = simulation.time + step;
		if (duration > 0.0) to = Math.min(to, delay + duration);
		if (to <= from) return 0;
		simulation.owed += (to - from) * rate * simulation.density;
		var born = Std.int(simulation.owed);
		simulation.owed -= born;
		return born;
	}

	/** @inheritDoc */
	public function finished(simulation:ParticleSimulation):Bool
	{
		return duration > 0.0 && simulation.time >= delay + duration;
	}

	/** @inheritDoc */
	public function most(life:Float):Int
	{
		return Math.ceil(rate * (duration > 0.0 ? Math.min(life, duration) : life)) + 1;
	}
}
