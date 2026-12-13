# Tasks: Camera Follows the Ship

**Input**: Design documents from `/specs/023-camera-follows-ship/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/camera.md, contracts/frame-camera.md, quickstart.md

**Tests**: Required. SC-004 and Principle II (a change to logic-bearing code MUST NOT merge
without accompanying or updated tests) ask for headless tests of the centre mappings, the (0, 0)
equivalence, the non-finite-centre rule, the tap conversion and the argument parsing (research R10).
The grid's *drawing* is shader code — purely visual, exempt, validated by the quickstart's
instrumented-build checks instead.

**Organization**: tasks are grouped by user story, so that each story can be implemented and
validated on its own.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: which user story the task belongs to (US1–US4)
- Paths are relative to the repository root. `R<n>` refers to research.md, `C<n>` to
  contracts/camera.md or contracts/frame-camera.md, `check <n>` to quickstart.md.

## Path Conventions

- The camera is `Sources/SwiftSkyRendering/Camera.swift`; the placements it is handed to are
  `Sources/SwiftSkyRendering/ShipSpritePlacement.swift` and `Sources/SwiftSkyRendering/OrderOverlay.swift`;
  the frame's camera lives in `Sources/SwiftSkyPlatform/FrameLoop.swift`; the input conversion in
  `Sources/SwiftSkyPlatform/MoveOrderRequest.swift`; the grid in
  `Sources/SwiftSkyRendering/Debug/DebugWorldGrid.swift` (new) and its fragment function in
  `Sources/SwiftSkyRendering/Shaders.metal`; the argument in
  `Sources/SwiftSkyPlatform/GameSurfaceView.swift`.
- Tests live where the suites they extend already live:
  `Tests/SwiftSkyRenderingTests/CameraTests.swift`, `ShipSpritePlacementTests.swift`,
  `OrderOverlayTests.swift`, and `Tests/SwiftSkyPlatformTests/MoveOrderRequestTests.swift`,
  `DebugWorldGridOptionTests.swift` (new).
- `Scripts/verify.sh`, `Scripts/build-instrumented.sh` and `Package.swift` do NOT change (plan,
  Scale/Scope). `swift test` builds Debug, which carries `SWIFTSKY_INSTRUMENTATION`, so the option
  tests run headless (R9).

---

## Phase 1: Setup

- [x] T001 Run `./Scripts/verify.sh` on the branch before any change and note the baseline: the full
  suite passes, no `warning:` lines, the Release-instrumentation check passes — the before-figure
  for quickstart check 1 (SC-004)

**Checkpoint**: the branch is green before the first change; the baseline is recorded.

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: the extended `Camera` and the whole hand-off chain, in one stroke — the old
initialiser is *replaced* (R1: removed, not kept alongside), so every caller is updated here and
the product compiles again with the ship already hard-locked to the camera centre (C1–C16, R1–R6).

**⚠️ CRITICAL**: no user story work can begin until this phase is complete — the story tests name
these new shapes.

- [x] T002 In `Sources/SwiftSkyRendering/Camera.swift`: add `public let centre: Vector2`; replace
  `public init?(surface: RenderSurface)` with `public init?(surface: RenderSurface, centre: Vector2)`
  — the only initialiser, the centre has no default (FR-001, R1) — returning `nil` for every 005
  reason (zero area, backing scale not finite and positive, a half-extent that is not a normal
  number) *plus* a centre that is NaN or ±∞ in either coordinate (FR-005, C1–C3); update the three
  mappings to subtract the centre (R2, C6–C12): `view(fromWorld:)` →
  `Vector2(x: halfWidth + world.x - centre.x, y: halfHeight - (world.y - centre.y))`,
  `world(fromView:)` → `Vector2(x: centre.x + view.x - halfWidth, y: centre.y + halfHeight - view.y)`,
  `clip(fromWorld:)` → `Vector2(x: (world.x - centre.x) / halfWidth, y: (world.y - centre.y) / halfHeight)`
  — subtract first, then divide. Update the type doc comment: the centre is the world point at the
  centre of the whole surface, `centre: .zero` is 005's camera bit for bit, the camera is a plain
  32-byte value rebuilt whenever the surface or the centre changes, never updated in place, never
  allocating (FR-010, C13)
- [x] T003 [P] In `Sources/SwiftSkyRendering/ShipSpritePlacement.swift`: change the initialiser to
  `init?(position: Vector2, heading: Double, camera: Camera?, surface: RenderSurface)` — the camera
  is handed in instead of built (R5); `nil` camera → `nil` placement (007 FR-012's precedent, C15);
  use `camera.view(fromWorld:)` for the centre and keep the `surface` parameter for the backing-scale
  rounding and pixel extents, exactly as before otherwise. Depends on T002
- [x] T004 [P] In `Sources/SwiftSkyRendering/OrderOverlay.swift`: change the initialiser to
  `init?(state: SimulationState, shipPose: ShipPose, poseTick: UInt64, camera: Camera?, surface: RenderSurface)`
  — the camera is handed in instead of built (R5); `nil` camera → `nil` overlay, alongside the
  guards it already has. Depends on T002
- [x] T005 In `Sources/SwiftSkyRendering/Renderer.swift`: change `render` to
  `render(state:shipPose:poseTick:camera:surface:drawable:timestamp:)` with `camera: Camera?` after
  `poseTick` (R5); hand the camera down to `encodeShip(at:camera:surface:encoder:)` and
  `encodeOrderOverlay(state:shipPose:poseTick:camera:surface:encoder:)` in place of building one;
  a `nil` camera draws no world content — the background quad and text still present, the frame
  still returns `true` (C15). Depends on T003, T004
- [x] T006 [P] In `Sources/SwiftSkyPlatform/MoveOrderRequest.swift`: change `apply(to:on:)` to
  `func apply(to state: inout SimulationState, camera: Camera?) -> MoveOrderOutcome` — the surface
  parameter is gone, the camera value *is* the drawn frame's surface and centre (R6, C17–C19):
  `nil` camera → `.noCamera`, state unchanged; otherwise
  `destination = camera.world(fromView: viewPoint)` and the outcome is unchanged
  (`.invalidDestination` for a world point that cannot be an order, 006). Update the doc comments:
  the request converts through the camera the last frame was **drawn** with, pure and
  allocation-free (C19). Update the existing call sites in
  `Tests/SwiftSkyPlatformTests/MoveOrderRequestTests.swift` to the new shape so the test target
  keeps compiling (its behavioural cases for US2 land in Phase 4, T011). Depends on T002
- [x] T007 In `Sources/SwiftSkyPlatform/FrameLoop.swift`: add step 4c after the blended pose (4b)
  and before the draw (5) — `let camera = Camera(surface: surface, centre: shipPose.position)`, the
  blended position only, never the heading (FR-006, R3, C14); pass it to `renderer.render` (C15);
  add `private var lastDrawnCamera: Camera?` and write it in step 5 when `render` returns `true` —
  a skipped frame does not update it (R4, C16); read it in step 1's `applyPendingEvents` as
  `request.apply(to: &state, camera: lastDrawnCamera)`. No lock, queue or atomic: both the write and
  the read are on the loop thread inside the frame boundary (FR-031 discipline, R4)

**Checkpoint**: `swift build --build-system swiftbuild` succeeds; both apps launch with the ship
centred. `MoveOrderRequestTests` keeps compiling from T006 on (its call sites are updated there);
the other three test files still name the old shapes and are updated in Phase 3 (T008–T010), so
`swift test` compiles again from T010 on.

---

## Phase 3: User Story 1 — The ship stays in the middle of the screen while it flies (Priority: P1) 🎯 MVP

**Goal**: pin every guarantee the centring rests on — the centre mappings, the (0, 0) equivalence
to 005, the non-finite rule and the placement — in the headless suite (the wiring itself landed in
Phase 2, R10).

**Independent Test**: `swift test --build-system swiftbuild` — the camera and placement suites
cover checks 3–7 (SC-004, FR-002–FR-005, FR-007). On device, flight is fully visible only once
US3's grid exists, so the centred-flight check runs in Phase 5 (check 11).

### Tests for User Story 1

> **NOTE**: written against contracts C1–C13; they pass once Phase 2 is complete — if one fails,
> fix `Camera.swift` / `ShipSpritePlacement.swift`, not the test (005's T010 precedent).

- [ ] T008 [P] [US1] Update `Tests/SwiftSkyRenderingTests/CameraTests.swift` (R10, C1–C12): every
  existing test gains an explicit centre — `.zero` keeps each 005 expectation as its own case, so
  FR-004's equivalence is tested, not assumed (check 5); add: the world point c maps to
  `(halfWidth, halfHeight)` and to clip `(0, 0)` (C6, check 3); c ± half-extents map to the view
  corners and to clip exactly `(±1, ±1)` per axis (C7, C8); a round-trip test over a fixed grid of
  positions within ±10⁶ points at non-zero centres, asserting within 1e-9 points per axis, at
  backing scales 1, 2 and 3, on 1,001 × 667 and portrait sizes (C9, FR-003, check 4); `nil` for a
  centre that is NaN or ±∞ in either coordinate, and for a finite centre with an unusable surface
  (C1, C2, FR-005, check 6); cameras differing only in `safeAreaInsets` are equal (C4)
- [ ] T009 [P] [US1] Update `Tests/SwiftSkyRenderingTests/ShipSpritePlacementTests.swift` (R10):
  with centre = ship position, the sprite's centre lands at the surface centre for ship positions
  across and beyond any screen and headings at many angles (FR-007, US1-4, US1-5, check 7);
  `nil` camera → `nil` placement (C15); centre `.zero` keeps the existing expectations
- [ ] T010 [P] [US1] Update `Tests/SwiftSkyRenderingTests/OrderOverlayTests.swift` (R10): the test
  helper builds a `Camera(surface:centre:)` and passes it in — the expectations are unchanged; with
  a centre that is not the ship's position the overlay's points move with it (C15)

**Checkpoint**: `swift test --build-system swiftbuild --filter Camera` and the placement and
overlay suites pass headlessly; the ship is provably centred for any position and heading.

---

## Phase 4: User Story 2 — An order lands on the point under the finger while the camera moves (Priority: P2)

**Goal**: the tap and click conversion is pinned to the drawn frame's camera — the world the
player saw, not the event queue's surface (R6, FR-008, SC-002).

**Independent Test**: `swift test --build-system swiftbuild` — `MoveOrderRequestTests` covers check 8;
on device, quickstart check 13 reads the logged `world=` under the finger.

### Tests for User Story 2

- [ ] T011 [P] [US2] Update `Tests/SwiftSkyPlatformTests/MoveOrderRequestTests.swift` (R10,
  C17–C19, check 8): the call shape landed in T006, so add the behavioural cases — with a camera of
  centre c drawn last frame, a tap at the surface centre
  orders c (US2-1); a tap at view offset d = (dx, dy) from the centre orders `c + (dx, −dy)` —
  x right, y flipped (US2-2); `nil` camera → `.noCamera` with the state unchanged (C19); a
  non-finite world point still → `.invalidDestination` as in 008; the request stays pure and the
  state byte-identical on every dropped outcome
- [ ] T012 [US2] On device, on both platforms, run quickstart check 13: tap/click while the camera
  is moving and read the order line with `/usr/bin/log show --last 1m --style compact --predicate 'subsystem == "com.swiftsky.app" AND category == "frame"'`;
  the logged `world=` is the point under the finger at the time of the frame the player saw — while
  the ship flies, the same view position logs different `world=` values (SC-002, US2-3); record the
  evidence in `specs/023-camera-follows-ship/quickstart.md`. Depends on T011 and the grid's
  visibility from T015

**Checkpoint**: the headless conversion tests pass; on device the order visibly lands where the
finger was, frame after frame.

---

## Phase 5: User Story 3 — The world is visible to scroll past the ship (Priority: P3)

**Goal**: the instrumented-only `--debug-world-grid` draws a faint world-fixed grid, built once,
no buffers, no per-frame CPU work (R7–R9, FR-009, C20–C23).

**Independent Test**: `swift test --build-system swiftbuild` for the option's parsing (check 9);
the check 10b `grep` proves every Swift grid hit is inside `#if SWIFTSKY_INSTRUMENTATION`, with the
fragment function the one hit outside it — dead code, unreachable without the pipeline (check 10b);
an instrumented build shows the grid scrolling and a plain Release build shows nothing (checks 11,
12, 15).

