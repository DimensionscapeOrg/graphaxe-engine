# 3D coordinates: down is +Y

The 3D renderer projects with **+Y pointing down the screen**, so that 3D agrees with 2D,
whose origin is the top left corner of the screen.

This is the **opposite** of the Y-up convention almost every 3D tool, tutorial, and code
sample assumes. Content made for Y-up renders **upside down**.

## The rule

- **Up is `-Y`. Down is `+Y`.**
- A mountain peak has a **smaller** Y than the valley floor.
- A camera placed *above* a scene sits at a **negative** Y and looks *down* toward `+Y`.

## Do this

```haxe
// Camera: this helper handles Y-down for you.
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

## Why not Y-up?

A point would then have one Y in 2D and the opposite one in 3D, and a `Surface`, which shows
2D content inside a 3D scene, would have to flip everything in it.

`lookAtDirection` and `lookAtPoint` aim in the coordinates you pass. Pass Y-down coordinates, or use
`placeOrbit`.
