package gxe.particles;

import gx.display.BlendMode;
import gx.textures.Texture;
import gxe.particles.actions.ParticleAction;
import gxe.particles.clocks.ParticleClock;
import gxe.particles.zones.ParticleZone;
import gxe.particles.zones.PointZone;

/**
 * One emitter of a {@link ParticleEffectSpec}: what its particles look like, when and where they are born, how they
 * begin, and what happens to them. It holds no particles, so every copy of the effect that is playing shares it.
 */
class ParticleEmitterSpec
{
	/** What other emitters of the effect call it, or `null`. */
	public var name:String;
	/**
	 * The pictures its particles show, by name in the {@link ParticleWorld}: each a texture's name, or the start of
	 * several (`"snow/"` is every frame in that folder). White squares when neither this nor `textures` is set.
	 */
	public var frames:Array<String> = [];
	/** The pictures its particles show, when they are already loaded. */
	public var textures:Array<Texture> = [];
	/** How they blend with what is behind. */
	public var blend:BlendMode = BlendMode.NORMAL;
	/** The most alive at once; 0 works it out from the clock and how long they live. */
	public var maxParticles:Int = 0;
	/** Whether it keeps its numbers when the world's `density` is low: for an effect the player has to see. */
	public var essential:Bool = false;
	/** When they are born; `null` for an emitter only other particles, or code, set off. */
	public var clock:ParticleClock;
	/** Where they are born. */
	public var zone:ParticleZone = new PointZone();
	/** How they begin. */
	public var start:ParticleStart = new ParticleStart();
	/** What happens to them. */
	public var actions:Array<ParticleAction> = [];
	/** What they set off in other emitters of the effect. */
	public var children:Array<ParticleChild> = [];

	/**
	 * Creates an emitter.
	 *
	 * @param name What other emitters of the effect call it.
	 */
	public function new(?name:String)
	{
		this.name = name;
	}

	/** The most alive at once: `maxParticles`, or enough for the clock. */
	public function capacity():Int
	{
		if (maxParticles > 0) return maxParticles;
		var most = clock != null ? clock.most(start.life.max) : 256;
		return most > 1 ? most : 1;
	}
}
