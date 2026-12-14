# Tasks: Loop-to-Main Screen Channel

**Input**: Design documents from `/specs/025-loop-main-screen-channel/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/screen-snapshot.md, contracts/screen-model.md, contracts/screen-intents.md, contracts/verification-screen.md, quickstart.md

**Tests**: Required (Principle II, SC-005). The channel's decision rules, the snapshot's equality
and bounds, the model's per-field apply and sequence guard, the screen-state transitions and the
accessibility mapping are logic with no GPU need — each gets headless tests at its contract's
boundaries (checks 2–4). The screen's appearance, the Leave round trip, VoiceOver and the
performance figures are visual or platform behavior unit tests cannot prove — each gets a quickstart
validation task that records the platform, scenario and observed outcome (checks 5–14). Test-first is
recommended, not mandated.

**Organization**: tasks are grouped by user story, so that each story can be implemented and
validated on its own.

**Bundle order**: this feature implements second, after SKY-49 (specs/024) has landed on the bundle
branch and before SKY-50/51/53. Every task below is executable against the repo state after 024
lands; T002 reconciles the few anchors 024 moves (it touches `buildSetup`'s load block, `FrameLoop`'s
step numbering — its step 4d — and 001's frame-loop contract, but *not* `SimulationState` or
`StateBits`, 024 data-model.md:174–176). Nothing here depends on 026/027/028 landing; they plug in
after, beside these files (plan, Structure Decision; C19's named seam).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: which user story the task belongs to (US1–US4)
- Paths are relative to the repository root. `R<n>` refers to research.md, `C<n>` to the numbered
  contracts in contracts/, `check <n>` to quickstart.md.

## Path Conventions

- The new pure values live in the platform layer: `Sources/SwiftSkyPlatform/ScreenSnapshot.swift`,
  `ScreenChannel.swift`, `ScreenModel.swift` (all new); the intent case joins
  `Sources/SwiftSkyPlatform/SurfaceEvent.swift`; the wiring lands in
  `Sources/SwiftSkyPlatform/FrameLoop.swift`, `GameSurfaceView.swift` and
  `MetalSurfaceRepresentable.swift`; the screen state lands in
  `Sources/SwiftSkySimulation/SimulationState.swift`; the screen is the first file in
  `Sources/SwiftSkyPlatform/Screens/`; the strings join
  `Sources/SwiftSkyPlatform/UserFacingText.swift` and
  `Sources/SwiftSkyPlatform/Resources/Localizable.xcstrings`.
- Tests live where their suites live: `Tests/SwiftSkySimulationTests/StateBits.swift` (changed) and
  `ScreenStateTests.swift` (new); `Tests/SwiftSkyPlatformTests/ScreenSnapshotTests.swift`,
  `ScreenChannelTests.swift`, `ScreenModelTests.swift`, `DebugDockedOptionTests.swift`,
  `SurfaceAccessibilityTests.swift` (all new).
- `Scripts/verify.sh`, `Scripts/build-instrumented.sh` and `Package.swift` do NOT change (plan,
  Scale/Scope). `swift test --build-system swiftbuild` builds Debug, which carries
  `SWIFTSKY_INSTRUMENTATION`, so every suite runs headless.
- 024 landed before this feature: `GameSurfaceView.buildSetup()` already loads the star system into
  `Setup.launchSystem` and `FrameLoop` already has step 4d (`DrawnBodies`); this feature's anchors
  are written against that state (T002 reconciles them).

---

## Phase 1: Setup

- [x] T001 Run `./Scripts/verify.sh` on the bundle branch (SKY-49's work landed) before any change
  and record the baseline for the before/after evidence (Principle III, quickstart checks 9–10):
  the full suite passes, no `warning:` lines, the Release-instrumentation check passes; then
  `./Scripts/build-instrumented.sh both` and record 60 s of frame summaries (`allocs=`,
  `mainworst=`, `mainover=`) on macOS and the iOS simulator with the screen closed — the
  screen-closed baseline every later figure is compared against. Record the figures with their
  machine, build and date in `specs/025-loop-main-screen-channel/quickstart.md`
- [x] T002 Reconcile this list's anchors against SKY-49's landed code, and note the result in
  `specs/025-loop-main-screen-channel/quickstart.md`'s evidence area: read
  `Sources/SwiftSkyPlatform/GameSurfaceView.swift` (where `buildSetup()` now also loads the star
  system — the commodity-names load this feature reuses sits in the same block),
  `Sources/SwiftSkyPlatform/FrameLoop.swift` (step 4c is followed by 024's step 4d; the publish
  check's anchor — after the `#if`/`#else` `drawFrame` block, before step 6's switch — is
  unchanged), `Sources/SwiftSkySimulation/SimulationState.swift` and
  `Tests/SwiftSkySimulationTests/StateBits.swift` (both untouched by 024, so T003/T004 land cleanly),
  and `specs/001-metal-app-shell/contracts/frame-loop.md` (024's task appends step 4d there first;
  T028 appends after it). Adjust any task below whose anchor moved; do not change code

