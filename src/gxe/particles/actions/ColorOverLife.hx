package gxe.particles.actions;

import gx.motion.tween.Ease;
import gxe.particles.ParticleCurve;
import gxe.particles.ParticleSimulation;

/**
 * Colours particles over their lives: the colour each was born, tinted by each colour in turn.
 */
class ColorOverLife extends ParticleAction
{
	private var red:ParticleCurve;
	private var green:ParticleCurve;
	private var blue:ParticleCurve;

	/**
	 * Creates the action.
	 *
	 * @param colors The colours, from birth to the end.
	 * @param times When each is reached, 0 to 1, rising; left out, they are evenly spread.
	 * @param ease How it goes from each colour to the next; straight when left out.
	 */
	public function new(colors:Array<Int>, ?times:Array<Float>, ease:Ease = Ease.LINEAR)
	{
		super(ParticleStage.LOOK);
		red = new ParticleCurve([for (color in colors) ((color >> 16) & 0xFF) / 255.0], times, ease);
		green = new ParticleCurve([for (color in colors) ((color >> 8) & 0xFF) / 255.0], times, ease);
		blue = new ParticleCurve([for (color in colors) (color & 0xFF) / 255.0], times, ease);
		changesColor = true;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var reds = simulation.quads.red, greens = simulation.quads.green, blues = simulation.quads.blue, progress = simulation.progress;
		for (index in 0...simulation.count)
		{
			var time = progress[index];
			reds[index] *= red.at(time);
			greens[index] *= green.at(time);
			blues[index] *= blue.at(time);
		}
	}
}
