package gxe.particles;

import gx.errors.LookupError;
import gx.math.Point;
import gx.math.Rectangle;
import gx.motion.IAdvanceable;
import gx.particles.ParticleEmitterDrawMode;
import gx.textures.Texture;
import gx.textures.TextureAtlas;
import gxe.BaseObject;
import gxe.utils.Random;
import haxe.ds.ObjectMap;

/**
 * What a screen's particle effects share: their pictures, the wind, what the camera shows, and how many particles
 * there may be. A {@link gxe.state.GameState} owns one as a service, and updates it with itself, so pausing the state
 * pauses its particles:
 *
 * ```haxe
 * override public function create():Void
 * {
 * 	particles = setService(ParticleWorld, new ParticleWorld(atlas));
 * 	contentRoot.addChild(particles.play(snow));
 * }
 *
 * override public function update(delta:Float):Void
 * {
 * 	super.update(delta);
 * 	camera2D.getViewRect(particles.view);
 * 	particles.update(delta);
 * }
 * ```
 *
 * It is also an `IAdvanceable`, for a juggler.
 */
class ParticleWorld extends BaseObject implements IAdvanceable
{
	/** How fast the wind blows, in pixels a second: what `Wind` actions follow. */
	public var wind(default, null):Point = new Point();
	/** What the camera shows, in the particles' own coordinates: set it each frame, before {@link update}. */
	public var view(default, null):Rectangle = new Rectangle();
	/** The most particles alive at once, over every effect; 0 is as many as they ask for. */
	public var maxParticles:Int = 0;
	/** How much of its usual number each emitter makes, 0 to 1: a phone can run fewer. Essential emitters ignore it. */
	public var density:Float = 1.0;
	/**
	 * How effects played from now on are drawn: as instances where the runtime can, unless set. A graphics chip that is
	 * slow at instances may be quicker with `BATCHED`.
	 */
	public var drawMode:ParticleEmitterDrawMode = ParticleEmitterDrawMode.AUTO;
	/** How many particles are alive, over every effect. */
	public var numParticles(default, null):Int = 0;
	/** How many effects it is playing. */
	public var numEffects(get, never):Int;
	/** Where chance comes from. Given the same seed, effects play the same. */
	public var random:Random = new Random();

	private var atlases:Array<TextureAtlas> = [];
	private var textures:Map<String, Texture> = new Map();
	/** What it plays; `null` where an effect was disposed during an update, until it ends. */
	private var effects:Array<ParticleEffect> = [];
	/** Simulations no effect is using, kept for the next that plays their emitter. */
	private var spare:ObjectMap<ParticleEmitterSpec, Array<ParticleSimulation>> = new ObjectMap();
	private var updating:Bool = false;

	/**
	 * Creates a world with no effects playing.
	 *
	 * @param atlas Where effects find their pictures.
	 */
	public function new(?atlas:TextureAtlas)
	{
		super();
		if (atlas != null) addAtlas(atlas);
	}

	/** Adds an atlas for effects to find their pictures in, after any already added. */
	public function addAtlas(atlas:TextureAtlas):Void
	{
		atlases.push(atlas);
	}

	/** Adds a picture for effects to find by name. */
	public function addTexture(name:String, texture:Texture):Void
	{
		textures.set(name, texture);
	}

	/**
	 * Plays an effect. Add what it returns to the layer its particles belong in; it is moved on with the world, and
	 * disposed once it is done. One that never ends, such as weather, plays until it is stopped or disposed.
	 *
	 * @param spec The effect.
	 * @param x Where its particles come from.
	 * @param y Where its particles come from.
	 */
	public function play(spec:ParticleEffectSpec, x:Float = 0.0, y:Float = 0.0):ParticleEffect
	{
		var effect = new ParticleEffect(spec, this, x, y);
		effects.push(effect);
		return effect;
	}

