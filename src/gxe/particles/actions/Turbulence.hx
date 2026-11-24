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
			// Eddies, and smaller ones slanting across them so the pattern doesn't show. They only turn: none of it
			// draws particles together, or they would gather in lines
			var across = x[index] * scale, down = y[index] * scale;
			var wide = across + time, tall = down - time * 0.7;
			var slant = Math.sin(across + down * 2.0 + time * 1.3) * 0.22, other = Math.sin(across * 2.0 - down - time * 1.1) * 0.22;
			var turnX = Math.sin(wide) * Math.cos(tall) + slant * 2.0 + other;
			var turnY = -Math.cos(wide) * Math.sin(tall) - slant + other * 2.0;
			var push = add / mass[index];
			velocityX[index] += turnX * push;
			velocityY[index] += turnY * push;
		}
	}
}
