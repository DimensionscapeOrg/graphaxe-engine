package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Something that happens to an emitter's particles. {@link run} is called once a step, and loops over the columns it
 * needs:
 *
 * ```haxe
 * class Rise extends ParticleAction
 * {
 * 	public function new()
 * 	{
 * 		super(ParticleStage.FORCE);
 * 	}
 *
 * 	public function run(simulation:ParticleSimulation, step:Float):Void
 * 	{
 * 		var velocityY = simulation.velocityY;
 * 		for (index in 0...simulation.count) velocityY[index] -= 40.0 * step;
 * 	}
 * }
 * ```
 *
 * Every copy of an effect shares its actions, so an action keeps nothing about its particles itself: it asks for
 * columns with `memory`.
 */
abstract class ParticleAction
{
	/** When in a step it runs. */
	public var stage(default, null):ParticleStage;
	/** How many numbers of its own it keeps for each particle ({@link ParticleSimulation.memory}). */
	public var memory(default, null):Int = 0;
	/** Whether it changes how big, solid or coloured particles are: each is first set back to how it was born. */
	public var changesScale(default, null):Bool = false;
	public var changesAlpha(default, null):Bool = false;
	public var changesColor(default, null):Bool = false;

	public function new(stage:ParticleStage)
	{
		this.stage = stage;
	}

	/** Particles `first` to `end` have just been born. */
	public function born(simulation:ParticleSimulation, first:Int, end:Int):Void {}

	/** `step` seconds pass. */
	public abstract function run(simulation:ParticleSimulation, step:Float):Void;
}