	/**
	 * Moves every effect on.
	 *
	 * @param delta Elapsed frame time in seconds.
	 */
	override public function update(delta:Float):Void
	{
		if (destroyed || !active || !exists || updating) return;
		updating = true;
		try
		{
			advanceEffects(delta);
		}
		catch (error:Dynamic)
		{
			// The error is the caller's, but the next frame still moves the effects on
			updating = false;
			throw error;
		}
		updating = false;
		sweep();
	}

	private function advanceEffects(delta:Float):Void
	{
		// One played meanwhile, by another's ending say, starts with the next update
		var playing = effects.length;
		for (index in 0...playing)
		{
			var effect = effects[index];
			if (effect != null) effect.advanceTime(delta);
			// Unless its ending disposed of it already
			if (effect != null && effect.done && effects[index] == effect)
			{
				effect.removeFromParent();
				effect.dispose();
			}
		}
	}

	/** Moves every effect on, from a juggler. */
	public function advanceTime(time:Float):Void
	{
		update(time);
	}

	/** Takes every effect away at once. */
	public function clear():Void
	{
		for (effect in effects.copy())
		{
			if (effect == null) continue;
			effect.removeFromParent();
			effect.dispose();
		}
	}

	/** Takes every effect away, and gives up what it keeps. */
	override public function destroy():Void
	{
		if (destroyed) return;
		clear();
		for (kept in spare)
		{
			for (simulation in kept) simulation.batch.dispose();
		}
		spare = new ObjectMap();
		textures = new Map();
		atlases.resize(0);
		super.destroy();
	}

	/**
	 * The pictures of a name: one added by it, or the atlas region it names, or every region it begins.
	 *
	 * @param name The name, or the start of several.
	 * @return The pictures, at least one.
	 * @throws gx.errors.LookupError If there are none.
	 */
	public function findTextures(name:String):Array<Texture>
	{
		var texture = textures.get(name);
		if (texture != null) return [texture];
		for (atlas in atlases)
		{
			texture = atlas.getTexture(name);
			if (texture != null) return [texture];
		}
		for (atlas in atlases)
		{
			var several = atlas.getTextures(name);
			if (several.length > 0) return several;
		}
		throw new LookupError("The particle world has no texture called '" + name + "', nor any whose name begins with it.");
	}

	/** How many of `amount` more particles there may be, which are then counted. */
	@:allow(gxe.particles.ParticleSimulation)
	private function admit(amount:Int):Int
	{
		if (maxParticles > 0 && amount > maxParticles - numParticles) amount = maxParticles - numParticles;
		if (amount <= 0) return 0;
		numParticles += amount;
		return amount;
	}

	@:allow(gxe.particles.ParticleSimulation)
	private function noteDeaths(amount:Int):Void
	{
		numParticles -= amount;
	}

	@:allow(gxe.particles.ParticleEffect)
	private function takeSimulation(spec:ParticleEmitterSpec):ParticleSimulation
	{
		var kept = spare.get(spec);
		var simulation = kept != null && kept.length > 0 ? kept.pop() : new ParticleSimulation(spec, this);
		simulation.batch.drawMode = drawMode;
		return simulation;
	}

	@:allow(gxe.particles.ParticleEffect)
	private function returnSimulation(simulation:ParticleSimulation):Void
	{
		if (destroyed)
		{
			simulation.batch.dispose();
			return;
		}
		var kept = spare.get(simulation.spec);
		if (kept == null)
		{
			kept = [];
			spare.set(simulation.spec, kept);
		}
		kept.push(simulation);
	}

	/** An effect has been disposed. */
	@:allow(gxe.particles.ParticleEffect)
	private function forget(effect:ParticleEffect):Void
	{
		var index = effects.indexOf(effect);
		if (index >= 0) effects[index] = null;
		if (!updating) sweep();
	}

	private function sweep():Void
	{
		var kept = 0;
		for (index in 0...effects.length)
		{
			var effect = effects[index];
			if (effect != null) effects[kept++] = effect;
		}
		effects.resize(kept);
	}

	private function get_numEffects():Int
	{
		var sum = 0;
		for (effect in effects)
		{
			if (effect != null) sum++;
		}
		return sum;
	}
}
