# graphaxe 3D coordinate convention (READ THIS - it is Y-DOWN)

graphaxe's 3D renderer projects with **+Y pointing DOWN the screen**. It negates Y in
the projection so 3D agrees with the 2D engine's screen-space origin (top-left, Y-down).

This is the **opposite** of the Y-up convention almost every 3D tool, tutorial, and code
sample assumes. Authoring content Y-up makes the world render **upside down**. This trips
up nearly everyone the first time.

## The rule

- **Up is `-Y`. Down is `+Y`.**
- A mountain peak has a **smaller** Y than the valley floor.
- A camera placed *above* a scene sits at a **negative** Y and looks *down* toward `+Y`.

## Do this

```haxe
// Camera: use the blessed helper - it handles Y-down for you.
import gxe.utils.Camera3DUtil;
Camera3DUtil.placeOrbit(view.camera, center, /*yaw*/ 0.0, /*pitchDown*/ 0.3, /*distance*/ 800.0);

// ...or aim manually, in Y-down coordinates (eye above = negative Y):
Camera3DUtil.lookAtPoint(view.camera, new Vector3D(cx, -300, -250), new Vector3D(cx, -90, 900));

// Mesh vertices: write up as -Y (negate your intuitive "height").
mesh.vertexData.setFloat3(id, Mesh3D.POSITION_OFFSET, x, -elevation, z);
```

## Don't do this

```haxe
// Y-up camera + Y-up geometry => renders upside down.
view.camera.y = 300;                 // WRONG: positive Y is BELOW the scene here
view.camera.rotationX = -0.3;        // fighting the projection won't un-flip it
mesh.vertexData.setFloat3(id, Mesh3D.POSITION_OFFSET, x, +elevation, z); // WRONG
```

## Why not just flip the engine to Y-up?

It would break all existing Y-down-authored 3D content (e.g. the Open World sample) and
diverge 3D from the 2D engine's screen-space Y. The convention is kept; this doc + the
`Camera3DUtil` helpers/asserts make the right pattern discoverable instead.

`lookAtDirection`/`lookAtPoint` are **not** buggy - they aim correctly in whatever
coordinates you pass. Pass Y-down coordinates (or use `placeOrbit`).
