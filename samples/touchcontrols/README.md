# graphaxe-engine Touch Controls

On-screen controls for phones: a D-pad and a stick move a square, one button makes it bigger while it is held, and
another changes its colour. Each is a Graphaxe `gx.ui` control connected to `engine.input`, so the program reads only
actions and axes:

- `moveX` and `moveY` from the D-pad (`pad.x`, `pad.y`), the stick (`stick.x`, `stick.y`), the arrow keys and
  W, A, S, D;
- `grow` and `color` from the buttons, J and K.

Several touches work at once: move with one thumb and press with the other. On a desktop the mouse's left button
drives the controls. See [touch input](../../docs/touch-input.md).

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

It needs a Graphaxe with `gx.ui.VirtualControl`.
