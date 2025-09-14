package compilefail;

import gx.display.Sprite;
import gxe.GameObject;

class DuplicateDisplayObject extends GameObject
{
	@:display public var primary:Sprite;
	@:display public var secondary:Sprite;

	public static function main():Void {}
}
