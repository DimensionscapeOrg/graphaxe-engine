package gxe.particles.zones;

import gx.math.Point;
import gxe.particles.ParticleSimulation;

/**
 * A rectangle about its middle, or just its edge.
 */
class RectangleZone extends ParticleZone
{
	/** Where its middle is. */
	public var x:Float;
	public var y:Float;
	public var width:Float;
	public var height:Float;
	/** Whether particles are placed only on its edge. */
	public var edge:Bool;

	public function new(width:Float, height:Float, x:Float = 0.0, y:Float = 0.0, edge:Bool = false)
	{
		this.width = width;
		this.height = height;
		this.x = x;
		this.y = y;
		this.edge = edge;
	}

	/** @inheritDoc */
	public function place(simulation:ParticleSimulation, out:Point):Void
	{
		var random = simulation.random;
		var left = x - width * 0.5, top = y - height * 0.5;
		if (!edge)
		{
			out.setTo(left + random.float() * width, top + random.float() * height);
			return;
		}
		// Along the top, down the right, then the left and bottom
		var along = random.float() * (width + height) * 2.0;
		if (along < width) out.setTo(left + along, top);
		else if (along < width + height) out.setTo(left + width, top + along - width);
		else if (along < width + height * 2.0) out.setTo(left, top + along - width - height);
		else out.setTo(left + along - width - height * 2.0, top + height);
	}

	/** Whether a point is inside it. */
	public function contains(simulation:ParticleSimulation, x:Float, y:Float):Bool
	{
		return Math.abs(x - this.x) <= width * 0.5 && Math.abs(y - this.y) <= height * 0.5;
	}
}
