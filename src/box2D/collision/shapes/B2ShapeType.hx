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

package box2D.collision.shapes;


@:enum abstract B2ShapeType(Int) from Int to Int {

	var UNKNOWN_SHAPE = 0;
	var CIRCLE_SHAPE = 1;
	var POLYGON_SHAPE = 2;
	var EDGE_SHAPE = 3;
	
}

//static public var e_circleShape:Int = 	0;
//static public var e_polygonShape:Int = 	1;
//static public var e_edgeShape:Int =       2;
//static public var e_shapeTypeCount:Int = 	3;