package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Keeps particles inside a box, bouncing off its sides.
 */
class BounceInBox extends ParticleAction
{
	/** The box's middle, about the effect's source. */
	public var x:Float;
	public var y:Float;
	public var width:Float;
	public var height:Float;
	/** How much of their speed they keep: 1 all, 0 none. */
	public var bounce:Float;

	public function new(width:Float, height:Float, x:Float = 0.0, y:Float = 0.0, bounce:Float = 0.5)
	{
		super(ParticleStage.PLACE);
		this.width = width;
		this.height = height;
		this.x = x;
		this.y = y;
		this.bounce = bounce;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var left = simulation.effect.sourceX + x - width * 0.5, right = left + width;
		var top = simulation.effect.sourceY + y - height * 0.5, bottom = top + height;
		var xs = simulation.x, ys = simulation.y, velocityX = simulation.velocityX, velocityY = simulation.velocityY;
		for (index in 0...simulation.count)
		{
			if (xs[index] < left || xs[index] > right)
			{
				xs[index] = xs[index] < left ? left : right;
				if ((velocityX[index] < 0.0) == (xs[index] == left)) velocityX[index] *= -bounce;
			}
			if (ys[index] < top || ys[index] > bottom)
			{
				ys[index] = ys[index] < top ? top : bottom;
				if ((velocityY[index] < 0.0) == (ys[index] == top)) velocityY[index] *= -bounce;
			}
		}
	}
}
