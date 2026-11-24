package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Plays an emitter's frames, from whichever each particle was born showing.
 */
class Flipbook extends ParticleAction
{
	/** How many frames a second; 0 plays them through once over a particle's life. */
	public var fps:Float;
	/** Whether it plays again after the last frame, rather than stay on it. */
	public var loop:Bool;

	public function new(fps:Float = 0.0, loop:Bool = true)
	{
		super(ParticleStage.LOOK);
		this.fps = fps;
		this.loop = loop;
		// The frame each was born showing
		memory = 1;
	}

	/** @inheritDoc */
	override public function born(simulation:ParticleSimulation, first:Int, end:Int):Void
	{
		var from = simulation.memory(this), frame = simulation.quads.frame;
		for (index in first...end) from[index] = frame[index];
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var frames = simulation.batch.textureVariants.length;
		if (frames <= 1) return;
		var from = simulation.memory(this), frame = simulation.quads.frame, age = simulation.age, progress = simulation.progress;
		var last = frames - 1;
		for (index in 0...simulation.count)
		{
			// Once through fills a life with every frame alike, so the very end of it is still the last
			var on = fps > 0.0 ? Std.int(age[index] * fps) : Std.int(Math.min(progress[index] * frames, last));
			on += Std.int(from[index]);
			frame[index] = loop || fps <= 0.0 ? on % frames : (on < last ? on : last);
		}
	}
}
