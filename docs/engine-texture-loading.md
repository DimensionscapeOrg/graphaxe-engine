# Engine texture loading

GXE provides construction defaults for `TextureStream` attached to its runtime.
Supported native PNG streams use bounded row decode/upload by default. Standalone
GX defaults, eager `Texture` factories, `AssetManager` typed/string loads and their
cache ownership are unchanged. This is not transparent interception of every loader.

```haxe
// The engine is already mounted on this runtime. No explicit stream options means
// inherit its construction defaults; the stream still owns its entries/views.
var stream = new gx.textures.TextureStream(runtime.assets, null, runtime);
var icon = stream.addPath("icon", "assets/items/icon.png");
stream.request("icon");
// Use icon as the stable view while loading. Remove/dispose entries normally.
// The runtime advances the shared upload queue before main-stage rendering.
```

Explicit stream options win in full: `new TextureStreamOptions()` preserves GX's
PNG whole-image default. Options are cloned at construction; changing engine/runtime
defaults does not reconfigure existing streams. Explicit queues remain caller-owned.
Streams do not dispose the runtime queue. Supplying an `AssetManager` preserves
provider/catalog URI resolution; callers need not resolve filesystem paths themselves.
Typed-ref sources still go through `AssetManager`, not a separate engine cache.

## Configuration and ownership

Configure before the engine first attaches to a runtime:

```haxe
var engine = new gxe.game.Engine();
engine.assets.loadingOptions.pngRowUploads = true;       // default
engine.assets.loadingOptions.backgroundPngDecode = false; // default: bounded owner decode
// Opt-in for controlled loading after measuring cold startup on target devices:
// engine.assets.loadingOptions.backgroundPngDecode = true;
engine.assets.loadingOptions.workerStripBytes = 131072; // default worker mailbox
```

The worker option is not a hot toggle. The shared runtime queue keeps its initial
execution settings until disposal. An already initialized queue or caller-authored
`runtime.textureStreamDefaults` is respected, not replaced. Multiple engine owners
share the existing runtime coordinator and service; they do not create pools per stream.

`engine.assets.enabled=false` restores GX construction defaults when the last owner
detaches. Existing streams, accepted work and reload recipes remain usable. Disabling
an optimizer is not permission to destroy original resources. The runtime owns the
installed queue and any engine-created pool; disposal cancels its leases and requests
a nonblocking worker shutdown. In-flight CPU cleanup can briefly retain its reservation.
Later caller overrides of runtime defaults are preserved during engine detach.

The existing queue limits remain 256 KiB reusable upload storage, 256 KiB transfer
per step, 1 MiB aggregate decoder reservations, one decoder start per step, 256 leases
and 128 MiB pending/resident queue storage. The optional single worker has eight pending
tasks maximum and one bounded mailbox per active decoder. Its mailbox is charged to
the same decoder allowance, including reload recipes; it is not another memory pool.
These are queue/source limits, separate from managed batching reservations and not
total process/driver memory limits. There is no new maintenance loop, larger asset
promotion budget, worker GL call, hidden forced collection or device-setting change.

`GraphaxeRuntime.textureStreamDefaults` and `initializeTextureUploads(factory)` are
optional GX primitives, with no automatic policy in standalone GX. Initialization
calls a supplied factory only once, transfers queue ownership to the runtime and
never replaces live leases. Null/failing/reentrant factories are rejected without
publishing a queue; unavailable runtimes and active rendering reject custom setup.

## Supported paths and limits

Native RGB8/RGBA8 PNG row decoding retains the existing capability/fallback rules.
Unsupported PNG features, providers, targets or texture options use the ordinary
loader with a fallback reason. Corrupt data after decoder preparation is an error,
not a reason to retry permissively. Temporarily busy decoder memory waits rather
than selecting a full-image fallback. Worker-safe input transfer is required for
background execution; custom non-transferable sources retain bounded owner decode.
Compressed KTX2 transport continues through its existing row path; it is not decoded
as PNG or automatically recompressed. Arbitrary mip/detail selection is unchanged.

## Why background decode is opt-in

Decoding on a worker makes the frames of a warm load a little more even, and costs a longer load and about three
times the decoder memory. The default therefore decodes on the main thread in bounded steps. Turn the worker on after
measuring cold and warm loads on the devices you ship to.

## Tests

`TextureLoadingGpuOracle` covers inherited defaults, real files through
the runtime manager, independent streams, busy decoder memory, recovery, cancellation,
explicit stream opt-out, optimizer opt-out and pixel parity. It needs files and threads, so it
runs in the C++ build of `tests/native/graphics` only. `TextureLoadingSmoke`
covers default/explicit settings, preexisting services, later overrides and pool
ownership. These are correctness checks, not loading/FPS speedup measurements.
