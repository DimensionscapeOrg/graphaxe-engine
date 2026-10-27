# Engine-managed asset residency

## Ownership and opt-outs

`Engine.assets` is enabled by default and observes normal texture submissions,
regardless of loader. GX provides resource and observation primitives; GXE owns
admission, pacing, retirement and migration policy. Original texture wrappers,
pixels and authored array membership remain caller-owned. Borrowed placements
redirect supported draws without rewriting cached source-relative UVs.

Set `engine.assets.enabled=false` to opt out at engine level, or
`texture.data.automaticBatching=false` for one shared payload. Authored family
members require explicit `allowFamilyPlacement` consent before borrowing storage.
Unsupported, stale, repeating borrowed or opted-out sampling uses the original
backing. Retirement/disabling releases managed backing, never original textures.

The last runtime owner closes its coordinator at a safe boundary. Closure is terminal
and idempotent: it removes only its own registry entry, retires its work once and
restores hooks only when it still owns them. Caller wrappers may retain an old
coordinator across opt-out/rebind; retired callbacks still forward earlier hooks
but cannot restart maintenance or collect policy evidence. A stale callback cannot
unregister a replacement coordinator. Explicitly overwriting a live hook is still
the caller's responsibility; teardown does not overwrite later caller installations.

## Admission and scheduling

Existence alone is not a reason to repack. Eligible resources must warm up and
produce repeated compatible draw evidence. Ordered evidence is bounded and expires;
representation costs include preparation/upload bytes, managed storage and waste.
Modest avoided-call estimates are policy units, not predicted GPU milliseconds.
Unchanged authored/opted-out sources stay in evidence as barriers or contextual
slots, without becoming replacement candidates.

`assets.promotionMode` defaults to `Paced`. `Immediate` is intended for controlled
loading screens and may hitch. Both preserve permissions, memory limits, allocation
ceilings and atomic publication. Paced maintenance additionally applies CPU-copy,
upload and cooperative CPU budgets, measured main-frame headroom and staged upload
feedback. Work rotates among independent members/phases to avoid starvation.

The GL adapter can retain an unpublished texture name when name creation exhausts a preparation
deadline before storage allocation. The reservation stays pending; no native storage or transfer
bytes are acknowledged until they actually exist. `stats.allocationYields` counts these allocation
continuations. Their CPU cost belongs to allocation timing, not row-upload throughput feedback.
Existing cancellation, memory ceilings, recovery and complete-generation publication still apply.
See the [allocation validation](texture-allocation-validation-2026-10-28.md) for phase measurements and
the limits of cooperative deadlines.
The [mixed main-frame validation](mixed-asset-frame-validation-2026-10-29.md) covers concurrent text,
themes, projectiles, real 3D ships, streamed textures, compaction and memory-pressure recovery.
GL pre-check/setup/storage/verification stay indivisible so a slow pre-check cannot repeatedly
consume the deadline without making allocation progress.

Array-queue and mixed-tree admission rotate first opportunities in two-pass pairs,
so both alpha pools get a turn before another lane consumes the slice. Tree pools
query confirmed benefit in one read-only batch, validating each shared ordered
window once per query. Validation is not retained across queries, source changes,
backend callbacks or frames. `firstAdmissionLane` reports the starting lane (array
queues: 0, mixed trees: 1, skipped: -1). Scan limits and CPU deadlines are unchanged.

`assets.options.rejectedCandidateRetrySeconds` defaults to one second. Unchanged
rejected array proposals skip cost simulation; rejected mixed-tree pools skip page
packing and simulation. Source identity/revision/pixels, dimensions, producer consent
or membership changes invalidate the snapshot. New/removed/invalidated ordered draw
evidence, confirmation thresholds, renderer/adapter capabilities, context generations,
managed memory availability and admission-policy changes bypass the interval. Gradual
frequency changes are reconsidered on the bounded periodic retry. Set the interval
to zero to disable backoff for comparison. Immediate promotion still honors rejection
policy and never bypasses allocation or ownership constraints.

Only negative decisions are cached: one last proposal per live array candidate key
and one mixed-tree pool per premultiplication class. They share the bounded candidate
queues; removed keys, empty pools, context reset and coordinator close drop snapshots.
Deadline-interrupted tree searches preserve only fully evaluated negative sizes and
resume at the first unchecked page size; they never reject the whole pool. A cost-rejected array
continues to offer its candidates to the independent tree fallback during backoff.
`candidateBackoffSkips` counts avoided plans; allocation/cost rejection counters count
actual reevaluations, not every skipped frame. These remain policy diagnostics, not
measured GPU savings.

New arrays and mixed-size tree pages prepare before publication. Updates invalidate
affected placements immediately; original sources remain available while the
existing staged preparation/refresh adapters finish complete replacements. Raw
external pins prevent unsafe retirement. Resource-generation changes invalidate
unpinned managed backing and return sources through normal paced admission.

## Compressed and source-backed texture admission

