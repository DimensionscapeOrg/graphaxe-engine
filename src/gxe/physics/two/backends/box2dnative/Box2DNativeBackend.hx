package gxe.physics.two.backends.box2dnative;

import gxe.physics.two.PhysicsBackendKind2D;
import gxe.physics.two.PhysicsCapabilities2D;
import gxe.physics.two.World2D;
import gxe.physics.two.WorldOptions2D;
import gxe.physics.two._internal.IPhysicsBackend2D;
import gxe.physics.two._internal.IPhysicsWorld2DBackend;

class Box2DNativeBackend implements IPhysicsBackend2D
{
	public static final instance = new Box2DNativeBackend();

	public var kind(default, null):PhysicsBackendKind2D;
	public var capabilities(default, null):PhysicsCapabilities2D;

	private function new()
	{
		kind = PhysicsBackendKind2D.BOX2DNATIVE;
		capabilities = new PhysicsCapabilities2D(kind, true);
	}

	public function isAvailable():Bool
	{
		#if (cpp && gxe_box2d_native)
		return true;
		#else
		return false;
		#end
	}

	public function createWorld(world:World2D, options:WorldOptions2D):IPhysicsWorld2DBackend
	{
		return new Box2DNativeWorldBackend(world, options);
	}
}
