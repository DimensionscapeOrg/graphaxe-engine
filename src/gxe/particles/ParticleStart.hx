package gxe.particles;

/**
 * How an emitter's particles begin. Every number is a {@link ParticleRange}, and each particle takes its own.
 *
 * A particle's velocity is the sum of whichever are set: `velocityX` and `velocityY`; `speed` towards `angle`; and
 * `outward`, away from where the emitter is.
 */
class ParticleStart
{
	/** How long it lives, in seconds. */
	public var life:ParticleRange = 1.0;
	public var velocityX:ParticleRange = 0.0;
	public var velocityY:ParticleRange = 0.0;
	/** How fast it goes towards `angle`, in pixels a second. */
	public var speed:ParticleRange = 0.0;
	/** The way `speed` takes it, in radians: 0 is right, `Math.PI * 0.5` down. Anywhere round unless set. */
	public var angle:ParticleRange = new ParticleRange(0.0, Math.PI * 2.0);
	/** How fast it goes away from the emitter, or towards it when negative. One born right on it goes any way. */
	public var outward:ParticleRange = 0.0;
	/** Its size, as a multiple of its texture's. */
	public var scale:ParticleRange = 1.0;
	/** Which way it is turned, in radians. */
	public var rotation:ParticleRange = 0.0;
	/** How fast it turns, in radians a second. */
	public var spin:ParticleRange = 0.0;
	/** How solid it is, 0 to 1. */
	public var alpha:ParticleRange = 1.0;
	/** The colours it may be, one picked for each particle. */
	public var colors:Array<Int> = [0xFFFFFF];
	/** How hard it is to push: forces move one of mass 2 half as far. */
	public var mass:ParticleRange = 1.0;
	/** Which of the emitter's frames it shows. */
	public var frame:ParticleFrame = ParticleFrame.RANDOM;

	public function new() {}
}
