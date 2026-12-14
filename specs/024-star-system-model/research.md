# Research: A Star System with Planets and Stations

**Feature**: `024-star-system-model` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

The spec's Clarifications answered its own questions (launch system, draw order, no interpolation,
art, load failure, `--no-bodies`, the loading owner, the 1e-9 reduction). The items below are the
unknowns the plan surfaced, resolved from the repo's own code and specs — no network access was
needed or used. Every decision follows the Decision / Rationale / Alternatives format, with the
files and lines actually read. One decision (R3) forced a small amendment to the spec itself, noted
there and in the plan's Complexity Tracking.

## R1 — Where the model lives: two new logic-layer files, hot code Foundation-free

- **Decision**: two files in `Sources/SwiftSkySimulation/`:
  - `StarSystem.swift` — `BodyKind` (star, planet, station), `Orbit` (centre, radius, phase,
    period), `BodyPlacement` (a fixed `Vector2` or an `Orbit`), `StarSystemBody` (id, name, kind,
    size, placement, `position(atTick:)`), `StarSystem` (id, name, bodies,
    `drawnBodies(atTick:)`), and `DrawnBody` / `DrawnBodies` (the per-frame hand-off value, R5).
    Imports only `Darwin`, for `cos`/`sin` — like `ShipMotion.swift` and `AutopilotLaw.swift`.
  - `StarSystemList.swift` — `StarSystemList`, `StarSystemListError`, `load()` and the testable
    `load(from:)`. The layer's second `Foundation` file (after `Commodity.swift`), for
    `Bundle.module` and `JSONDecoder`, loaded once at launch and never on the hot path.
- **Rationale**: the repo's flat one-file-per-concept layout (CLAUDE.md key locations), and a real
  property it buys: the per-frame code (positions, drawn bodies) stays in a file with no `Foundation`
  import at all, exactly as `Commodity.swift` (launch-time list, `Commodity.swift:4-6`) sits beside
  `CargoHold.swift`/`PlannedPath.swift` (per-frame rules). The model does not go into
  `SimulationState`: 022's precedent is that the *mutable* hold is state (`CargoHold` in
  `SimulationState`) while the *immutable loaded list* is not (`CommodityList` is loaded by the
  platform layer, `GameSurfaceView.swift:176`). Nothing in the simulation consumes body positions
  until 026's hit-test, which will be handed the system the same way the hold's rules are handed the
  commodity list (`CargoHold.add(_:of:in:)`, `Commodity.swift:105`).
- **Alternatives considered**: one file like `Commodity.swift` (rejected: it would mix launch-time
  `Foundation` decoding with the per-frame hot code the allocation counter watches); the system
  inside `SimulationState` (rejected: 022's list precedent — loaded immutable data is not per-tick
  state, and the state gains nothing until docking exists); the model in the rendering layer
  (rejected: FR-001, and 026 needs hit-tests in the logic layer).

## R2 — The data file: shape, bounds, and one error per rule

- **Decision**: `Sources/SwiftSkySimulation/Resources/star-systems.json`, declared `.copy` in
  `Package.swift` beside `commodities.json` (`Package.swift:70`), decoded and validated whole by
  `StarSystemList.init(decoding:)` with the error taxonomy `StarSystemListError`, mirroring
  `CommodityListError` (`Commodity.swift:18-28`): `fileMissing`, `malformed(reason:)`, `empty`,
  `tooManySystems(max:)`, `tooManyBodies(id:max:)`, `duplicateID(String)`, `emptyID`,
  `emptyName(id:)`, `wrongStarCount(id:count:)`, `nonPositiveSize(id:)`,
  `nonPositiveRadius(id:)`, `nonPositivePeriod(id:)`, `phaseOutsideOneTurn(id:)`,
  `nonFiniteNumber(id:)`. The file shape:

  ```json
  { "systems": [ { "id": "haven", "name": "Haven", "bodies": [
      { "id": "star", "name": "Ember", "kind": "star", "size": 600,
        "fixed": { "position": [0, 0] } },
      { "id": "planet-a", "name": "Thistle", "kind": "planet", "size": 200,
        "orbit": { "centre": [0, 0], "radius": 1800, "phase": 4.71238898038469, "period": 21600 } },
      { "id": "planet-b", "name": "Marrow", "kind": "planet", "size": 150,
        "orbit": { "centre": [0, 0], "radius": 4800, "phase": 1.5707963267948966, "period": 216000 } },
      { "id": "station", "name": "Cradle", "kind": "station", "size": 60,
        "fixed": { "position": [400, 0] } }
  ] } ] }
  ```

  Exactly one of `fixed` / `orbit` per body — both or neither is `malformed`. The values are the
  spec's Assumptions (a 600-unit star at (0, 0), planets of 200 and 150 units at orbit radii 1,800
  and 4,800 with periods of 21,600 ticks — six minutes a revolution — and 216,000 ticks, and the
  60-unit station fixed at (400, 0), the user-decided fixed dockable body, 70 units clear of the
  star's drawn edge); the phases start the planets below and above the origin so the launch view
  shows both sides. Names are required and non-empty because 027's docked screen shows them
  (`specs/027-docked-screen/spec.md:39, 307`), and ids unique across the file because 028 keys
  market prices by the station's identity (`specs/028-station-market/spec.md:64-65`).
