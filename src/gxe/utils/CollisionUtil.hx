package gxe.utils;

import gx.math.Point;
import gx.math.Rectangle;

/**
 * Small collision and geometry helpers that are broadly useful in gameplay
 * code and stay independent of any specific object architecture.
 */
class CollisionUtil
{
	/**
	 * Checks whether a point lies inside rectangle coordinates.
	 *
	 * This is an alias for `containsPointXY()`.
	 *
	 * @param pointX Point X.
	 * @param pointY Point Y.
	 * @param rectX Rectangle X.
	 * @param rectY Rectangle Y.
	 * @param rectWidth Rectangle width.
	 * @param rectHeight Rectangle height.
	 * @return `true` when the point lies inside or on the rectangle bounds.
	 */
	public static function pointInCoordinates(pointX:Float, pointY:Float, rectX:Float, rectY:Float, rectWidth:Float, rectHeight:Float):Bool
	{
		return containsPointXY(pointX, pointY, rectX, rectY, rectWidth, rectHeight);
	}

	/**
	 * Checks whether a point lies inside rectangle coordinates.
	 *
	 * @param pointX Point X.
	 * @param pointY Point Y.
	 * @param rectX Rectangle X.
	 * @param rectY Rectangle Y.
	 * @param rectWidth Rectangle width.
	 * @param rectHeight Rectangle height.
	 * @return `true` when the point lies inside or on the rectangle bounds.
	 */
	public static function containsPointXY(pointX:Float, pointY:Float, rectX:Float, rectY:Float, rectWidth:Float, rectHeight:Float):Bool
	{
		return pointX >= rectX && pointX <= rectX + rectWidth && pointY >= rectY && pointY <= rectY + rectHeight;
	}

	public static function pointInRectangle(pointX:Float, pointY:Float, rect:Rectangle):Bool
	{
		return rect != null && rect.contains(pointX, pointY);
	}

	public static inline function pointInRect(point:Point, rect:Rectangle):Bool
	{
		return point != null && pointInRectangle(point.x, point.y, rect);
	}

	/**
	 * Computes where a segment first enters a rectangle.
	 *
	 * This is an alias for `segmentRectEntry()`.
	 *
	 * @param rect Rectangle to test.
	 * @param start Segment start point.
	 * @param end Segment end point.
	 * @param result Optional point to reuse.
	 * @return Entry point, or `null` when the segment never enters the rectangle.
	 */
	public static function calcRectEntry(rect:Rectangle, start:Point, end:Point, ?result:Point):Null<Point>
	{
		return segmentRectEntry(rect, start, end, result);
	}

	/**
	 * Computes where a segment first enters a rectangle.
	 *
	 * @param rect Rectangle to test.
	 * @param start Segment start point.
	 * @param end Segment end point.
	 * @param result Optional point to reuse.
	 * @return Entry point, or `null` when the segment never enters the rectangle.
	 */
	public static function segmentRectEntry(rect:Rectangle, start:Point, end:Point, ?result:Point):Null<Point>
	{
		inline function getResult(x:Float, y:Float):Point
		{
			if (result == null) result = new Point();
			return result.setTo(x, y);
		}

		if (rect == null || start == null || end == null) return null;
		if (rect.containsPoint(start)) return getResult(start.x, start.y);

		if ((start.y < rect.top && end.y < rect.top)
			|| (start.y > rect.bottom && end.y > rect.bottom)
			|| (start.x > rect.right && end.x > rect.right)
			|| (start.x < rect.left && end.x < rect.left))
		{
			return null;
		}

		if (start.x == end.x)
		{
			if (start.y < rect.top) return getResult(start.x, rect.top);
			return getResult(start.x, rect.bottom);
		}

		var slope = (start.y - end.y) / (start.x - end.x);
		var intercept = start.y - slope * start.x;
		var leftY = slope * rect.left + intercept;
		var rightY = slope * rect.right + intercept;

		if ((leftY < rect.top && rightY < rect.top) || (leftY > rect.bottom && rightY > rect.bottom))
		{
			return null;
		}
		else if (start.x < end.x)
		{
			if (leftY < rect.top) return getResult((rect.top - intercept) / slope, rect.top);
			if (leftY > rect.bottom) return getResult((rect.bottom - intercept) / slope, rect.bottom);
			return getResult(rect.left, leftY);
		}

		if (rightY < rect.top) return getResult((rect.top - intercept) / slope, rect.top);
		if (rightY > rect.bottom) return getResult((rect.bottom - intercept) / slope, rect.bottom);
		return getResult(rect.right, rightY);
	}

	/**
	 * Computes where a segment exits a rectangle.
	 *
	 * This is an alias for `segmentRectExit()`.
	 *
	 * @param rect Rectangle to test.
	 * @param start Segment start point.
	 * @param end Segment end point.
	 * @param result Optional point to reuse.
	 * @return Exit point, or `null` when the segment does not cross the rectangle.
	 */
	public static inline function calcRectExit(rect:Rectangle, start:Point, end:Point, ?result:Point):Null<Point>
	{
		return segmentRectExit(rect, start, end, result);
	}

	/**
	 * Computes where a segment exits a rectangle.
	 *
	 * @param rect Rectangle to test.
	 * @param start Segment start point.
	 * @param end Segment end point.
	 * @param result Optional point to reuse.
	 * @return Exit point, or `null` when the segment does not cross the rectangle.
	 */
	public static inline function segmentRectExit(rect:Rectangle, start:Point, end:Point, ?result:Point):Null<Point>
	{
		return segmentRectEntry(rect, end, start, result);
	}
}
