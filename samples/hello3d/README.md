# graphaxe-engine Hello3D

`hello3d` is the first end-to-end sample for `graphaxe-engine`.

It exercises the current engine stack in one scene:

- `View3D` as a normal Graphaxe display object
- `Model3D` built from the real `models/ship.glb` sample asset
- OBJ fallback through the same Ship model set
- simple `.mtl` application using `models/ship.mtl` and `models/ship.png`
- `Image3D` using `billboardMode`
- `Surface` capturing a live 2D Graphaxe subtree into 3D
- `DirectionalLight` plus stage ambient light
- regular 2D overlay siblings around the 3D host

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
