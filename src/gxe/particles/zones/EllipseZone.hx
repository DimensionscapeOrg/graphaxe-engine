package gxe.particles.zones;

import gx.math.Point;
import gxe.particles.ParticleSimulation;

/**
 * An ellipse, a circle, or a ring.
 */
class EllipseZone extends ParticleZone
{
	/** Where its middle is. */
	public var x:Float;
	public var y:Float;
	public var radiusX:Float;
	public var radiusY:Float;
	/** The part of it cut out of the middle, 0 to 1: 0 is whole, 1 just its edge. */
	public var hollow:Float;

	public function new(radiusX:Float, radiusY:Float, x:Float = 0.0, y:Float = 0.0, hollow:Float = 0.0)
	{
		this.radiusX = radiusX;
		this.radiusY = radiusY;
		this.x = x;
		this.y = y;
		this.hollow = hollow;
	}

	/** @inheritDoc */
	public function place(simulation:ParticleSimulation, out:Point):Void
	{
		var random = simulation.random;
		var around = random.float() * Math.PI * 2.0;
		// The square root spreads them evenly over its area
		var inner = hollow * hollow;
		var reach = hollow >= 1.0 ? 1.0 : Math.sqrt(inner + (1.0 - inner) * random.float());
		out.setTo(x + Math.cos(around) * reach * radiusX, y + Math.sin(around) * reach * radiusY);
	}

	/** Whether a point is inside it, and not in the part cut out. */
	public function contains(simulation:ParticleSimulation, x:Float, y:Float):Bool
	{
		var dx = radiusX > 0.0 ? (x - this.x) / radiusX : (x == this.x ? 0.0 : 2.0);
		var dy = radiusY > 0.0 ? (y - this.y) / radiusY : (y == this.y ? 0.0 : 2.0);
		var reach = dx * dx + dy * dy;
		return reach <= 1.0 && reach >= hollow * hollow;
	}
}