**Checkpoint**: the branch is green with 024 landed; the baselines and the reconciled anchors are
recorded.

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: the shapes every story names, in one stroke — the screen state on the simulation
(`screenOpen`, `closeScreen()`), the bare `SurfaceEvent` case, and the three new pure values
(snapshot, channel, model) — so the product compiles, the story tests have shapes to name, and the
visible product is unchanged (nothing opens a screen yet; the channel is silent while closed, C5).

**⚠️ CRITICAL**: no user story work can begin until this phase is complete.

- [x] T003 In `Sources/SwiftSkySimulation/SimulationState.swift`: add `public var screenOpen: Bool`
  — the screen state, "docked or not", default `false`, held beside `tickCount` and `ship` in the
  logic layer, never in the loop or SwiftUI (FR-008, C17); add an
  `init(tickCount:ship:screenOpen:)` entry point beside the existing inits — the initial condition,
  the logic layer's only opener in this feature (C18, C20); add
  `public mutating func closeScreen()` — open → closed, closed → no change, idempotent, touching
  nothing else: not the ship, the order, the autopilot, the hold (FR-009, C18). Update the type doc:
  the field is 026's seam — dock order widens it into "the body the ship is docked at, or none"
  (C19), and the snapshot's open field publishes its "is docked"
- [x] T004 In `Tests/SwiftSkySimulationTests/StateBits.swift`: extend `bits(_ state:)` with the
  screen-state bit (0 closed, 1 open) so every whole-state bit-for-bit comparison covers it (C17).
  Depends on T003
- [x] T005 In `Sources/SwiftSkyPlatform/SurfaceEvent.swift`: add
  `case screenLeaveRequested` — a bare case, no payload, documented like `moveOrderRequested`:
  posted from the main thread through the one queue, applied at a frame boundary, queue order
  preserved; an intent case carries a `Sendable` payload only when the intent has data (FR-010,
  C21–C22). In the same stroke, in `Sources/SwiftSkyPlatform/FrameLoop.swift`: add the case's
  handler to `applyPendingEvents`'s drain switch (FrameLoop.swift:281 — the only switch over the
  enum) — `state.closeScreen()` (C23, FR-009) — so the switch stays exhaustive and the build stays
  green from this task on; nothing posts the case until T016's Leave control, so the product is
  unchanged. Depends on T003