Retained CPU and bounded-reloadable GPU-only BC7/ASTC LDR payloads participate in the same discovery, workload evidence,
paced preparation, publication, compaction and recovery scheduler. Compression does not
bypass age, benefit, permission, memory or shader-readiness checks. Compatible arrays share
native dimensions, alpha convention, compression family/internal format and complete authored
mip layout. Linear and sRGB formats, different ASTC block sizes and different mip counts stay
separate. Repeating sources and incompatible or unsupported formats remain original.

GX's optional `ITextureArraySourcePreparationContext` advertises format/source support
for the existing array transport. The GL adapter uses immutable compressed storage and
block-aligned subimage updates, including partial edge blocks and every authored mip.
Allocation and transfer remain separate work units. Reservations, admission costs, minimum
upload units, pending work and migration overlap use encoded block/mip bytes, not RGBA estimates.
Partial authored chains retain their declared final level; no mips are generated or dropped.

Replicas borrow original block buffers without decoding or making another complete CPU copy.
Original wrappers and authored family membership remain caller-owned. Frozen payload snapshots
check revision, level/buffer identity and compatibility before and after preparation callbacks.
Compressed placements are identity-UV complete replacements only: no compressed atlas packing,
rotation, pixel extrusion or automatic decompression. Changed compressed members decline stale
placements immediately and retire through normal maintenance; new compatible cohorts can later
be admitted. They never enter the RGBA regional-refresh adapter. In-place block edits require the
same content-revision notification as other source edits.

GPU-only streamed KTX2 and opted-in PNG backings (`uploadOnly`) use their producer's optional `ITextureRowSource`
recipe. `TextureStream` provides it automatically; direct upload-queue clients can supply an
independent streaming `reopen` callback. Compatible retained and streamed single-level sources
can share an array. The same queue, admission costs and transfer allowance apply: there is no
second scheduler or decoded staging image. This also supports raw RGBA8 streams; retained and
GPU-only raw sources with matching native dimensions/alpha share the same layout key and array.
Native RGB8/RGBA8 PNG reloads use the same row transport and remain straight-alpha. Their readers
reserve the original upload queue's `TextureDecoderBudget` before opening an input, yield without
failure while it is busy, and release it after a layer or on cancellation. This is not another
engine scheduling lane. Standalone GX PNG rows remain opt-in. GXE supplies native
row-loading defaults for runtime-attached streams constructed without explicit options;
eager `AssetManager`/`Texture` loading remains unchanged. See
[engine texture loading](engine-texture-loading.md) for scope, configuration and ownership.
Initial PNG requests also share that allowance: registration probes only the 33-byte header,
then existing queue advancement starts at most one decoder per step by default. Temporarily busy
memory queues the original load instead of selecting whole-image fallback. Decoder starts have
their own bound (`maxDecoderStartsPerStep`), separate from the normal transfer-byte limits.
An explicit GX queue can now borrow `ITextureWorkExecutor` for native file PNG reads/decode.
The same executor follows its reload recipes; `IAsyncTextureRowReader` yields while one bounded
worker strip is pending. Its extra strip is included in the shared decoder allowance, not another
engine memory pool or scheduling lane. Source transfer is explicit (`IWorkerAssetByteSource`),
and all GPU work/publication stays at existing safe boundaries. Cancelling an active read revokes
publication immediately but keeps its allowance until worker cleanup; the producer budget can
therefore temporarily include cancelled work no longer attached to an active array plan. The
executor is caller-owned and must outlive its dependent queues/recipes. When explicitly
enabled, GXE's queue owns its one worker until runtime disposal; an explicit GX queue
still borrows its executor. See [native background validation](png-background-validation-2026-10-17.md).
The [worker tuning follow-up](png-worker-tuning-2026-10-18.md) documents explicit strip/concurrency
choices and controlled read-latency tests. First-strip decode now overlaps owner allocation; it
does not change the shared limits. GXE's later runtime-loading integration keeps
background execution opt-in, with a 128 KiB mailbox when enabled.
The GL adapter shares one lazy 64 KiB reload strip
across array jobs, reported separately as `inspectMemory().context.stagingCpuBytes`; it does not
count as a retained managed/source payload. Metadata/provider overhead and the original stream's
own staging are separate. Source rows exceeding that strip remain ineligible; recipes returning
non-streaming inputs fail preparation explicitly. Cancellation closes independent readers, including late async delivery.
`inspectMemory().context.decoderReservedBytes` reports active array codec reservations. These may
also appear in the producer's shared decoder budget; do not add the same allowance twice or treat
native-state estimates as measured heap allocations.

