package gxe.physics.two;

/**
 * Shared 2D collision shape attached to a `Body2D`.
 *
 * Its size and its offset from the body are in meters: see `World2D` for how that goes with pixels.
 */
class Shape2D
{
	public var destroyed(default, null):Bool = false;
	public var body(default, null):Body2D = null;
	public var material(default, null):Material2D;
	public var type(default, null):ShapeType2D = ShapeType2D.NONE;

	public var radius(default, null):Float = 0.0;
	public var width(default, null):Float = 0.0;
	public var height(default, null):Float = 0.0;
	public var offsetX(default, null):Float = 0.0;
	public var offsetY(default, null):Float = 0.0;
	public var rotation(default, null):Float = 0.0;

	public var sensor(get, set):Bool;
	public var categoryBits(get, set):Int;
	public var maskBits(get, set):Int;
	public var groupIndex(get, set):Int;

	@:dox(hide) public var backendHandle:Dynamic = null;

	private var _sensor:Bool = false;
	private var _categoryBits:Int = 0x0001;
	private var _maskBits:Int = -1;
	private var _groupIndex:Int = 0;
	private var followsMaterial:Bool = false;

	public function new(?material:Material2D)
	{
		this.material = material != null ? material : new Material2D();
	}

	public static function circle(radius:Float, offsetX:Float = 0.0, offsetY:Float = 0.0, ?material:Material2D):Shape2D
	{
		return new Shape2D(material).setCircle(radius, offsetX, offsetY);
	}

	public static function box(width:Float, height:Float, offsetX:Float = 0.0, offsetY:Float = 0.0, rotation:Float = 0.0, ?material:Material2D):Shape2D
	{
		return new Shape2D(material).setBox(width, height, offsetX, offsetY, rotation);
	}

	public function setCircle(radius:Float, offsetX:Float = 0.0, offsetY:Float = 0.0):Shape2D
	{
		type = ShapeType2D.CIRCLE;
		this.radius = radius > 0.0 ? radius : 0.0;
		width = this.radius * 2.0;
		height = this.radius * 2.0;
		this.offsetX = offsetX;
		this.offsetY = offsetY;
		rotation = 0.0;
		invalidateGeometry();
		return this;
	}

	public function setBox(width:Float, height:Float, offsetX:Float = 0.0, offsetY:Float = 0.0, rotation:Float = 0.0):Shape2D
	{
		type = ShapeType2D.BOX;
		this.width = width > 0.0 ? width : 0.0;
		this.height = height > 0.0 ? height : 0.0;
		radius = 0.0;
		this.offsetX = offsetX;
		this.offsetY = offsetY;
		this.rotation = rotation;
		invalidateGeometry();
		return this;
	}

	public function destroy():Void
	{
		if (destroyed) return;
		destroyed = true;
		if (body != null) body.removeShape(this);
	}

	private inline function get_sensor():Bool
	{
		return _sensor;
	}

	private function set_sensor(value:Bool):Bool
	{
		if (_sensor == value) return value;
		_sensor = value;
		if (body != null && body.world != null && !destroyed)
		{
			body.world.backend.setShapeSensor(this, value);
			body.world.contacts.tell();
		}
		return _sensor;
	}

	private inline function get_categoryBits():Int
	{
		return _categoryBits;
	}

	private function set_categoryBits(value:Int):Int
	{
		if (_categoryBits == value) return value;
		_categoryBits = value;
		applyFilter();
		return _categoryBits;
	}

	private inline function get_maskBits():Int
	{
		return _maskBits;
	}

	private function set_maskBits(value:Int):Int
	{
		if (_maskBits == value) return value;
		_maskBits = value;
		applyFilter();
		return _maskBits;
	}

	private inline function get_groupIndex():Int
	{
		return _groupIndex;
	}

	private function set_groupIndex(value:Int):Int
	{
		if (_groupIndex == value) return value;
		_groupIndex = value;
		applyFilter();
		return _groupIndex;
	}

	@:dox(hide)
	public function attachToBody(body:Body2D):Void
	{
		this.body = body;
		followMaterial();
	}

	@:dox(hide)
	public function detachFromBody():Void
	{
		body = null;
		backendHandle = null;
		followMaterial();
	}

	/**
	 * Has the material tell this shape of its changes while the shape is in a world, and no longer: a material kept for
	 * the whole game would keep every shape that ever had it.
	 */
	@:allow(gxe.physics.two.Body2D)
	private function followMaterial():Void
	{
		var follows = body != null && body.world != null;
		if (follows == followsMaterial) return;
		followsMaterial = follows;
		if (follows) material.shapes.push(this);
		else material.shapes.remove(this);
	}

	private function invalidateGeometry():Void
	{
		if (body != null && body.world != null && !destroyed)
		{
			body.world.backend.recreateShape(this);
			body.world.contacts.tell();
		}
	}

	@:allow(gxe.physics.two.Material2D)
	private function applyMaterial():Void
	{
		body.world.backend.setShapeMaterial(this);
	}

	private function applyFilter():Void
	{
		if (body != null && body.world != null && !destroyed)
		{
			body.world.backend.setShapeFilter(this, _categoryBits, _maskBits, _groupIndex);
		}
	}
}
