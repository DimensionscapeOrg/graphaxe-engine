# graphaxe-engine

`graphaxe-engine` is an extension library that adds a small 3D display stack on top of Graphaxe core.

The goal is still intentionally narrow:

- keep Graphaxe's regular 2D renderer fast
- keep one cohesive primitive stack with Graphaxe core
- let `View3D` participate in the normal display list
- share `Texture`, `RenderTexture`, `Material`, `VertexData`, and `IndexData` with core
- leave room for a future direct fast path without turning every `DisplayObject` into a custom renderer hook

## Architecture spine

`graphaxe-engine` is intentionally not built around one universal root type.
Instead it has a clear layered spine:

1. `gxe.game.GameApplication`
   - the display-facing root
   - owns the real Graphaxe scene entry point
   - hosts `gameStage`, `GameStateHost`, and the shared `View3D`
2. `gxe.game.Engine`
   - the orchestration root
   - owns input, state-stack control, runtime-facing references, and frame advancement
3. `gxe.state.GameStateHost`
   - the stack manager
   - owns push/pop/switch semantics plus visibility/update rules for stacked states
4. `gxe.state.GameState`
   - the scene-level orchestration boundary
   - owns 2D roots, the single 3D scene root, cameras, services, and lifecycle hooks
5. `gxe.GameObject`
   - the optional gameplay-entity composition host
   - meant for authored gameplay entities, not for every visible thing in the engine
6. `gxe.members.*`
   - compile-time composed object parts
   - `Member` is the real base; `State`, `Behavior`, and `Controller` are semantic specializations
7. Graphaxe display objects
   - the actual rendering truth
   - scene-graph nodes stay first-class and are not hidden behind the object/member system

That means the engine is intentionally mixed in structure:

- rendering is a tree
- game-state flow is a stack
- gameplay entities are mostly flat
- each composed object has a small owned member graph

This is deliberate. The engine should stay scene-graph-first, state-stack-driven,
and composition-friendly without forcing every subsystem into one fake universal
hierarchy.

## Current shape

