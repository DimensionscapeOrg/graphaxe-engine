# SDL host recovery validation

This opt-in Windows C++ fixture creates a real primary GraphaxeApplication window
and a secondary gx.runtime.Window. Both have a separate SDL GL context, with
shared texture storage. Its scenes contain a texture, cached sprite, text,
NanoVG Canvas and textured GXE View3D.

The test destroys **both** SDL contexts before delivering loss notifications to
their actual window listeners. All owners must abandon old wrappers before the
first replacement allocation. It then recreates the SDL contexts through Lime's
normal context-creation routine, reconstructs the Lime context wrappers and
delivers restore notifications. Each recovered scene must match its baseline
exactly. Finally it closes the actual secondary window and verifies that the
primary still renders before closing the primary.

This is not automatic device-reset detection. The fixture injects the host
notifications and uses a private test adapter to exercise GX's gated native
abandonment implementation. It does not enable production native recovery, test
sleep/wake, or certify native video recovery in a multiwindow host.

## Build

Lime must contain the opt-in `lime_window_test_context_replacement` primitive.
It is compiled only with `LIME_CONTEXT_RECOVERY_TESTS`; ordinary builds do not
export it. Build it to a **separate** output directory, not the installed ndll:

```powershell
# From the Lime checkout. Use the dependency paths appropriate to that checkout.
haxelib run lime rebuild windows -64 -release -DLIME_CONTEXT_RECOVERY_TESTS `
  -DOUTPUT_DIR=<graphaxe>/bin/test/sdl-host-lime `
  -DSTAGEWEBVIEW_PATH=<stagewebview checkout> `
  -DNATIVE_DESKTOP_PATH=<native-desktop checkout>

# From GXE, using the registered Graphaxe checkout:
haxe tests/native/sdl-host-recovery.hxml
```

For a separately selected libhxcpp runtime, generate with `-D no-compilation`,
then run that runtime's `hxcpp.n` against the generated Build.xml as with the
other native ownership fixtures. Do not launch before linking finishes.

Copy the isolated test ndll beside the generated executable (which has no
application-local Lime override until this step). Set
`GRAPHAXE_SDL_TEST_OUTPUT` to a fresh, existing directory and run
`EngineSdlHostRecoveryMain.exe` by its absolute path. A successful test exits zero
and writes `result.json` with `complete:true`, `success:true` and three cycles
(six actual SDL context replacements).

`primary/secondary-baseline.png` and `primary/secondary-restored-N.png` are
application-owned offscreen captures of the two host scenes, not desktop captures.
The report includes overlapping numeric GL names from the two contexts so that
context-local namespace collisions are not mistaken for replacement allocation.
On a loss-cleanup error, it writes the failure and exits without allocating a
replacement context. The OS then releases the test process; this failure path
must not attempt ordinary GL disposal against a missing namespace.

`GRAPHAXE_SDL_TEST_LIVE_ONLY=1` is a separate live-window/close control without
context destruction. `GRAPHAXE_SDL_TEST_SKIP_SECONDARY_LOSS=1` deliberately omits
the secondary loss callback: the test must fail its suspended/ownership checks
and stop before replacement allocation. Clear both flags for a recovery run.
