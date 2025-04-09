package gxe.members;

import gxe.BaseObject;
import gxe.GameObject;

/**
 * Universal structural base for `GameObject` composition.
 *
 * Concrete members may be passive, active, or somewhere in between. The
 * compile-time object builder cares about members as a single composition
 * unit; semantic subclasses like `State`, `Behavior`, and `Controller` exist
 * for readability, not to force separate runtime taxonomies.
 */
abstract class Member<T = Any> extends BaseObject<T>
{
	/** Owning game object, or `null` when detached. */
	public var owner(default, null):GameObject<Any>;

	public function new()
	{
		super();
	}

	public function removeFromOwner():Void
	{
		detachFromOwner();
	}

	public function onAttach():Void {}

	public function onDetach():Void {}

	override public function destroy():Void
	{
		if (destroyed) return;
		detachFromOwner();
		super.destroy();
	}

	public function attachTo(value:GameObject<Any>):Void
	{
		if (destroyed || owner == value) return;
		if (owner != null) detachFromOwner();
		owner = value;
		onAttach();
	}

	public function detachFromOwner():Void
	{
		if (owner == null) return;
		var previousOwner = owner;
		onDetach();
		if (owner == previousOwner) owner = null;
	}
}
