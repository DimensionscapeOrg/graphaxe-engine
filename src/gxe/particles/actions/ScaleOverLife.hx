package gxe.particles.actions;

import gxe.particles.ParticleCurve;
import gxe.particles.ParticleSimulation;

/**
 * Grows or shrinks particles over their lives: how big each was born, times a curve.
 */
class ScaleOverLife extends ParticleAction
{
	public var curve:ParticleCurve;

	public function new(curve:ParticleCurve)
	{
		super(ParticleStage.LOOK);
		this.curve = curve;
		changesScale = true;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var scaleX = simulation.quads.scaleX, scaleY = simulation.quads.scaleY, progress = simulation.progress;
		for (index in 0...simulation.count)
		{
			var scale = curve.at(progress[index]);
			scaleX[index] *= scale;
			scaleY[index] *= scale;
		}
	}
}
