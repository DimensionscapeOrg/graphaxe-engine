package gxe.particles.actions;

import gxe.particles.ParticleSimulation;
import gxe.particles.zones.ParticleZone;

/**
 * Ends particles that come into a zone, or that leave it.
 */
class DieInZone extends ParticleAction
{
	public var zone:ParticleZone;
	/** Whether it is leaving the zone that ends them. */
	public var outside:Bool;

	public function new(zone:ParticleZone, outside:Bool = false)
	{
		super(ParticleStage.PLACE);
		this.zone = zone;
		this.outside = outside;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var x = simulation.x, y = simulation.y;
		var sourceX = zone.inWorld ? 0.0 : simulation.effect.sourceX, sourceY = zone.inWorld ? 0.0 : simulation.effect.sourceY;
		for (index in 0...simulation.count)
		{
			if (zone.contains(simulation, x[index] - sourceX, y[index] - sourceY) != outside) simulation.kill(index);
		}
	}
}
