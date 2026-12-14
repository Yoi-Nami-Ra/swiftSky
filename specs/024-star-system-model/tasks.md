# Tasks: A Star System with Planets and Stations

**Input**: Design documents from `/specs/024-star-system-model/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/star-system.md,
contracts/body-drawing.md, quickstart.md

**Tests**: Required. SC-002/SC-003 and Principle II ask for headless tests of the model's decode,
every validation rule, the orbit positions (with their numeric boundaries: ticks 0, 1, T/4, T and
10⁹, the `t ≡ t mod T` identity, period 1, coordinates near 10⁶, a JSON `1e999`), the placement
maths and the `--no-bodies` parsing (research R11). The bodies' *drawing* is GPU-side and purely
visual — exempt, validated by the quickstart's instrumented-build and plain-Release checks
(12–16) with the observed outcomes recorded.

**Organization**: tasks are grouped by user story, so that each story can be implemented and
validated on its own.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: which user story the task belongs to (US1–US4)
- Paths are relative to the repository root. `R<n>` refers to research.md, `C<n>` to
  contracts/star-system.md (C1–C16) or contracts/body-drawing.md (C17–C33), `check <n>` to
  quickstart.md.

## Path Conventions

- The model lives in `Sources/SwiftSkySimulation/StarSystem.swift` (new) and the loader in
  `Sources/SwiftSkySimulation/StarSystemList.swift` (new), with the data at
  `Sources/SwiftSkySimulation/Resources/star-systems.json` (new); the hand-off value
  `DrawnBodies` is in `StarSystem.swift`.
- The rendering side: `Sources/SwiftSkyRendering/BodySpritePlacement.swift` (new),
  `Sources/SwiftSkyRendering/BodySprites.swift` (new), and changed
  `ShipImageBitmap.swift`, `ShipSprite.swift`, `RendererError.swift`, `Renderer.swift`;
  the art copies land in `Sources/SwiftSkyRendering/Resources/{star,planet,station}.png`.
- The platform side: `Sources/SwiftSkyPlatform/FrameLoop.swift` (Setup, step 4d, the render
  call) and `Sources/SwiftSkyPlatform/GameSurfaceView.swift` (the load and `DebugBodiesOption`).
- Tests live where the suites they extend already live:
  `Tests/SwiftSkySimulationTests/StarSystemTests.swift` (new),
  `Tests/SwiftSkyRenderingTests/BodySpritePlacementTests.swift` (new),
  `Tests/SwiftSkyPlatformTests/DebugBodiesOptionTests.swift` (new).
- `Scripts/verify.sh` gains three art-identity stages; `Package.swift` gains the resource
  declarations; `Scripts/build-instrumented.sh` does NOT change (plan, Scale/Scope). `swift test`
  builds Debug, which carries `SWIFTSKY_INSTRUMENTATION`, so the option tests run headless (R10).

**Bundle sequencing**: SKY-49 lands **first** in its bundle (then SKY-92/025, SKY-50/026,
SKY-51/027, SKY-53/028), so every task below is executable against today's repo — no task depends
on sibling code. The boundaries the siblings own are reserved, not built: 026's `dockingRadius`
rule joins `StarSystemList`'s validator later (do not add it here), 027 reads the bodies' `name`,
028 keys market prices by the station's `id`, and 025's snapshot is untouched because the system
is not simulation state (plan, Project Structure).

---

## Phase 1: Setup

- [x] T001 Run `./Scripts/verify.sh` on the branch before any change and note the baseline: the full
  suite passes, no `warning:` lines, the Release-instrumentation check passes — the before-figure
  for quickstart check 1 (SC-002)

**Checkpoint**: the branch is green before the first change; the baseline is recorded.

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: the logic layer's whole model — the types, the position law, the hand-off value, the
bundled data and the validated loader — in one stroke, so every story's tests name these shapes
(FR-001–FR-009, R1–R5).

**⚠️ CRITICAL**: no user story work can begin until this phase is complete.

- [x] T002 Create `Sources/SwiftSkySimulation/StarSystem.swift` (R1, R3, R5, C1–C10): `BodyKind`
  (star, planet, station), `Orbit` (a fixed `centre: Vector2`, a positive `radius: Double`, a
  `phase: Double` in [0, 2π), a positive `period: UInt64`), `BodyPlacement` (`.fixed(Vector2)` /
  `.orbit(Orbit)`), `StarSystemBody` (a non-empty `id` and `name`, a `kind`, a positive finite
  `size`, a `placement`, and `position(atTick t: UInt64) -> Vector2` — fixed: the stored position
  bit-identically at every tick (FR-004, C1); orbit: `let steps = t % period` — exact — then
  `centre + radius * Vector2(x: cos(angle), y: sin(angle))` with
  `angle = phase + 2π · Double(steps) / Double(period)`, `cos`/`sin` from `Darwin`, so
  `position(atTick: t)` is bit-identical to `position(atTick: t % period)` (FR-003, C2–C7)),
  `StarSystem` (an `id`, a `name`, `bodies: [StarSystemBody]` in data order, and
  `drawnBodies(atTick:) -> DrawnBodies` — one `DrawnBody` per body, kind, size and position at the
  tick, data order, C9–C10), `DrawnBody` (`kind`, `size`, `position`) and `DrawnBodies` (`count`
  plus `InlineArray<16, DrawnBody>` storage, an `empty` value, and a hand-written slot-by-slot
  `Equatable` because `InlineArray` is not `Equatable` — `CargoHold.swift:84`'s precedent; ~600
  bytes of stack, never allocating — C16). The file imports `Darwin` only, no `Foundation` (R1)
- [x] T003 [P] Create `Sources/SwiftSkySimulation/Resources/star-systems.json` (R2, FR-006, the
  spec's Assumptions): one system `haven` / `Haven` with four bodies, in this data order —
  `star` / `Ember`, kind `star`, size 600, `fixed` at (0, 0) (the superseded SKY-40 landmark);
  `planet-a` / `Thistle`, kind `planet`, size 200, `orbit` centre (0, 0), radius 1,800, phase
  3π/2, period 21,600 ticks (six minutes a revolution at 60 Hz); `planet-b` / `Marrow`, kind
  `planet`, size 150, `orbit` centre (0, 0), radius 4,800, phase π/2, period 216,000 ticks (one
  hour); `station` / `Cradle`, kind `station`, size 60, `fixed` at (400, 0) — the user-decided
  fixed dockable body, 70 units clear of the star's drawn edge. Shape per data-model.md:
  `{ "systems": [ { "id", "name", "bodies": [ { "id", "name", "kind", "size", "fixed": {"position": [x, y]} | "orbit": {"centre", "radius", "phase", "period"} } ] } ] }`
  — exactly one of `fixed` / `orbit` per body. Can run alongside T002 (different files)
- [x] T004 Create `Sources/SwiftSkySimulation/StarSystemList.swift` (R1, R2, C11–C15, FR-006,
  FR-007, FR-008): `StarSystemListError` with the fourteen cases
  (`fileMissing`, `malformed(reason:)`, `empty`, `tooManySystems(max:)`, `tooManyBodies(id:max:)`,
  `duplicateID(String)`, `emptyID`, `emptyName(id:)`, `wrongStarCount(id:count:)`,
  `nonPositiveSize(id:)`, `nonPositiveRadius(id:)`, `nonPositivePeriod(id:)`,
  `phaseOutsideOneTurn(id:)`, `nonFiniteNumber(id:)`) mirroring `CommodityListError`
  (`Commodity.swift:18-28`); `StarSystemList` with `init(decoding:) throws(StarSystemListError)`
  — decode, then validate whole, **never returning a partial list**: 1…8 systems, each with
  1…16 bodies and exactly one star, ids unique and non-empty across the file, names non-empty,
  sizes/radii/periods positive, phases in [0, 2π), centres finite, every number re-checked finite
  after decode (a JSON `1e999` decodes to `Double.infinity`), both-or-neither placement keys →
  `malformed`; and `load()` / `load(from:)` exactly in `CommodityList`'s shape
  (`Commodity.swift:92-97`), reading `star-systems.json` through `Bundle.module`. The layer's
  second `Foundation` file, launch-time only (R1). Depends on T002 (the types) and T003 (the shape)
- [x] T005 Update `Package.swift`: add `.copy("Resources/star-systems.json")` to the
  `SwiftSkySimulation` target's resources beside `commodities.json` (`Package.swift:70`), and
  update the target's header comment — `Foundation` now lives in `Commodity.swift` and
  `StarSystemList.swift` (R1). Depends on T003, T004

**Checkpoint**: `swift build --build-system swiftbuild` succeeds; the logic layer carries the
model, the data and the loader; `swift test` still passes (nothing consumed the new types yet).

---

## Phase 3: User Story 1 — The player flies over a living star system (Priority: P1) 🎯 MVP

**Goal**: the bodies are drawn — SKY-87 sprites through the ship's own pipeline, the frame
hand-off, the load-once wiring and the `--no-bodies` switch (R4, R6–R10, C17–C33 minus the test
rows).

**Independent Test**: `swift test --build-system swiftbuild` for the placement and option suites
(checks 9, 10); on device, quickstart checks 12, 13, 15, 16 — the star at the origin, the station
fixed at (400, 0), the two planets, above the background and below the ship and the overlay, taps
landing as before, `--no-bodies` hiding them, plain Release unaffected.

### Implementation for User Story 1

- [x] T006 [P] [US1] In `Sources/SwiftSkyRendering/ShipImageBitmap.swift`: add
  `init(contentsOf url: URL, expectedSize: Int) throws(ShipImageError)` — the existing decode and
  error mapping with the expected square size as a parameter — and make the existing
  `init(contentsOf:)` delegate with 80, so 007's call site and tests are untouched (R8)
- [x] T007 [P] [US1] In `Sources/SwiftSkyRendering/ShipSprite.swift`: extract the texture-creation
  steps (the `rgba8Unorm_srgb` descriptor, the bytes replace, the GPU mip generation) into one
  internal helper, used by the ship exactly as before — behaviour identical, no contract change;
  the bodies' builder calls the same helper (R8)
- [x] T008 [P] [US1] In `Sources/SwiftSkyRendering/RendererError.swift`: add
  `case bodyImageUnavailable(reason: String)` with the stable code `body_image_unavailable`, in
  `shipImageUnavailable`'s documented shape — one case and one diagnostic code for the family,
  `reason` says which image and which step (`RendererError.swift:29-30, 41`) (FR-012, C28)
- [x] T009 [P] [US1] Ship the art and its checks: `cp design/sprites/star.png planet.png station.png
  Sources/SwiftSkyRendering/Resources/`, and in `Scripts/verify.sh` add three byte-identity stages
  beside the ship's (`verify.sh:114-124`): `cmp -s design/sprites/<kind>.png
  Sources/SwiftSkyRendering/Resources/<kind>.png`, each its own `run_stage` naming the file
  (FR-011, R9, check 11c)
- [x] T010 [P] [US1] Create `Sources/SwiftSkyRendering/BodySpritePlacement.swift` (R7, C22–C24):
  `init?(position: Vector2, size: Double, camera: Camera?, surface: RenderSurface)` — the camera
  maps the world position to view points (`camera.view(fromWorld:)`), the centre snaps to a whole
  surface pixel (007 FR-006a's precedent), the corners are centre ± half `size` on both axes
  (axis-aligned always — no rotation, the sprite's up is screen up), the same clip conversion and
  `clipCorners` shape as `ShipSpritePlacement` (`ShipSpritePlacement.swift:56-80`); `nil` camera →
  `nil` placement (C23); a plain value of doubles, allocating nothing (C24, FR-017)
- [x] T011 [US1] Create `Sources/SwiftSkyRendering/BodySprites.swift` (R8, C25, C27): hold the
  three textures — star, planet, station, decoded once through
  `ShipImageBitmap(contentsOf: url, expectedSize: 1024)` and built once through the shared helper
  from T007 (full mip chains, `rgba8Unorm_srgb`) — and the encode:
  `encode(bodies: DrawnBodies, camera: Camera?, surface: RenderSurface, encoder:)`, which per body
  builds the `BodySpritePlacement`, writes the 32-byte clip corners with `setVertexBytes`, binds
  the kind's texture with `setFragmentTexture`, and draws one 4-vertex triangle strip through
  **the ship's** `pipelineState` — the `encodeShip` shape (`Renderer.swift:258-283`) — in data
  order, a later body over an earlier one (C22). No pipeline state, shader function or sampler of
  its own exists (C27, R8). Depends on T006, T007, T009, T010
- [x] T012 [US1] In `Sources/SwiftSkyRendering/Renderer.swift` (R6, C21, C25–C27): add
  `bodies: DrawnBodies` to `render` after `camera`; load the three body images in
  initialisation and build the textures once (a load or creation failure →
  `RendererError.bodyImageUnavailable(reason:)` — the 001 FR-024 failure notice names the image,
  the 001 FR-026 diagnostic carries `body_image_unavailable`, FR-012, C28); add
  `public var drawsBodies = true` inside the `#if SWIFTSKY_INSTRUMENTATION` block beside
  `drawsShip` and `drawsWorldGrid` (`Renderer.swift:77-86`) — plain Release always draws bodies
  (C32); call `bodySprites.encode` between the debug grid (`Renderer.swift:225`) and the order
  overlay, guarded by `drawsBodies` under the conditional — the frame's order is background →
  grid → **bodies** → order overlay → ship → text (FR-010, C26); a `nil` camera draws no bodies,
  the frame still presents (C21). Depends on T008, T011
