package gxe.display3d;

/**
 * Placeholder 3D particle emitter node for the initial scene graph.
 */
class ParticleEmitter3D extends DisplayObject3D
{
	/** Whether the particles are expected to billboard toward the camera. */
	public var billboard:Bool = true;
	/** Maximum active particle count. */
	public var maxParticles:Int = 128;

	/**
	 * Creates a placeholder particle-emitter node.
	 */
	public function new()
	{
		super();
	}
}
