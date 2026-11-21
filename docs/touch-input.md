# Touch input and on-screen controls

A game reads named actions and axes from `engine.input` (`gxe.input.InputManager`). Keys, mouse buttons, gamepads
and joysticks are bound to them directly. Touch reaches them through on-screen controls from Graphaxe, which the
manager connects to *virtual* buttons and axes, and code can press the same virtual buttons, or an action itself.

## Where each part lives

| Part | Library | Why |
| --- | --- | --- |
| `gx.ui.VirtualDPad`, `VirtualButton`, `VirtualStick` | Graphaxe | Pointer-driven, themed widgets, like `Button` and `Slider`. A game on Graphaxe alone can use them and listen to `Event.CHANGE`. |
| `Theme.styleVirtualDPad`, `styleVirtualButton`, `styleVirtualStick` | Graphaxe | `Theme.apply` styles controls by their `gx.ui` class. |
| `InputButtonBinding.virtual`, `InputAxisBinding.virtual`, `pressVirtual`, `setVirtualAxis`, `pressAction` | Graphaxe Engine | Actions, axes and bindings live in `InputManager`; Graphaxe has no actions. |
| `InputManager.connectDPad`, `connectButton`, `connectStick` | Graphaxe Engine | They turn a control's state into virtual buttons and axes. |

Graphaxe already delivers every touch as its own pointer in `PointerEvent.POINTER`, held by the object it began on
until it lifts. On the web and on Android, Lime also sends the first touch as the mouse, so it arrives as two
pointers. The controls act on it once, but an action bound to the mouse (`bindMouseAction`) fires on it too.

## The controls

All three follow the pointers that began on them, by id, until they lift, wherever they move: a thumb that slides
off the D-pad keeps steering it. Each control follows its own pointers, so a D-pad and a button work at
the same time. Touch, pen and the mouse's left button all drive them, so they can be tried on a desktop. Disabling a
control, or taking it off the stage, lets go of its pointers.

- **`VirtualDPad`**: `direction` is `UP`, `DOWN`, `LEFT` or `RIGHT`, whichever way the thumb is further from the
  pad's centre, or `NONE` inside `deadZone` (a fraction of the half size, default 0.2) and when not held. It keeps
  the direction while the thumb is held and changes it as the thumb slides. `diagonals = true` gives two directions
  at once (`UP | LEFT`) in eight sectors. One pointer at a time; a second finger on the pad is ignored.
- **`VirtualButton`**: `isDown` from the first touch until the last touch that began on it lifts. It acts on press
  and never cancels on a drag, unlike `gx.ui.Button`. Created with `applyThemeNow` false and no skin, it is an
  invisible pointer region of its size.
- **`VirtualStick`**: `axisX` and `axisY` from -1 to 1, down and right positive like a gamepad stick: the thumb's
  offset from the centre over `radius`, limited to the unit circle, with `deadZone` cut out and the rest rescaled.
  The knob follows the thumb. `floating = true` moves the centre to where the thumb lands.

### Styling

The current theme styles them (`DefaultTheme` draws translucent discs and a cross). A custom `Theme` overrides
`styleVirtualDPad`, `styleVirtualButton` and `styleVirtualStick`. To use plain display objects instead, create the
control with `applyThemeNow` false and set its factories; each skin is made once and sized to the control:

```haxe
var dpad = new VirtualDPad(false);
dpad.skinFactory = direction -> new Image(padTextures[direction]); // NONE, UP, DOWN, LEFT, RIGHT
var jump = new VirtualButton(false);
jump.skinFactory = state -> new Image(state == ControlState.DOWN ? jumpDown : jumpUp);
var stick = new VirtualStick(false);
stick.baseSkinFactory = () -> new Image(ring);
stick.knobSkinFactory = state -> new Image(knob);
```

## Connecting controls to actions

```haxe
var input = engine.input;

input.connectDPad(dpad, "pad");            // pad.up, pad.down, pad.left, pad.right; axes pad.x, pad.y
input.connectStick(stick, "stick");        // axes stick.x, stick.y; buttons stick.up ... stick.right
input.connectButton(jump, "jump"); // jump

input.bindVirtualAction("moveUp", "pad.up");
input.bindVirtualAxis("moveX", "pad.x");
input.bindVirtualAxis("moveX", "stick.x");
input.bindKeyAxis("moveX", KeyCode.LEFT, KeyCode.RIGHT); // the same axis from the keyboard
input.bindVirtualAction("jump", "jump");

if (input.wasActionPressed("jump")) player.jump();
player.vx = input.getAxisClamped("moveX") * speed;
```

- A virtual button goes through the same tracker as a key: `wasActionPressed`, `wasActionReleased`,
  `wasActionTapped` (a touch shorter than `tapMaxDuration`, also between two updates), `wasActionDoubleTapped`,
  `isActionHeld`, `wasActionRepeated`, hold durations, and the press floor that hides a press from a state entered
  after it.
- A stick's direction buttons press at `pressThreshold` (default 0.5) and release below `releaseThreshold`
  (default 0.35), so they do not chatter.
- `disconnect(control)` releases what the control held and zeroes its axes; `destroy()` disconnects everything.
  Connecting a control that is already held picks up what it holds.
- Losing window focus clears virtual buttons, axes and code presses with everything else.
- Bindings name virtual sources, not controls, so they compare with `matches`, can be removed by value, and could be
  saved.

## Pressing from code

```haxe
input.pressVirtual("pad.up");     // as if the D-pad were held up
input.releaseVirtual("pad.up");
input.setVirtualAxis("stick.x", 0.5);

input.pressAction("pause");       // the action itself, with no binding
input.releaseAction("pause");
```

Presses take effect at the next `update()`, like key events.

## Tests

- Graphaxe: `tests/cases/ui/VirtualControlsTest.hx` (runtime suite, headless Chrome) drives the controls through a
  `PointerProcessor`.
- Graphaxe Engine: `tests/InputTouchSmoke.hx` (Neko: `-cp tests -lib graphaxe-engine -main InputTouchSmoke`) lays
  out a D-pad and four buttons, and checks actions and axes with
  several touches at once.

## Sample

`samples/touchcontrols`: a D-pad, a stick and two buttons; the arrow keys and
W, A, S, D, J, K drive the same actions.

The sample has been driven by several fingers at once on an Android emulator (API 30), upright and on its side, and
by synthetic touches in a desktop browser. It has not been on a phone.

## Not covered

- Gestures (pinch, swipe, long press) and multi-touch on an arbitrary display object: listen to
  `PointerEvent.POINTER` directly.
- Focusing a `TextInput` and placing its caret by touch: Graphaxe's text editor listens to `MouseEvent` only.
- The soft keyboard on phones.