The producer revokes the recipe on release or generation loss; placements decline immediately
and retained scene commands are invalidated. Only the original stream/queue owns its source
texture and context recovery. Reload inputs must remain immutable during the recipe's lifetime;
same-layout on-disk replacement is not an asset reload protocol. Compatible resident compressed
originals can now use the optional native GL image-copy path described in
[compressed copy validation](compressed-texture-copy-2026-10-20.md); all other sources retain
bounded reloads. Neither path uses production readback or decompression. GPU-only sources without a valid recipe and formats/devices without
immutable compressed array storage remain original; there is no CPU-atlas fallback. Existing mixed raw/array
transition limitations still apply: no observed sampler-capacity evidence means no default
promotion, even when the scene has many separate draws.

RGBA8 reloads use the same existing preparation lane, deadline, byte/allocation limits and
source lifetime rules. Replicas retain no complete CPU pixel buffer. Source-backed placements
freeze the reload recipe/layout identity and retire when it changes or is revoked; they do not
enter CPU regional refresh or CPU tree packing, including during migration. Whole-ship/application
memory savings are not implied: original GPU textures remain alive alongside prepared arrays.
Admission checks every selected member's transport capability, so an older CPU-only adapter
declines a mixed retained/streamed cohort regardless of ordering. The source-capability interface
and `supportsTextureArraySource` query replace the earlier compressed-only names; custom
compressed adapters need to implement this generalized metadata-only query. Unknown/unreloadable
GPU sources still remain on their original backing.

The [real-frame compressed comparison](compressed-texture-live-validation-2026-10-24.md) exercises
normal engine hooks, alternating copy/reload bursts, partial cancellation and logical context
recovery. Copies avoid promotion-time reopens, but allocation/driver and non-residency frame
outliers remain. Loading defaults and budget guards are unchanged.

Native desktop Lime must include the corrected `compressedTexImage3D` and
`compressedTexSubImage3D` bindings. Older bindings incorrectly compiled those calls only for
GLES 3, silently doing nothing on desktop GL. Rebuild/deploy Lime after that source fix; merely
rebuilding Haxe cannot repair a stale native library. This change does not alter GXE's defaults
or opt-outs, add a second scheduler, or enable Vulkan work.

## Diagnostics and limits

`assets.stats` exposes lightweight counters. `assets.inspectMemory()` performs an
explicit diagnostic scan and is not intended as a per-frame HUD getter.
Its `renderers` snapshot includes known renderer-owned GPU buffers, retained CPU
source/staging arrays and program-object counts. `Basic3DRenderer` reports automatically
to an existing residency owner, up to `options.maxMemorySources` registrations (32
by default). Geometry retirement does not hide retained instance/stream buffers or
programs. Disposal unregisters the renderer; stale context generations contribute
no native objects. Inspection neither changes the current window nor queries GL.

Custom renderers can implement `IAssetMemorySource.collectMemory(runtime,collector)`
and pass sources explicitly to `assets.inspectMemory([renderer])`. This also works
when automatic residency is disabled and supplements bounded automatic discovery.
Repeated sources and shared allocation identities count once per inspection.
Use allocation objects, not numeric native names that can be reused by another
context. CPU views report their complete backing buffer; source attribution wins
over staging if both retain the same allocation. Known GPU copies in two renderers
count separately even when their source arrays are shared. Reports must not mutate
resources; invalid or conflicting sizes throw rather than produce false totals.

These renderer numbers are separate from texture/context accounting and are not
part of promotion budgets. Program **counts** do not imply known shader byte sizes.
Driver overhead, draw-local fallback buffers, transient peaks, render targets and
unreported custom allocations remain outside this snapshot. Registration limits
mean automatic inspection is not a completeness or total-VRAM guarantee.
`assets.memoryPressureBytes` is an optional host-supplied managed-memory target,
not an OS/VRAM detector. Null clears pressure; zero requests eligible full release.

Managed budgets exclude original textures, CPU shadows, geometry, shaders,
render targets and driver overhead. Deadlines are cooperative: an indivisible
allocation or driver call can exceed them. Cached assets not resubmitted are not
proof of ongoing draw benefit. No GPU-time or hitch-free guarantee is implied.

## External and 3D rendering

GX `GPUContext.prepareTextureBinding` describes the current backing, native handle,
array layer, root UV transform and source texel-center bounds. Resolve at the draw
boundary, apply transforms/clamps when requested, and never retain raw bindings
across maintenance/reset. Original `prepareTexture` remains a raw 2D API.

`Basic3DRenderer` samples current 2D/array bindings on both cached GPU meshes and
CPU/billboard geometry. Shader variants retain their own uniform state. Compatible
adjacent opaque standard-material meshes sharing vertex/index data and backing use
GPU instancing. Runs retain sort order and stop at geometry, material, lighting,
sampler or target-class barriers. Each run is limited to 256 instances and requires
indexed-instancing support plus 13 vertex attributes. Each instance uploads 144
bytes, while source geometry remains revision-cached.

Transparent objects, billboards, unsupported lighting/formats/materials and
unavailable transport retain separate draws. `modelBatchingEnabled` and
`textureArraysEnabled` are independent public renderer opt-outs. Divisors are
reset and instance-only attributes disabled before returning to GX. Mesh/triangle
counters account for all instances, not only API calls.

