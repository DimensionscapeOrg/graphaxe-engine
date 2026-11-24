package gxe.particles.actions;

import gxe.particles.ParticleCurve;
import gxe.particles.ParticleSimulation;

/**
 * Fades particles over their lives: how solid each was born, times a curve.
 */
class AlphaOverLife extends ParticleAction
{
	public var curve:ParticleCurve;

	public function new(curve:ParticleCurve)
	{
		super(ParticleStage.LOOK);
		this.curve = curve;
		changesAlpha = true;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var alpha = simulation.quads.alpha, progress = simulation.progress;
		for (index in 0...simulation.count) alpha[index] *= curve.at(progress[index]);
	}
}
