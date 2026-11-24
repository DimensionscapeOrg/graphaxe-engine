package gxe.particles._internal;

import gxe.particles.ParticleRange;
import gxe.particles.ParticleSimulation;
import gxe.particles.actions.ParticleAction;
import gxe.particles.actions.ParticleStage;
import haxe.ds.Vector;

/**
 * Each particle goes from its own size, angle and colour to its own others over its life.
 */
class PexLook extends ParticleAction
{
	private static inline var SCALE:Int = 4;

	/** What they end as: size, angle, and red, green, blue and alpha. */
	public var scale:ParticleRange = 1.0;
	public var rotation:ParticleRange = 0.0;
	public var to:Array<ParticleRange>;
	/** The colour they begin as. */
	public var from:Array<ParticleRange>;

	public function new()
	{
		super(ParticleStage.LOOK);
		// The four parts of its last colour, and its last size
		memory = 5;
	}

	override public function born(simulation:ParticleSimulation, first:Int, end:Int):Void
	{
		var random = simulation.random;
		var lasts = simulation.memory(this, SCALE);
		for (index in first...end)
		{
			lasts[index] = scale.pick(random);
			simulation.spin[index] = (rotation.pick(random) - simulation.rotation[index]) / simulation.life[index];
		}
		for (channel in 0...4)
		{
			var begins = bornAs(simulation, channel), ends = simulation.memory(this, channel), shows = shownAs(simulation, channel);
			for (index in first...end)
			{
				begins[index] = shows[index] = from[channel].pick(random);
				ends[index] = to[channel].pick(random);
			}
		}
	}

	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var alive = simulation.count, progress = simulation.progress;
		var bornScale = simulation.bornScale, lasts = simulation.memory(this, SCALE), scaleX = simulation.quads.scaleX, scaleY = simulation.quads.scaleY;
		for (index in 0...alive)
		{
			var scale = bornScale[index] + (lasts[index] - bornScale[index]) * progress[index];
			scaleX[index] = scale;
			scaleY[index] = scale;
		}
		for (channel in 0...4)
		{
			var begins = bornAs(simulation, channel), ends = simulation.memory(this, channel), shows = shownAs(simulation, channel);
			for (index in 0...alive)
			{
				var value = begins[index] + (ends[index] - begins[index]) * progress[index];
				shows[index] = value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
			}
		}
	}

	private static function bornAs(simulation:ParticleSimulation, channel:Int):Vector<Float>
	{
		return switch (channel)
		{
			case 0: simulation.bornRed;
			case 1: simulation.bornGreen;
			case 2: simulation.bornBlue;
			default: simulation.bornAlpha;
		};
	}

	private static function shownAs(simulation:ParticleSimulation, channel:Int):Vector<Float>
	{
		return switch (channel)
		{
			case 0: simulation.quads.red;
			case 1: simulation.quads.green;
			case 2: simulation.quads.blue;
			default: simulation.quads.alpha;
		};
	}
}
