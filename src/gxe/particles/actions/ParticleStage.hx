package gxe.particles.actions;

/**
 * When in a step an action runs, whatever order an emitter lists its actions in.
 */
enum abstract ParticleStage(Int)
{
	/** Before particles move: changing how fast they go. */
	var FORCE = 0;

	/** After they move: changing where they are, or ending them. */
	var PLACE = 1;

	/** Once a frame, after they have moved: changing how they look. */
	var LOOK = 2;
}
