# Tasks: Dock at a Planet or Station

**Input**: Design documents from `/specs/026-dock-order/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/docking.md,
contracts/frame-docking.md, quickstart.md; siblings specs/024 (SKY-49) and specs/025 (SKY-92)
landed first — see T001.

**Tests**: Required. SC-002 and Principle II ask for headless tests of the hit-test's boundaries, the
docked condition's two inclusive bounds (and just outside each), the undock placement and its
degenerate ray, the frozen ship, and the data validation rejections (data-model's Test data,
contracts C1–C12). The marker's *shape* distinction is purely visual — exempt, validated by
quickstart checks 7 and 11 instead (constitution II's exemption clause).

**Organization**: tasks are grouped by user story, so that each story can be implemented and
validated on its own.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: which user story the task belongs to (US1–US4)
- Paths are relative to the repository root. `R<n>` refers to research.md, `C<n>` to
  contracts/docking.md or contracts/frame-docking.md, `check <n>` to quickstart.md, `FR-<n>` to
  spec.md.

## Path Conventions

- The docking rules and their constants live in `Sources/SwiftSkySimulation/Docking.swift` (new);
  the order gains its dock target in `Sources/SwiftSkySimulation/Autopilot.swift`; the state's
  transitions in `Sources/SwiftSkySimulation/SimulationState.swift` and
  `Sources/SwiftSkySimulation/Simulation.swift`.
- 024's artifacts (names confirmed by T002 once SKY-49 has landed; expected
  `Sources/SwiftSkySimulation/StarSystem.swift` and `Resources/systems.json`) gain the
  `dockingRadius` field and its validation.
- The order entry and its hand-off: `Sources/SwiftSkyPlatform/MoveOrderRequest.swift`,
  `Sources/SwiftSkyPlatform/FrameLoop.swift`, `Sources/SwiftSkyPlatform/OrderLogLine.swift`,
  `Sources/SwiftSkyPlatform/Instrumentation.swift`.
- The overlay: `Sources/SwiftSkyRendering/OrderOverlay.swift`,
  `OrderOverlayPipelines.swift`, `Shaders.metal`, `Debug/DebugOverlay.swift`.
- Tests live where the suites they extend already live: `Tests/SwiftSkySimulationTests/`
  (`DockingTests.swift` new), `Tests/SwiftSkyRenderingTests/OrderOverlayTests.swift`,
  `Tests/SwiftSkyPlatformTests/MoveOrderRequestTests.swift`, `OrderLogLineTests.swift`.
- `Scripts/verify.sh`, `Scripts/build-instrumented.sh` and `Package.swift` do NOT change (plan,
  Scale/Scope).

---

## Phase 1: Setup

- [x] T001 Sequencing guard and baseline: confirm the bundle order has held — 024's star system is
  drawn on both platforms (the fixed station at world (400, 0)) and the frame loop holds the loaded
  system, 025's channel has landed; if either has not, stop — this feature's tasks are written for
  the repo state after them (plan's Complexity Tracking, R10). Then run `./Scripts/verify.sh` and
  record the green baseline, plus the before-figures for quickstart check 12 (R11): 011's check-25
  summaries and frame times on both platforms under the closest workload the pre-change build can
  fly — launch, one move order, idle — since docking does not exist before this feature; the
  docking half of the workload is measured after (T023) and reported as the feature's own cost

**Checkpoint**: the branch is green before the first change; the before-figures are recorded; the
siblings' landed state is confirmed.

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: the docking state machine and the dock-aware order path, in one stroke — `MoveOrder`
gains a field and `MoveOrderRequest.apply` gains a parameter, so every caller is updated here and
the product compiles again with tap-to-dock already working headlessly (C1–C16, R1–R6).

**⚠️ CRITICAL**: no user story work can begin until this phase is complete — the story tests name
these new shapes.

- [x] T002 [P] Reconciliation against the landed siblings, recorded in this feature's quickstart
  notes: read 024's landed star-system code (the body value type and its fields, the data file's
  name and format, the body list's order, the loader and its validation site, where the frame loop
  keeps the loaded system) and confirm each name this plan uses — `Body`, the body list's index
  order (C1's identity, FR-001's tie-break), the data file, the loader — recording the real names
  wherever plan.md/data-model.md wrote an expectation (R10). Read 025's landed screen state and
  confirm the boundary: 025's screen-open state and this feature's `docked` are distinct facts —
  docking adds the gameplay fact, changes nothing in 025's code, and 027 later unifies them at its
  Leave intent (C19)
- [x] T003 Create `Sources/SwiftSkySimulation/Docking.swift` (C1–C3, C8, C11, R3–R6): `DockTarget`
  (`bodyIndex: Int`, `centre: Vector2`, `dockingRadius: Double`, no heap storage, FR-014); the
  constants, each the only place its value is written — `dockSpeed = 0.1` u/s (FR-005),
  `undockMargin = 1` unit, `minimumRadius = 2` units; `dockTarget(under:in:)` — the hit-test: the
  nearest dockable body whose closed zone contains the point (distance at most the radius,
  inclusive), ties broken by the earlier body in the data order, bodies without a radius and the
  star never matching, never random (FR-001, FR-002); `isDocked(ship:target:)` — distance at most
  the radius AND speed at most `dockSpeed`, both inclusive (FR-006); `undockPlacement(ship:target:)`
  — on the ray from the centre through the ship's position at `dockingRadius + undockMargin`, the
  ship's heading giving the ray when the positions coincide (FR-009). Pure, deterministic,
  allocation-free; doc comments citing the spec's FRs
- [x] T004 In 024's star-system code and data file (names from T002): the body value gains
  `dockingRadius: Double?`; the loader validates it — finite, at least
  `max(minimumRadius, size·√2/2)` (the circumscribed radius of the drawn square), never on a star,
  never on an orbiting body, each failure failing the whole load with an error naming the rule
  (FR-002, FR-008, C11); the shipped launch system's station gains `dockingRadius: 100` and its
  orbiting planets and star carry none (R6). Depends on T002, T003
- [x] T005 In `Sources/SwiftSkySimulation/Autopilot.swift`: `MoveOrder` gains
  `public let dockTarget: DockTarget?` with `init?(destination:dockTarget: DockTarget? = nil)` —
  `nil` is a plain move order exactly as before; a dock order's destination is the body's position
  (FR-003, C5). `AutopilotLaw` reads only `destination` and is NOT touched (R2). Update the type's
  doc comment
- [x] T006 In `Sources/SwiftSkySimulation/SimulationState.swift`: add
  `public var docked: DockTarget?` (`nil` at launch, 025's and 027's single fact, C19); add
  `setOrder(to:system:)` — the dock-aware entry (FR-001, FR-004, C4): undock first if docked, then
  hit-test the world point through `Docking.dockTarget(under:in:)` — a hit gives a dock order to
  that body, no hit delegates to the plain move order, either way replacing any current order whole
  and predicting the path as ever (010 unchanged); add `undock()` — the FR-009 transition:
  position from `Docking.undockPlacement`, velocity and `angularVelocity` exactly zero, heading
  unchanged, `docked = nil`, no order created, a no-op when not docked; make the existing
  `setOrder(to:)` undock first too, so FR-004 holds by construction
- [x] T007 In `Sources/SwiftSkySimulation/Simulation.swift`: in
  `advance(_:ticks:previousPose:)`'s per-tick loop, before each `tick`, while the order carries a
  dock target, evaluate `Docking.isDocked` from the ship state at that boundary — the state the
  tick is evaluated from (FR-006, R3) — and on a hold perform the docking transition: order and
  `plannedPath` cleared, velocity and `angularVelocity` set to exactly zero, `docked = target`
  (FR-007); the remaining ticks run as no-ops and `tickCount` still advances by all ticks; in
  `advance(_:ticks:input:)`, step no tick of the ship while `docked != nil`, the tick count still
  advancing (FR-007, C10, R9). The check is NOT in `tick` — the prediction never docks (R3)
- [x] T008 In `Sources/SwiftSkyPlatform/MoveOrderRequest.swift`: `apply` becomes
  `apply(to:camera:system:)` — the conversion through the last drawn frame's camera is unchanged
  (023 FR-008, C14) and the call becomes the dock-aware `state.setOrder(to:system:)`;
  `MoveOrderOutcome.ordered` carries the dock target (or its absence) for the log line; update the
  call site in `Sources/SwiftSkyPlatform/FrameLoop.swift` to pass the loaded system it holds (C13)
  and the call sites in `Tests/SwiftSkyPlatformTests/MoveOrderRequestTests.swift` so the test target
  keeps compiling (its behavioural cases land in T011). Depends on T004, T006

**Checkpoint**: `swift build --build-system swiftbuild` succeeds; both apps launch and a click on
the station docks the ship (with the plain marker until Phase 5); `verify.sh` passes with the
existing suite; `swift test` compiles again from T008 on.

---

## Phase 3: User Story 1 — Tap a planet or station and the ship docks there (Priority: P1) 🎯 MVP

**Goal**: the dock order, its condition and its completion pinned headlessly, and the docking
observable on device through the log and the debug overlay (FR-001–FR-003, FR-005–FR-007,
FR-012, FR-013, SC-001, SC-002).

**Independent Test**: `swift test --build-system swiftbuild` — the docking, simulation and
request suites cover quickstart checks 2, 3 and 6. On device, quickstart check 8 (docking
completes) and check 10 (the star stays a plain move order) on macOS.

### Tests for User Story 1

> Written against contracts C1–C14; they pass once Phase 2 is complete — if one fails, fix the
> implementation, not the test (023's T008 precedent).

- [x] T009 [P] [US1] Create `Tests/SwiftSkySimulationTests/DockingTests.swift` (C1–C3, C6, C11–C12,
  checks 2, 3, 6): the hit-test at the exact radius (inclusive) and just outside; overlapping zones
  resolve to the nearest centre; an exact tie resolves to the earlier body in the data order; the
  star and a body without a radius never hit; a non-finite point hits nothing (FR-001); the
  condition docked at distance exactly the radius and speed exactly `dockSpeed`, not docked just
  outside either bound (FR-006); a ship already inside the zone at rest docks at the first boundary
  of its order; a dock order flown from rest and from speed docks inside the zone with the order
  cleared, velocity exactly zero and `docked` set, the states compared bit for bit through
  `StateBits` (C12); a from-speed flight that crosses the zone still braking docks mid-brake before
  the arrival tolerances — the condition working as specified, not an error (spec Edge Cases); an
  order that passes through arrival keeps flying the dock order until the speed decays and docking
  completes (FR-007); the validation rejections of T004 — a radius below
  the floor, non-finite, smaller than the body, on a star, on an orbiting body — each failing the
  whole load; the shipped file loads with the station's radius 100 (FR-008)
- [x] T010 [P] [US1] Update `Tests/SwiftSkySimulationTests/SimulationTests.swift`: a dock order
  flown to docking is bit-identical to the same flight as a plain move order up to the docking tick
  (the law is untouched, R2); after docking, further autopilot-flown ticks move the ship not at all
  (velocity exact zero, neutral input) while `tickCount` advances (C7, FR-007 — the explicit-input
  half of the frozen-ship rule is T016's, quickstart check 5); every pre-existing autopilot and
  simulation expectation still passes unchanged — 006's flights are untouched, proven not assumed
- [x] T011 [P] [US1] Update `Tests/SwiftSkyPlatformTests/MoveOrderRequestTests.swift` (C14, check
  3): with a system whose station's zone contains the converted world point, the outcome is a dock
  order carrying the target; a point outside every zone is a plain move order; `nil` camera and a
  non-finite point drop the request with the state byte-identical, exactly as today (008); the
  request stays pure and allocation-free (FR-014)

### Implementation for User Story 1

- [x] T012 [US1] The log lines: in `Sources/SwiftSkyPlatform/OrderLogLine.swift` carry the dock
  target so the order line identifies a dock order and its body (FR-013, C15); in
  `Sources/SwiftSkyPlatform/Instrumentation.swift` add `recordDocked` beside `recordArrival`; in
  `Sources/SwiftSkyPlatform/FrameLoop.swift` note the `docked` line at the first frame that sees
  `state.docked != nil` — once per dock order, beside the arrival flag, written after the counted
  stretch (C16, R8); update `Tests/SwiftSkyPlatformTests/OrderLogLineTests.swift` for the dock
  fields. Depends on T008
- [x] T013 [P] [US1] In `Sources/SwiftSkyRendering/Debug/DebugOverlay.swift` (FR-012, C17): the
  order line writes `dock` before the phase while a dock order is active and `docked` with the
  target body's name while docked, in the existing line style and 4 Hz refresh; the body's name
  reaches the overlay the way the commodity names do (022's pipeline, the launch-path load at
  `GameSurfaceView.swift`). The plain move order line is unchanged. Extend
  `Tests/SwiftSkyRenderingTests/DebugOverlayTests.swift` to pin the new pure state mapping headlessly
  (constitution II): `DebugOverlayShip` reports the dock flag for an active dock order, the docked
  state and its body name while docked, and neither for a plain move order or an un-docked ship.
  Depends on T008
- [x] T014 [US1] On device, macOS instrumented build (quickstart checks 8 and 10, SC-001): click the
  station and watch the flight — the ship brakes and stops dead inside the zone; the overlay clears
  at the docking moment; the debug overlay's order line reads `docked` with the station's name; the
  log shows the dock order line and one `docked` line (read with `/usr/bin/log`, 008's predicate);
  click the star — a plain move order, the ship flying over it. Record the evidence in
  `specs/026-dock-order/quickstart.md`. Depends on T009–T013

**Checkpoint**: docking is pinned headlessly at both inclusive bounds and observable on macOS; the
star and plain orders are proven untouched.

---

## Phase 4: User Story 2 — The ship undocks to just outside the zone at rest (Priority: P2)

**Goal**: the undock transition, the order-while-docked path and the frozen ship, pinned headlessly
and visible on device (FR-004, FR-007, FR-009, FR-010, SC-003).

**Independent Test**: `swift test --build-system swiftbuild` — quickstart check 4's cases. On
device, quickstart check 9 on macOS.

### Tests for User Story 2

- [x] T015 [P] [US2] In `Tests/SwiftSkySimulationTests/DockingTests.swift` (C4, C8, C9, check 4):
  undock from a docked state places the ship on the docked ray at exactly `dockingRadius + 1` from
  the centre with velocity exactly zero and the heading unchanged (FR-009); a docked position
  coinciding with the centre undocks along the ship's heading (the degenerate ray); undocking a
  ship that is not docked changes nothing; a new order while docked — dock or move — undocks first
  and then flies (FR-004); a plain move order that ends at rest inside a zone never docks and an
  undocked ship never re-docks without a dock order (FR-010); dock → undock → re-dock round trips
  bit-identically
- [x] T016 [P] [US2] In `Tests/SwiftSkySimulationTests/SimulationTests.swift` (C10, check 5): the
  explicit-input advance steps no tick of a docked ship while `tickCount` advances — the frozen-ship
  rule — and the ship flies normally again the tick after undocking

### Implementation for User Story 2

- [x] T017 [US2] On device, macOS instrumented build (quickstart check 9, SC-003): while docked,
  click anywhere else — the ship reappears just outside the station's zone, at rest, and flies;
  click the station again — it re-docks. Record the undock start position against the station's
  drawn edge in `specs/026-dock-order/quickstart.md`. Depends on T014, T015, T016

**Checkpoint**: the docked state has a proven exit, pinned at its exact bounds and visible on
device.

---

## Phase 5: User Story 3 — The overlay tells a dock order from a move order (Priority: P3)

**Goal**: the dock marker's corner brackets and the clear-on-dock rule (FR-011, SC-005, R7).

**Independent Test**: `swift test --build-system swiftbuild` — the overlay placement rules
(survives `arrived`, clears on docking, plain move unchanged). On device, quickstart checks 7 and
11 on both platforms.

### Implementation for User Story 3

- [x] T018 [P] [US3] In `Sources/SwiftSkyRendering/OrderOverlay.swift` (FR-011, C18): the
  `arrived` guard gains the dock-order exception — an order with a dock target keeps the overlay
  alive through arrival; the overlay exposes the dock flag and the marker's bracket style fields in
  `OrderOverlayStyle` (bracket arms and half-extent sized against the 7-pt marker, distinct by
  shape, the colour unchanged); plain move orders draw exactly as in 014
- [x] T019 [US3] Add the dock marker's vertex function to `Sources/SwiftSkyRendering/Shaders.metal`
  — corner brackets sharing `swiftsky_overlay_fragment`, sized by the new style fields — and the
  third pipeline instance in `Sources/SwiftSkyRendering/OrderOverlayPipelines.swift`, built once at
  renderer setup, drawn instead of the circle when the order carries a dock target (C18, R7).
  Depends on T018
- [x] T020 [P] [US3] Update `Tests/SwiftSkyRenderingTests/OrderOverlayTests.swift`: a dock order
  with phase `arrived` still yields an overlay, its marker centred on the destination; once docked
  (order cleared) the overlay is `nil`; a plain move order's overlay is unchanged, expectation for
  expectation (014's suite, unedited). Depends on T018
- [x] T021 [US3] On device, both platforms (quickstart checks 7 and 11, SC-001, SC-005): on macOS,
  a dock order and a plain move order side by side — brackets vs circle, distinguishable without
  colour; if the ship keeps station before docking, the marker visibly outlives `arrived` and
  clears at docking; on the iOS simulator, the full flow by tap — dock, `docked` line via
  `xcrun simctl spawn`, undock, re-dock. Record the evidence in
  `specs/026-dock-order/quickstart.md`. Depends on T014, T017, T019, T020

**Checkpoint**: a player can see at a glance that an order ends at a dock, on both platforms.

---

## Phase 6: User Story 4 — The hot path does not pay for docking (Priority: P4)

**Goal**: zero app allocations per frame and frame times within budget, measured before and after
(Principle III, FR-014, SC-004, R11).

**Independent Test**: quickstart check 12 — the structural read and 011's check-25 measurement on
both platforms, before (T001's baseline) and after.

- [x] T022 [P] [US4] Structural evidence (C21, R11), recorded in `specs/026-dock-order/quickstart.md`:
  read `Sources/SwiftSkySimulation/Docking.swift`, `SimulationState.swift`, `Simulation.swift` and
  `Sources/SwiftSkyPlatform/MoveOrderRequest.swift` — `DockTarget` is three value fields with no
  reference or growable storage, the dock check runs only while a dock order is active and is pure
  arithmetic on stored `Double`s, the hit-test walks at most 16 bodies, and the transitions write
  fields — nothing allocates (FR-014, US4-2)
- [x] T023 [US4] Run 011's check 25 by "the method" (`specs/011-draw-allocation-counter/quickstart.md`,
  quickstart check 12, R11): after the change, on macOS and in the iOS simulator, in the instrumented
  build, repeat T001's before-workload (launch, one move order, idle) and add the docking half (one
  dock order flown to docking, one undock-and-fly); record every summary's `allocs=`, `eventallocs=`
  and the frame times in `specs/026-dock-order/quickstart.md`'s Evidence table with the conditions
  and any uncertainty — the move-order and idle frames compare like for like against T001's
  before-figures, the dock frames report the feature's own cost; `allocs=0` on frames without input,
  event frames' allocations under `eventallocs=`, frame times within budget and not worse than the
  before-figures on the comparable frames (SC-004, US4-1). Depends on Phase 5

**Checkpoint**: the feature's cost is measured and proven allocation-free on both platforms.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [x] T024 [P] Update `CLAUDE.md`: add spec 026 to the "Built so far" paragraph (tap a dockable
  body for a dock order; the docked condition and undock placement; the overlay's dock brackets) and
  add `Docking.swift`, the dock target on `MoveOrder`, `SimulationState.docked`/`undock()` and the
  data file's `dockingRadius` to Key locations; record the boundary note for 027's implementer in
  `specs/026-dock-order/quickstart.md`'s notes — Leave's undock intent maps to
  `SimulationState.undock()`, the docked screen's open fact is `state.docked` (C19)
- [x] T025 Run `./Scripts/verify.sh`, then `swift test --build-system swiftbuild` 10 times in a row
  (quickstart checks 1, 2): all existing and new tests pass, 10 identical passes, no `warning:`
  lines, the Release-instrumentation check passes; complete the Evidence table in
  `specs/026-dock-order/quickstart.md`; compare the final diff against the spec's acceptance
  criteria and FRs, recording only observed results and naming anything unrun as unverified
  (constitution's workflow gate). Depends on T009–T023
- [x] T026 Mark `.tickets/50.yaml` `status: done`. Depends on T025

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (T001)** → **Foundational (T002–T008)** → stories. T002 first inside the foundation: it
  fixes the real names of 024's artifacts; T004 and T008 depend on it.
- Within the foundation: T003 and T005 are independent; T004 needs T002 and T003; T006 needs T003
  and T005; T007 needs T006; T008 needs T004 and T006 — the old `apply` shape is replaced in T008,
  so its call sites update there.
- **US1 (T009–T014)** needs the foundation; T009–T011 and T013 are parallel test/overlay work;
  T012 needs T008; T014 needs them all.
- **US2 (T015–T017)** needs the foundation only — its transitions landed in T006 — so it can run
  alongside US1's tests; T017 also needs T014 (a docked ship to undock on device).
- **US3 (T018–T021)** needs the foundation; T018 and T020 pair, T019 needs T018, T021 needs US1's
  and US2's device checks plus T019 and T020.
- **US4 (T022, T023)**: T022 any time after the foundation; T023 needs Phase 5 (the full workload,
  marker included) and T001's baseline.
- **Polish (T024–T026)** last; T024 is independent of everything else and may run at any point.

### Within each story

- Tests are written against the contracts and pass once the implementation lands (Principle II
  recommends test-first, does not mandate). If a test fails, fix the implementation, not the test.
- Within US1: headless tests (T009–T011) and the observability code (T012, T013) before the device
  validation (T014).
- Within US3: the overlay value and style (T018) before the shader and pipeline (T019) and the tests
  (T020, parallel), then the device validation (T021).

### Parallel opportunities

- T002, T003 and T005 in parallel after T001 (T002 reads, T003 and T005 write different files).
- T009, T010, T011 and T013 all in parallel (different files) once the foundation is done.
- T015 and T016 alongside US1's tests (different files).
- T018 and T020 alongside US2 (different files); T022 alongside any phase after the foundation.
- T024 at any point.

## Parallel Example

```text
After T001:  T002 (reconciliation reads) | T003 (Docking.swift) | T005 (Autopilot.swift)
After T003:  T004 (024's data + loader) | T006 (SimulationState.swift)
After T008:  T009 (DockingTests) | T010 (SimulationTests) | T011 (MoveOrderRequestTests) |
             T012 (log lines) | T013 (DebugOverlay) | T015/T016 (US2 tests) |
             T018 (OrderOverlay) | T022 (structural read)
After T018:  T019 (Shaders.metal + pipelines) | T020 (OrderOverlayTests)
```

## Implementation Strategy

### MVP first (User Story 1)

1. T001 → T002–T008 (the docking state machine and the dock-aware order path) → T009–T014 (its
   guarantees pinned headlessly, docking observable on macOS).
2. **Stop and validate**: `swift test --build-system swiftbuild` passes with the docking suite;
   quickstart checks 2, 3, 5, 6, 8 and 10 are recorded. Tap-to-dock already works end to end — only
   the marker's shape and the measurement are missing.

### Incremental delivery

1. + US2 (T015–T017): the docked state has its exit, pinned and visible (SC-003).
2. + US3 (T018–T021): the player can see a dock order for what it is, on both platforms (SC-005).
3. + US4 (T022–T023): the hot path is proven allocation-free before and after (SC-004).
4. + Polish (T024–T026): docs, the 027 boundary note, full verification, evidence, the ticket.

## Notes

- [P] tasks touch different files with no dependency on an incomplete task.
- `AutopilotLaw.swift` and `PlannedPath.swift` are untouched — the law reads only the destination
  and the prediction shares `tick`, where the dock check deliberately is not (R2, R3). Every
  pre-existing 006/010/020 expectation must still pass unchanged; that is tested, not assumed (T010).
- 024's artifacts are extended in place once their real names are known (T002); nothing duplicates
  them (plan's Complexity Tracking).
- 025's channel and screen state are not modified: `SimulationState.docked` is an added fact whose
  publishers (025) and readers (027) come to it (C19).
- `Scripts/verify.sh`, `Scripts/build-instrumented.sh` and `Package.swift` do not change; the new
  tests join the existing targets and the existing command.
- Commit after each phase; stop at any checkpoint to validate a story independently.

---

## Phase 8: Convergence

Appended by the convergence pass (2026-12-14): the codebase was assessed against spec.md,
plan.md, the contracts (C1–C21), the research decisions (R1–R12) and this task list — every
FR, success criterion, acceptance scenario and constitution principle is satisfied by the landed
code and its recorded quickstart evidence (zero missing, zero contradicts, zero unrequested);
one bookkeeping item remains from the implemented tasks.

- [x] T027 Mark `.tickets/50.yaml` `status: done`, completing T026's checked-off end state: the
  ticket file still reads `ready` at HEAD `532896a` (the phase-7 commit claiming T024–T026 changed
  only `CLAUDE.md`, `quickstart.md` and `tasks.md`, never the ticket), and the working tree carries
  a pre-existing uncommitted `in-progress` edit — set the ticket to `done` once this feature's
  verification is accepted per tasks.md T026 (partial)

> Orchestrator note (2026-12-14): T027 completed by moving SKY-50 to `in-review`
> (implemented, not merged — the bundle's shared PR is not pushed yet), matching SKY-49
> and SKY-92; `done` arrives with the PR's merge.
