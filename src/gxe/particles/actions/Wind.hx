package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Carries particles on the world's wind ({@link gxe.particles.ParticleWorld.wind}), on top of however else they move.
 * Every effect feels it change together. With {@link Drag} too, particles slow to the wind rather than to a stop.
 */
class Wind extends ParticleAction
{
	/** How much of the wind they take: 1 goes as fast as it does. */
	public var strength:Float;

	public function new(strength:Float = 1.0)
	{
		super(ParticleStage.FORCE);
		this.strength = strength;
	}

	/** @inheritDoc */
	override public function born(simulation:ParticleSimulation, first:Int, end:Int):Void
	{
		push(simulation, simulation.airX, simulation.airY, first, end);
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		// Particles already have the wind of the last step: what they feel is its change
		var wind = simulation.world.wind;
		var airX = wind.x * strength, airY = wind.y * strength;
		var changeX = airX - simulation.airX, changeY = airY - simulation.airY;
		simulation.airX = airX;
		simulation.airY = airY;
		push(simulation, changeX, changeY, 0, simulation.count);
	}

	private function push(simulation:ParticleSimulation, x:Float, y:Float, first:Int, end:Int):Void
	{
		if (x == 0.0 && y == 0.0) return;
		var velocityX = simulation.velocityX, velocityY = simulation.velocityY, mass = simulation.mass;
		for (index in first...end)
		{
			velocityX[index] += x / mass[index];
			velocityY[index] += y / mass[index];
		}
	}
}