### Implementation for User Story 3

- [ ] T013 [P] [US3] Create `Sources/SwiftSkyRendering/Debug/DebugWorldGrid.swift`, entirely under
  `#if SWIFTSKY_INSTRUMENTATION` (R7, R8, C23): the style constants — `spacingWorldUnits = 100`
  (world (0, 0) on a line crossing), the colour sRGB (0.55, 0.55, 0.60) at 25 % strength converted
  once to linear premultiplied exactly as `OrderOverlayStyle.colour` converts (014 research R5) —
  the render pipeline (`swiftsky_quad_vertex` + `swiftsky_debug_grid_fragment`), built once by the
  renderer, a creation failure a `RendererError` like the quad's and the ship's, and the encode call:
  16 bytes of fragment uniforms via `setFragmentBytes` (the world point at surface pixel (0, 0),
  the world units per pixel `1 / backingScale`, and the spacing), one fullscreen draw with no
  geometry and no buffers
- [ ] T014 [P] [US3] Add the `swiftsky_debug_grid_fragment` fragment function to
  `Sources/SwiftSkyRendering/Shaders.metal` (R7): reuse `swiftsky_quad_vertex` through the new
  pipeline; per pixel, compute the pixel's world point from the uniforms and draw an
  `fwidth`-antialiased one-pixel faint line where it is within half a pixel of a multiple of the
  spacing on either axis, blended `one` / `oneMinusSourceAlpha` over the background. The function
  stays in the shared metallib for every build and is dead code in non-instrumented ones: its
  pipeline, draw call and argument all live under `#if SWIFTSKY_INSTRUMENTATION` (R7, plan
  Complexity Tracking, quickstart check 10b)