`Basic3DRenderer.modelBatchingAvailable` reports whether the active GL context
supports indexed instancing and the renderer's required vertex-attribute count;
`modelBatchingCapabilityKnown` distinguishes the pre-render state. Both are separate
from `modelBatchingEnabled`, which is only the caller's preference.

The renderer optionally reports bounded ordered runs through
`IModelTextureUsageObserver`. Model evidence uses one backing per instance run,
not the 2D sampler-slot model; array layers do not consume separate draws. The
shared cost model checks observed submissions against that representation before
admitting a promotion, including the 256-instance limit and unchanged contextual
sources. Nonadjacent runs cannot merge through barriers. Partial replacements that
worsen any witnessed run veto the proposal. Repeating samplers, unsupported paths
and disabled instancing produce no speculative model benefit. Renderer capability
changes retire that renderer's evidence without replacing the active 2D signature.
Both evidence types share history limits, scan budgets, confirmation, expiry and
the existing paced preparation/publication scheduler.

## 3D renderer lifecycle

`View3D` owns its default renderer and releases it when replaced or disposed.
Custom renderer overrides remain caller-owned, so sharing one does not let a view
destroy another view's renderer. `view.setRenderer(renderer,true)` explicitly
transfers ownership and requires `IView3DRendererLifecycle`. A disposed view cannot
accept another renderer, and disposing `Basic3DRenderer` is idempotent and terminal.
It deletes its programs and CPU/GPU/instance buffers and drops cached references;
source textures, authored families and source vertex/index data remain caller-owned.
Model evidence for a released renderer is retired as well.

Call `renderer.warmup(runtime)` at a controlled loading boundary until it returns
true. The default limit is one missing program variant per call; pass a positive
`maxPrograms` for an explicit larger loading-screen batch. Capability flags determine
which variants are needed. Warmup performs no draws, geometry uploads or texture
discovery and repeated calls after readiness do not compile again.
`shaderCompilationCount` counts successful publications over the renderer's lifetime.
Warmup and disposal reject active rendering scopes. Compilation/linking remains an
indivisible driver operation, so one variant can exceed a frame budget. Unwarmed
variants still compile on demand.
Lazy drawing creates only the shader variant actually selected by that draw. Empty
views create no model programs, and GPU-only scenes do not create CPU staging GPU
buffers. A first instanced or array draw no longer compiles unused base shaders.
Readiness means cached linked programs; drivers may defer additional work until the
first actual draw, so it does not guarantee hitch-free first use.

Engine-managed renderers also register for opportunistic warmup when drawn.
Automatic recovery follows variants actually used by that renderer; merely enabling
arrays or model batching does not compile every possible variant. Explicit
`warmup(runtime,maxPrograms)` retains its all-enabled-variant loading behavior.
The runtime's existing maintenance scheduler rotates a fourth shader lane alongside
cleanup, admission and staged texture work. It attempts at most one missing variant
per main-frame boundary, after the usual minimum age/observed-frame gates. Explicit
captures do not run automatic maintenance. No new coordinator is created by a draw.
GX itself remains policy-free, and custom renderers need not implement this feature.

`assets.options.shaderWarmupEnabled` and `renderer.automaticShaderWarmup` are
independent opt-outs; disabling asset residency removes its scheduler altogether.
`maxShaderWarmupTasks` bounds registered renderers (default 32), and idle tasks expire
under `idleSeconds`. Disposal, runtime transfer and context reset cancel registrations.
Tasks whose observed variants are ready remain observable for later use/recovery,
but do not compile again. Source discovery never compiles programs.

### Shader-aware 3D publication

Texture promotion and migration now wait for exact shader requirements of known 3D
consumers as well as standard 2D batches. `Basic3DRenderer` implements the optional
`IModelShaderPreparation` interface: `ModelShaderVariant` selects CPU/GPU transform,
ordinary/array sampling and (GPU only) instancing. Readiness reads existing metadata
without compiling, uploading, allocating geometry or querying native driver state.
`prepareModelShader(runtime,variant)` prepares one exact variant through the normal
renderer cache at an owning-runtime safe boundary. It activates that window and
rejects all active render scopes. A fresh renderer can adopt the supplied runtime
without first calling the broader `warmup()` API. An already-associated renderer
cannot transfer to another runtime through this exact-preparation method. Explicit
preparation remains available with automatic warmup disabled; opt-out does not
delete programs or invalidate linked-cache readiness.

For example, when the loading scene knows it will reveal adjacent, instance-compatible
GPU meshes with ordinary textures:

```haxe
var renderer = new gxe.rendering.Basic3DRenderer();
// At a loading boundary, outside rendering. Check false for unsupported features.
var ready = renderer.prepareModelShader(runtime,
    new gxe.rendering.ModelShaderVariant(true, false, true));
```

