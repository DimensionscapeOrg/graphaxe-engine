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

package box2D.dynamics.controllers;

import box2D.dynamics.B2Body;

class B2ControllerEdge 
{
	public function new () {}
	/** provides quick access to other end of this edge */
	public var controller:B2Controller;
	/** the body */
	public var body:B2Body;
	/** the previous controller edge in the controllers's body list */
	public var prevBody:B2ControllerEdge;
	/** the next controller edge in the controllers's body list */
	public var nextBody:B2ControllerEdge;
	/** the previous controller edge in the body's controller list */
	public var prevController:B2ControllerEdge;
	/** the next controller edge in the body's controller list */
	public var nextController:B2ControllerEdge;
}