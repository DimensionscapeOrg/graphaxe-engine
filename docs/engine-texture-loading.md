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

## Why background decode is still opt-in

The real-frame 37-image warm-file comparison on 2026-11-02 used the existing inline
64 KiB worker-strip configuration and GXE's runtime-owned one-worker/128 KiB path.
The fixture did not manually advance the runtime queue. All eight trials passed
exact eager-reference pixel comparisons and existing memory/transfer/start limits.
No readbacks occurred during measured loading and no sleeps were injected.

| Three measured trials | Inline explicit queue | Runtime-owned worker |
| --- | ---: | ---: |
| Completion (ms) | 60.50-60.94 | 70.11-70.56 |
| Frame interval p95 (ms) | 1.514-1.543 | 1.011-1.014 |
| Peak decoder reservation (bytes) | 155,663 | 476,638 |

However, the first worker warmup had a **401.60 ms frame interval** and took
475.31 ms to finish. No cause is assigned from that interval alone. It is not a
driver/GC diagnosis or evidence that the warm improvement eliminates cold stalls.
This cold risk, together with slower warm completion and higher reservations, is
why background decoding is not enabled by default. The policy's
first implementation was tested with workers on, then conservatively changed after
this measurement. Existing PNG worker tuning remains useful for explicit callers.
Direct queue `advanceMilliseconds` is intentionally null for runtime-owned trials:
the operation runs inside runtime rendering, not the fixture's update scope.

The final bounded-owner default was also rerun against an explicit inline queue:
all eight trials passed exact pixel checks. Its three measured runtime-owned loads
took 64.29-70.15 ms, versus 63.33-65.50 ms for the explicit queue; both peaked at
155,663 decoder bytes. A **240.59 ms cold warmup interval** occurred on the runtime
owner path even with workers disabled. Cold spikes are therefore not established
as worker-specific, and no claim is made that this default fixes them. The default
provides automatic bounded loading/ownership, not a proven frame-time speedup.

The later [cold-start investigation](native-loading-startup-review-2026-11-02.md)
localized a reproduced 300-372 ms gap to a driver wait in `GL.getError`. Collector
worker stacks and a controlled startup comparison identify an application/runtime
initialization interaction: the isolated runner omitted the normal demo's existing
native preparation. Reusing that application-owned step removed the comparable gap
in the tested owner/worker repeats. The runner now matches normal application startup.
This does not make driver calls preemptible or remove first-use shader costs. The
earlier measurements above remain historical data, not post-correction benchmarks.
The default remains bounded owner decoding for its lower reservation/completion costs;
background execution is not re-enabled on the strength of a small startup sample.

`TextureLoadingGpuOracle` separately covers inherited defaults, real files through
the runtime manager, independent streams, busy decoder memory, recovery, cancellation,
explicit stream opt-out, optimizer opt-out and pixel parity. `TextureLoadingSmoke`
covers default/explicit settings, preexisting services, later overrides and pool
ownership. These are correctness checks, not loading/FPS speedup measurements.

Final verification on 2026-11-02: native default-owner loading oracle 37,104 checks;
explicit worker path 37,308; GX browser runtime 308,070 assertions with zero
errors/failures; native PNG/queue suite 275,111 checks. GX tools, GXE loading policy
(14), shared engine ownership (63), streamed policy (2,342) and PNG residency (923)
smokes passed. HTML5 engine-policy typechecking passed; browser runtime checks
exercise GX's optional primitives, not native file workers. The final native build
also passed sampler capacity (48,442), publication (18,457) and managed render-state
(524,481) checks. Optional Khronos encoder interoperability was not enabled.
