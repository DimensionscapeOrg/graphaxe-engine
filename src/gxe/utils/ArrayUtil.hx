package gxe.utils;

/**
 * Small array helpers that come up frequently in gameplay and engine-side code.
 */
class ArrayUtil
{
	public static inline function fastSplice<T>(array:Array<T>, element:T):Array<T>
	{
		return removeSwap(array, element);
	}

	public static inline function removeSwap<T>(array:Array<T>, element:T):Array<T>
	{
		var index = array.indexOf(element);
		if (index != -1) return swapRemove(array, index);
		return array;
	}

	public static inline function swapAndPop<T>(array:Array<T>, index:Int):Array<T>
	{
		return swapRemove(array, index);
	}

	public static inline function swapRemove<T>(array:Array<T>, index:Int):Array<T>
	{
		if (array == null || index < 0 || index >= array.length) return array;
		array[index] = array[array.length - 1];
		array.pop();
		return array;
	}

	public static inline function swapByIndex<T>(array:Array<T>, index1:Int, index2:Int):Array<T>
	{
		return swapAt(array, index1, index2);
	}

	public static inline function swapAt<T>(array:Array<T>, index1:Int, index2:Int):Array<T>
	{
		var temp = array[index1];
		array[index1] = array[index2];
		array[index2] = temp;
		return array;
	}

	public static inline function safeSwapByIndex<T>(array:Array<T>, index1:Int, index2:Int):Array<T>
	{
		return safeSwapAt(array, index1, index2);
	}

	public static inline function safeSwapAt<T>(array:Array<T>, index1:Int, index2:Int):Array<T>
	{
		if (index1 >= 0 && index1 < array.length && index2 >= 0 && index2 < array.length)
		{
			swapAt(array, index1, index2);
		}
		return array;
	}

	public static inline function swap<T>(array:Array<T>, item1:T, item2:T):Array<T>
	{
		return swapAt(array, array.indexOf(item1), array.indexOf(item2));
	}

	public static inline function safeSwap<T>(array:Array<T>, item1:T, item2:T):Array<T>
	{
		return safeSwapAt(array, array.indexOf(item1), array.indexOf(item2));
	}

	public static function flatten2DArray<T>(array:Array<Array<T>>):Array<T>
	{
		return flatten2D(array);
	}

	public static function flatten2D<T>(array:Array<Array<T>>):Array<T>
	{
		var result:Array<T> = [];
		for (innerArray in array)
		{
			for (element in innerArray)
			{
				result.push(element);
			}
		}
		return result;
	}

	public static function equals<T>(array1:Array<T>, array2:Array<T>):Bool
	{
		if (array1 == null && array2 == null) return true;
		if (array1 == null || array2 == null) return false;
		if (array1.length != array2.length) return false;

		for (i in 0...array1.length)
		{
			if (array1[i] != array2[i]) return false;
		}

		return true;
	}

	public static function last<T>(array:Array<T>):Null<T>
	{
		if (array == null || array.length == 0) return null;
		return array[array.length - 1];
	}

	public static function safePush<T>(array:Null<Array<T>>, element:T):Array<T>
	{
		return pushOrCreate(array, element);
	}

	public static function pushOrCreate<T>(array:Null<Array<T>>, element:T):Array<T>
	{
		if (array == null) array = [];
		array.push(element);
		return array;
	}

	public static inline function contains<T>(array:Array<T>, element:T):Bool
	{
		return array.indexOf(element) != -1;
	}

	public static inline function safeContains<T>(array:Null<Array<T>>, element:T):Bool
	{
		return array != null && contains(array, element);
	}
}
