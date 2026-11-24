package gxe.particles._internal;

import gxe.particles.ParticleRange;
import gxe.particles.ParticleSimulation;
import gxe.particles.actions.ParticleAction;
import gxe.particles.actions.ParticleStage;

/**
 * Each particle speeds up at its own rate away from where the source was when it was born, and around it.
 */
class PexAcceleration extends ParticleAction
{
	private static inline var RADIAL:Int = 0;
	private static inline var TANGENTIAL:Int = 1;
	private static inline var FROM_X:Int = 2;
	private static inline var FROM_Y:Int = 3;

	private var radial:ParticleRange;
	private var tangential:ParticleRange;

	public function new(radial:ParticleRange, tangential:ParticleRange)
	{
		super(ParticleStage.FORCE);
		this.radial = radial;
		this.tangential = tangential;
		memory = 4;
	}

	override public function born(simulation:ParticleSimulation, first:Int, end:Int):Void
	{
		var radials = simulation.memory(this, RADIAL), tangentials = simulation.memory(this, TANGENTIAL);
		var fromX = simulation.memory(this, FROM_X), fromY = simulation.memory(this, FROM_Y);
		for (index in first...end)
		{
			radials[index] = radial.pick(simulation.random);
			tangentials[index] = tangential.pick(simulation.random);
			fromX[index] = simulation.effect.sourceX;
			fromY[index] = simulation.effect.sourceY;
		}
	}

	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var radials = simulation.memory(this, RADIAL), tangentials = simulation.memory(this, TANGENTIAL);
		var fromX = simulation.memory(this, FROM_X), fromY = simulation.memory(this, FROM_Y);
		var x = simulation.x, y = simulation.y, velocityX = simulation.velocityX, velocityY = simulation.velocityY;
		for (index in 0...simulation.count)
		{
			var dx = x[index] - fromX[index], dy = y[index] - fromY[index];
			var far = Math.max(Math.sqrt(dx * dx + dy * dy), 0.01);
			dx *= step / far;
			dy *= step / far;
			velocityX[index] += dx * radials[index] - dy * tangentials[index];
			velocityY[index] += dy * radials[index] + dx * tangentials[index];
		}
	}
}
