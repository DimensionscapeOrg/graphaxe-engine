package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Pulls particles towards a point, pushes them from it, or swirls them about it.
 */
class Pull extends ParticleAction
{
	/** The point, about the effect's source. */
	public var x:Float;
	public var y:Float;
	/** How hard it pulls, in pixels a second each second; negative pushes. */
	public var strength:Float;
	/** How hard it swirls them clockwise about the point. */
	public var swirl:Float;
	/** The distance it weakens over: at this far it is half as strong. 0 is as strong however far. */
	public var reach:Float;

	public function new(strength:Float, swirl:Float = 0.0, x:Float = 0.0, y:Float = 0.0, reach:Float = 0.0)
	{
		super(ParticleStage.FORCE);
		this.strength = strength;
		this.swirl = swirl;
		this.x = x;
		this.y = y;
		this.reach = reach;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var xs = simulation.x, ys = simulation.y, velocityX = simulation.velocityX, velocityY = simulation.velocityY, mass = simulation.mass;
		var pointX = simulation.effect.sourceX + x, pointY = simulation.effect.sourceY + y;
		for (index in 0...simulation.count)
		{
			var dx = pointX - xs[index], dy = pointY - ys[index];
			var far = Math.sqrt(dx * dx + dy * dy);
			if (far < 0.001) continue;
			var push = step / (far * mass[index]);
			if (reach > 0.0) push *= reach / (reach + far);
			velocityX[index] += (dx * strength + dy * swirl) * push;
			velocityY[index] += (dy * strength - dx * swirl) * push;
		}
	}
}
