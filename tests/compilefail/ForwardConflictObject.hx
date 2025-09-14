package compilefail;

import gxe.GameObject;
import gxe.members.LifeState;

class ForwardConflictObject extends GameObject
{
	@:member public var life:LifeState;

	public function kill():Void {}

	public static function main():Void {}
}
