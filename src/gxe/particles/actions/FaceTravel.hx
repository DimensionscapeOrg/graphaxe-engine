package gxe.particles.actions;

import gxe.particles.ParticleSimulation;

/**
 * Points particles the way they are going, and can stretch them along it: raindrops, sparks.
 */
class FaceTravel extends ParticleAction
{
	/** The way the picture is drawn pointing, in radians: 0 is right, `Math.PI * 0.5` down. */
	public var textureAngle:Float;
	/** How much longer they are for each pixel a second they go: 0.01 at 100 is twice as long. */
	public var stretch:Float;

	public function new(textureAngle:Float = 0.0, stretch:Float = 0.0)
	{
		super(ParticleStage.LOOK);
		this.textureAngle = textureAngle;
		this.stretch = stretch;
		changesScale = stretch != 0.0;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var velocityX = simulation.velocityX, velocityY = simulation.velocityY, rotation = simulation.rotation;
		// A picture that points across is stretched across
		var across = Math.abs(Math.cos(textureAngle)) >= Math.abs(Math.sin(textureAngle));
		var scale = across ? simulation.quads.scaleX : simulation.quads.scaleY;
		for (index in 0...simulation.count)
		{
			var vx = velocityX[index], vy = velocityY[index];
			// One that stops keeps its angle
			if (vx == 0.0 && vy == 0.0) continue;
			rotation[index] = Math.atan2(vy, vx) - textureAngle;
			if (stretch != 0.0) scale[index] *= 1.0 + Math.sqrt(vx * vx + vy * vy) * stretch;
		}
	}
}
