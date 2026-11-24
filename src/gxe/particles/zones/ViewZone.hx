package gxe.particles.zones;

import gx.math.Point;
import gxe.particles.ParticleSimulation;

/**
 * What the camera shows ({@link gxe.particles.ParticleWorld.view}), wherever it goes.
 */
class ViewZone extends ParticleZone
{
	/** How far past the view's edges it reaches, so particles aren't seen to appear. */
	public var margin:Float;

	public function new(margin:Float = 0.0)
	{
		this.margin = margin;
		inWorld = true;
	}

	/** @inheritDoc */
	public function place(simulation:ParticleSimulation, out:Point):Void
	{
		var view = simulation.world.view, random = simulation.random;
		out.setTo(view.x - margin + random.float() * (view.width + margin * 2.0), view.y - margin + random.float() * (view.height + margin * 2.0));
	}

	/** @inheritDoc */
	public function contains(simulation:ParticleSimulation, x:Float, y:Float):Bool
	{
		var view = simulation.world.view;
		return x >= view.x - margin && y >= view.y - margin && x <= view.x + view.width + margin && y <= view.y + view.height + margin;
	}
}