- **Rationale**: the commodity list set the whole pattern — `.copy` so SwiftPM never re-encodes the
  shipped bytes, one validated type, no partial results, errors naming the broken rule
  (`Commodity.swift:52-77`). The bounds (8 systems, 16 bodies) are the spec's FR-005; the star-count
  rule (exactly one) is FR-002. The phase rule (`[0, 2π)`) and the finiteness re-check after decode
  (a JSON exponent such as `1e999` decodes to `Double.infinity`) exist for R3's reason: a defensible
  numeric contract. `load(from:)` stays testable for `fileMissing` exactly as
  `CommodityList.load(from:)` is (`Commodity.swift:92-97`).
- **Alternatives considered**: one file per system (rejected: YAGNI — one file holds the bound); a
  format version field (rejected: no reader exists to branch on); a Codable discriminator enum for
  the placement (kept out: two optional keys with an exactly-one check is less machinery than a
  custom `Decodable` and gives a better `malformed` message); `Array` storage inside
  `StarSystem` (fine for the model — the bound is enforced at load, and the model is immutable; the
  per-frame value is fixed-capacity instead, R5).

## R3 — Orbit positions: pure, closed-form, exactly reduced — and the tolerance that forced a spec amendment

- **Decision**: `StarSystemBody.position(atTick t: UInt64) -> Vector2`. Fixed: the stored position,
  bit-identical at every tick (FR-004). Orbit: `let steps = t % period` — `UInt64` mod `UInt64`,
  exact — then `let angle = phase + 2π · Double(steps) / Double(period)` and
  `centre + radius · (cos(angle), sin(angle))`, with `cos`/`sin` from `Darwin`
  (`ShipMotion.swift`'s precedent for the import). No state, no accumulation, no per-tick work at
  all: positions are computed once per **frame** from `state.tickCount`, not per tick — nothing in
  the simulation consumes them until 026.
- **Rationale**: the tick counter is a whole number (`SimulationState.tickCount: UInt64`,
  `SimulationState.swift:17`), so reducing it modulo the period is exact, and the angle stays within
  `[phase, phase + 2π)` — the argument never exceeds one turn plus the phase, so the trigonometry
  loses no argument precision at any tick (the clarify pass found naive evaluation at ~10⁹ radians
  would lose ~10⁻⁷ radians). This makes `position(atTick: t)` bit-identical to
  `position(atTick: t mod T)` — an exact, strong test at tick 10⁹.
  **The amendment**: the spec's FR-003 promised the position within 1e-9 world units at coordinates
  up to 10⁹ — but a double holding a position of magnitude 10⁹ has an ulp of ~2.2 × 10⁻⁷, so no
  double evaluation can hold 1e-9 there; the constitution's Principle II forbids a numeric promise
  no implementation can keep ("MUST NOT promise unbounded 'any finite' behavior without a
  defensible implementation and validation strategy"). FR-003, FR-007, SC-003, US3-2 and the
  large-tick edge case were amended (2026-12-14, this planning session): within 10⁶ world units of
  the origin the position is within 1e-9 of the exact real-number closed form (a 10⁶-magnitude
  double has an ulp of ~2.3 × 10⁻¹⁰, so the tolerance has ~4 ulps of margin); out to the 10⁹
  coordinate limit the position is bit-identical to the closed form evaluated in double precision
  with the same reduction — deterministic and formula-exact, with the double result's own rounding,
  not the formula, bounding agreement. The shipped demo's positions (≤ 4,950 units from the origin)
  sit entirely inside the 1e-9 regime.
- **Alternatives considered**: accumulating a per-tick angle (rejected: drift, per-tick state, and
  it breaks determinism across runs); reducing only in tests (rejected: the implementation must be
  the defensible thing, not the test); relaxing to a relative tolerance everywhere (rejected: the
  two-regime wording says exactly where each guarantee holds, which is what Principle II asks).

## R4 — Who owns the loaded system: loaded once in platform setup, immutable on the loop

- **Decision**: `GameSurfaceView.buildSetup()` calls `StarSystemList.load()` once at launch, on
  the path that loads the commodity list (`GameSurfaceView.swift:172-181`). On failure it logs one
  line — `star system unavailable: <error>`, subsystem `com.swiftsky.app`, category `frame`, the
  commodity precedent's exact shape (`GameSurfaceView.swift:179-181`) — and hands no system on.
  `FrameLoop.Setup` gains `launchSystem: StarSystem?` (the list's first system, FR-009); the loop
  stores it once as an immutable value. Nothing reloads or mutates it; `jump` (the rest of SKY-48)
  will swap the stored value, not mutate a system.
- **Rationale**: the commodity list set the ownership precedent — the platform layer loads at
  launch, the loop and the pure types stay clean of loading (`GameSurfaceView.swift:176`). A launch
  failure is a content bug surfaced (the spec's Clarifications), and the game runs with no bodies:
  the empty `DrawnBodies` draws nothing, which is FR-008's "no crash, no partial draw". One system
  is kept, not the list: the game draws the launch system only (FR-009), and handing the loop the
  one value it consumes is simpler than handing it the list to index every frame.
- **Alternatives considered**: the renderer loading the system (rejected: it must not compute
  orbits, FR-009, and the logic layer owns the data); loading in `FrameLoop.init` (rejected: the
  loop would then own `Foundation` decoding; `Setup` exists for exactly this hand-off —
  `debugShipSpin` / `debugNoInterpolation` are passed the same way, `FrameLoop.swift:72-76`);
  loading per frame (rejected: FR-008 — once, immutable).

## R5 — The hand-off value: `DrawnBodies`, fixed-capacity, allocation-free

- **Decision**: `StarSystem.drawnBodies(atTick:) -> DrawnBodies` — a `Sendable` value holding
  `count` and an `InlineArray<16, DrawnBody>` (the standard library's fixed-capacity inline array,
  already the storage of `CargoHold`'s amounts at 16, `CargoHold.swift:36`, `PlannedPath`'s 256
  points, `PlannedPath.swift:23`, the order overlay's 258, `OrderOverlay.swift:43`, and the frame
  figures' buckets, `FrameTimeWindow.swift:35`). `DrawnBody` is the kind, the size and the world
  position, in the system's data order (FR-010's draw order). `Equatable` is written by hand, slot
  by slot, because `InlineArray` is not `Equatable` — `CargoHold`'s precedent (`CargoHold.swift:84`).
  The launch system's `drawnBodies(atTick:)` fills at most 16 slots; an absent system gives the empty
  value.
- **Rationale**: FR-009 says the hand-off carries kind, size and position per body, and FR-017 and
  011's check 25 say the hot path allocates nothing — a per-frame `[DrawnBody]` would allocate, so
  the value is fixed-capacity storage, the repo's established answer wherever per-frame data has a
  bound. It is ~600 bytes of stack, built once per frame and copied once into `render` — the same
  shape as the order overlay, whose 258 inline points are a stack value handed across every frame
  allocation-free (014 FR-013, `Renderer.swift:313`).
- **Alternatives considered**: passing the whole `StarSystem` and letting the renderer compute
  positions (rejected: FR-009 forbids the renderer computing orbits, and it would put trig on the
  render side); an `UnsafeBufferPointer` into loop-owned storage (rejected: a lifetime dance to save
  nothing — the value is small); a class instance reused per frame (rejected: shared mutable state
  where a value does, against 001 FR-015's spirit and the frame-context rule).

## R6 — The render call: one new parameter, one new draw step

- **Decision**: `Renderer.render` gains `bodies: DrawnBodies` after `camera`
  (`Renderer.swift:180-187`). The loop computes it in a new step 4d — after 4c builds the frame's
  camera and before the draw — as `launchSystem?.drawnBodies(atTick: state.tickCount)`, the frame's
  last completed tick (FR-009, the tick the `--no-interpolation` ship pose uses). `encodeBodies` is
  called in `render` between the debug grid (`Renderer.swift:225`) and the order overlay, so the
  frame's order is background → grid → **bodies** → order overlay → ship → text (FR-010). A `nil`
  camera draws no bodies, like every other world content (023 contract C15). `Renderer` gains
  `drawsBodies`, set once before the loop starts, inside the same `#if SWIFTSKY_INSTRUMENTATION`
  block as `drawsShip` and `drawsWorldGrid` (`Renderer.swift:77-86`) — plain Release always draws
  bodies, and the flag, the parsing and the string do not exist there.
- **Rationale**: FR-009's hand-off is a render argument like `shipPose` and `poseTick`; computing it
  beside the camera in step 4d keeps the "built once, handed to every consumer" discipline of the
  frame context (constitution I) — one `DrawnBodies` per frame, the same one the loop would hand
  026's hit-test later. Drawing between the grid and the overlay is the order the spec's
  Clarifications fixed: the overlay's marker, ring and path stay on top of bodies (014's blend
  approximation over a body is accepted there).
- **Alternatives considered**: bodies inside `SimulationState` so `render` reads them from `state`
  (rejected: the state is per-tick and would carry positions the tick does not update — the
  hand-off argument is the honest shape); step 4d before 4c (no difference, but the camera and the
  bodies are both "the frame's world view" and 4c→4d reads in order); culling before the hand-off
  (rejected: FR-010 draws every body every frame, and 16 quads are nothing).

## R7 — `BodySpritePlacement`: a second pure placement, not a generalization of 007's

- **Decision**: `Sources/SwiftSkyRendering/BodySpritePlacement.swift` — a pure value mirroring
  `ShipSpritePlacement`'s shape (`ShipSpritePlacement.swift:56-80`) with two differences: no
  heading (the quad is axis-aligned; the sprite's up is screen up, FR-010) and a `size` parameter
  where the ship's is pinned to `GameSpace.shipLength` (40 units). Same steps otherwise: the camera
  maps the world position to view points, the centre is snapped to a whole surface pixel (007
  FR-006a's precedent, which also keeps slow orbits from shimmering), corners are centre ± half the
  size on both axes, and the same clip conversion (`ShipSpritePlacement.swift:70-81`). Tested
  headlessly exactly as `ShipSpritePlacementTests` is.
- **Rationale**: the body placement is a different contract — variable size, no rotation — and
  007's placement is a tested, heavily documented contract with the 40-unit half baked in
  (`ShipSpritePlacement.swift:65`); parameterizing it would touch 007's tests and doc-comment
  guarantees for a feature that needs neither. ~40 mirrored lines are cheaper than churn on a proven
  contract (recorded in the plan's Complexity Tracking).
- **Alternatives considered**: generalizing `ShipSpritePlacement.init` with a `size:` parameter and
  keeping the ship's call at 40 (rejected: changes a shipped, tested signature for no ship-side
  gain); reusing the ship's struct at heading π/2 (rejected: the pinned 40-unit half makes it
  unusable, and a fake heading to mean "no rotation" is a trap); rotation via a degenerate heading
  (same objection).

## R8 — No new shader, no new pipeline: the ship's sprite path, three textures

- **Decision**: bodies draw through the ship's exact pipeline — `swiftsky_sprite_vertex` /
  `swiftsky_sprite_fragment` — reusing `ShipSprite`'s `pipelineState` object (`ShipSprite.swift`,
  built in `Renderer.init`). A new `BodySprites` value in the rendering layer holds three
  `rgba8Unorm_srgb` textures with full mip chains (star, planet, station; 1,024 × 1,024 each, the
  SKY-87 files), built once in `Renderer.init` through the same texture-creation steps as the
  ship's — extracted into one internal helper beside the sprite pipeline and used four times
  (once by the ship, three by the bodies) instead of being copied. The fragment function's
  `constexpr sampler trilinear` (`Shaders.metal:160`) is FR-011's smooth sampling, for free.
  `ShipImageBitmap` gains `init(contentsOf:expectedSize:)`; the existing `init(contentsOf:)`
  delegates with 80, so 007's call site and tests are untouched — the CPU decode (premultiplied
  sRGB, `ShipImageBitmap.swift:50-60`) is reused, not duplicated. A missing, undecodable or
  wrong-sized image fails renderer initialisation with `RendererError.bodyImageUnavailable(reason:)`
  — stable code `body_image_unavailable` (the `shipImageUnavailable` precedent, one case and one
  diagnostic code per failure family, `RendererError.swift:29-30, 41`).
- **Rationale**: the sprite pipeline is generic already — clip corners in, texture out; bodies at
  zero rotation are the same draw. Reusing the pipeline state means the whole rendering surface of
  the feature is three textures, one placement type and one encode loop (~15 lines per body:
  placement → `setVertexBytes` of the 32-byte corners → `setFragmentTexture` → `drawPrimitives`,
  the `encodeShip` shape, `Renderer.swift:258-283`). Nothing is added to `Shaders.metal`, so no
  metallib question exists at all.
- **Alternatives considered**: one new pipeline per body kind (rejected: three identical
  pipelines for one binding difference); a texture atlas (rejected: speculative machinery for three
  1,024² images — binding three textures per frame is free); a parallel `BodyImageBitmap`
  (rejected: duplicates the decode and error mapping the parameterized init already has); loading
  textures lazily on first draw (rejected: FR-011 says loaded once at setup, and lazy loading would
  put allocation inside the counted stretch).

## R9 — Shipping the art: byte-identical copies, checked by `verify.sh`

- **Decision**: `cp design/sprites/star.png planet.png station.png` into
  `Sources/SwiftSkyRendering/Resources/`, each declared `.copy` in `Package.swift` beside
  `ship.png` (`Package.swift:82` — `.copy`, never `.process`, which could re-encode the PNG and
  break identity). `Scripts/verify.sh` gains three byte-identity stages beside the ship's
  (`verify.sh:114-124`): `cmp -s design/sprites/<kind>.png Sources/SwiftSkyRendering/Resources/<kind>.png`,
  each its own `run_stage` so a failure names the file.
- **Rationale**: the ship image's exact regime (`Package.swift:78-83`, `verify.sh:114-124`): the
  design file is the source of truth, the shipped bytes are a copy, and the check is what keeps them
  equal. SKY-87's sprites exist under `design/sprites/` (1024 × 1024 each, confirmed by reading
  them); the rendering-layer copies do not exist on this branch yet, so this feature adds them and
  the checks.
- **Alternatives considered**: referencing `design/` directly from the target (rejected: the
  design tree is not app content and the precedent ships copies); `.process` (rejected above);
  checking identity in tests (rejected: `verify.sh` is the single checked-in gate and already does
  this for the ship).

## R10 — `--no-bodies`: parsed where the other arguments are, absent from Release

- **Decision**: `DebugBodiesOption` in `GameSurfaceView.swift`, inside the same
  `#if SWIFTSKY_INSTRUMENTATION` block as `DebugShipOptions`, `DebugCargoOption` and
  `DebugWorldGridOption` (`GameSurfaceView.swift:287-355`): `static let argument = "--no-bodies"`,
  `var hidesBodies` via `arguments.contains`, parsed in `buildSetup()` beside the others
  (`GameSurfaceView.swift:186-188`), setting `renderer.drawsBodies = !option.hidesBodies`. Bodies
  are on by default (like the ship); only the argument hides them.
- **Rationale**: FR-016 says follow `--no-ship`'s rules exactly (007 FR-014, FR-015), and the
  option types are the established shape — one small struct, one `contains`, testable because
  `swift test` builds Debug, which defines `SWIFTSKY_INSTRUMENTATION` (`Package.swift:47`).
  The switch is what keeps 001's and 002's visible-output checks alive: with bodies drawn in every
  build unconditionally, `--no-ship --no-debug-overlay --no-bodies` is the new uniformly-black
  combination, and the existing Release-instrumentation strings check in `verify.sh` covers the
  argument's absence from plain Release with no new work.
- **Alternatives considered**: `--no-star-system` (rejected: the spec names `--no-bodies`);
  an environment variable or `UserDefaults` (rejected: every debug switch is a double-dash launch
  argument — `DebugWorldGridOption`'s research R9 reasoning carries over); hiding bodies by
  shipping an empty data file (rejected: a debug switch must not mutate content).

## R11 — Tests: extend the suites where the contracts live, three new files

- **Decision**:
  - `Tests/SwiftSkySimulationTests/StarSystemTests.swift` (new): the bundled file decodes (four
    bodies, the star fixed at (0, 0), the station fixed at (400, 0), kinds, sizes); every
    `StarSystemListError` case is produced by crafted input (missing file via `load(from:)`,
    malformed JSON, empty list, 9 systems, 17 bodies, duplicate and empty ids, empty names, star
    counts 0 and 2, non-positive size/radius/period, phase ≥ 2π, a `1e999` number);
    `position(atTick:)` — fixed bit-identical at ticks 0, 1, 10⁹; orbit within 1e-9 of the real
    closed form at t = 0, 1, T/4, T and at coordinates near 10⁶; bit-identical to
    `position(atTick: t mod T)` at t = 10⁹ (R3's exact test); ten identical runs byte-identical
    (`StateBits.swift`'s comparison); `drawnBodies(atTick:)` in data order, count, and the
    reduction identity holding through it.
  - `Tests/SwiftSkyRenderingTests/BodySpritePlacementTests.swift` (new): the quad is a square of
    the body's size in world units at 1× (005 FR-001), centred on the camera's view position for
    the body's position, snapped to a whole pixel, axis-aligned at any position; `nil` camera →
    `nil`; sizes 60, 150, 200, 600 at backing scales 1, 2, 3 — the `ShipSpritePlacementTests`
    pattern.
  - `Tests/SwiftSkyPlatformTests/DebugBodiesOptionTests.swift` (new): `hidesBodies` true only with
    `--no-bodies`, independent of the other arguments, the exact argument string.
  - `./Scripts/verify.sh` runs all of these unchanged except R9's three identity stages.
- **Rationale**: the new logic is exactly where the existing suites live (023 research R10's
  reasoning): the model and its validation in the logic-layer suite (headless, GPU-free — the
  tests never create a Metal device, which `verify.sh` enforces), the pure placement in the
  rendering suite, the option in the platform suite. The bodies' *drawing* is GPU-side and exempt
  (Principle II), validated by the quickstart's manual checks instead; the byte-identity of the
  art is `verify.sh`'s, structural.
- **Alternatives considered**: a `StarSystemListTests` file too (rejected: one feature, one
  suite — `CommodityTests`-scale splitting scatters the contract); testing positions through
  `DrawnBodies` only (rejected: `position(atTick:)` is the primitive 026 will call; test it
  directly).

## R12 — Performance evidence: structural case plus the before/after the constitution requires

- **Decision**: the structural case — the model is structs of `Double`s and small enums;
  `drawnBodies(atTick:)` is three orbits' worth of `cos`/`sin` (six calls) into an `InlineArray`;
  `DrawnBodies` is ~600 bytes of stack; `encodeBodies` is at most 16 × (one 32-byte
  `setVertexBytes`, one texture bind, one 4-vertex draw), the `encodeShip` shape (`Renderer.swift:258-283`);
  textures, pipeline and placement are built once at setup. Nothing allocates per frame by
  construction. The measurement: 011's check 25 by "the method" (`specs/011-draw-allocation-counter/quickstart.md`),
  60-second runs with orders, `main` before and this branch after, bodies on and `--no-bodies`,
  on macOS and the iOS simulator, with the instrumented build (`Scripts/build-instrumented.sh`),
  recording `allocs=` and frame times alongside the conditions and any uncertainty
  (constitution III v1.2.0's comparability clause).
- **Rationale**: this feature touches the hottest path there is — every frame, in every build,
  builds and draws the bodies — so FR-017 and SC-004 demand numbers, not the argument; 023's
  quickstart check 14 is the exact template for the procedure and the evidence table.
- **Alternatives considered**: structural evidence alone (rejected: 005 could stop at structure
  because it touched no hot path; this one cannot).
