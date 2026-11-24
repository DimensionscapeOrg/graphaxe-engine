# graphaxe-engine Particles

Weather and spells on the particle engine (`gxe.particles`):

- **Snow, sand, leaves and rain**, each a JSON file in `effects/`. Turn on as many as you like: they share one wind,
  which gusts, and the slider sets. Rain has a second emitter for its splashes.
- **A fireball** for every click: a `GameObject` that carries an effect for a trail, and plays another where it lands.
- **A campfire** from a Particle Designer file, `pex/embers.pex`.
- **An aura**, played as the hero's child, so its particles go where the hero does.

Walk with the arrow keys or W, A, S and D, or drag the ground. Falling things stay put on the ground as the camera
moves, and however far it goes there are never more of them than fill the view once. The second slider is the world's
`density`, which a phone would turn down.

See [particles](../../docs/particles.md).

## Build

From this sample folder:

```bash
graphaxe build html5
graphaxe build windows
```

Without the global CLI:

```bash
haxe -cp ../../../graphaxe/src --run gx.tools.Run build --cwd . html5
haxe -cp ../../../graphaxe/src --run gx.tools.Run build --cwd . windows
```

It needs a Graphaxe with `gx.particles.ParticleBatch`.

The pictures are drawn by `tools/make_art.py`.