Declare other CPU/GPU, array and non-instanced requirements only when the scene needs
them, or use `warmup()` for explicit all-enabled-variant coverage. Exact preparation
creates no geometry buffers and uploads no textures. Readiness remains generation-
scoped; it does not prepare geometry or certify deferred driver work. This is the
existing loading API, not a separate queue or an eager default for GX.

The optional `IModelShaderUsageObserver` records actual source use by CPU/billboard,
ordinary GPU and compatible opaque GPU-candidate paths. This is not evidence of draw
savings. CPU and non-instanced GPU use can add readiness dependencies but cannot
justify a texture allocation on their own. Exact post-replacement instanced versus
singleton GPU requirements come from the existing ordered model evidence and its
instance limit, scoped to the renderer's stable domain. Partial promotion never
assumes unselected sources will use the new backing. The same source in two
renderers needs readiness in both independent caches.

Recent use is bounded independently of the co-use cost history: at most
`maxShaderWarmupTasks` renderer associations and `maxBenefitEntries` source/renderer
associations. CPU, ordinary GPU and candidate timestamps expire independently
under `benefitEvidenceSeconds`; a GPU user cannot keep an obsolete CPU dependency
alive. Cleanup scans at most `maxScanPerFrame` associations per pass. Renderer
release/transfer, context reset and coordinator close remove associations. Overflow
is not completeness certification: untracked/custom uses keep their lazy paths.

Each pending replacement has one bounded, non-owning 3D dependency task in the same
shared shader queue as 2D and recovery work. One lane attempt prepares at most one
missing variant across its renderer consumers. Existing headroom, pressure, measured
compile-cost and queue limits still apply; there is no additional compiler budget.
Unchanged requirement sets retain failure suppression even when unrelated evidence
changes. Source cancellation, pressure and generation recovery remove pending tasks;
renderer/engine opt-outs remove the respective automatic dependencies. The old
generation stays usable until both 2D and tracked 3D requirements are ready and the
existing staged upload/source validation/atomic publication complete.

This covers witnessed built-in paths, not arbitrary custom shader requirements or
unseen changes in geometry/material/order. Unknown/expired candidate evidence is
not guessed. The forecast also prepares GX's standalone fast-quad shader when a
changed placement leaves a single ordinary 2D source segment. That shader has its
own `BatchShaderVariant(SINGLE, 1, true)` key and cache readiness; preparing the
ordinary `SINGLE` batch does not imply it is ready. Other geometry/material splits
remain outside the texture-slot forecast. Linked readiness never certifies deferred
driver work or physical context loss.

Warmup shares the existing CPU deadline and measured frame headroom, with no second
maintenance allowance. Immediate texture promotion does not bypass shader pacing.
The initial admission estimate is `shaderWarmupEstimateMilliseconds` (0.05 ms),
then measured compile/link CPU cost conservatively raises the runtime-wide estimate.
Required draw-time and explicit loading-screen compilations also seed this feedback,
so a known expensive driver does not need another speculative stall to be identified.
If that cost cannot fit, automatic work stays deferred; use explicit loading-screen
warmup instead. One cold compile can still exceed the deadline. Drivers may also
defer GPU work until first use, so this is not a hitch-free or GPU-time guarantee.
Warmup failures are counted with the last error retained, without per-frame retry;
actual draw-time compilation still reports required shader failures normally.
`assets.stats` includes task, successful-step, failure, deferral and CPU-time counters.

GX exposes the existing `ITextureGenerationContext` through the runtime without
allocating a descriptor or initializing the device. The renderer compares adapter
identity and generation before using cached resources. After a context reset it
forgets stale native handles, uniform locations and binding state, then recreates
programs/buffers and uploads source geometry even if revisions did not change.
It never deletes stale names in a new context. A renderer keeps one runtime's cache;
moving it between live hosted windows releases the old cache in its owning window
and restores the current window. Use separate renderers for concurrent windows to
avoid repeated cache replacement. Unhosted cross-context transfers must release
the renderer with its owning context current.

The native lifecycle oracle checks real object deletion, bounded warmup and fresh
uploads/pixels after explicit invalidation with old fixture resources discarded.
This is not certification of physical driver loss or multi-window/device recovery.
Broader driver scheduling and application-wide memory budgets remain separate work. Vulkan is
not covered by this GL path.

## 3D geometry residency

`Basic3DRenderer.geometryCacheOptions` bounds retained vertex/index buffers by
allocated capacity (64 MiB and 1024 buffers per renderer by default). Vertex and
index sources each count once by object identity, so shared geometry is not charged
once per mesh. Source arrays, renderer CPU staging, instance buffers, programs,
render targets and driver overhead are not included. These are cache limits, not
a total GPU-memory measurement or an application-wide VRAM budget.

Retention uses an allocation-free-hit LRU. Admission charges power-of-two capacities,
including growth, before allocating. The current scene submission pins buffers it
has used; later admissions cannot delete a vertex buffer while its indices or another
mesh in the same submission still need it. Admission eviction scans are shared across
that submission and bounded by `maxScans` (64 by default).

