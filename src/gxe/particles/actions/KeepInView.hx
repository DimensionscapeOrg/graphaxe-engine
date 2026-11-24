package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Sends a particle that leaves one side of what the camera shows in at the other, so weather covers the view wherever
 * it goes, with no more particles than it takes to fill it once. Each still stays put on the ground as the camera
 * moves.
 */
class KeepInView extends ParticleAction
{
	/** How far past the view's edges they go before they are sent across, so that isn't seen. */
	public var margin:Float;

	public function new(margin:Float = 32.0)
	{
		super(ParticleStage.PLACE);
		this.margin = margin;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var view = simulation.world.view;
		var left = view.x - margin, top = view.y - margin;
		var width = view.width + margin * 2.0, height = view.height + margin * 2.0;
		if (view.width <= 0.0 || view.height <= 0.0) return;
		var x = simulation.x, y = simulation.y;
		for (index in 0...simulation.count)
		{
			var across = x[index] - left;
			if (across < 0.0 || across >= width) x[index] -= Math.floor(across / width) * width;
			var down = y[index] - top;
			if (down < 0.0 || down >= height) y[index] -= Math.floor(down / height) * height;
		}
	}
}
