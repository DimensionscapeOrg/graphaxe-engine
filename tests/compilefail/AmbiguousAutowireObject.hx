package compilefail;

import gxe.GameObject;
import gxe.members.Behavior;
import gxe.members.BodyState;
import gxe.members.TransformState;

private class AmbiguousTransformBehavior extends Behavior
{
	public var transform:TransformState;

	public function new()
	{
		super();
	}
}

class AmbiguousAutowireObject extends GameObject
{
	@:member public var bodyA:BodyState;
	@:member public var bodyB:BodyState;
	@:member public var behavior:AmbiguousTransformBehavior;

	public static function main():Void {}
}