When an allocation cannot fit, the draw uses a temporary buffer instead of retaining
it. Zero `maxBytes` or `maxBuffers` disables retention, not rendering. Temporary
buffers use the required size and are released after the draw, including error paths.
Vertex attributes and instancing divisors are cleared before releasing their backing
and returning to GX. This prevents dangling enabled inputs from leaking into a later
2D shader with fewer attributes. A working set that exceeds the cache will incur
repeat uploads; increase the limits deliberately if sustained reuse warrants it.

An existing engine coordinator registers geometry retirement independently of shader
warmup opt-outs. It rotates one renderer through the same cleanup lane and CPU
deadline used for texture retirement, including the cleanup floor on busy frames.
`assets.options.maxGeometryCaches` bounds participating caches (32 by default).
Overflow uses uncached draws rather than bypassing the engine budget. Empty caches
release their registration slot. An already-cached standalone renderer attaching to
a full registry releases its own old cache before drawing uncached; this explicit
policy-adoption path is not a paced background retirement. Background cleanup retires
idle buffers after `geometryCacheOptions.idleSeconds` (15 by default) and reconciles
reduced limits; each invocation has the same scan bound and cooperative deadline.
No background cache maintenance occurs during an explicit capture or an active render scope.

An attached engine also enforces shared runtime limits: `maxGeometryBytes` (64 MiB)
and `maxGeometryBuffers` (1024). These supplement, rather than replace, each
renderer's limits. Different renderers' GPU copies count separately, even when they
share source arrays. Admissions reserve capacity before upload; failure, disposal
and generation loss return that reservation. Cache hits remain allocation-free.
No draw admission evicts another renderer's storage. A denied request instead uses
draw-local storage and asks the rotating safe-boundary cleanup lane to retire cold
entries, older than `minimumAgeSeconds`. Recent geometry stays cached under ordinary
admission pressure. Reduced hard limits reconcile regardless of age. Each cache's
scan bound and the shared cooperative deadline still apply; pressure requests expire
after `idleSeconds` if no longer observed. Requests too large to ever fit do not flush
other caches. This is bounded round-robin cleanup, not a global LRU or a guarantee
that every draw fits the retained working set.

Zero shared byte/buffer limits disable new retention, not drawing. Tightening limits
or attaching an engine to existing standalone caches may leave temporary reservation
debt until safe maintenance; no newly admitted allocation may increase that debt.
Disabling/detaching engine residency removes the shared policy without deleting
renderer-owned buffers. Standalone renderer limits remain in effect.
`assets.stats.geometryRetainedBytes`, `geometryRetainedBuffers`,
`peakGeometryRetainedBytes` and `geometryBudgetDeferrals` expose this reservation
ledger. Texture budgets, instance/stream buffers, temporary draws, source/staging
arrays, programs, targets and driver memory are not part of this retained geometry
allowance. It must not be advertised as total VRAM.

Standalone renderers may call `maintainGeometryCache(runtime,now,deadline)` at a
controlled safe boundary with their owning runtime current. Disabling engine asset
residency removes background scheduling but does not remove renderer admission
limits or dispose caller-owned renderers. Disposing or moving a renderer cancels its
registration and releases live owned buffers. Context-generation changes drop cache
metadata without deleting stale native names. Subsequent use re-uploads geometry
even when source revisions have not changed; eviction never mutates source arrays.

`geometryCacheStats` reports retained buffers/bytes, peak retained capacity, hits,
misses, evictions, uncached admissions, scans and generation drops. The native oracle
checks actual GL deletion, bounded capacities, fresh uploads, repeated temporary
draws, instancing, source growth and surrounding 2D pixels. This is not certification
of physical driver loss, all devices, or hitch-free uploads/deletion.

## Standard 2D shader readiness

Automatic array promotion, CPU-tree promotion and managed migration now forecast
standard shader requirements from confirmed ordered draw evidence before uploading
and publishing their replacement backing. GX's rich pressure observation explicitly
identifies the exact standard `Material` path. GXE simulates the witnessed texture
slot segments with the proposed shared backing, including unchanged contextual
sources, and requests only the resulting exact transport/count variants. It does
not prepare every sampler count or reinterpret SDF/custom/3D evidence as standard.

A cold supported forecast becomes a dependency in the existing shared shader lane,
not an inline compile during texture publication. Original source textures (or the
old managed generation during migration) remain usable while it waits. Built CPU
data stays unpublished and the replacement's full reservation remains charged under
existing limits. The initial shader wait does not allocate or upload the new GPU
backing. Normal staged uploads begin after readiness, with
another readiness check after adapter acknowledgement before atomic publication.
Source changes, permission changes, cancellation, pressure and context recovery
cancel the unpublished work and its queued dependency. Completed/cancelled jobs do
not own or delete context programs.

