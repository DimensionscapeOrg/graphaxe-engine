package gxe.particles.zones;

import gx.math.Point;
import gxe.particles.ParticleSimulation;

/**
 * A slice of a ring: between two distances from a point, and two angles.
 */
class SectorZone extends ParticleZone
{
	public var x:Float;
	public var y:Float;
	/** How near the point it begins, and how far it reaches. */
	public var minRadius:Float;
	public var maxRadius:Float;
	/** The angles it lies between, in radians: 0 is right, `Math.PI * 0.5` down. */
	public var minAngle:Float;
	public var maxAngle:Float;

	public function new(minRadius:Float, maxRadius:Float, minAngle:Float, maxAngle:Float, x:Float = 0.0, y:Float = 0.0)
	{
		this.minRadius = minRadius;
		this.maxRadius = maxRadius;
		this.minAngle = minAngle;
		this.maxAngle = maxAngle;
		this.x = x;
		this.y = y;
	}

	/** @inheritDoc */
	public function place(simulation:ParticleSimulation, out:Point):Void
	{
		var random = simulation.random;
		var angle = minAngle + (maxAngle - minAngle) * random.float();
		var inner = minRadius * minRadius;
		var reach = Math.sqrt(inner + (maxRadius * maxRadius - inner) * random.float());
		out.setTo(x + Math.cos(angle) * reach, y + Math.sin(angle) * reach);
	}

	/** @inheritDoc */
	public function contains(simulation:ParticleSimulation, x:Float, y:Float):Bool
	{
		var dx = x - this.x, dy = y - this.y;
		var reach = dx * dx + dy * dy;
		if (reach < minRadius * minRadius || reach > maxRadius * maxRadius) return false;
		var turn = Math.PI * 2.0;
		var past = (Math.atan2(dy, dx) - minAngle) % turn;
		if (past < 0.0) past += turn;
		return past <= maxAngle - minAngle;
	}
}
