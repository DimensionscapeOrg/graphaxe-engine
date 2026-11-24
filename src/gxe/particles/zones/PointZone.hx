package gxe.particles.zones;

import gx.math.Point;
import gxe.particles.ParticleSimulation;

/**
 * A single point.
 */
class PointZone extends ParticleZone
{
	public var x:Float;
	public var y:Float;

	public function new(x:Float = 0.0, y:Float = 0.0)
	{
		this.x = x;
		this.y = y;
	}

	/** @inheritDoc */
	public function place(simulation:ParticleSimulation, out:Point):Void
	{
		out.setTo(x, y);
	}

	/** @inheritDoc */
	public function contains(simulation:ParticleSimulation, x:Float, y:Float):Bool
	{
		return x == this.x && y == this.y;
	}
}