Forecasts are bounded by `maxBatchShaderVariants`; overflow cannot be reported as
an empty ready set. Queue pressure, unsupported requested variants, compile failure
or insufficient measured headroom may keep a candidate on its original backing.
Failed jobs do not retry every frame. Disabling shader warmup removes the dependency
and retains legacy lazy behavior. Backends without the optional preparation
capability and evidence without the standard shader contract keep their existing
publication behavior. `shaderPublicationDeferrals` counts waiting checks, not lost
frames or milliseconds. `Immediate` texture promotion does not bypass shader pacing.

This forecast covers witnessed texture-slot segmentation only. Unseen orderings,
geometry/vertex-limit splits, SDF, filters, custom materials, particles and 3D shader
requirements are not certified by it. Observation may expire or become invalid;
an uncovered future draw retains lazy compilation. Driver compilation remains
indivisible and first-use driver work can still occur after link readiness.

The engine observes actually used standard 2D batch variants through GX's optional
`IBatchShaderPreparationContext`. It remembers bounded exact descriptions and can
prepare them again after context-generation changes. It does not scan every sampler
count, guess unseen scenes or change standalone GX's lazy default. Contexts without
the optional capability keep their existing behavior.

For a known upcoming scene, request its exact variants before revealing it:

```haxe
var shaders = engine.assets.requestBatchShaders([
    new gx.rendering.BatchShaderVariant(gx.rendering.TextureBatchMode.MULTI_ARRAY_SAMPLER, 3),
    new gx.rendering.BatchShaderVariant(gx.rendering.TextureBatchMode.TEXTURE_ARRAY)
]);
// At a controlled loading boundary, outside all rendering/capture scopes:
shaders.prepare(1);
// Reveal when shaders.ready; dispose the ticket when no longer needed.
```

`BatchShaderWarmup` is a non-owning readiness ticket. Descriptions are deduplicated;
`variantCount` reports the unique count. `ready`, `available` and `unsupported` are
metadata-only queries. Before normal context initialization, `available` is false
and `unsupported` is empty; do not interpret that as a completed capability check.
Unsupported requested variants keep `ready` false, so loading UI should offer the
application's usual fallback rather than wait forever. An empty live request is
ready. SDF/custom text, filters, 3D and arbitrary materials are outside this ticket.
The optional `fastQuad` variant prepares the standalone quad program without creating
its vertex buffer; the buffer remains lazy until a quad is actually drawn.

Request descriptions and linked programs are not one-to-one. GX GL uses bounded
capacities for the two standard multi-sampler transports: 2, 4, 8 and so on, capped
at the active slot limit. Requests for three and four samplers can share a program,
while five through eight share the next capacity when supported. Other transports
remain independent. Capability validation still applies to each request; a cached
wider program does not override the active profile. Observer counts describe the
selected program capacity, not the number of textures in a particular draw.

Declared requests bypass discovery age/use thresholds, not memory-pressure,
headroom, shared CPU-budget or measured compiler-cost gates. The shared 2D/3D shader
queue attempts at most one variant per maintenance pass. `backgroundScheduled`
means the task was accepted by this bounded queue, not that compilation will finish
within a particular deadline. There are at most `maxShaderWarmupTasks` recorded
requests and queue entries (32 by default); a request beyond capacity still supports
manual preparation. A ticket retains at most `maxBatchShaderVariants` unique
descriptions (64 by default); requests exceeding that bound are rejected.

`prepare(maxPrograms = 1)` activates the owning window and prepares at most that
many cold requests. It bypasses background pacing, not capability or render-scope
safety, and returns the number prepared, not driver work remaining. Compatible
requests already made ready by that work are skipped, so `variantCount` can exceed
the number of linked programs and one preparation can satisfy several descriptions.
Use it on a loading screen when an indivisible compile cannot fit maintenance.
Normal backend initialization may precede preparation. It uploads no source
textures and draws nothing. The ticket remains tied to its original runtime even
if the asset facade is later moved. Faulted/disposed runtimes cannot prepare.
`lastError` records preparation failures; a subsequent explicit attempt may retry.
Automatic failures are not retried every frame.

Disabling `shaderWarmupEnabled` or asset residency removes automatic scheduling,
not explicit loading preparation or already compiled programs. Context-generation
changes invalidate readiness. `dispose()` cancels/removes the ticket, not
context-owned programs; release tickets after loading rather than retaining unused
requests indefinitely. Observer installation preserves previous hooks and does not
overwrite later caller overrides when detached.

Readiness is linked program-cache readiness, not a guarantee that deferred driver
work is finished. The first encounter with an undeclared variant can still compile
on the drawing path. No policy makes a driver compile interruptible, and no whole
scene hitch-free claim follows from these APIs.

### SDF and filter loading requirements

