# Graphaxe Engine

Graphaxe Engine is a game engine on top of [Graphaxe](https://github.com/DimensionscapeOrg/graphaxe). Graphaxe draws, plays
sound and loads assets; the engine adds what a game is made of:

- **Game states** on a stack: play, pause menus, dialogs and transitions.
- **Input** by name: keys, mouse, gamepads, joysticks and on-screen touch controls all press the same actions and move the
  same axes.
- **Cameras** for 2D and 3D, with following, dead zones and shakes.
- **Game objects** put together from parts such as a body, a motion and a picture, wired up when you compile.
- **2D physics** on Box2D, with one API for the Haxe version, which runs everywhere, and the native one.
- **Particles** for weather and spells, written in code, in JSON or in Particle Designer.
- **Pathfinding** with A* and Dijkstra, over tile maps or your own graph.
- **A 3D display list** that sits among 2D objects: meshes, OBJ and glTF models, lights, billboards, and 2D content on
  surfaces in 3D.
- **Texture batching at run time**: textures used together are moved into shared storage while the game runs, so that it
  needs fewer draw calls.

## Install

```bash
haxelib install graphaxe-engine
```

It needs Haxe 4.3 or later and [Graphaxe](https://github.com/DimensionscapeOrg/graphaxe), whose readme says how to set up the
`graphaxe` command.

## A first game

A crate that falls to the ground, and jumps with the space bar. `src/Main.hx`:

```haxe
import gx.display.Quad;
import gxe.game.GameApplication;
import gxe.physics.two.Body2D;
import gxe.physics.two.BodyType2D;
import gxe.physics.two.World2D;
import gxe.state.GameState;
import lime.ui.KeyCode;

class Main extends GameApplication
{
	public function new()
	{
		super(null, 960, 540);
		engine.switchState(new PlayState());
	}
}

class PlayState extends GameState
{
	static inline var METER = 50.0; // pixels

	var world = new World2D().setGravity(0, 9.8); // metres and seconds, y down
	var crate:Body2D;
	var picture = new Quad(METER, METER, 0xF4D35E);

	override public function create():Void
	{
		var ground = new Quad(960, 40, 0x3A5A40);
		ground.y = 500;
		contentRoot.addChild(ground);
		contentRoot.addChild(picture);
		picture.alignPivot();

		var floor = world.createBody(BodyType2D.STATIC).setPosition(9.6, 10.4);
		floor.addBox(19.2, 0.8);
		crate = world.createBody().setPosition(9.6, 2);
		crate.addBox(1, 1);

		context.input.bindKeyAction("jump", KeyCode.SPACE);
	}

	override public function update(delta:Float):Void
	{
		super.update(delta);
		if (context.input.wasActionPressed("jump")) crate.setLinearVelocity(0, -6);
		world.step(delta);
		picture.x = crate.x * METER;
		picture.y = crate.y * METER;
		picture.rotation = crate.angle;
	}

	override public function destroy():Void
	{
		world.destroy();
		super.destroy();
	}
}
```

And `Graphaxe.hx`, the project:

```haxe
import gx.build.Project;
import gx.build.ProjectSpec.LibrarySpec;
import gx.build.ProjectSpec;

class Graphaxe
{
	public static final project:ProjectSpec = Project.named("Main")
		.source("src")
		.identity("falling-crate", "Falling Crate")
		.library(LibrarySpec.haxelib("graphaxe-engine"))
		.window(function(window)
		{
			window.size(960, 540);
			window.background(0x07131B);
			window.depthBuffer();
			window.stencilBuffer();
		})
		.graphaxe(function(runtime) runtime.size(960, 540))
		.done();
}
```

Run it in a browser, or as a Windows program:

```bash
graphaxe test html5
graphaxe test windows
```

The depth and stencil buffers are for the 3D view, which every game has.

### Keep the game apart from the picture

The crate's game and its pictures share one state to keep the example short. In a bigger game, put the rules in classes of
their own and let the state show them. `gxe.physics` doesn't need the display list, so such a class also runs without a
window, in a test for example. `src/CrateWorld.hx`:

```haxe
import gxe.physics.two.Body2D;
import gxe.physics.two.BodyType2D;
import gxe.physics.two.World2D;

class CrateWorld
{
	public final crate:Body2D;

	final world = new World2D().setGravity(0, 9.8);

	public function new()
	{
		var floor = world.createBody(BodyType2D.STATIC).setPosition(9.6, 10.4);
		floor.addBox(19.2, 0.8);
		crate = world.createBody().setPosition(9.6, 2);
		crate.addBox(1, 1);
	}

	public function jump():Void
	{
		crate.setLinearVelocity(0, -6);
	}

	public function step(delta:Float):Void
	{
		world.step(delta);
	}

	public function destroy():Void
	{
		world.destroy();
	}
}
```

The state then has the pictures and the keys:

```haxe
class PlayState extends GameState
{
	static inline var METER = 50.0; // pixels

	var game = new CrateWorld();
	var picture = new Quad(METER, METER, 0xF4D35E);

	override public function create():Void
	{
		var ground = new Quad(960, 40, 0x3A5A40);
		ground.y = 500;
		contentRoot.addChild(ground);
		contentRoot.addChild(picture);
		picture.alignPivot();

		context.input.bindKeyAction("jump", KeyCode.SPACE);
	}

	override public function update(delta:Float):Void
	{
		super.update(delta);
		if (context.input.wasActionPressed("jump")) game.jump();
		game.step(delta);
		picture.x = game.crate.x * METER;
		picture.y = game.crate.y * METER;
		picture.rotation = game.crate.angle;
	}

	override public function destroy():Void
	{
		game.destroy();
		super.destroy();
	}
}
```

## How a game is put together

`GameApplication` is the root of the display list. It has an `Engine`, which runs the input and the state stack, and one
`View3D`, which the states share.

A `GameState` is one screen of the game. Each has:

- `contentRoot`, the 2D world, which `camera2D` moves
- `underlayRoot`, `overlayRoot` and `hudRoot`, which stay still on the screen: behind everything, in front of the 3D scene,
  and in front of it all
- `scene3D`, its 3D scene, which `camera3D` looks at. It is drawn between `contentRoot` and `overlayRoot`.
- services, for what the parts of a state share: `setService(cls, value)` and `getService(cls)`

`engine.switchState()` replaces the state, `pushState()` puts one on top, and `popState()` goes back. A pause menu is a state
with `obscuresBelow = false`, so that the game stays in view; it stops as long as `blocksBelowUpdate` is true.
`gxe.state.transitions` has fades between states.

A `GameObject` is made of members: states such as `BodyState`, behaviors such as `Motion`, and controllers of your own.
Declare each with `@:member`, and the picture with `@:display`. Members find each other when you compile, by name or by type,
and a mistake is a compile error. Use game objects for the things that act in your game, and plain Graphaxe display objects
for the rest.

## Input

Give actions and axes names, bind them, and read only the names:

```haxe
var input = context.input;
input.bindKeyAction("jump", KeyCode.SPACE);
input.bindGamepadAction("jump", GamepadButton.A);
input.bindKeyAxis("moveX", KeyCode.LEFT, KeyCode.RIGHT);

if (input.wasActionPressed("jump")) jump();
x += input.getAxis("moveX") * speed * delta;
```

For phones, connect Graphaxe's `VirtualDPad`, `VirtualStick` and `VirtualButton` to the same names; see
[touch input](docs/touch-input.md).

## Physics

`gxe.physics.two` has static, kinematic and dynamic bodies made of boxes and circles, with density, friction and restitution,
sensors, collision filters, contact events, forces and impulses, ray casts, and finding the shapes at a point or in a
rectangle. It works in meters, kilograms and seconds. It has no joints, polygons or capsules yet, and no 3D physics.

`WorldOptions2D.backend` chooses what runs it:

| Backend | Where |
| --- | --- |
| `BOX2DHAXE` | Everywhere. |
| `BOX2DNATIVE` | C++ builds with the define `gxe_box2d_native`. It throws anywhere else. |
| `AUTO` (default) | The native one where it was compiled in, otherwise the Haxe one. |

## Particles

An effect is made of emitters, each with a clock, a zone, a start and a list of actions. A `ParticleWorld`, kept by a state,
holds what effects share: the wind, what the camera shows, and how many particles there may be.

```haxe
var particles = setService(ParticleWorld, new ParticleWorld(atlas));
contentRoot.addChild(particles.play(context.runtime.assets.get(Assets.effects.snow)));
```

See [particles](docs/particles.md).

## 3D

Down is `+Y` in 3D, as in 2D. Read [3D coordinates](COORDINATES.md) before you place a camera or bring in a model.

- `View3D` is a display object with a 3D scene in it. Put 2D objects around it as usual.
- `Mesh3D` draws your own geometry, and `gxe.display3d.primitives` has planes, boxes, cubes and spheres.
- `Model3D` loads OBJ (with MTL), glTF and GLB.
- `Image3D` is a picture in the scene, which can turn to face the camera. `Surface` shows any 2D display object there.
- `gxe.display3d.light` has directional, point and spot lights, next to the ambient light of the stage.

What it doesn't do yet:

- glTF animations aren't played; a model with a skeleton stands in the pose it was saved in. Of its materials, the base color
  and the base color's texture are used.
- There are no normal maps, no physically based materials and no shadows.
- A scene with a point or spot light, or with more than four directional ones, is lit on the CPU, which is much slower.

### Counting what 3D costs

Add the engine's counters to Graphaxe's statistics panel:

```haxe
var stats = new gx.core.StatsDisplay();
stats.addProvider(new gxe.rendering.StatsProvider3D(runtime));
addChild(stats);
```

It shows the latest frame, for all 3D views together:

- `3D calls`: draw calls
- `3D meshes`: meshes drawn. Several that share geometry and a texture can take one call.
- `3D tris`: triangles sent, before any are clipped away
- `3D upKB`: geometry uploaded, in KB. It is zero while no geometry changes.
- `3D cpu ms`: time spent sorting and sending 3D scenes. It is not the graphics card's time.

A 3D view that hasn't changed isn't drawn again, and counts for nothing. Only `Basic3DRenderer`, the default, is counted.

The panel's own `2D calls` counts a 3D view as well, so don't add the two up.

## Textures

`engine.assets` watches which textures are drawn together and copies them into shared storage in small steps, within limits
on memory and time per frame. Your own textures stay as they are. Turn it off with `engine.assets.enabled = false`, or for one
texture with `texture.data.automaticBatching = false`. See [asset residency](docs/asset-residency.md) and
[texture loading](docs/engine-texture-loading.md).

## Samples

- `samples/particles`: snow, sand, leaves and rain in one wind, a campfire, an aura, and a fireball for every click
- `samples/touchcontrols`: a D-pad, a stick and two buttons that work by touch, mouse or keyboard
- `samples/hello3d`: a model, a billboard, a 2D surface and lights in one 3D view
- `samples/ship`: the same ship on its own, turning in the light

Build one from its folder:

```bash
graphaxe test html5
```

## Tests

```bash
haxe test.hxml
haxe test-graphics.hxml
```

The first runs every check that needs no graphics card, on Neko, and the mistakes that must stop a build. The second runs
those that draw, the `*GpuOracle` classes, in headless Chrome (Node 22 or later). To run them with the PC's own driver, along
with the few that need files or threads:

```bash
haxelib run lime test tests/native/graphics windows
```

The `*Profile` programs in `tests` measure instead of check, and are run by themselves. Box2D's native version is in `project/lib/box2d`, and
`include.xml` compiles it.

## License

Graphaxe Engine is under the [Mozilla Public License 2.0](LICENSE). The parts that come from Box2D have licenses of their own, in
[third-party notices](THIRD-PARTY-NOTICES.md), with HaxeFlixel's.