- [x] T006 [P] Create `Sources/SwiftSkyPlatform/ScreenSnapshot.swift` (C1–C3, data-model §1): a
  `Sendable`, `Equatable` struct of exactly three fields — `screenOpen: Bool`,
  `shipSpeed: Double` (the magnitude of the ship's velocity, world units per second), and
  `hold: CargoHold` embedded as the existing value (its `InlineArray<16, Int>` is the bounded row
  carrier; slots past `commodityCount` are not rows — the omission rule, FR-002); exact equality,
  no tolerances (FR-003); a doc comment naming the sources (the frame's final state, never the
  drawn pose, FR-001) and the no-heap guarantee. Compiled in every build — it is the mechanism, not
  a debug aid
- [x] T007 [P] Create `Sources/SwiftSkyPlatform/ScreenChannel.swift` (C4–C9, data-model §2): a pure
  value shaped like `DisplayIntervalLearner` — `lastPublished: ScreenSnapshot?`,
  `lastDataPublishClock: Double?`, `sequence: UInt64`, `suppressed: Bool`, and the named constant
  `publishInterval = 1.0` s (FR-004, SKY-91); one `mutating` decision entry fed per frame with the
  candidate's open state, the full candidate when a screen is open on either side, and the frame's
  timestamp (`nil` on frames that never read the clock): both closed → one `Bool` compare, no
  candidate, nothing (C5); open state differs from `lastPublished` → publish now (FR-005, C6);
  only data fields differ → publish only at ≥ 1.0 s since `lastDataPublishClock` (C7); equal →
  never (FR-003, C4); every publish bumps `sequence` and re-anchors the cadence (C8, C9). No
  `Foundation`, no clock of its own — the timestamp is fed in (FR-033, R3). Depends on T006 (the
  channel stores a `ScreenSnapshot` as `lastPublished`)
- [x] T008 [P] Create `Sources/SwiftSkyPlatform/ScreenModel.swift` (C11–C16, data-model §3): a
  `@MainActor @Observable final class` with one stored property per field — `isOpen`, `shipSpeed`,
  `holdCapacity`, `holdCommodityCount`, `holdTons` (the snapshot's hold read out for the view) — and
  a private `lastAppliedSequence: UInt64`; `apply(_ snapshot: ScreenSnapshot, sequence: UInt64)`
  drops any sequence not greater than `lastAppliedSequence` (C14, FR-005's ordering) then compares
  each field and writes only the ones that differ, so unchanged fields re-render nothing (C13,
  FR-007); an `init(initiallyOpen: Bool = false)` for the quiet-mode exception (C15, R10). No
  singleton, no global (001 FR-015; the POC's `static let shared` is rejected). Compiled in every
  build. Depends on T006 (`apply` takes a `ScreenSnapshot`)
- [x] T009 [P] Create `Tests/SwiftSkySimulationTests/ScreenStateTests.swift` (C18, check 4):
  `SimulationState(screenOpen: true)` starts open and `tickCount`/`ship`/`autopilot`/`plannedPath`
  unchanged (C17); `closeScreen()` from open → closed; the state's bits before and after a
  closed-state `closeScreen()` are identical (idempotence); every transition compared with
  `StateBits`' `bits(_:)` so whole-state equality covers the new field (T004). Depends on T003, T004
- [x] T010 [P] Create `Tests/SwiftSkyPlatformTests/ScreenSnapshotTests.swift` (C1–C3, check 2):
  exact equality — equal fields equal, a 1-ulp speed difference unequal (FR-003's exactness);
  the hold bounds — `commodityCount` 0, 6 (the bundled list) and 16 (the cap), slots past the count
  not rows (FR-002); speed is the velocity's magnitude at rest, on the axes and diagonally. Depends
  on T006
- [x] T011 [P] Create `Tests/SwiftSkyPlatformTests/ScreenChannelTests.swift` (C4–C9, quickstart
  check 2, at the contract's bounds): equal candidate → no publish (C4); both closed → nothing,
  from a nil `lastPublished` too (C5, the launch case); an open-state change → publish now, ahead of
  the cadence (C6); a data change at exactly 1.0 s since the last publish → publish, at 0.99 s →
  wait, from a nil anchor → publish (C7); a publish re-anchors — a data change right after a prompt
  open publish waits the full interval (C8); `sequence` increments only on publishes (C9);
  `suppressed` → never publishes, prompt or cadenced (C31). Depends on T006, T007
- [x] T012 [P] Create `Tests/SwiftSkyPlatformTests/ScreenModelTests.swift` (C13–C16, check 3): a
  snapshot with an equal or lower sequence than the last applied changes nothing (C14); a newer
  snapshot writes only the fields that differ — an equal snapshot writes nothing, a speed-only
  change leaves the hold properties untouched (C13); created closed by default, open through
  `initiallyOpen` (the quiet exception, C15); properties have no other writer (C16's visibility
  rule, asserted through the model's own API). `@MainActor` tests, headless. Depends on T008

**Checkpoint**: `swift build --build-system swiftbuild` and `swift test --build-system swiftbuild`
pass; the product behaves exactly as before — no screen can open (nothing sets the initial
condition yet), the channel is silent while closed, and `verify.sh` stays green.

---

## Phase 3: User Story 1 — A screen opened by the simulation shows live data from the loop (Priority: P1) 🎯 MVP

**Goal**: the channel wired end to end — the publish check after the counted stretch, the model
created in `buildSetup`, and the instrumented-only verification screen opened at launch by
`--debug-docked`, showing the speed (changing) and the hold (static) at the cadence (FR-001–FR-007,
FR-012–FR-013, SC-001).

**Independent Test**: `swift test --build-system swiftbuild` (the foundational suites, checks 2–4);
then quickstart checks 5–6 on the instrumented build — `--debug-docked` opens the screen at launch,
the speed updates at most 1 Hz while flying and stops when the speed is constant, and `allocs=0`
holds on frames without input.

### Implementation for User Story 1

- [x] T013 [US1] In `Sources/SwiftSkyPlatform/FrameLoop.swift`: store the `@MainActor` screen model
  reference passed at construction (C11, C12 — touched only inside the hop) and a loop-thread
  `ScreenChannel` plus a loop-thread `frameTimestamp: Double?` set at step 3 (`now`, FR-033) and
  left `nil` on frames that never reach step 3; under `#if SWIFTSKY_INSTRUMENTATION`, accept the
  initial screen state at construction (the `debugShipSpin` setup-field pattern) and create the
  initial `SimulationState` with `screenOpen` set from it (C20, FR-012); add the publish check as one
  call after the `#if`/`#else` `drawFrame` block and before step 6's switch — after the counted
  stretch in instrumented builds, after `drawFrame` in plain ones, every build, unconditional on the
  frame's outcome (C10, R1: a leave applied on a notRenderable frame — events apply at step 1 before
  the step-2 guard — still publishes); the check runs the channel's decision with the frame's
  timestamp and, on a publish, hops
  `Task { @MainActor in model.apply(snapshot, sequence: channel.sequence) }` — the hop's allocation
  is outside the counted stretch by construction, and the per-frame check allocates nothing (FR-006)
- [x] T014 [US1] In `Sources/SwiftSkyPlatform/GameSurfaceView.swift`: in `buildSetup()` — beside
  024's `StarSystemList` load — create the `ScreenModel` once and, inside the existing
  `#if SWIFTSKY_INSTRUMENTATION` names block that loads the commodity names for the overlay
  (GameSurfaceView.swift:176–181, R9), lift those names onto `Setup` so the screen can read them by
  slot index; `Setup` gains `screenModel` (every build) and the names (instrumented only);
  `LoopHost.start` passes `setup.screenModel` into `FrameLoop` (T013's signature); `body` shows the
  verification screen over the surface when `model.isOpen` — the overlay block sits inside
  `#if SWIFTSKY_INSTRUMENTATION` (the POC's shape: the type it references exists only there),
  reading `isOpen` only, so data publishes never re-evaluate the surface host (C16, per-field
  granularity). Depends on T013
- [x] T015 [P] [US1] In `Sources/SwiftSkyPlatform/UserFacingText.swift` and
  `Sources/SwiftSkyPlatform/Resources/Localizable.xcstrings`: add the verification screen's
  catalog keys and members, no `defaultValue` — the title, the speed row's label and unit, the hold
  capacity's wording, Leave, and the rows' accessibility labels — English only (SKY-15, C29)
- [x] T016 [US1] Create `Sources/SwiftSkyPlatform/Screens/VerificationScreen.swift`, entirely under
  `#if SWIFTSKY_INSTRUMENTATION` (C27–C29, R9): the first file in `Screens/`, per 001 FR-007a — a
  SwiftUI view over the surface, drawing nothing into or under the game world, reading the model
  only; the title, the ship's speed in fixed-width digits (the changing field, FR-013), the hold's
  rows (names from `Setup`'s list by slot index, tons per row, capacity — the static fields) and a
  Leave control that posts `screenLeaveRequested` through the surface-event sink (C21 — the case
  and its `closeScreen()` handler exist from T005, so the control works end to end from this task;
  the log line and the round-trip validation are US2's T020–T022); no live tick
  counter, no timers, no scheduled text (FR-004); Dynamic Type, VoiceOver labels, contrast not by
  colour alone (Principle IV, FR-013). Depends on T014, T015
- [x] T017 [US1] In `Sources/SwiftSkyPlatform/GameSurfaceView.swift`, under
  `#if SWIFTSKY_INSTRUMENTATION` (the `DebugWorldGridOption` precedent, R9): add
  `DebugDockedOption` with `static let dockedArgument = "--debug-docked"` and
  `static let quietArgument = "--debug-docked-quiet"`, reading `arguments.contains`; parse both in
  `buildSetup()` beside the other debug arguments; `--debug-docked` sets the loop's initial screen
  state (T013's parameter, C30); `--debug-docked-quiet` sets it too, sets the channel's
  `suppressed` (C31) and creates the model with `initiallyOpen: true` (C15's exception, R10) — so
  the screen shows with the channel fully off. Nothing exists outside the conditional (FR-012).
  Depends on T013, T014, T016
- [x] T018 [P] [US1] Create `Tests/SwiftSkyPlatformTests/DebugDockedOptionTests.swift` (C30–C31,
  check 4): `docked`/`quiet` true only with their own arguments; each independent of the other and
  of the existing debug arguments when mixed; the argument strings are exactly
  `"--debug-docked"` and `"--debug-docked-quiet"`. Depends on T017
- [x] T019 [US1] On device, record quickstart checks 5–6 in
  `specs/025-loop-main-screen-channel/quickstart.md`: `./Scripts/build-instrumented.sh both`;
  launch the macOS app with `open -n <app> --args --debug-docked` and the iOS simulator app
  likewise — the screen appears over the surface within 0.25 s of launch (check 5, SC-001, the
  launch edge case); order the ship to fly and watch the speed update at roughly 1 Hz while it
  accelerates and turn — and stop entirely once the speed is constant — while the hold rows never
  re-render (check 6, FR-004); relaunched without the argument, no screen appears (C30). Depends
  on T016–T018

**Checkpoint**: the channel is live — a screen opened by the logic layer shows live data at the
cadence, and no publish happens without a change.

---

## Phase 4: User Story 2 — Leave reaches the simulation; the screen closes because the state says so (Priority: P2)

**Goal**: the return half of the one-way flow — the leave intent's application proven at the
frame-boundary drain, its log line written after the stretch, and the screen closing only when the
published snapshot says so (FR-008–FR-011, SC-002). The application handler itself landed with the
case in T005 (Phase 2), so the switch stays exhaustive from the start; this story delivers its
validation, its log line and the on-device round trip.

**Independent Test**: `swift test --build-system swiftbuild` (T021's transition boundaries, check
4's leave cases); quickstart check 7 on the instrumented build — the log names the applied leave,
the close follows it, `eventallocs=` covers its frame.

### Implementation for User Story 2

- [x] T020 [US2] In `Sources/SwiftSkyPlatform/FrameLoop.swift`: the drain's `screenLeaveRequested`
  handler landed with the case in T005 (`state.closeScreen()`, C23, FR-009 — kept there so the
  switch stays exhaustive from Phase 2 on); here, under `#if SWIFTSKY_INSTRUMENTATION`, note the
  applied intent in the drain and write one `screen leave applied` line in
  `writePendingLogLines()` — subsystem `com.swiftsky.app`, category `frame`, written after the
  counted stretch exactly as the order lines are (C25, FR-010, OrderLogLine's
  note-here-write-after shape; the line carries no data, so a pending flag suffices — no
  `OrderLogLine`-sized struct needed, R8). The frame that applied the intent publishes the
  closed state on that same callback through the T013 check (C24 — the round trip closes the
  screen, never the button). Depends on T013, T005

### Tests for User Story 2

- [x] T021 [P] [US2] Extend `Tests/SwiftSkySimulationTests/ScreenStateTests.swift` with the
  leave-application boundaries (C18, check 4): a leave applied to an open state — the whole state's
  bits before and after differ only in the screen-state bit, the ship, order, autopilot and hold
  bit-identical (FR-009's "nothing else"); a leave applied to a closed state — every bit identical
  (idempotence at the boundary). These pin the mapping the drain calls (C23)
- [x] T022 [US2] On device, record quickstart checks 7–8 in
  `specs/025-loop-main-screen-channel/quickstart.md`: with `--debug-docked`, press Leave — the
  screen closes and the log shows `screen leave applied` exactly once, the covering frame summary
  reporting it under `eventallocs=` (check 7, SC-002, FR-010); double-press Leave rapidly and order
  a move while a leave is in flight — the screen closes once, the order flies exactly as before,
  no stuck state (check 8, FR-009, C23); hide the macOS window with the screen open and show it
  again — the screen is unchanged on return (no frames ran hidden, so nothing published), and a
  leave posted while hidden closes the screen on the first resumed frame (the paused loop still
  drains its queue on the 0.1 s turns, 012 R13 — the spec's paused-loop edge case); read the log
  with
  `/usr/bin/log show --last 1m --style compact --predicate 'subsystem == "com.swiftsky.app" AND category == "frame"'`
  (on the simulator: `xcrun simctl spawn <udid> log stream`). Depends on T019, T020, T021

**Checkpoint**: intents reach the simulation through the one queue; the screen closes only when the
state says so — both directions of the mechanism proven end to end.

---

## Phase 5: User Story 3 — VoiceOver reaches the screen, not the surface beneath it (Priority: P3)

**Goal**: the surface hidden from assistive technology while a screen is open and restored after,
through a pure mapping applied at the representable level (FR-014, C32–C33, SC-006).

**Independent Test**: `swift test --build-system swiftbuild` (the mapping's suite, check 4);
quickstart check 12 — VoiceOver and the Accessibility Inspector on both platforms.

### Implementation for User Story 3

- [x] T023 [P] [US3] In `Sources/SwiftSkyPlatform/MetalSurfaceRepresentable.swift` (the one file
  the contract names, C32–C33): the pure mapping `surfaceHidden(screenOpen: Bool) -> Bool` — true
  while open, false while closed — plus `Tests/SwiftSkyPlatformTests/SurfaceAccessibilityTests.swift`
  covering both branches and the rule that the mapping is the only input (the surface's 001 FR-009
  label and traits never change — FR-014)
- [x] T024 [US3] In `Sources/SwiftSkyPlatform/MetalSurfaceRepresentable.swift`: `MetalSurface` gains
  the model's open state as a plain input; `GameSurfaceView`'s body passes it (the body already
  re-evaluates only on an open-state change, C16); `updateUIView` sets
  `view.accessibilityElementsHidden = surfaceHidden(…)` and `updateNSView` calls
  `view.setAccessibilityElementsHidden(…)` — the platform's own spellings, applied at the
  representable level to `MetalSurfaceView`, today's accessibility element
  (MetalSurfaceView.swift:83–87) (C32, R11). Depends on T023
- [x] T025 [US3] On device, record quickstart check 12 in
  `specs/025-loop-main-screen-channel/quickstart.md`: with the screen open, VoiceOver (iOS
  simulator and macOS, or the Accessibility Inspector) reaches the screen's labelled elements and
  not the surface; after Leave, the surface's 001 FR-009 description is reachable again; a Dynamic
  Type change while open relayouts the screen once per change, never per publish (SC-006, FR-014,
  the recorded-outcome requirement of Principle II's visual exemption). Depends on T022, T024

**Checkpoint**: the surface's accessibility swaps exactly with the open state, driven by a tested
pure mapping.

---

## Phase 6: User Story 4 — The hot path does not pay for the screen (Priority: P4)

**Goal**: the before/after evidence (Principle III): `allocs=0` on frames without input on both
platforms, main-thread figures matching the baseline with the screen open and unchanged, and the
A/B isolation the quiet argument exists for (FR-006, FR-015, SC-003, SC-004).

**Independent Test**: quickstart checks 9–11 and 13 — the instrumented build's summaries, compared
against T001's recorded baseline under the same conditions.

- [ ] T026 [US4] Run quickstart checks 9–10 and record the evidence in
  `specs/025-loop-main-screen-channel/quickstart.md`: by 011's "the method"
  (specs/011-draw-allocation-counter/quickstart.md), 60 s runs on the instrumented build, macOS and
  the iOS simulator, in three configurations — screen closed, open with `--debug-docked` and the
  ship at rest, open while flying — comparing against T001's baseline figures under the same
  conditions (same platform, build mode, workload, method — recorded with the figures, Principle
  III): `allocs=0` on frames without input everywhere (the leave frame under `eventallocs=`),
  011's check 25 still PASS on both platforms, steady-state `mainworst` with the open static screen
  matching the screen-closed baseline, no publish-caused stretch over one frame interval outside
  user interaction, no 200 ms-class idle stretch, the launch burst confined to the first summary
  (SC-003, SC-004). Depends on T019, T022
- [ ] T027 [US4] Run quickstart checks 11 and 13 and record the evidence: `--debug-docked-quiet`
  — the screen shown, the channel fully suppressed, 60 s of baseline-matching `mainworst` figures
  (the A/B isolation, FR-012, SC-004); then the macOS live-resize drag with the screen open per
  012's procedure (specs/012-main-thread-stall-probe/quickstart.md) — the app's own code under 5 %
  of the main thread's busy samples during the drag (001 SC-016, FR-015). Depends on T026

**Checkpoint**: the channel's cost is measured and zero on the counted path, on both platforms,
with its conditions recorded.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [ ] T028 [P] Update `specs/001-metal-app-shell/contracts/frame-loop.md`: append the publish step
  to the normative sequence — once per frame, after the counted stretch (after the pending log
  lines), unconditional on the frame's outcome, feeding the channel the frame's step-3 timestamp —
  beside 024's already-appended step 4d, so 001's contract stays accurate (plan, Project
  Structure). Nothing else in any other spec's contracts changes
- [ ] T029 [P] Update `CLAUDE.md`: add spec 025 to the "Built so far" paragraph (the loop-to-main
  snapshot channel — change-driven, ≤ 1 Hz data, prompt open/close, per-field model; the leave
  intent as a `SurfaceEvent` case; the screen state in the simulation; the surface hidden from
  VoiceOver while a screen is open; `--debug-docked` and `--debug-docked-quiet` in instrumented
  builds) and add `ScreenSnapshot`/`ScreenChannel`/`ScreenModel` and `Screens/` to Key locations
- [ ] T030 Run `./Scripts/verify.sh`, then `swift test --build-system swiftbuild` 10 times in a row
  (quickstart checks 1–2): all existing and new tests pass, 10 identical passes, no `warning:`
  lines, the Release-instrumentation check passes — which also proves check 14: neither argument
  name nor any verification-screen string exists in plain Release (FR-012); complete the evidence
  table in `specs/025-loop-main-screen-channel/quickstart.md` with the observed results, naming
  every check actually run and marking any unrun check as unverified. Depends on T019–T027
- [ ] T031 Mark `.tickets/92.yaml` `status: done`. Depends on T030

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (T001–T002)** → **Foundational (T003–T012)** → stories.
- The foundational shapes land as one stroke: T006 lands first among the new values (T007 and T008
  both name its type); T005 needs T003 (its drain handler calls `closeScreen()`) and touches
  `FrameLoop.swift`, so it is not parallel with the type-only tasks; T004 needs T003; each test
  file (T009–T012) needs its type and lands beside it, so the suites pin the contracts before any
  wiring exists.
- **US1 (T013–T019)** needs the foundation; within it, T013 defines the loop's new construction
  signature, T014 passes it, T015 can run in parallel from T003 onward, T016 needs T014 and T015,
  T017 needs T013/T014/T016, T018 needs T017, T019 needs T016–T018.
- **US2 (T020–T022)** needs T013 (the publish check closes the round trip) and T005 (the
  application handler); T021 is independent of T020 (different files); T022 needs T019's screen
  on device plus T020/T021.
- **US3 (T023–T025)** needs only the foundation until T024 wires it (T024 needs T023 and the
  US1 overlay's open state); T025 needs T022's Leave on device.
- **US4 (T026–T027)** needs the stories complete enough to measure: T026 needs T019 and T022;
  T027 needs T026.
- **Polish (T028–T031)** last; T028 and T029 are independent of everything else and may run at any
  point after their anchors exist.

### Within each story

- Tests are written against the contracts and pass once the implementation lands (Principle II
  recommends test-first, does not mandate; 023's precedent). If a test fails, fix the
  implementation, not the test.
- Within US1: the loop wiring (T013) before the host wiring (T014), the screen (T016) after its
  strings (T015) and its model/names (T014), the arguments (T017) after the screen exists.

### Parallel opportunities

- T004 and T006 in parallel once T003 lands; T007 and T008 in parallel once T006 lands (different
  files, both naming its type); T005 after T003 (it touches `FrameLoop.swift`, unlike the rest).
- T009, T010, T011 and T012 in parallel (four different test files) once their types exist.
- T015 alongside T013/T014; T021 alongside T020; T023 anytime after Phase 2.
- T028 and T029 alongside any later phase.

## Parallel Example

```text
After T003:  T004 (StateBits.swift) | T006 (ScreenSnapshot.swift) | T005 (SurfaceEvent.swift + the
             drain handler in FrameLoop.swift)
After T006:  T007 (ScreenChannel.swift) | T008 (ScreenModel.swift)
After Phase 2: T009 | T010 | T011 | T012 (four test files) — and T013 (FrameLoop.swift), T015 (UserFacingText)
After T014:  T016 (Screens/VerificationScreen.swift)
After T017:  T018 (DebugDockedOptionTests.swift) | T021 (ScreenStateTests.swift) | T023 (accessibility mapping)
Any time:     T028 (001 frame-loop contract) | T029 (CLAUDE.md)
```

## Implementation Strategy

### MVP first (User Story 1)

1. T001–T002 (baseline green, anchors reconciled) → T003–T012 (the shapes and their suites) →
   T013–T019 (the channel wired, the screen shown, live data at the cadence).
2. **Stop and validate**: `swift test --build-system swiftbuild` passes with the five new suites;
   the instrumented build shows the screen opening at launch and updating while flying. The
   mechanism exists end to end — Leave is present but inert until US2 applies it.

### Incremental delivery

1. + US2 (T020–T022): intents reach the simulation and the screen closes from the state (SC-002).
2. + US3 (T023–T025): VoiceOver reaches the screen, not the surface (SC-006).
3. + US4 (T026–T027): the cost measured and zero on the counted path (SC-003, SC-004).
4. + Polish (T028–T031): contracts, docs, the ten-pass run and the ticket; all evidence recorded.

## Notes

- [P] tasks touch different files with no dependency on an incomplete task.
- The rendering layer (`Sources/SwiftSkyRendering/`) is completely untouched — the channel draws
  nothing, and the world is unaware a screen exists (plan, Structure Decision).
- `Scripts/verify.sh`, `Scripts/build-instrumented.sh` and `Package.swift` do not change; the new
  suites join the existing targets and the existing command.
- The bundle order matters only at the reconciliation points named in T002: SKY-49 lands before
  this feature (its step 4d and `Setup.launchSystem` exist when these tasks start); SKY-50/51/53
  land after and plug in beside these files (C19's seam, C27's repoint note) — no task here blocks
  on them.
- Commit after each phase; stop at any checkpoint to validate a story independently.
