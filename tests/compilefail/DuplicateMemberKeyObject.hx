package compilefail;

import gxe.GameObject;
import gxe.members.BodyState;

class DuplicateMemberKeyObject extends GameObject
{
	@:member("physics") public var bodyA:BodyState;
	@:member("physics") public var bodyB:BodyState;

	public static function main():Void {}
}
