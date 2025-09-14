package compilefail;

import gxe.GameObject;
import gxe.members.Behavior;

private class CycleBehaviorA extends Behavior
{
	public var behaviorB:CycleBehaviorB;

	public function new()
	{
		super();
	}
}

private class CycleBehaviorB extends Behavior
{
	public var behaviorA:CycleBehaviorA;

	public function new()
	{
		super();
	}
}

class DependencyCycleObject extends GameObject
{
	@:member public var behaviorA:CycleBehaviorA;
	@:member public var behaviorB:CycleBehaviorB;

	public static function main():Void {}
}
