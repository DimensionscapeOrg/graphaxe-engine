package gxe.particles;

/**
 * Which of its emitter's frames a particle is born showing.
 */
enum abstract ParticleFrame(String) to String
{
	/** Any of them. */
	var RANDOM = "random";

	/** The first. A flipbook plays from here. */
	var FIRST = "first";

	/** Each in turn. */
	var CYCLE = "cycle";
}
