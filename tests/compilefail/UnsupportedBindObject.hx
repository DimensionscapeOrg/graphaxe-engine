package compilefail;

import gxe.GameObject;
import gxe.members.Behavior;
import gxe.members.BodyState;

private class UnsupportedBindBehavior extends Behavior
{
	public var body:BodyState;

	public function new()
	{
		super();
	}
}

class UnsupportedBindObject extends GameObject
{
	@:member public var body:BodyState;
	@:member @:bind(body) public var behavior:UnsupportedBindBehavior;

	public static function main():Void {}
}
