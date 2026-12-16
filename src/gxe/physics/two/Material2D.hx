package gxe.physics.two;

/**
 * Shared surface material for 2D shapes.
 *
 * Any number of shapes can have the same one, and a change to it reaches them all.
 */
class Material2D
{
	public var density(get, set):Float;
	public var friction(get, set):Float;
	public var restitution(get, set):Float;

	/** The shapes in a world that have this material. They come and go by themselves. **/
	@:allow(gxe.physics.two.Shape2D)
	private var shapes:Array<Shape2D> = [];
	private var _density:Float;
	private var _friction:Float;
	private var _restitution:Float;

	public function new(density:Float = 1.0, friction:Float = 0.2, restitution:Float = 0.0)
	{
		_density = sanitizeDensity(density);
		_friction = sanitizeUnit(friction);
		_restitution = sanitizeUnit(restitution);
	}

	public function clone():Material2D
	{
		return new Material2D(_density, _friction, _restitution);
	}

	private inline function get_density():Float
	{
		return _density;
	}

	private function set_density(value:Float):Float
	{
		_density = sanitizeDensity(value);
		markDirty();
		return _density;
	}

	private inline function get_friction():Float
	{
		return _friction;
	}

	private function set_friction(value:Float):Float
	{
		_friction = sanitizeUnit(value);
		markDirty();
		return _friction;
	}

	private inline function get_restitution():Float
	{
		return _restitution;
	}

	private function set_restitution(value:Float):Float
	{
		_restitution = sanitizeUnit(value);
		markDirty();
		return _restitution;
	}

	private function markDirty():Void
	{
		for (shape in shapes) shape.applyMaterial();
	}

	private static inline function sanitizeDensity(value:Float):Float
	{
		return value >= 0.0 ? value : 0.0;
	}

	private static inline function sanitizeUnit(value:Float):Float
	{
		return value >= 0.0 ? value : 0.0;
	}
}
