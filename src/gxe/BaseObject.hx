package gxe;

/**
 * Minimal engine-side root object.
 *
 * `BaseObject` owns lifecycle state only. It intentionally does not assume
 * transform, motion, rendering, or 3D scene responsibilities.
 */
abstract class BaseObject<T = Any>
{
	private static var idEnumerator:Int = 0;

	/** Monotonic object id assigned at construction time. */
	public var id(default, null):Int;

	/** Whether update-style work should run automatically. */
	public var active(get, set):Bool;

	/** Whether the object should participate in update/draw at all. */
	public var exists(get, set):Bool;

	/** Whether `destroy()` has already been called. */
	public var destroyed(default, null):Bool = false;

	/** Optional caller-owned wrapped value. */
	public var inner:Null<T> = null;

	private var _active:Bool = true;
	private var _exists:Bool = true;

	public function new()
	{
		id = idEnumerator++;
	}

	/**
	 * Permanently tears the object down.
	 *
	 * Override in subclasses to release owned resources, then call `super.destroy()`.
	 */
	public function destroy():Void
	{
		if (destroyed) return;
		destroyed = true;
		_active = false;
		_exists = false;
		inner = null;
	}

	/**
	 * Override with update logic.
	 */
	public function update(delta:Float):Void {}

	private inline function get_active():Bool
	{
		return _active;
	}

	private function set_active(value:Bool):Bool
	{
		if (destroyed) return _active;
		_active = value;
		return value;
	}

	private inline function get_exists():Bool
	{
		return _exists;
	}

	private function set_exists(value:Bool):Bool
	{
		if (destroyed) return _exists;
		_exists = value;
		return value;
	}
}
