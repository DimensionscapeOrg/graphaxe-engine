package gxe.particles.clocks;

import gxe.particles.ParticleRange;
import gxe.particles.ParticleSimulation;

/**
 * So many particles at once, once or again and again.
 */
class BurstClock extends ParticleClock
{
	/** How many in a burst. */
	public var count:ParticleRange;
	/** How many bursts; 0 is until the effect is stopped. */
	public var times:Int;
	/** How many seconds from each burst to the next. */
	public var interval:Float;

	/**
	 * Creates a burst.
	 *
	 * @param count How many in a burst.
	 * @param times How many bursts; 0 is until the effect is stopped.
	 * @param interval How many seconds from each burst to the next.
	 */
	public function new(count:ParticleRange, times:Int = 1, interval:Float = 1.0)
	{
		this.count = count;
		this.times = times;
		this.interval = interval;
	}

	/** @inheritDoc */
	public function births(simulation:ParticleSimulation, step:Float):Int
	{
		var born = 0;
		var last = dueBy(simulation.time + step);
		for (_ in dueBy(simulation.time)...last)
		{
			// However thin the world's particles are, a burst is seen
			born += Std.int(Math.max(1.0, Math.round(count.pick(simulation.random) * simulation.density)));
		}
		return born;
	}

	/** @inheritDoc */
	public function finished(simulation:ParticleSimulation):Bool
	{
		return times > 0 && dueBy(simulation.time) >= times;
	}

	/** @inheritDoc */
	public function most(life:Float):Int
	{
		var alive = interval > 0.0 ? Math.ceil(life / interval) + 1 : times;
		if (times > 0 && alive > times) alive = times;
		return Math.ceil(count.max) * alive;
	}

	/** How many bursts have gone off before `time`. */
	private function dueBy(time:Float):Int
	{
		if (time <= delay) return 0;
		var due = interval > 0.0 ? Math.ceil((time - delay) / interval) : 1;
		return times > 0 && due > times ? times : due;
	}
}
