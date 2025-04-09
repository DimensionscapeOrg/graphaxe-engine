package gxe.members;

/**
 * Gameplay-style living/dead lifecycle hosted on a member instead of the base
 * engine root.
 */
class LifeState extends State
{
	public var alive(default, set):Bool = true;

	public function new()
	{
		super();
	}

	@:forward
	public function kill():Void
	{
		alive = false;
		exists = false;
		if (owner != null) owner.exists = false;
	}

	@:forward
	public function revive():Void
	{
		if (destroyed) return;
		alive = true;
		exists = true;
		if (owner != null) owner.exists = true;
	}

	private function set_alive(value:Bool):Bool
	{
		if (destroyed) return alive;
		alive = value;
		return value;
	}
}
