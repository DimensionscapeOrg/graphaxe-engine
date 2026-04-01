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

New arrays and mixed-size tree pages prepare before publication. Updates invalidate
affected placements immediately; original sources remain available while the
existing staged preparation/refresh adapters finish complete replacements. Raw
external pins prevent unsafe retirement. Resource-generation changes invalidate
unpinned managed backing and return sources through normal paced admission.

## Diagnostics and limits

`assets.stats` exposes lightweight counters. `assets.inspectMemory()` performs an
explicit diagnostic scan and is not intended as a per-frame HUD getter.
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

Shader warmup, complete 3D resource disposal/recovery and broader driver budgeting
remain separate work. New shader variants compile at first use and can hitch.
Vulkan is not covered by this GL path.

## Tests

The `tests` folder includes focused policy smoke tests and native GPU oracles for
source identity, permissions, stale placements, preparation, refresh, migration,
cost evidence, recovery, dynamic text/theme producers, external bindings and model
instancing. Native pixel oracles compare against original unbatched sources and
check actual draw/upload counts. Controlled fallback fixtures are not certifications
of unsupported hardware, browser/mobile drivers or representative live FPS.
