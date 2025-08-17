package gxe.physics.two._internal;

import gxe.physics.two.PhysicsBackendKind2D;
import gxe.physics.two.PhysicsCapabilities2D;
import gxe.physics.two.World2D;
import gxe.physics.two.WorldOptions2D;

interface IPhysicsBackend2D
{
	public var kind(default, null):PhysicsBackendKind2D;
	public var capabilities(default, null):PhysicsCapabilities2D;
	public function isAvailable():Bool;
	public function createWorld(world:World2D, options:WorldOptions2D):IPhysicsWorld2DBackend;
}
