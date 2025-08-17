package gxe.physics.two._internal;

import gxe.physics.two.PhysicsBackendKind2D;
import gxe.physics.two.backends.box2dhaxe.Box2DHaxeBackend;
import gxe.physics.two.backends.box2dnative.Box2DNativeBackend;

class PhysicsBackends2D
{
	public static function select(kind:PhysicsBackendKind2D):IPhysicsBackend2D
	{
		return switch (kind)
		{
			case PhysicsBackendKind2D.AUTO:
				if (Box2DNativeBackend.instance.isAvailable()) cast Box2DNativeBackend.instance;
				else cast Box2DHaxeBackend.instance;
			case PhysicsBackendKind2D.BOX2DHAXE:
				cast Box2DHaxeBackend.instance;
			case PhysicsBackendKind2D.BOX2DNATIVE:
				if (!Box2DNativeBackend.instance.isAvailable())
				{
					throw "gxe.physics.two: native Box2D backend is not available on this target.";
				}
				cast Box2DNativeBackend.instance;
			default:
				throw "gxe.physics.two: unknown backend `" + kind + "`.";
		}
	}
}
