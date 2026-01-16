# Ship

One model from a GLB file, turning in the light: a `View3D`, a `DirectionalLight` and `Model3D.fromGlbBytes`.

The ship and its picture are made by `tools/make_ship.py`, which needs Python with Pillow.

## Build

From this folder:

```bash
graphaxe build html5
graphaxe build windows
```

Without the global CLI:

```bash
haxelib run graphaxe build --cwd . html5
haxelib run graphaxe build --cwd . windows
```