- `Engine.assets`
  - default-on engine-managed asset residency; no loader-specific registration
  - observes ordinary GX submissions and lazily promotes eligible warmed textures into frozen
    array cohorts or leased mixed-size CPU tree pages under memory/byte/cooperative CPU budgets
  - engine-wide and per-payload opt-outs; caller texture ownership and references are preserved
  - default-on staged upload-cost feedback with hard byte/memory ceilings and rotating work
    opportunities; feedback can be disabled without disabling automatic residency
  - measured main-frame CPU headroom shrinks discretionary work; host-supplied managed-memory
    pressure retires whole eligible backings while preserving original textures and raw pins
  - public `assets.promotionMode`: default `Paced`, opt-in `Immediate` for controlled loading
    screens; immediate work still obeys eligibility, allocation/memory and GPU-readiness rules
  - resource-generation changes retire lost unpinned managed backing before submission;
    originals remain usable while existing staged builders prepare atomic replacements
    - original/3D resources and raw-binding cohorts retain normal backend recovery
  - all managed arrays/tree pages prepare before publication, with incremental CPU row packing,
    allocation-only GL steps, bounded uploads and atomic generation replacement
    - new defaults: 64 KiB destination CPU copy bytes/pass, 4 MiB indivisible allocation ceiling
    - see [admission and scheduling](docs/asset-residency.md#admission-and-scheduling)
  - consenting generated font/theme pages share borrowed same-size arrays without surrendering
    producer membership; incremental glyph updates retain regional upload journals
  - mixed-size consenting producer pages also borrow tree regions, including no-array fallback;
    distance-field fill/outline/glow transport preserves source ownership and cached geometry
  - default policy requires repeated texture-capacity pressure; large producer cohorts prepare
    in byte-bounded GPU chunks with full memory reservation and atomic publication
    - bounded per-resource ordered co-use evidence weighs estimated avoided calls against
      upload/preparation bytes, added storage and waste; harmful partial arrays can yield to trees
    - authored and opted-out sources remain unchanged ordered context, not candidates;
      see [residency tests](docs/asset-residency.md#tests)
  - oversized live alias updates refresh their existing array layer in bounded chunks;
    unchanged peers remain usable, and changed sources fall back until completion
    - bounded cross-cohort planning compares array/tree replacements and compacts sparse managed
      backing; peak reservations, staged arrays, atomic publication and raw-binding guards retain old usability
  - stable source-relative placement preserves cached geometry; safe standard 2D paths and
    no-array fallback are implemented, not the entire adaptive producer/migration optimizer
  - default 3D rendering reports source use and samples current packed 2D/array regions
    without editing mesh UVs; unsupported/repeating borrowed sampling retains originals
  - compatible adjacent opaque meshes sharing geometry/backing use bounded GPU instancing;
    transparent draws remain separate and renderer toggles allow explicit opt-out
    - see [external bindings and model instancing](docs/asset-residency.md#external-and-3d-rendering)
  - see [asset residency](docs/asset-residency.md) for contracts, tests and limits

- `gx.display.RenderView`
  - Graphaxe core render host abstraction
  - renamed from `gx.display.GPUView`
  - exposes requested vs effective render mode
- `gxe.display3d.View3D`
  - Graphaxe display-list host for a 3D stage
  - specializes `gx.display.RenderView`
  - owns a `Stage3D` and `gxe.camera.Camera3D`
  - 2D content should layer around it as siblings, or use `Surface` to appear inside 3D
- `gxe.display3d.*`
  - public 3D display-list API
  - `DisplayObject3D`, `DisplayObjectContainer3D`, and `Stage3D`
  - `gxe.display3d.light.*` holds light nodes such as `DirectionalLight`, `PointLight`, and `SpotLight`
  - `Mesh3D` is the low-level geometry node backed by core `VertexData`, `IndexData`, and `Material`
  - `Mesh3D.receivesLight` controls whether a node responds to scene lighting
  - `Model3D` is the asset-style container and already supports `fromObjString(...)`, `fromGltfString(...)`, `fromGlbBytes(...)`, plus simple `.mtl` application for imported OBJ material sections
  - `Image3D` adds textured 3D display semantics with `billboardMode` and stays unlit by default
  - `Surface` bridges a 2D Graphaxe subtree into 3D through `RenderTexture`
- `gxe.game.Engine` and `gxe.game.GameApplication`
  - `GameApplication` is the display-facing `gxe` entry point, similar in role to a game root rather than a runtime replacement
  - it owns a regular 2D `gameStage`, a `GameStateHost`, and a 3D `View3D`/`stage3D`
  - `Engine` keeps the non-display side separate by owning state-stack orchestration and runtime-facing references without becoming another display object
  - both `Engine` and `GameApplication` expose convenient access to the current state plus `camera2D`/`camera3D`
- `gxe.camera.*`
  - explicit camera state types such as `Camera2D` and `Camera3D`
  - `Camera` remains a backward-compatible alias for `Camera3D`
  - `CameraFollow2D` layers Flixel-style follow/deadzone/lerp behavior onto `Camera2D` without bloating the base camera type
  - `gxe.*`
  - engine-facing gameplay foundations such as abstract `BaseObject` and macro-host `GameObject`
  - `gxe.members.Member` is the universal structural base for declared object composition
  - `gxe.members.State`, `gxe.members.Behavior`, and `gxe.members.Controller` are semantic specializations of `Member`, not separate macro-enforced families
  - concrete members live directly in `gxe.members.*`, with truth-oriented types such as `TransformState`, `BodyState`, `DisplayState`, `CollisionState`, and `LifeState`, plus cohesive active members such as `Motion` and `AngularMotion`
  - `gxe.flags.*` holds small flag-style and direction-style enum abstracts such as `CollisionMask`, `Axes`, and `Direction`
  - `gxe.physics.two.*` is the engine-owned 2D physics surface, with thin wrappers like `World2D`, `Body2D`, `Shape2D`, `Material2D`, `RaycastHit2D`, `Contact2D`, and backend selection through `PhysicsBackendKind2D`
  - `gxe.physics.two.backends.box2dhaxe.*` is the guaranteed fallback backend built on the older Haxe Box2D port, vendored into the engine source so it can compile cleanly across targets
  - `gxe.physics.two.backends.box2dnative.*` is the preferred native backend when the vendored official Box2D C bridge is compiled in
  - `gxe.physics.three.*` is intentionally left for future 3D physics work; this pass is 2D-only
  - `gxe.particles.*` is a particle engine for weather and spells: effects of emitters, clocks, zones and actions, kept in code, JSON or Particle Designer files, sharing a wind, the camera's view and a cap on how many; see [particles](docs/particles.md)
  - `gxe.path.*` holds generic pathfinding plus graph adapters, including `AStar`, `Dijkstra`, `grid.TileGridGraph2D`, and `nav.NavGraph3D`
  - `gxe.tile.*` holds gameplay-facing helpers around core `gx.display.TileMap`, such as `TileMapUtil` and `TileCollisionUtil`
  - `gxe.utils.*` holds reusable engine-side helpers such as `MathUtil`, `ArrayUtil`, `StringUtil`, `ColorUtil`, `MotionUtil`, `CollisionUtil`, `SortUtil`, `CleanupUtil`, `CameraEffects`, `Camera3DUtil`, `CameraOrbit3D`, `Vector3DUtil`, `DisplayObject3DUtil`, `Mesh3DUtil`, `Model3DUtil`, and seeded `Random`
  - `gxe._internal.*` holds non-public compile-time/runtime plumbing such as the `GameObjectBuilder` autobuild macro
  - bitmap-focused helpers live in Graphaxe core under `gx.utils.*`, including `BitmapDataUtil` and `GradientUtil`
  - declared object composition stays on `@:member`, with optional disambiguation keys such as `@:member("physics")`
  - `@:display` declares the single resident `DisplayObject` or `DisplayObject3D` owned by a `GameObject`
  - all members update in declaration order, then generated display sync runs
  - normal `GameObject`s also get a small generated public convenience surface for canonical scalar state such as `x`, `y`, `z`, `angle`, `width`, `height`, `depth`, `visible`, and `alpha`
  - public member methods explicitly marked `@:forward` are projected onto the owning `GameObject`, so high-value verbs like `kill()` or `stopMotion()` can stay ergonomic without exposing every member method automatically
  - object-level shortcut projection is facade-only; normal engine objects stay explicit, while classes marked with `@:shortcutSurface` may project member APIs
  - `@:noShortcut`, `@:shortcut`, and `@:shortcutExclude(...)` are only valid inside `@:shortcutSurface` classes, and they only project declared member surfaces rather than dependency slots
  - dependency wiring is compile-time autowiring by exact `@:member("key")`, exact member field name, then unique assignable type; `@:bind(...)` is no longer part of the object model
  - convenience accessors and forwarded methods fail loudly when they would collide with authored object fields or other generated surfaces
  - the intended member split is semantic rather than dogmatic: use `State` when a concern is property-heavy, `Behavior` when it is active/cohesive, and `Controller` when it specifically directs input or intent
  - engine objects do not imply a parallel draw phase; visuals should flow through Graphaxe's scene graph instead
- `gxe.state.*`
  - stack-based state hosting without making the state itself a giant display-object blob
  - there is no separate `SubState` type; modals, pause layers, and overlays are just normal `GameState` instances pushed on the host stack
  - `GameState` owns typed 2D layer roots plus one 3D scene root:
    - `contentRoot`
    - `underlayRoot`
    - `overlayRoot`
    - `hudRoot`
    - `scene3D`
  - each state owns both `camera2D` and `camera3D`
  - `contentRoot` exists by default; `underlayRoot`, `overlayRoot`, `hudRoot`, and `scene3D` are created lazily on first use
  - the host sandwiches the shared `View3D` between `contentRoot` and `overlayRoot`, so one state can own both 2D and 3D presentation without pretending there are multiple stacked 3D renderers
  - extra 2D lanes are created through `createLayer(...)` with `GameStateLayerType`, so the engine provides a few semantic 2D root types without pretending 3D is just another generic layer bucket
  - `scene3D` is the single 3D scene slot per state; it is intentionally outside the generic `createLayer(...)` API so a state can never designate multiple independent 3D content lanes
  - `camera2D` only drives `contentRoot`; `underlayRoot`, `overlayRoot`, and `hudRoot` stay screen-space by default
  - `GameStateHost` owns stack operations such as `switchState()`, `pushState()`, and `popState()`
  - state-scoped services live on the state itself through `setService()`, `getService()`, `requireService()`, and `clearServices()`, with `GameStateContext` proxying that access
  - states are intended to orchestrate explicit collaborators such as world controllers, HUD helpers, flows, and services rather than acting as another compile-time composition host
  - top states declare `blocksBelowUpdate` and `obscuresBelow` instead of relying on Flixel-style persistent flags on the background state
  - `GameStateContext` gives a state convenient access to the host, stage, runtime, and stack operations without requiring a global singleton
  - `gxe.state.transitions.*` provides lightweight overlay transitions like `ColorFadeTransition`, so pause menus, modals, and transitions are all just states plus host overlays, not a separate sub-state hierarchy
- `gxe.display3d.primitives.*`
  - lower-level geometry primitives like `Plane`, `Box`, `Cube`, and `Sphere`
- `gxe.rendering.*`
  - public 3D rendering contracts such as `IView3DRenderer` and the default `Basic3DRenderer`
- `gxe.rendering._internal.*`
  - non-public renderer support types such as `Null3DRenderer`

## Physics

`gxe.physics.two` is meant to be the stable public 2D physics API rather than a direct re-export of any one physics library.

The shared v1 surface includes:

- `World2D`
- `WorldOptions2D`
- `Body2D`
- `BodyType2D`
- `Shape2D`
- `ShapeType2D`
- `Material2D`
- `RaycastHit2D`
- `Contact2D`
- `PhysicsCapabilities2D`
- `PhysicsBackendKind2D`

The supported shared feature set is intentionally narrow:

- static, kinematic, and dynamic bodies
- circle and box shapes
- density, friction, restitution
- gravity and stepping
- linear/angular velocity and damping
- forces, impulses, and torque
- closest raycast
- point-pick and overlap queries
- begin/end contact events
- sensors and collision filtering

Deferred for later:

- joints
- shape casts
- richer polygon/capsule support
- 3D rigid-body simulation

### Backend selection

`World2D` chooses a backend from `WorldOptions2D.backend`:

- `AUTO`
  - prefers the vendored native Box2D backend when it is compiled in
  - otherwise falls back to the `box2dhaxe` backend
- `BOX2DHAXE`
  - forces the vendored Haxe Box2D fallback backend
- `BOX2DNATIVE`
  - forces the vendored native backend and throws clearly when unavailable

Feature checks live on the world:

- `world.backendKind`
- `world.capabilities`
- `world.isSupported(...)`

### Backend support matrix

- `box2dhaxe`
  - baseline fallback on every target
  - backed by a vendored snapshot of the Haxe/OpenFL Box2D port, with the old Flash-only debug draw path replaced by a cross-target no-op shim
- `box2dnative`
  - preferred native backend
  - backed by vendored official Box2D C sources
  - currently compiled in only when the `gxe_box2d_native` define is enabled

### Vendored native Box2D layout

The native backend is vendored in a Lime-style project layout:

- `include.xml`
- `project/box2d/Build.xml`
- `project/box2d/NativeBox2D.h`
- `project/lib/box2d/upstream`
- `src/gxe/physics/two/backends/box2dnative/_internal/*`

Only the Box2D core library is intended to be vendored there. Sample-app dependencies are not part of the engine runtime story.

## Current renderer

The first renderer is intentionally small:

- OpenGL/WebGL only
- one simple textured triangle path
- real depth testing
- ambient plus directional lighting from vertex normals
- opaque and transparent item separation
- billboard support through `Image3D.billboardMode`
- basic OBJ material application through mesh textures plus per-vertex diffuse tint
- static glTF 2.0 and GLB import for triangle meshes with baked node transforms
- `Surface` capture updates before the 3D pass
- shared core textures and materials instead of a parallel engine stack

## Lightweight 3D statistics

Append engine counters to the existing Graphaxe panel:

```haxe
var stats = new gx.core.StatsDisplay();
stats.addProvider(new gxe.rendering.StatsProvider3D(runtime));
addChild(stats);
```

`StatsProvider3D` observes `Basic3DRenderer` across all views on that runtime. Collection runs only
while a provider is active. Distinct panels use distinct provider instances, with a shared,
reference-counted runtime collector. No `telemetry` define or trace listener is necessary.
The panel refreshes every half-second and displays the latest main-stage frame, not interval totals:

- `3D calls`: actual `GL.drawElements` calls, including opaque and transparent meshes.
- `3D meshes`: mesh submissions (currently one per draw), not unique scene nodes/assets.
- `3D tris`: submitted indices divided by three, not visible pixels or post-clipping triangles.
- `3D upKB`: geometry payload bytes uploaded that frame divided by 1024; excludes texture uploads,
  buffer-capacity allocation and resident memory. Unchanged GPU geometry uploads zero bytes.
- `3D cpu ms`: CPU elapsed time collecting/sorting/submitting Basic3DRenderer passes. This is not
  GPU time and excludes separate 2D Surface captures and compositing. Timer precision is target-dependent.

Only actual redraws count: a cached portrait contributes nothing until its renderer runs again.
Multiple views accumulate in one frame; frames without 3D work show zero rather than stale counts.
Explicit out-of-frame captures/sync calls are excluded. Unsupported/custom renderers are not
instrumented by this provider; these are Basic3DRenderer counters, not universal driver counters.
Hidden/detached/disposed panels release collection; the last observer removes the runtime collector.
The core `2D calls` value still includes render-view boundaries and must not be added blindly to
these internal 3D draws.

`tests/StatsMetricsSmoke.hx` covers panel/provider lifecycle, row layout, shared observers, runtime
isolation, aggregation, cached/no-work frames, capture exclusion and cleanup. Run with Haxe/Neko
using `-cp tests -lib graphaxe-engine -main StatsMetricsSmoke`, with or without `advanced_stats`.

## Touch input

`engine.input` takes touch through Graphaxe's on-screen controls (`gx.ui.VirtualDPad`, `VirtualButton`,
`VirtualStick`): `connectDPad`, `connectButton` and `connectStick` turn them into virtual buttons and axes, bound
like keys with `InputButtonBinding.virtual(name)` and `InputAxisBinding.virtual(name)`. Code can press virtual
buttons (`pressVirtual`) or actions (`pressAction`). Several touches work at once. See
[touch input](docs/touch-input.md) and `samples/touchcontrols`.

## Particles

`gxe.particles` plays effects put together from parts: emitters with a clock, a zone, a start and a list of actions.
They can be written in code, in JSON that Graphaxe's typed decoders load, or in Particle Designer (`.pex`). A
`ParticleWorld`, owned by a state, holds what they share: the wind, what the camera shows, and how many there may be.

```haxe
var particles = setService(ParticleWorld, new ParticleWorld(atlas));
contentRoot.addChild(particles.play(context.runtime.assets.get(Assets.effects.snow)));
```

See [particles](docs/particles.md) and `samples/particles`. It needs a Graphaxe with `gx.particles.ParticleBatch`.

## Samples

The current end-to-end samples live at:

- `samples/hello3d`
- `samples/ship`
- `samples/touchcontrols`: a phone layout of a D-pad, a stick and two buttons driving actions by touch,
  mouse or keyboard
- `samples/particles`: snow, sand, leaves and rain in one wind, a campfire, an aura, and a fireball for every click

`hello3d` demonstrates:

- `View3D` as a normal Graphaxe display object
- `Model3D.fromGlbBytes(...)` fed by the sample's real `models/ship.glb` asset
- OBJ fallback through `Model3D.fromObjString(...)` fed by the sample's `models/ship.obj` asset
- `applyMtlString(...)` fed by the sample's real `models/ship.mtl` and `models/ship.png` assets
- `Image3D` with `billboardMode`
- `Surface` capturing live 2D Graphaxe content into the 3D scene
- `DirectionalLight` plus stage ambient light
- regular 2D siblings layered around the 3D host

`ship` is the stripped-down model viewer:

- the same real Ship GLB asset, with OBJ/MTL/texture fallback
- a simple directional key light plus ambient fill
- no extra 3D helper nodes
- just the model, camera motion, and the `View3D` host

From the sample folder:

```bash
graphaxe build html5
graphaxe build windows
```

Without the global CLI:

```bash
haxe -cp ../../../graphaxe/src --run gx.tools.Run build --cwd . html5
haxe -cp ../../../graphaxe/src --run gx.tools.Run build --cwd . windows
```

## Current limitations

- the direct path is intentionally conservative and may still fall back to offscreen
- no lighting, tangents, or material models yet
- OBJ import is still intentionally simple and currently handles `mtllib`, `o`, `g`, `usemtl`, `v`, `vt`, `vn`, fan-triangulated `f`, plus basic `.mtl` `Kd`, `d`, `Tr`, and `map_Kd`
- glTF/GLB import is intentionally static-only for now and currently handles triangle primitives, node transforms, base-color textures/factors, external buffers, data URIs, and embedded GLB images
- batching is still minimal and will need a broader internal render-item pipeline
- this is a small focused engine layer, not a complete general-purpose 3D engine
