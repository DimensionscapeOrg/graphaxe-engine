package gxe.physics.two.backends.box2dhaxe;

import gxe.physics.two.PhysicsBackendKind2D;
import gxe.physics.two.PhysicsCapabilities2D;
import gxe.physics.two.World2D;
import gxe.physics.two.WorldOptions2D;
import gxe.physics.two._internal.IPhysicsBackend2D;
import gxe.physics.two._internal.IPhysicsWorld2DBackend;

class Box2DHaxeBackend implements IPhysicsBackend2D
{
	public static final instance = new Box2DHaxeBackend();

	public var kind(default, null):PhysicsBackendKind2D;
	public var capabilities(default, null):PhysicsCapabilities2D;

	private function new()
	{
		kind = PhysicsBackendKind2D.BOX2DHAXE;
		capabilities = new PhysicsCapabilities2D(kind);
	}

	public function isAvailable():Bool
	{
		return true;
	}

	public function createWorld(world:World2D, options:WorldOptions2D):IPhysicsWorld2DBackend
	{
		return new Box2DHaxeWorldBackend(world, options);
	}
}
