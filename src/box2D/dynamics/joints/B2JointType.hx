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

package box2D.dynamics.joints;


@:enum abstract B2JointType(Int) from Int to Int {
	
	var UNKNOWN_JOINT = 0;
	var REVOLUTE_JOINT = 1;
	var PRISMATIC_JOINT = 2;
	var DISTANCE_JOINT = 3;
	var PULLEY_JOINT = 4;
	var MOUSE_JOINT = 5;
	var GEAR_JOINT = 6;
	var LINE_JOINT = 7;
	var WELD_JOINT = 8;
	var FRICTION_JOINT = 9;
	
}