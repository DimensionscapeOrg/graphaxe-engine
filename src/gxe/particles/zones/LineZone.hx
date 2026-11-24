package gxe.particles.zones;

import gx.math.Point;
import gxe.particles.ParticleSimulation;

/**
 * A line from one point to another.
 */
class LineZone extends ParticleZone
{
	public var x1:Float;
	public var y1:Float;
	public var x2:Float;
	public var y2:Float;

	public function new(x1:Float, y1:Float, x2:Float, y2:Float)
	{
		this.x1 = x1;
		this.y1 = y1;
		this.x2 = x2;
		this.y2 = y2;
	}

	/** @inheritDoc */
	public function place(simulation:ParticleSimulation, out:Point):Void
	{
		var along = simulation.random.float();
		out.setTo(x1 + (x2 - x1) * along, y1 + (y2 - y1) * along);
	}

	/** Whether a point is within a pixel of it. */
	public function contains(simulation:ParticleSimulation, x:Float, y:Float):Bool
	{
		var dx = x2 - x1, dy = y2 - y1;
		var length = dx * dx + dy * dy;
		var along = length > 0.0 ? ((x - x1) * dx + (y - y1) * dy) / length : 0.0;
		along = along < 0.0 ? 0.0 : (along > 1.0 ? 1.0 : along);
		var offX = x - x1 - dx * along, offY = y - y1 - dy * along;
		return offX * offX + offY * offY <= 1.0;
	}
}
