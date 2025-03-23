package gxe.utils;

/**
 * Small sort helpers for gameplay collections.
 */
class SortUtil
{
	public static inline var ASCENDING:Int = -1;
	public static inline var DESCENDING:Int = 1;

	public static inline function byValues(order:Int, value1:Float, value2:Float):Int
	{
		return compareNumbers(order, value1, value2);
	}

	public static inline function compareNumbers(order:Int, value1:Float, value2:Float):Int
	{
		if (value1 < value2) return order;
		if (value1 > value2) return -order;
		return 0;
	}
}
