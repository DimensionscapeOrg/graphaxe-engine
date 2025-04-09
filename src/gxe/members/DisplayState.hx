package gxe.members;

/**
 * Render-facing visibility and alpha truth owned by gameplay objects.
 */
class DisplayState extends State
{
	public var alpha(get, set):Float;
	public var visible:Bool = true;

	private var _alpha:Float = 1.0;

	public function new()
	{
		super();
	}

	private inline function get_alpha():Float
	{
		return _alpha;
	}

	private function set_alpha(value:Float):Float
	{
		var resolved = value;
		if (resolved < 0.0) resolved = 0.0;
		else if (resolved > 1.0) resolved = 1.0;
		_alpha = resolved;
		return resolved;
	}
}
