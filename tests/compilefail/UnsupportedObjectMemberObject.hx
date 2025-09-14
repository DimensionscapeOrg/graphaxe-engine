package compilefail;

import gxe.GameObject;

private class UnsupportedThing
{
	public function new()
	{
	}
}

class UnsupportedObjectMemberObject extends GameObject
{
	@:member public var bad:UnsupportedThing;

	public static function main():Void {}
}