- [ ] T015 [US3] In `Sources/SwiftSkyRendering/Renderer.swift` under `#if SWIFTSKY_INSTRUMENTATION`
  (R7): add `public var drawsWorldGrid = false` (like `drawsShip`), build the grid's pipeline once
  in the renderer's initialisation, and encode it when `drawsWorldGrid` — drawn after the background
  and before the order overlay and the ship (background, grid, overlay, ship, text). Depends on
  T013, T014
- [ ] T016 [US3] In `Sources/SwiftSkyPlatform/GameSurfaceView.swift` under
  `#if SWIFTSKY_INSTRUMENTATION` (R9, the `DebugCargoOption` precedent): add `DebugWorldGridOption`
  with `static let argument = "--debug-world-grid"` and `init(arguments: [String])` reading
  `arguments.contains`; parse it in `buildSetup()` beside the other debug arguments and set
  `renderer.drawsWorldGrid = option.draws`. Nothing exists outside the conditional, so plain
  Release has neither the string nor the parsing (C22) and the `verify.sh`
  Release-instrumentation check keeps passing (001 check 27). Depends on T015
- [ ] T017 [P] [US3] Create `Tests/SwiftSkyPlatformTests/DebugWorldGridOptionTests.swift` (R9,
  R10, check 9): `draws` is true only with `--debug-world-grid`; independent of the other debug
  arguments when mixed with them; the argument string is exactly `"--debug-world-grid"` (C20, C22)
