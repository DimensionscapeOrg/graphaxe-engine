package gxe.particles;

import gx.display.Sprite;
import gx.events.Event;
import gx.motion.IAdvanceable;

/**
 * A {@link ParticleEffectSpec} playing. {@link ParticleWorld.play} makes one and moves it on; add it to the layer its
 * particles belong in.
 *
 * Its particles come from its source, `sourceX` and `sourceY`. Move the source, and the particles already out stay
 * where they are: a trail. Move the effect itself (`x`, `y`), and they all go with it: an aura. Leave the effect where
 * it is, in a layer the camera moves, and particles stay put on the ground.
 *
 * @event gx.events.Event.COMPLETE It has run its course, or been stopped, and its last particle has ended.
 */
class ParticleEffect extends Sprite implements IAdvanceable
{
	/** The longest a particle moves in one go. A longer frame is taken as several steps. */
	private static inline var LONGEST_STEP:Float = 1.0 / 20.0;
	/** The most of a frame that is played: after a stall, effects carry on rather than catch up. */
	private static inline var LONGEST_FRAME:Float = 0.25;

	/** What it plays. */
	public var spec(default, null):ParticleEffectSpec;
	/** What it shares with other effects. */
	public var world(default, null):ParticleWorld;
	/** Where its particles come from. Moving it leaves a trail; {@link placeSource} jumps. */
	public var sourceX:Float = 0.0;
	public var sourceY:Float = 0.0;
	/** Which way it faces, in radians: it turns where its particles are born, and the way they set off. */
	public var sourceAngle:Float = 0.0;
	/** Whether its clocks run. */
	public var emitting(default, null):Bool = true;
	/** Whether it has run its course, or been stopped, and its last particle has ended. */
	public var done(default, null):Bool = false;
	/** How many of its particles are alive. */
	public var numParticles(get, never):Int;

	private var simulations:Array<ParticleSimulation>;
	/** Whether only code sets its particles off: it isn't done until it is stopped. */
	private var byHand:Bool = true;

	/**
	 * Creates an effect that nothing moves on yet: advance it yourself, or add it to a juggler.
	 * {@link ParticleWorld.play} makes one the world moves on.
	 *
	 * @param spec What it plays.
	 * @param world What it shares with other effects.
	 * @param x Where its particles come from.
	 * @param y Where its particles come from.
	 */
	public function new(spec:ParticleEffectSpec, world:ParticleWorld, x:Float = 0.0, y:Float = 0.0)
	{
		super();
		this.spec = spec;
		this.world = world;
		interactive = false;
		sourceX = x;
		sourceY = y;
		simulations = [];
		for (emitter in spec.emitters)
		{
			if (emitter.clock != null) byHand = false;
			var simulation = world.takeSimulation(emitter);
			simulation.begin(this);
			simulations.push(simulation);
			addChild(simulation.batch);
		}
		for (simulation in simulations) simulation.linkChildren(simulations);
	}

	/** @inheritDoc */
	override public function dispose():Void
	{
		if (simulations != null)
		{
			for (simulation in simulations)
			{
				simulation.batch.removeFromParent();
				simulation.clear();
				world.returnSimulation(simulation);
			}
			simulations = null;
			done = true;
			world.forget(this);
		}
		super.dispose();
	}

	/**
	 * Moves it on.
	 *
	 * @param time Seconds to advance.
	 */
	public function advanceTime(time:Float):Void
	{
		if (time <= 0.0 || done) return;
		run(time < LONGEST_FRAME ? time : LONGEST_FRAME);

		if (byHand && emitting) return;
		for (simulation in simulations)
		{
			if (!simulation.finished()) return;
		}
		done = true;
		dispatchEventWith(Event.COMPLETE);
	}

	/** Runs it on at once, so it looks as if it had been playing a while. */
	public function prewarm(seconds:Float):Void
	{
		if (!done) run(seconds);
	}

	/** Starts its clocks again, where they left off, after {@link stop}. */
	public function start():Void
	{
		if (simulations == null) return;
		emitting = true;
		done = false;
	}

	/** Stops its clocks. The particles already out live on, and it is done once the last has ended. */
	public function stop():Void
	{
		emitting = false;
	}

	/** Clears every particle at once. */
	public function clear():Void
	{
		if (simulations == null) return;
		for (simulation in simulations) simulation.clear();
	}

	/** Puts the source somewhere else, leaving no trail on the way. */
	public function placeSource(x:Float, y:Float):Void
	{
		sourceX = x;
		sourceY = y;
		if (simulations == null) return;
		for (simulation in simulations) simulation.placeSource();
	}

	/**
	 * Makes particles now, whatever its clocks say.
	 *
	 * @param amount How many.
	 * @param emitter The name of the emitter to make them; the first when left out.
	 * @return How many there was room for.
	 */
	public function emit(amount:Int, ?emitter:String):Int
	{
		var simulation = emitter != null ? simulationOf(emitter) : (simulations != null ? simulations[0] : null);
		return simulation != null ? simulation.emit(amount) : 0;
	}

	/** The emitter of that name as it plays, or `null`. */
	public function simulationOf(emitter:String):ParticleSimulation
	{
		if (simulations == null) return null;
		for (simulation in simulations)
		{
			if (simulation.spec.name == emitter) return simulation;
		}
		return null;
	}

	private function run(seconds:Float):Void
	{
		var left = seconds;
		while (left > 0.0)
		{
			var step = left < LONGEST_STEP ? left : LONGEST_STEP;
			for (simulation in simulations) simulation.advance(step);
			left -= LONGEST_STEP;
		}
		for (simulation in simulations) simulation.show(seconds);
	}

	/**
	 * An effect has no size to set: its particles come and go. A GameObject with a body gives its display the body's
	 * size each update, which would stretch them.
	 */
	override private function set_width(value:Float):Float
	{
		return value;
	}

	override private function set_height(value:Float):Float
	{
		return value;
	}

	private function get_numParticles():Int
	{
		var sum = 0;
		if (simulations != null)
		{
			for (simulation in simulations) sum += simulation.count;
		}
		return sum;
	}
}
