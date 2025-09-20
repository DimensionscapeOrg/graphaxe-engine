package gxe.display3d;

/**
 * 3D node that can own an ordered list of child nodes.
 */
class DisplayObjectContainer3D extends DisplayObject3D
{
	/** Number of children currently attached. */
	public var numChildren(get, never):Int;

	private var children:Array<DisplayObject3D> = [];

	/**
	 * Creates an empty 3D container node.
	 */
	public function new()
	{
		super();
	}

	/**
	 * Appends a child to the end of the child list.
	 *
	 * @param child Child node to add.
	 * @return The child instance for chaining.
	 */
	public function addChild(child:DisplayObject3D):DisplayObject3D
	{
		return addChildAt(child, children.length);
	}

	/**
	 * Inserts a child at a specific index.
	 *
	 * Existing parents are cleared automatically before insertion.
	 *
	 * @param child Child node to add.
	 * @param index Target index. Values outside the valid range are clamped.
	 * @return The child instance for chaining.
	 */
	public function addChildAt(child:DisplayObject3D, index:Int):DisplayObject3D
	{
		if (child == null || child == this) return child;
		if (index < 0) index = 0;
		if (index > children.length) index = children.length;

		if (child.parent == this)
		{
			setChildIndex(child, index);
			return child;
		}

		child.removeFromParent();
		children.insert(index, child);
		child.__setParent(this);
		invalidate();
		return child;
	}

	/**
	 * Disposes every child recursively before removing this container from its parent.
	 */
	public override function dispose():Void
	{
		var snapshot = children.copy();
		children.resize(0);
		for (child in snapshot)
		{
			if (child == null) continue;
			child.__setParent(null);
			child.dispose();
		}
		super.dispose();
	}

	/**
	 * Returns a child by zero-based index.
	 *
	 * Negative indices address from the end of the child list.
	 *
	 * @param index Child index to resolve.
	 * @return Matching child, or `null` when out of range.
	 */
	public function getChildAt(index:Int):DisplayObject3D
	{
		if (index < 0) index = children.length + index;
		return index >= 0 && index < children.length ? children[index] : null;
	}

	/**
	 * Returns the first child with a matching `name`.
	 *
	 * @param name Name to match.
	 * @return Matching child, or `null` when none is found.
	 */
	public function getChildByName(name:String):DisplayObject3D
	{
		for (child in children)
		{
			if (child.name == name) return child;
		}

		return null;
	}

	/**
	 * Returns a snapshot copy of the current child list.
	 *
	 * @return New array containing the current children in draw order.
	 */
	public function getChildren():Array<DisplayObject3D>
	{
		return children.copy();
	}

	/**
	 * Returns the current index of a child.
	 *
	 * @param child Child instance to search for.
	 * @return Zero-based index, or `-1` when the child is not attached.
	 */
	public function getChildIndex(child:DisplayObject3D):Int
	{
		return children.indexOf(child);
	}

	/**
	 * Removes a specific child from the container.
	 *
	 * @param child Child instance to remove.
	 * @return The removed child, or `null` when it was not attached.
	 */
	public function removeChild(child:DisplayObject3D):DisplayObject3D
	{
		if (child == null) return null;
		return removeChildAt(children.indexOf(child));
	}

	/**
	 * Removes a child by index.
	 *
	 * @param index Zero-based child index.
	 * @return The removed child, or `null` when the index is out of range.
	 */
	public function removeChildAt(index:Int):DisplayObject3D
	{
		if (index < 0 || index >= children.length) return null;
		var child = children[index];
		children.splice(index, 1);
		child.__setParent(null);
		invalidate();
		return child;
	}

	/**
	 * Reorders an existing child within the container.
	 *
	 * @param child Child instance to move.
	 * @param index Target index. Values outside the valid range are clamped.
	 */
	public function setChildIndex(child:DisplayObject3D, index:Int):Void
	{
		var currentIndex = children.indexOf(child);
		if (currentIndex < 0) return;

		if (index < 0) index = 0;
		if (index >= children.length) index = children.length - 1;
		if (currentIndex == index) return;

		children.splice(currentIndex, 1);
		children.insert(index, child);
		invalidate();
	}

	private inline function get_numChildren():Int
	{
		return children.length;
	}
}
