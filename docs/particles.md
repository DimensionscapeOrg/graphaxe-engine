# Particles

`gxe.particles` is a particle engine for weather, spells and everything between. It follows
[Stardust](https://github.com/matyasf/stardust-library-plumbee) for ActionScript: an effect is made of emitters, and an
emitter is put together from parts, so a new effect is mostly a new choice of parts. Nothing of Stardust's code is in it.

Graphaxe's own `gx.particles.ParticleEmitter` is still there, and is simpler: one emitter, one behaviour, a handful of
settings. Use it for a puff of smoke in a menu. Use this for anything with wind, weather, several emitters, or effects
kept as files.

## The parts

| Class | What it is |
| --- | --- |
| `ParticleEffectSpec` | What an effect is: its emitters. Holds no particles, so every copy playing shares one. |
| `ParticleEmitterSpec` | One emitter: its pictures, when and where particles are born, how they begin, what happens to them. |
| `ParticleEffect` | An effect playing: a display object. |
| `ParticleWorld` | What a screen's effects share: pictures, the wind, the camera's view, and how many particles there may be. |
| `ParticleSimulation` | One emitter of a playing effect: its particles. Actions work on it. |

## Playing an effect

A `GameState` owns a `ParticleWorld` as a service, and updates it with itself, so pausing the state pauses its
particles:

```haxe
class PlayState extends GameState
{
	var particles:ParticleWorld;

	override public function create():Void
	{
		particles = setService(ParticleWorld, new ParticleWorld(atlas));
		contentRoot.addChild(particles.play(context.runtime.assets.get(Assets.effects.snow)));
	}

	override public function update(delta:Float):Void
	{
		super.update(delta);
		particles.wind.setTo(40, 0);
		camera2D.getViewRect(particles.view);
		particles.update(delta);
	}
}
```

`play(spec, x, y)` returns a `ParticleEffect`. Add it to the layer its particles belong in. The world moves it on, and
takes it away once it has run its course; one that never ends, such as weather, plays until you `stop()` or `dispose()`
it. `stop()` lets the particles already out live on. `Event.COMPLETE` says it is done.

A world with its own camera sets `view` itself: the part of the world on screen, in the particles' own coordinates. A
world is also an `IAdvanceable`, so a juggler can run one, or a single `new ParticleEffect(spec, world)`.

### Where particles stay

A particle stays in the coordinates of the display object it is drawn in:

- **On the ground.** Leave the effect at 0, 0 in a layer the camera moves, and move its source (`sourceX`, `sourceY`).
  Particles already out stay put: a trail. `placeSource` jumps, leaving none on the way.
- **With a character.** Add the effect as the character's child, and every particle goes where it goes: an aura.
- **Over the screen.** Add it to `hudRoot`.

`sourceAngle` turns an effect: an arrow's burst, say, the way the arrow was going.

### With a GameObject

`gxe.members.EffectBehavior` carries an effect's source along with its object's body, and stops it when the object goes:

```haxe
class Fireball extends GameObject
{
	@:member public var body:BodyState = new BodyState();
	@:member public var motion:Motion = new Motion();
	@:member public var trail:EffectBehavior = new EffectBehavior();

	public function new(effect:ParticleEffect)
	{
		super();
		trail.carry(effect);
	}
}
```

An effect can also be the object's `@:display`, which moves particles and all. Declare the field with `= null` and set
it in the constructor, as `@:display var glow:ParticleEffect = null;`, or the object tries to make one itself.

## Effects as files

An effect is JSON, loaded as a `ParticleEffectSpec` by Graphaxe's typed decoders:

```haxe
.asset(AssetRule.copy("effects"))
.assetCatalog(function(catalog)
{
	// A pattern is matched against an asset's path without its extension
	catalog.decoder("effects/*", "gxe.particles.ParticleEffectSpec", "gxe.particles.ParticleEffectSpec.fromJson",
		AssetDecoderSource.JSON);
})
```

```json
{
	"emitters": [{
		"frames": "snow/",
		"clock": {"type": "fill", "count": 420},
		"zone": {"type": "view", "margin": 40},
		"start": {"life": [4, 9], "velocity": {"x": [-10, 10], "y": [35, 65]}, "scale": [0.5, 1.1], "spin": [-70, 70]},
		"actions": [
			{"type": "gravity", "y": 80},
			{"type": "drag", "amount": 1.6},
			{"type": "wind", "strength": 0.8},
			{"type": "turbulence", "strength": 90, "size": 180},
			{"type": "keepInView", "margin": 40},
			{"type": "alpha", "keys": [[0, 0], [0.12, 1], [0.88, 1], [1, 0]]}
		]
	}]
}
```

- A number can be a pair, `[least, most]`, and each particle takes its own from between them.
- Angles are in degrees. (In code they are in radians, as everywhere in Graphaxe.)
- Colours are `"#RRGGBB"`.
- Over a life, `keys` are values evenly spread, `[1, 0]`, or each with its time, `[[0, 1], [0.8, 1], [1, 0]]`. `ease`
  is any of Graphaxe's easing names (`gx.motion.tween.Transitions`).
- `comment` is allowed anywhere. Any other field it doesn't know is an error that names it, such as
  `emitters[0].clok: there is no such field here`, so a misspelt one is found when the file loads.

### An emitter's fields

| Field | What it is |
| --- | --- |
| `name` | What children of other emitters call it. |
| `frames` | A picture's name in the world, or the start of several (`"snow/"`), or a list. White squares without it. |
| `blend` | A Graphaxe blend mode: `"normal"`, `"add"`, `"screen"`... |
| `max` | The most alive at once. Without it, as many as the clock and their lives need. |
| `essential` | `true` keeps its numbers when the world's `density` is low. |
| `clock` | When they are born. Without one, only children or code set it off. |
| `zone` | Where they are born. Without one, at the source. |
| `start` | How they begin. |
| `actions` | What happens to them. |
| `children` | What they set off in other emitters. |

**Clocks**, each with an optional `delay`:

| `type` | Fields | |
| --- | --- | --- |
| `steady` | `rate`, `duration` | So many a second, for so long, or until stopped. |
| `burst` | `count`, `times`, `interval` | So many at once: once, or `times` (0 is until stopped). |
| `fill` | `count` | Keeps so many alive: weather. |

**Zones**, about the source, except `view`:

| `type` | Fields |
| --- | --- |
| `point` | `x`, `y` |
| `line` | `x1`, `y1`, `x2`, `y2` |
| `rectangle` | `width`, `height`, `x`, `y` (its middle), `edge` |
| `ellipse` | `radius`, or `radiusX` and `radiusY`; `x`, `y`, `hollow` (0 to 1) |
| `ring` | as an ellipse, on its edge |
| `sector` | `radius` and `angle`, both pairs; `x`, `y` |
| `view` | `margin`: what the camera shows, wherever it goes |

**Start**: `life` (seconds), `velocity` (`x` and `y`; `speed` and `angle`; `outward`, from the source; or any of them
together), `scale`, `rotation`, `spin`, `alpha`, `color` (one, or a list to pick from), `mass`, and `frame` (`random`,
`first` or `cycle`).

**Actions**:

| `type` | Fields | What it does |
| --- | --- | --- |
| `gravity` | `x`, `y` | Speeds every particle up the same way. |
| `wind` | `strength` | Carries them on the world's wind. With `drag`, they slow to the wind, not to a stop. |
| `drag` | `amount` | Slows them. With `gravity`, they fall no faster than gravity over drag. |
| `speedLimit` | `limit` | |
| `turbulence` | `strength`, `size`, `speed` | Stirs them in slow eddies, neighbours the same way. |
| `drift` | `strength` | Jostles each its own way. |
| `pull` | `strength`, `swirl`, `x`, `y`, `reach` | Draws them to a point (negative pushes), or round it. |
| `path` | `points`, `speed`, `steer`, `near`, `loop` | Steers them from point to point. |
| `bounce` | `line`, `box` or `circle`; `bounce`, `friction` (line) | Off a floor or wall, inside a box, or outside a circle. |
| `die` | `zone`, `outside` | Ends those that enter a zone, or leave it. |
| `keepInView` | `margin` | Sends one that leaves a side of the view in at the other. |
| `alpha`, `scale` | `keys`, `ease` | Over their lives, times how they were born. |
| `color` | `colors`, `ease` | Over their lives, tinting how they were born. |
| `pulse` | `rate`, `least` | Brightens and dims them, `rate` times a second, each in its own time. Below 0, `least` has them out for part of it. |
| `faceTravel` | `textureAngle`, `stretch`, `mirror` | Points them the way they go, and stretches them by their speed. `mirror` turns them over to face left or right instead. |
| `flipbook` | `fps`, `loop` | Plays their frames; once through a life without `fps`. |

A bounce's `line` is `[x1, y1, x2, y2]`, its `box` `[x, y, width, height]` about its middle, its `circle`
`[x, y, radius]`.

**Children**: `on` (`birth`, `life` or `death`), `emitter`, `count` (for `life`, how many a second), `chance`, and
`inherit`, how much of the particle's velocity they begin with. Give the emitter that makes them no `clock`.

### From Particle Designer

`ParticleEffectSpec.fromPex(asset)` reads a `.pex` file, which Graphaxe's asset catalog loads with its texture, so an
editor for those makes effects for this. They play as Starling plays them. A `.pex` file has no bursts, children, wind
or view; change what it gives, or add actions to it, in code.

## Effects in code

```haxe
var sparks = new ParticleEmitterSpec("sparks");
sparks.frames = ["spark"];
sparks.blend = BlendMode.ADD;
sparks.clock = new BurstClock([26, 34]);
sparks.start.life = [0.5, 1.1];
sparks.start.speed = [120, 340];
sparks.actions = [new Gravity(0, 620), new Drag(0.6), new FaceTravel(), new AlphaOverLife(new ParticleCurve([1, 1, 0]))];
var hit = new ParticleEffectSpec([sparks]);
particles.play(hit, x, y);
```

`effect.emit(10)` makes particles now, whatever the clocks say.

## Weather

The sample's snow, sand, leaves and rain are all the same three parts: a `fill` clock, a `view` zone and, but for the
rain, `keepInView`. The number of particles never changes: one that leaves one side of the view comes in at the other,
wherever the camera goes. Each stays put on the ground meanwhile. Give them a life of some seconds and fade them in and
out, so the weather fades when it is stopped.

Rain falls for less than a second, and a drop's life ends where it meets the ground, so a child on its death is its
splash.

## How many

- `world.maxParticles` is the most alive at once over every effect. Once there, no more are born until some end.
- `world.density`, 0 to 1, thins every emitter that isn't `essential`. Turn it down on a phone.
- An emitter's `max` is what its arrays are made for. They are made when it first plays and kept for the next time it
  does, so playing an effect again allocates nothing for its particles.

### What it costs

Milliseconds of the processor's time a frame, at 10,000 particles: moving them, and writing their instances for the
graphics card. Measured on 2026-12-09 by `tests/ParticleFrameProfile.hx` on a desktop PC (release builds; Chrome for
the web). The particles were four pixels across, so filling the screen with bigger ones is not in it.

| | Windows | Web |
| --- | --- | --- |
| Graphaxe's `ParticleEmitter`, before this engine | 0.02 + 0.30 | 0.03 + 0.40 |
| `ParticleEmitter`, now | 0.02 + 0.21 | under 0.03 + 0.47 |
| The engine, doing the same | 0.09 + 0.14 | 0.07 + 0.30 |
| The engine, doing the sample's snow | 0.38 + 0.12 | 0.80 + 0.30 |

Cost goes up with the count, so the sample's 420 flakes are a twenty-fifth of that. Whole frames of 50,000 took:

| 50,000 particles | Windows | Web | Android emulator |
| --- | --- | --- | --- |
| `ParticleEmitter`, now | 1.9 ms | 3.3 ms | 10.9 ms |
| The engine, doing the same | 2.0 ms | 2.7 ms | 9.3 ms |
| The engine, doing the sample's snow | 3.5 ms | 6.1 ms | 8.7 ms |

The emulator (API 30, x86_64) ran on the PC's processor and graphics card: it shows the engine working on Android, and
says nothing of a phone, which has not been tried. One thing to look for there is the cost of instancing. Where the
emulator drew in software, each instance took 17 µs, and 1,000 particles took most of a frame; drawing
them as meshes (`world.drawMode = ParticleEmitterDrawMode.BATCHED`) may be quicker on a phone whose graphics chip is as
poor at it.

## Writing an action

An action runs once a step, over all of an emitter's particles at once:

```haxe
class Rise extends ParticleAction
{
	public function new()
	{
		super(ParticleStage.FORCE);
	}

	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		var velocityY = simulation.velocityY;
		for (index in 0...simulation.count) velocityY[index] -= 40.0 * step;
	}
}

ParticleEffectSpec.registerAction("rise", data -> new Rise()); // {"type": "rise"} in JSON
```

Its stage says when: `FORCE` before particles move, `PLACE` after, and `LOOK` once a frame, so the order an emitter
lists its actions in doesn't matter between stages. Every copy of an effect shares its actions, so one that has to
remember something about each particle asks for a column with `memory`, and reads it with `simulation.memory(this)`.

Particles are arrays, one for each thing a particle has, and drawing reads the same arrays the actions write
(`gx.particles.ParticleBatch`). That is what lets an effect be put together from parts at about the speed of one
written by hand.

## Tests

`tests/ParticleSmoke.hx` and `tests/ParticleDataSmoke.hx`, with a seeded `world.random`, so every run is the same:

```bash
haxe -cp tests -lib graphaxe-engine -main ParticleSmoke -neko particles.n && neko particles.n
haxe -cp tests -lib graphaxe-engine -main ParticleDataSmoke -neko particles.n && neko particles.n
```