- [x] T013 [US1] In `Sources/SwiftSkyPlatform/FrameLoop.swift` (R4, R6, C17–C21): add
  `var launchSystem: StarSystem?` to `Setup`, store it once on the loop as an immutable value;
  add step 4d after 4c (the camera) and before the draw —
  `let bodies = launchSystem?.drawnBodies(atTick: state.tickCount) ?? .empty`, the frame's last
  completed tick (FR-009, C17), never interpolated (C18); pass it to
  `renderer.render(…, bodies: bodies, …)`. Nothing reloads, mutates or locks (C20). Depends on
  T002, T012
- [x] T014 [US1] In `Sources/SwiftSkyPlatform/GameSurfaceView.swift` (R4, R10, C16, C30–C32): in
  `buildSetup()`, load the system **outside** the `SWIFTSKY_INSTRUMENTATION` conditional so every
  build draws bodies — `StarSystemList.load()`, on failure log one line
  `star system unavailable: <error>` (subsystem `com.swiftsky.app`, category `frame`, the
  commodity precedent's shape, `GameSurfaceView.swift:179-181`) and continue with none; pass
  `list?.systems.first` into `Setup.launchSystem` in both branches (FR-008, C16). Under the
  conditional, add `DebugBodiesOption` — `static let argument = "--no-bodies"`,
  `var hidesBodies` via `arguments.contains`, the `DebugCargoOption` shape
  (`GameSurfaceView.swift:314-320`) — parsed beside the other debug arguments
  (`GameSurfaceView.swift:186-188`) with `renderer.drawsBodies = !option.hidesBodies`; nothing
  exists outside the conditional, so plain Release has neither the string nor the parsing
  (FR-016, C31, C32). Depends on T004, T005, T013
- [x] T015 [P] [US1] Create `Tests/SwiftSkyRenderingTests/BodySpritePlacementTests.swift` (R11,
  check 9, C22–C24): a square of exactly the body's size in points at 1× for sizes 60, 150, 200
  and 600, at backing scales 1, 2 and 3, positions across and beyond any screen and odd surface
  sizes (005 FR-001, FR-010); the centre on the camera's view position for the body's world
  position, snapped to a whole pixel, axis-aligned at any position; `nil` camera → `nil`
  placement (C23) — the `ShipSpritePlacementTests` pattern
- [x] T016 [P] [US1] Create `Tests/SwiftSkyPlatformTests/DebugBodiesOptionTests.swift` (R10,
  check 10, C30–C32): `hidesBodies` true only with `--no-bodies`; independent of the other debug
  arguments when mixed with them; the argument string is exactly `"--no-bodies"`. Depends on T014
  (the type exists)
- [x] T017 [US1] Verify the system on device and structurally, recording the evidence in
  `specs/024-star-system-model/quickstart.md`: run structural check 11b
  (`grep -n "no-bodies\|DebugBodiesOption\|drawsBodies\|bodySprites" Sources/`) — every hit inside
  `#if SWIFTSKY_INSTRUMENTATION` (FR-016); instrumented build on macOS and the iOS simulator
  (checks 12, 13): launch — the star fills the view at the world origin where the ship spawns,
  order the ship right ~500 units — the station (60 units) comes into view fixed at (400, 0), the
  two planets above the background and below the ship and the order overlay, sizes constant
  across a window resize, taps and clicks land on world points exactly as before over any body
  (FR-014, SC-001); relaunch with `--no-bodies` (check 15) — no bodies, the surface otherwise
  unchanged, and with `--no-ship --no-debug-overlay --no-bodies` — the uniformly black surface
  001/002 expect; plain Release with the argument (check 16) — no effect, bodies drawn. Depends
  on T014, T015, T016

**Checkpoint**: the world is drawn on both platforms — a star, two planets and a station, above
the background and below the ship — and every earlier visible-output check still runs against the
black surface it expects.

---

## Phase 4: User Story 2 — A star system is data, not code (Priority: P2)

**Goal**: the loader's guarantees pinned headlessly — the bundled file decodes, every broken rule
is rejected whole with its own error, and no partial list ever escapes (FR-005–FR-008, C11–C16).

**Independent Test**: `swift test --build-system swiftbuild` — the decode and validation suites
(quickstart checks 3, 4).

### Tests for User Story 2

- [x] T018 [US2] Create `Tests/SwiftSkySimulationTests/StarSystemTests.swift`, part one — the
  bundled data (R11, check 3, FR-006): `StarSystemList.load()` decodes the shipped file — one
  system `haven`, four bodies in data order, `Ember` the star (600) fixed at (0, 0), `Thistle`
  (200) and `Marrow` (150) orbiting, `Cradle` the station (60) fixed at (400, 0), kinds, sizes and
  orbits exactly as shipped (data-model.md's table); ten identical loads compare equal (US2's
  determinism bullet — a pure decode, byte-identical every time); `DrawnBodies.empty` has count 0
  and equals another empty (the value a failed launch hands the renderer, FR-008's no-bodies
  path); `load(from:)` throws `fileMissing` for a bundle without the file (the
  `CommodityList.load(from:)` test path, `Commodity.swift:92-97`); the list is immutable after load
  (a `let`, no mutating member exists — structural)
- [x] T019 [US2] Extend `Tests/SwiftSkySimulationTests/StarSystemTests.swift`, part two — every
  validation rule (R11, check 4, FR-007, C11–C15): for each `StarSystemListError` case, craft the
  input that must produce it — malformed JSON; a body with both or neither of `fixed` / `orbit`;
  an empty `systems` list; 9 systems; a system with 17 bodies; a duplicate id across the file; an
  empty id; an empty name; star counts 0 and 2; a non-positive size, radius or period; a phase at
  2π and a negative phase; a JSON `1e999` — which this platform's parser rejects at parse, so the
  exact error is `.malformed`, the whole file rejected (amended 2026-12-14, user decision: the
  original wording assumed `1e999` decodes to `Double.infinity` and expected
  `.nonFiniteNumber(id:)`; the validator's finite re-checks stay as defense in depth, unreachable
  from JSON input — contract C14's amendment) — and assert the exact error and that no partial
  system is returned (the throwing call yields, it never hands back a value).
  Depends on T018 (same file)

**Checkpoint**: systems are provably content — a bad file is named and rejected whole, a good
one loads, and the game's launch behaviour (FR-008) is the contract C16 records.

---

## Phase 5: User Story 3 — Bodies move with the simulation tick (Priority: P3)

**Goal**: the position law pinned headlessly — the closed form, the exact reduction, the
determinism — and the motion seen on device (FR-003, FR-004, C1–C10).

**Independent Test**: `swift test --build-system swiftbuild` — the position suite (quickstart
checks 5–8); on device, check 14: the planets move, the star and the station stay put.

### Tests for User Story 3

- [x] T020 [US3] Extend `Tests/SwiftSkySimulationTests/StarSystemTests.swift`, part three —
  positions (R3, R11, checks 5–8, C1–C10): a fixed body returns its position bit-identically at
  ticks 0, 1 and 10⁹ (FR-004, C1); an orbiting body is within 1e-9 world units of the exact
  real-number closed form at t = 0, 1, T/4 and T — back at the phase position at T — and at
  positions near 10⁶ units from the origin (FR-003, C5);
  `position(atTick: 10⁹)` is bit-identical to `position(atTick: 10⁹ % T)` for several periods
  including 1 (C4, C7 — the reduction's exact test, the amendment's anchor); the same system and
  tick across ten runs is byte-identical (`StateBits.swift` comparison, C3, SC-003);
  `drawnBodies(atTick:)` returns data order, the right count, kind/size/position per slot, and
  carries `position(atTick:)`'s values unchanged (C9, C10). Depends on T019 (same file)
- [x] T021 [US3] On device, on both platforms, run quickstart check 14 and record the evidence in
  `specs/024-star-system-model/quickstart.md`: with the debug overlay on, idle long enough (a
  minute suffices at six minutes per revolution for `Thistle`) — the orbiting planets are seen to
  move on their circles while the star and the fixed station stay put (SC-001, FR-003). Depends
  on T017 (the drawing landed)

**Checkpoint**: where a body is at tick t is settled by arithmetic — provably, headlessly — and
the world is seen to turn on both platforms.

---

## Phase 6: User Story 4 — The hot path does not pay for the bodies (Priority: P4)

**Goal**: zero app allocations per frame with the bodies drawn, frame times within budget,
measured before and after under the same conditions (Principle III, FR-017, SC-004, R12).

**Independent Test**: quickstart checks 11a and 17 — the structural read and 011's check-25
measurement on both platforms, on `main` and on this branch.

- [x] T022 [P] [US4] Structural evidence (quickstart check 11a, R12), recorded in
  `specs/024-star-system-model/quickstart.md`: read `Sources/SwiftSkySimulation/StarSystem.swift`,
  `StarSystemList.swift`, `Sources/SwiftSkyPlatform/FrameLoop.swift` and
  `Sources/SwiftSkyRendering/Renderer.swift` — the model is structs of `Double`s and small enums;
  `DrawnBodies` is `InlineArray<16, _>` with the hand-written `Equatable`; the loop stores
  `launchSystem` once and builds `DrawnBodies` in step 4d inside the counted stretch, and a
  `nil` launch system (the load-failed launch, FR-008) yields the empty value that encodes
  nothing; the body images load once at setup and a load or creation failure maps to
  `RendererError.bodyImageUnavailable` (FR-012, C28 — read, not run: a missing bundled image is a
  packaging bug); the bodies' textures, pipeline and placement are created at setup and the
  per-frame cost is placement arithmetic and encoder calls — no new pipeline state or shader
  function exists anywhere (FR-017, C29). Can run after T013
- [x] T023 [US4] Run 011's check 25 by "the method" in
  `specs/011-draw-allocation-counter/quickstart.md` (quickstart check 17, R12): 60-second runs with
  orders, bodies on and `--no-bodies`, on macOS and in the iOS simulator, on a `main` checkout for
  the before-figure and on this branch after — the same platform, build, workload and method
  (constitution III's comparability clause); record every summary's `allocs=`, the frame times
  and any uncertainty in `specs/024-star-system-model/quickstart.md` — `allocs=0 allocframes=0`
  in every steady summary with the bodies drawn, frame times within budget and not worse than
  `main` (SC-004, FR-017). Depends on T017, T022

**Checkpoint**: the feature's cost is measured and proven zero-allocation on both platforms, with
comparable before/after evidence.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [ ] T024 [P] Update `specs/001-metal-app-shell/contracts/frame-loop.md` (plan, Project
  Structure): add step 4d — the loop builds the frame's `DrawnBodies` from the launch system at
  the frame's last completed tick and hands it to `render` — to the normative sequence, 023's
  precedent for its step 4c, so 001's contract stays accurate. No other spec's contracts change
- [ ] T025 [P] Update `CLAUDE.md`: add spec 024 to the "Built so far" paragraph (the logic layer
  gains a star system loaded from a bundled data file — a star, two planets, a station, fixed or
  on tick-driven circular orbits — drawn through the ship's sprite pipeline above the background
  and below the ship; `--no-bodies` in instrumented builds) and add `StarSystem.swift`,
  `StarSystemList.swift`, `star-systems.json`, `BodySpritePlacement.swift` / `BodySprites.swift`
  and the argument to Key locations
- [ ] T026 Run `./Scripts/verify.sh`, then `swift test --build-system swiftbuild` 10 times in a
  row (quickstart checks 1, 2): all existing and new tests pass, 10 identical passes, no
  `warning:` lines, the three art-identity stages and the Release-instrumentation check pass.
  Then the final audit (constitution, Development Workflow): compare the diff against the spec's
  acceptance criteria and FRs one by one — FR-015 included (no standalone landmark-planet code
  exists; the only world bodies drawn are the bundled system's) — complete the Evidence table in
  `specs/024-star-system-model/quickstart.md` recording only observed results, and name any
  check not run as unverified. Depends on T017–T023
- [ ] T027 Mark `.tickets/49.yaml` `status: done`. Depends on T026

---

## Dependencies & Execution Order

### Phase dependencies
- **Setup (T001)** → **Foundational (T002–T005)** → stories.
- The logic layer lands first and whole (T002 → T004; T003 alongside T002; T005 after both), so
  every story's tests name real shapes from the start.
- **US1 (T006–T017)**: T006–T010 are independent of each other; T011 needs T006, T007, T009 and
  T010; T012 needs T008 and T011; T013 needs T002 and T012; T014 needs T004, T005 and T013;
  T015 and T016 are test files that can be written once T010 and T014 exist; T017 validates.
- **US2 (T018–T019)** needs the foundation only; T018 and T019 are sequential (one file).
- **US3 (T020–T021)**: T020 extends the same test file (after T019); T021 needs the drawing
  (T017).
- **US4 (T022–T023)**: T022 can run any time after T013; T023 needs T017 and T022.
- **Polish (T024–T027)** last; T024 and T025 are independent of everything else and may run at
  any point; T026 needs every story; T027 needs T026.

### Within each story
- Tests are written against the contracts and pass once the implementation lands (Principle II
  recommends test-first, does not mandate; 005's and 013's precedent). If a test fails, fix the
  implementation, not the test.
- Within US1: the rendering pieces (T006–T010) before the encode (T011), the renderer (T012),
  the loop (T013) and the platform wiring (T014), then the tests and the device validation.

### Parallel opportunities
- T003, T006, T007, T008, T009 and T010 all alongside each other (different files, no shared
  dependency).
- T015 and T016 alongside each other and alongside US2's T018 (three different test files).
- T022 alongside Phase 4 and Phase 5 (a read, no file it shares).
- T024 and T025 alongside any phase.

## Parallel Example

```text
After T002:  T003 (star-systems.json) | T006 (ShipImageBitmap.swift) | T007 (ShipSprite.swift) |
             T008 (RendererError.swift) | T009 (art + verify.sh) | T010 (BodySpritePlacement.swift)
After T014:  T015 (BodySpritePlacementTests.swift) | T016 (DebugBodiesOptionTests.swift) |
             T018 (StarSystemTests.swift) | T022 (structural read)
After T019:  T020 (positions, same file — sequential)
Any time:    T024 (001 contract) | T025 (CLAUDE.md)
```

## Implementation Strategy

### MVP first (User Story 1)

1. T001 → T002–T005 (the model, the data, the loader) → T006–T017 (the rendering chain, the
   hand-off, the switch, the placement tests, the device pass).
2. **Stop and validate**: `swift test --build-system swiftbuild` passes with the placement and
   option suites; on both platforms the star, the two planets and the station are drawn and
   everything earlier still checks green. The system is visible — US2 and US3 then pin what it is
   made of and how it moves.

### Incremental delivery

1. + US2 (T018–T019): the data contract is proven — decode and every rejection (SC-002).
2. + US3 (T020–T021): the orbit law is proven — positions per tick, exact at 10⁹ (SC-003).
3. + US4 (T022–T023): the hot path is proven allocation-free with comparable evidence (SC-004).
4. + Polish (T024–T027): contracts, docs, the final audit and the ticket.

## Notes

- [P] tasks touch different files with no dependency on an incomplete task.
- The simulation state, the ship's motion, the autopilot, the input path and the camera are
  completely untouched — bodies are scenery the logic layer models and the renderer draws (FR-014,
  FR-015; 004/005/006/008/009/023 all hold unchanged).
- No new shader and no new pipeline state exist anywhere in the feature: bodies reuse the ship's
  sprite pipeline, vertex shader and trilinear sampler (R8), so `Shaders.metal` and the metallib
  question do not arise.
- SKY-49 lands first in its bundle: nothing here waits on a sibling, and the boundaries the
  siblings own are reserved — 026's `dockingRadius` validation joins `StarSystemList`'s validator
  in its own feature (do not add it here); 027 reads the bodies' `name` (validated non-empty,
  C13); 028 keys market prices by the station `id` (unique across the file, C13) **and adds a
  second station to the launch system as data** — a pure data edit FR-006's no-code rule already
  carries, with "exactly one" binding only the star (FR-002), so this feature's four-body demo
  data is this feature's content, not a permanent shape; 025's snapshot gains nothing because the
  system is not simulation state (plan, Project Structure). If a sibling's landed code ever
  disagrees with these contracts, reconcile against contracts/star-system.md and
  contracts/body-drawing.md — they are the settled boundary.
- Commit after each phase; stop at any checkpoint to validate a story independently.
