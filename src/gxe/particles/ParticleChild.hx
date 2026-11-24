package gxe.particles;

/**
 * Particles that particles make: a splash where a raindrop ends, a trail behind a spark. `emitter` names another
 * emitter of the same effect, which makes them its own way; leave that one's `clock` out, so it makes none by itself.
 */
class ParticleChild
{
	/** The name of the emitter that makes them. */
	public var emitter:String;
	/** When in a particle's life they are made. */
	public var on:ParticleChildMoment;
	/** How many are made; for `LIFE`, how many a second. */
	public var count:ParticleRange;
	/** The chance, 0 to 1, that a birth or death makes any. */
	public var chance:Float = 1.0;
	/** How much of the particle's velocity they begin with: 0 none, 1 all. */
	public var inherit:Float = 0.0;

	/**
	 * Creates a link to a child emitter.
	 *
	 * @param emitter The name of the emitter that makes them.
	 * @param on When they are made.
	 * @param count How many; for `LIFE`, how many a second.
	 */
	public function new(emitter:String, on:ParticleChildMoment, count:ParticleRange)
	{
		this.emitter = emitter;
		this.on = on;
		this.count = count;
	}
}

/**
 * When in its life a particle makes others.
 */
enum abstract ParticleChildMoment(String) to String
{
	/** As it is born. */
	var BIRTH = "birth";

	/** All the while it lives. */
	var LIFE = "life";

	/** Where it ends. */
	var DEATH = "death";
}
