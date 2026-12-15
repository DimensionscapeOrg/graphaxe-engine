# Third-Party Notices

Graphaxe Engine is licensed under the Mozilla Public License 2.0, in [LICENSE](./LICENSE). It has parts that come from other
projects. Those are listed here, with the licences they came under. If you ship a game made with Graphaxe Engine, ship these
notices with it, and those of [Graphaxe](https://github.com/DimensionscapeOrg/graphaxe).

## Box2D, in Haxe

`src/box2D` is a port of Box2D 2.1 to Haxe, by way of Box2DFlash and the
[Haxe port kept by OpenFL](https://github.com/openfl/box2d), and is changed here. `gxe.physics.two` runs on it wherever the
native version isn't compiled in.

```text
Copyright (c) 2006-2007 Erin Catto http://www.gphysics.com

This software is provided 'as-is', without any express or implied
warranty.  In no event will the authors be held liable for any damages
arising from the use of this software.
Permission is granted to anyone to use this software for any purpose,
including commercial applications, and to alter it and redistribute it
freely, subject to the following restrictions:
1. The origin of this software must not be misrepresented; you must not
claim that you wrote the original software. If you use this software
in a product, an acknowledgment in the product documentation would be
appreciated but is not required.
2. Altered source versions must be plainly marked as such, and must not be
misrepresented as being the original software.
3. This notice may not be removed or altered from any source distribution.
```

## Box2D 3.1

`project/lib/box2d/upstream` is [Box2D](https://github.com/erincatto/box2d) v3.1.1, unchanged. It is compiled in only with the
define `gxe_box2d_native`.

```text
MIT License

Copyright (c) 2022 Erin Catto

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## HaxeFlixel

`gxe.utils.ArrayUtil`, `CleanupUtil`, `CollisionUtil`, `MathUtil`, `Random`, `SortUtil` and `StringUtil`, `gxe.flags.Axes`, and
the following and effects of `gxe.camera.Camera2D`, `CameraFollow2D` and `gxe.utils.CameraEffects` have parts adapted from
[HaxeFlixel](https://github.com/HaxeFlixel/flixel).

```text
The MIT License (MIT)

Copyright (c) 2009 Adam 'Atomic' Saltsman
Copyright (c) 2012 Matt Tuttle
Copyright (c) 2013 HaxeFlixel Team

Permission is hereby granted, free of charge, to any person
obtaining a copy of this software and associated documentation
files (the "Software"), to deal in the Software without
restriction, including without limitation the rights to use,
copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the
Software is furnished to do so, subject to the following
conditions:

The above copyright notice and this permission notice shall be
included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES
OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
OTHER DEALINGS IN THE SOFTWARE.
```
