package gxe.utils;

import gx.display.DisplayObject;

/**
 * Null-safe cleanup helpers for destroy/dispose/detach patterns.
 */
class CleanupUtil
{
	/**
	 * Calls `destroy()` on an object when it is non-null and returns `null`.
	 *
	 * @param object Object to destroy.
	 * @return Always `null`, which makes this handy inside assignment chains.
	 */
	public static function destroy<T:{function destroy():Void;}>(object:Null<T>):Null<T>
	{
		if (object != null)
		{
			object.destroy();
		}

		return null;
	}

	/**
	 * Calls `destroy()` on every element in an array, clears the array, and returns `null`.
	 *
	 * @param array Array to destroy and clear.
	 * @return Always `null`.
	 */
	public static function destroyArray<T:{function destroy():Void;}>(array:Null<Array<T>>):Null<Array<T>>
	{
		if (array != null)
		{
			for (item in array)
			{
				destroy(item);
			}

			array.splice(0, array.length);
		}

		return null;
	}

	/**
	 * Calls `dispose()` on an object when it is non-null and returns `null`.
	 *
	 * @param object Object to dispose.
	 * @return Always `null`.
	 */
	public static function dispose<T:{function dispose():Void;}>(object:Null<T>):Null<T>
	{
		if (object != null)
		{
			object.dispose();
		}

		return null;
	}

	/**
	 * Calls `dispose()` on every element in an array, clears the array, and returns `null`.
	 *
	 * @param array Array to dispose and clear.
	 * @return Always `null`.
	 */
	public static function disposeArray<T:{function dispose():Void;}>(array:Null<Array<T>>):Null<Array<T>>
	{
		if (array != null)
		{
			for (item in array)
			{
				dispose(item);
			}

			array.splice(0, array.length);
		}

		return null;
	}

	/**
	 * Removes a display object from its parent and optionally disposes it.
	 *
	 * @param displayObject Display object to detach.
	 * @param disposeObject Whether `removeFromParent()` should also dispose the object.
	 * @return Always `null`.
	 */
	public static function detachDisplayObject<T:DisplayObject>(displayObject:Null<T>, disposeObject:Bool = false):Null<T>
	{
		if (displayObject != null)
		{
			displayObject.removeFromParent(disposeObject);
		}

		return null;
	}

	public static inline function removeFromParent<T:DisplayObject>(displayObject:Null<T>, disposeObject:Bool = false):Null<T>
	{
		return detachDisplayObject(displayObject, disposeObject);
	}
}
