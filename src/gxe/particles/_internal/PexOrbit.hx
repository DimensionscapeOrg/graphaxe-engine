package gxe.particles._internal;

import gxe.particles.ParticleRange;
import gxe.particles.ParticleSimulation;
import gxe.particles.actions.ParticleAction;
import gxe.particles.actions.ParticleStage;

/**
 * Particles circle the source, from one distance to another over their lives.
 */
class PexOrbit extends ParticleAction
{
	private static inline var ANGLE:Int = 0;
	private static inline var TURN:Int = 1;
	private static inline var RADIUS:Int = 2;
	private static inline var REACH:Int = 3;

	private var angle:ParticleRange;
	private var turn:ParticleRange;
	private var from:ParticleRange;
	private var to:ParticleRange;

	public function new(angle:ParticleRange, turn:ParticleRange, from:ParticleRange, to:ParticleRange)
	{
		super(ParticleStage.PLACE);
		this.angle = angle;
		this.turn = turn;
		this.from = from;
		this.to = to;
		memory = 4;
	}

	override public function born(simulation:ParticleSimulation, first:Int, end:Int):Void
	{
		var angles = simulation.memory(this, ANGLE), turns = simulation.memory(this, TURN);
		var radii = simulation.memory(this, RADIUS), reaches = simulation.memory(this, REACH);
		for (index in first...end)
		{
			angles[index] = angle.pick(simulation.random);
			turns[index] = turn.pick(simulation.random);
			radii[index] = from.pick(simulation.random);
			// How much further out each second
			reaches[index] = (to.pick(simulation.random) - radii[index]) / simulation.life[index];
		}
		place(simulation, first, end);
	}

	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		place(simulation, 0, simulation.count);
	}

	private function place(simulation:ParticleSimulation, first:Int, end:Int):Void
	{
		var angles = simulation.memory(this, ANGLE), turns = simulation.memory(this, TURN);
		var radii = simulation.memory(this, RADIUS), reaches = simulation.memory(this, REACH);
		var x = simulation.x, y = simulation.y, age = simulation.age;
		var sourceX = simulation.effect.sourceX, sourceY = simulation.effect.sourceY;
		for (index in first...end)
		{
			var radius = radii[index] + reaches[index] * age[index], angle = angles[index] + turns[index] * age[index];
			x[index] = sourceX - Math.cos(angle) * radius;
			y[index] = sourceY - Math.sin(angle) * radius;
		}
	}
}
