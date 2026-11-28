package gxe.particles.actions;

import gxe.particles.ParticleSimulation;
import haxe.ds.Vector;

/**
 * Points particles the way they are going, and can stretch them along it: raindrops, sparks. Or it turns them over to
 * face left or right, as they go: butterflies.
 */
class FaceTravel extends ParticleAction
{
	/** The way the picture is drawn pointing, in radians: 0 is right, `Math.PI * 0.5` down. */
	public var textureAngle:Float;
	/** How much longer they are for each pixel a second they go: 0.01 at 100 is twice as long. */
	public var stretch:Float;
	/** Whether they turn over to face left or right and never tilt, as a picture drawn from the side does: butterflies, birds, fish. */
	public var mirror(default, null):Bool;

	/** How fast across one goes, in pixels a second, before it turns over: one that hovers doesn't flicker. */
	private static inline var TURNS:Float = 6.0;

	public function new(textureAngle:Float = 0.0, stretch:Float = 0.0, mirror:Bool = false)
	{
		super(ParticleStage.LOOK);
		this.textureAngle = textureAngle;
		this.stretch = stretch;
		this.mirror = mirror;
		changesScale = stretch != 0.0 || mirror;
		// Which way each faces
		if (mirror) memory = 1;
	}

	/** @inheritDoc */
	override public function born(simulation:ParticleSimulation, first:Int, end:Int):Void
	{
		if (!mirror) return;
		var faces = simulation.memory(this), drawn = Math.cos(textureAngle) < 0.0 ? -1.0 : 1.0;
		for (index in first...end) faces[index] = drawn;
	}

	/** @inheritDoc */
	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var velocityX = simulation.velocityX, velocityY = simulation.velocityY, rotation = simulation.rotation;
		// A picture that points across is stretched across
		var across = Math.abs(Math.cos(textureAngle)) >= Math.abs(Math.sin(textureAngle));
		var scale = across ? simulation.quads.scaleX : simulation.quads.scaleY;
		if (mirror)
		{
			runMirrored(simulation, scale);
			return;
		}
		for (index in 0...simulation.count)
		{
			var vx = velocityX[index], vy = velocityY[index];
			// One that stops keeps its angle
			if (vx == 0.0 && vy == 0.0) continue;
			rotation[index] = Math.atan2(vy, vx) - textureAngle;
			if (stretch != 0.0) scale[index] *= 1.0 + Math.sqrt(vx * vx + vy * vy) * stretch;
		}
	}

	private function runMirrored(simulation:ParticleSimulation, scale:Vector<Float>):Void
	{
		var velocityX = simulation.velocityX, velocityY = simulation.velocityY, scaleX = simulation.quads.scaleX;
		var faces = simulation.memory(this), drawn = Math.cos(textureAngle) < 0.0 ? -1.0 : 1.0;
		for (index in 0...simulation.count)
		{
			var vx = velocityX[index], vy = velocityY[index];
			if (vx > TURNS) faces[index] = 1.0;
			else if (vx < -TURNS) faces[index] = -1.0;
			if (stretch != 0.0) scale[index] *= 1.0 + Math.sqrt(vx * vx + vy * vy) * stretch;
			scaleX[index] *= faces[index] * drawn;
		}
	}
}
