/*
* Copyright (c) 2006-2007 Erin Catto http://www.gphysics.com
*
* This software is provided 'as-is', without any express or implied
* warranty.  In no event will the authors be held liable for any damages
* arising from the use of this software.
* Permission is granted to anyone to use this software for any purpose,
* including commercial applications, and to alter it and redistribute it
* freely, subject to the following restrictions:
* 1. The origin of this software must not be misrepresented; you must not
* claim that you wrote the original software. If you use this software
* in a product, an acknowledgment in the product documentation would be
* appreciated but is not required.
* 2. Altered source versions must be plainly marked as such, and must not be
* misrepresented as being the original software.
* 3. This notice may not be removed or altered from any source distribution.
*/

package box2D.dynamics;

import box2D.common.B2Color;
import box2D.common.math.B2Transform;
import box2D.common.math.B2Vec2;

/**
 * Cross-target no-op debug draw shim that replaces the legacy Flash-only
 * version from the older Box2D Haxe port.
 */
class B2DebugDraw
{
	public static var e_shapeBit:Int = 0x0001;
	public static var e_jointBit:Int = 0x0002;
	public static var e_aabbBit:Int = 0x0004;
	public static var e_pairBit:Int = 0x0008;
	public static var e_centerOfMassBit:Int = 0x0010;
	public static var e_controllerBit:Int = 0x0020;

	public var m_sprite:Dynamic;

	private var m_drawFlags:Int = 0;
	private var m_drawScale:Float = 1.0;
	private var m_lineThickness:Float = 1.0;
	private var m_alpha:Float = 1.0;
	private var m_fillAlpha:Float = 1.0;
	private var m_xformScale:Float = 1.0;

	public function new()
	{
		m_sprite = {
			graphics: {
				clear: function():Void {},
				lineStyle: function(?thickness:Dynamic, ?color:Dynamic, ?alpha:Dynamic):Void {},
				moveTo: function(?x:Dynamic, ?y:Dynamic):Void {},
				lineTo: function(?x:Dynamic, ?y:Dynamic):Void {},
				beginFill: function(?color:Dynamic, ?alpha:Dynamic):Void {},
				endFill: function():Void {},
				drawCircle: function(?x:Dynamic, ?y:Dynamic, ?radius:Dynamic):Void {}
			}
		};
	}

	public function setFlags(flags:Int):Void
	{
		m_drawFlags = flags;
	}

	public function getFlags():Int
	{
		return m_drawFlags;
	}

	public function appendFlags(flags:Int):Void
	{
		m_drawFlags |= flags;
	}

	public function clearFlags(flags:Int):Void
	{
		m_drawFlags &= ~flags;
	}

	public function setSprite(sprite:Dynamic):Void
	{
		m_sprite = sprite;
	}

	public function getSprite():Dynamic
	{
		return m_sprite;
	}

	public function setDrawScale(drawScale:Float):Void
	{
		m_drawScale = drawScale;
	}

	public function getDrawScale():Float
	{
		return m_drawScale;
	}

	public function setLineThickness(lineThickness:Float):Void
	{
		m_lineThickness = lineThickness;
	}

	public function getLineThickness():Float
	{
		return m_lineThickness;
	}

	public function setAlpha(alpha:Float):Void
	{
		m_alpha = alpha;
	}

	public function getAlpha():Float
	{
		return m_alpha;
	}

	public function setFillAlpha(alpha:Float):Void
	{
		m_fillAlpha = alpha;
	}

	public function getFillAlpha():Float
	{
		return m_fillAlpha;
	}

	public function setXFormScale(xformScale:Float):Void
	{
		m_xformScale = xformScale;
	}

	public function getXFormScale():Float
	{
		return m_xformScale;
	}

	public function drawPolygon(vertices:Array<B2Vec2>, vertexCount:Int, color:B2Color):Void {}
	public function drawSolidPolygon(vertices:Array<B2Vec2>, vertexCount:Int, color:B2Color):Void {}
	public function drawCircle(center:B2Vec2, radius:Float, color:B2Color):Void {}
	public function drawSolidCircle(center:B2Vec2, radius:Float, axis:B2Vec2, color:B2Color):Void {}
	public function drawSegment(p1:B2Vec2, p2:B2Vec2, color:B2Color):Void {}
	public function drawTransform(xf:B2Transform):Void {}
}
