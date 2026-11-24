package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Stirs particles in slow eddies: particles near each other are stirred the same way.
 */
class Turbulence extends ParticleAction
{
	/** How hard it stirs, in pixels a second each second. */
	public var strength:Float;
	/** How wide an eddy is, in pixels. */
	public var size:Float;
	/** How fast the eddies change. */
	public var speed:Float;

	public function new(strength:Float, size:Float = 120.0, speed:Float = 1.0)
	{
		super(ParticleStage.FORCE);
		this.strength = strength;
		this.size = size;
		this.speed = speed;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var x = simulation.x, y = simulation.y, velocityX = simulation.velocityX, velocityY = simulation.velocityY, mass = simulation.mass;
		var add = strength * step, scale = Math.PI / size;
		var time = simulation.time * speed;
		for (index in 0...simulation.count)
		{
			// Two grids of eddies, one across the other and half as big, so the pattern doesn't show
			var across = x[index] * scale, down = y[index] * scale;
			var turnX = Math.sin(across + time) * Math.cos(down - time * 0.7) + 0.5 * Math.sin(down * 2.0 + across + time * 1.3);
			var turnY = -Math.cos(across + time) * Math.sin(down - time * 0.7) - 0.5 * Math.sin(across * 2.0 - down - time * 1.1);
			var push = add / mass[index];
			velocityX[index] += turnX * push;
			velocityY[index] += turnY * push;
		}
	}
}