`engine.assets.requestUiShaders(variants)` returns a typed `UiShaderWarmup` ticket.
It uses the same ticket lifecycle, queue, `shaderWarmupEnabled`, headroom,
memory-pressure and measured compile-cost gates as standard batches and 3D work.
There is no second scheduler or automatic all-variant compilation. UI and standard
requests share `maxShaderWarmupTasks`; `maxBatchShaderVariants` also bounds each UI
ticket's unique descriptions. Disposing a ticket removes its queued registration,
not context-owned programs.

```haxe
var requirements = glow.getShaderVariants();
requirements.push(gx.rendering.UiShaderVariant.distanceField(
    gx.rendering.TextureBatchMode.MULTI_SAMPLER, 3, "outline", true));
var shaders = engine.assets.requestUiShaders(requirements);
// Optional explicit loading work, outside all rendering/capture scopes:
shaders.prepare(1);
// Inspect available/unsupported/lastError; reveal when ready, or use a fallback.
// Dispose when the scene no longer needs this request.
```

`getShaderVariants()` snapshots the current built-in filter pass graph, including
single/multi-pass choices and transient composite inputs. It retains neither live
filters nor textures. Re-request after shader-affecting settings or filter-mode
changes. SDF requests specify transport, sampler count, effect, SDF/MSDF and
source-relative sampling; shadow normalizes the last flag on. See GX's
`docs/rendering/ui-shader-preparation.md` for the contract and custom-filter rules.

Queries remain metadata-only, and unsupported requirements keep `ready=false`.
Before normal backend initialization `available=false` is not a capability verdict.
The ticket follows its original runtime's current context/cache: invalidation or
replacement loses readiness, and retained declared requests can rebuild through
the same maintenance queue. Explicit `prepare()` remains usable when automatic
policy is disabled and activates the owning window before compilation. Faulted or
disposed runtimes cannot prepare. The shared base also prevents faulted standard
requests from remaining schedulable.

Only declared SDF/filter requirements are scheduled here. Existing standard-batch
observation/replacement forecasting does not become evidence for unknown UI
variants. No glyph generation, font layout, filter output, target allocation or
texture upload is performed by shader preparation. First-use resource and deferred
driver costs remain possible; Vulkan and arbitrary material preparation are unchanged.

`UiShaderWarmupSmoke` checks request bounds, capability changes, disposal,
failure/retry, shared registration limits and pacing. `UiShaderWarmupGpuOracle`
compares full built-in filter pixels before/after preparation and exercises
generation recovery, one-program maintenance passes, pressure and opt-outs.

`BatchShaderWarmupSmoke` checks exact descriptions, bounds, readiness, context changes,
safe boundaries, failure/retry and scheduling gates. `BatchShaderWarmupGpuOracle`
checks real native cache reuse, first-draw pixels, no preparation uploads/draws,
shader-source cleanup, invalidation, pressure and opt-outs. Neither is GPU-time or
cross-device certification.

`SamplerProgramCapacityGpuOracle` also checks native program cardinality, changing
batch widths, unused sampler state, mixed premultiplied/straight alpha and pixel
equivalence against single-texture draws. See the
[capacity validation](batch-shader-capacity-validation-2026-11-01.md) for results
and the remaining first-use driver limitations.

## Tests

The [workload validation review](asset-workload-validation.md) covers short-lived
theme replacements, sustained managed-memory pressure, resumed promotion, a
real-time engine-loop scene and the mixed-size admission regression. These are
local OpenGL correctness/CPU diagnostics, not cross-device or GPU-time certification.

`StatsProvider3D` counts actual `Basic3DRenderer` work during the main frame, including
automatic `RENDER` preparation for offscreen/MSAA views and direct presentation.
Both phases share one frame identity; a view's cached-texture presentation does not
count as another 3D draw. Instancing still reports one draw and all mesh/triangle
instances. Explicit `renderToTexture`/inline captures are excluded, including nested
captures during preparation. The runtime's accounting boundary is separate from
GPU-frame activation, so enabling statistics does not alter render-target lifecycle.
Inactive providers allocate no collector; multiple providers share it. Frames without
3D redraws show zero rather than replaying an older sample. Upload counts are actual
transfers. CPU time is scoped renderer wall time, not GPU time; nested work durations
are not independently additive.

`RenderStats3DSmoke` covers collector sharing, sample freshness and formatting.
`RenderStats3DGpuOracle` exercises cold/warm shared geometry, direct/offscreen/MSAA
views, nested and failing captures, cached views, and preparation-error recovery.

The `tests` folder includes focused policy smoke tests and native GPU oracles for
source identity, permissions, stale placements, preparation, refresh, migration,
cost evidence, recovery, dynamic text/theme producers, external bindings and model
instancing. Native pixel oracles compare against original unbatched sources and
check actual draw/upload counts. Controlled fallback fixtures are not certifications
of unsupported hardware, browser/mobile drivers or representative live FPS.

`AdmissionBackoffSmoke` covers periodic retry, source/cohort changes, budget and
context invalidation, unavailable adapters, independent tree fallback and opt-out.
