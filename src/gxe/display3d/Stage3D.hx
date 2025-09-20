package gxe.display3d;

/**
 * Root 3D display-list state owned by a `View3D`.
 */
class Stage3D extends DisplayObjectContainer3D
{
	/** Ambient light color used by the basic renderer. */
	public var ambientLightColor(get, set):Int;
	/** Ambient light intensity used by the basic renderer. */
	public var ambientLightIntensity(get, set):Float;
	/** Stage clear alpha. */
	public var clearAlpha:Float = 0.0;
	/** Stage clear color. */
	public var clearColor:Int = 0x000000;
	/** Whether the renderer should clear the 3D target before drawing. */
	public var clear:Bool = true;
	/** Owning `View3D`, or `null` when detached. */
	public var view(get, never):View3D;

	private var _view:View3D;
	private var _ambientLightColor:Int = 0xFFFFFF;
	private var _ambientLightIntensity:Float = 0.0;

	/**
	 * Creates an empty 3D scene root.
	 */
	public function new()
	{
		super();
	}

	@:allow(gxe.display3d.DisplayObject3D)
	private function __invalidateFromChild():Void
	{
		if (_view != null) _view.invalidateScene();
	}

	@:allow(gxe.display3d.View3D)
	private function __setView(value:View3D):Void
	{
		_view = value;
	}

	private inline function get_view():View3D
	{
		return _view;
	}

	private inline function get_ambientLightColor():Int
	{
		return _ambientLightColor;
	}

	private function set_ambientLightColor(value:Int):Int
	{
		if (_ambientLightColor == value) return value;
		_ambientLightColor = value;
		__invalidateFromChild();
		return value;
	}

	private inline function get_ambientLightIntensity():Float
	{
		return _ambientLightIntensity;
	}

	private function set_ambientLightIntensity(value:Float):Float
	{
		var resolved = value >= 0.0 ? value : 0.0;
		if (_ambientLightIntensity == resolved) return resolved;
		_ambientLightIntensity = resolved;
		__invalidateFromChild();
		return resolved;
	}
}
