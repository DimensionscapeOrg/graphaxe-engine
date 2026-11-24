package gxe.particles.zones;

import gx.math.Point;
import gxe.particles.ParticleSimulation;

/**
 * An area: where an emitter's particles are born, or where they end. Its place is about the effect's source, unless
 * `inWorld`.
 */
abstract class ParticleZone
{
	/** Whether its place is in the world's coordinates, rather than about the effect's source. */
	public var inWorld(default, null):Bool = false;

	/** Puts `out` anywhere in it. */
	public abstract function place(simulation:ParticleSimulation, out:Point):Void;

	/** Whether a point is in it. */
	public abstract function contains(simulation:ParticleSimulation, x:Float, y:Float):Bool;
}