- [ ] T018 [US3] Verify the grid on device and structurally, and record the evidence in
  `specs/023-camera-follows-ship/quickstart.md`: run quickstart check 10b
  (`grep -n "debug-world-grid\|DebugWorldGrid\|swiftsky_debug_grid_fragment" Sources/`)
  — every Swift hit inside `#if SWIFTSKY_INSTRUMENTATION`, the fragment function in `Shaders.metal`
  the one hit outside it, dead code with no pipeline or argument to reach it; instrumented build on
  macOS and the iOS simulator with `--debug-world-grid` — the ship stays centred for whole flights
  in every direction while the grid scrolls and its lines stay world-fixed (checks 11, 12, SC-001,
  US1's on-device check); relaunched without the argument — no grid (US3-2); plain Release with the
  argument — no grid, no change (check 15). Depends on T015, T016, T017

**Checkpoint**: movement is visible in instrumented builds only; the world provably scrolls past
the centred ship on both platforms.

---

## Phase 6: User Story 4 — The hot path does not pay for the camera (Priority: P4)

**Goal**: zero app allocations per frame and frame times within budget, measured before and after
(Principle III, FR-010, SC-003, R11).

**Independent Test**: quickstart checks 10a and 14 — the structural read and 011's check-25
measurement on both platforms, on `main` and on this branch.

- [ ] T019 [P] [US4] Structural evidence (quickstart check 10a, R11), recorded in
  `specs/023-camera-follows-ship/quickstart.md`: read `Sources/SwiftSkyRendering/Camera.swift`,
  `Sources/SwiftSkyPlatform/FrameLoop.swift` and `Sources/SwiftSkyPlatform/MoveOrderRequest.swift`
  — `Camera` is four `let Double`s with no reference or growable storage, `lastDrawnCamera` is one
  loop-thread stored property with no lock, `apply(to:camera:)` is pure arithmetic, and the grid's
  encode is one `setFragmentBytes` of a stack value (US4-2, FR-010)
- [ ] T020 [US4] Run 011's check 25 by "the method" in
  `specs/011-draw-allocation-counter/quickstart.md` (quickstart check 14, R11): 60-second runs with
  orders, grid on and off, on macOS and in the iOS simulator, on a `main` checkout for the
  before-figure and on this branch after; record every summary's `allocs=` and the frame times in
  `specs/023-camera-follows-ship/quickstart.md` — `allocs=0 allocframes=0` everywhere, frame times
  within budget and not worse than `main` (SC-003, US4-1, FR-010). Depends on Phase 5

**Checkpoint**: the feature's cost is measured and proven zero-allocation on both platforms.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [ ] T021 [P] Update `specs/001-metal-app-shell/contracts/frame-loop.md` (plan, Project
  Structure): add the blended-pose step (013's 4b — never yet recorded in 001's sequence) and
  step 4c (build the frame's camera from the blended position) and the
  input-conversion rule (input converts through the last drawn frame's camera) to the normative
  sequence, so 001's contract stays accurate
- [ ] T022 [P] Update `CLAUDE.md`: add spec 023 to the "Built so far" paragraph (the camera gains a
  required world-space centre, hard-locked to the ship's blended position; input converts through
  the drawn frame's camera; `--debug-world-grid` in instrumented builds) and add the centre,
  `DebugWorldGrid.swift` and the argument to Key locations
- [ ] T023 Run `./Scripts/verify.sh`, then `swift test --build-system swiftbuild` 10 times in a row
  (quickstart checks 1, 2): all existing and new tests pass, 10 identical passes, no `warning:`
  lines, the Release-instrumentation check passes; complete the Evidence table in
  `specs/023-camera-follows-ship/quickstart.md`. Depends on T008–T020
- [ ] T024 Mark `.tickets/42.yaml` `status: done`. Depends on T023

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (T001)** → **Foundational (T002–T007)** → stories.
- The old `Camera` initialiser is replaced in T002, so T002–T007 land as one stroke; T007 needs
  T005 and T006 to hand the camera down and to convert through it.
- **US1 (T008–T010)** needs the foundation only — its tests pin Phase 2's guarantees.
- **US2 (T011–T012)** needs the foundation only, so it can run alongside US1; T012 also wants the
  grid's visibility (T015) to see the tap land while the world moves.
- **US3 (T013–T018)** needs the foundation only: T013 and T014 are independent; T015 needs both;
  T016 needs T015; T017 needs T016; T018 needs T015–T017.
- **US4 (T019, T020)**: T019 can run any time after Phase 2; T020 needs Phase 5 (the grid exists to
  measure it on and off).
- **Polish (T021–T024)** last; T021 and T022 are independent of everything else and may run at any
  point.

### Within each story

- Tests are written against the contracts and pass once the implementation lands (Principle II
  recommends test-first, does not mandate; 005's and 013's precedent). If a test fails, fix the
  implementation, not the test.
- Within US3: style and shader (T013, T014) before the renderer wiring (T015), then the argument
  (T016), its tests (T017) and the device validation (T018).

### Parallel opportunities

- T003, T004 and T006 alongside each other after T002 (different files).
- T008, T009, T010 and T011 all in parallel (four different test files) once Phase 2 is done.
- T013, T014 and T019 in parallel (different files, no shared dependency).
- T021 and T022 alongside any phase.

## Parallel Example

```text
After T002:  T003 (ShipSpritePlacement.swift) | T004 (OrderOverlay.swift) | T006 (MoveOrderRequest.swift)
After T007:  T008 (CameraTests.swift) | T009 (ShipSpritePlacementTests.swift) |
             T010 (OrderOverlayTests.swift) | T011 (MoveOrderRequestTests.swift) |
             T013 (Debug/DebugWorldGrid.swift) | T014 (Shaders.metal) | T019 (structural read)
After T016:  T017 (DebugWorldGridOptionTests.swift)
Any time:    T021 (specs/001 contract) | T022 (CLAUDE.md)
```

## Implementation Strategy

### MVP first (User Story 1)

1. T001 → T002–T007 (the camera moves, the ship is centred) → T008–T010 (its guarantees pinned
   headlessly).
2. **Stop and validate**: `swift test --build-system swiftbuild` passes with the new centre,
   placement and overlay suites (checks 3–7). The world is already bigger than one screen; only
   movement is invisible until US3.

### Incremental delivery

1. + US2 (T011–T012): the order lands under the finger while the camera moves (SC-002).
2. + US3 (T013–T018): the grid makes movement visible in instrumented builds (SC-001).
3. + US4 (T019–T020): the hot path is proven allocation-free (SC-003).
4. + Polish (T021–T024): contracts, docs and the ticket updated; all evidence recorded.

## Notes

- [P] tasks touch different files with no dependency on an incomplete task.
- The logic layer (`Sources/SwiftSkySimulation/`) is completely untouched — the camera is a
  rendering value, set by the platform layer from the pose the logic layer already produces.
- `Scripts/verify.sh`, `Scripts/build-instrumented.sh` and `Package.swift` do not change; the new
  tests join the existing targets and the existing command.
- Commit after each phase; stop at any checkpoint to validate a story independently.
