# Tasks: The Docked Screen

**Input**: Design documents from `/specs/027-docked-screen/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/docked-screen.md,
contracts/snapshot-and-model.md, contracts/intents-and-verification.md, quickstart.md — plus the
bundle's landed siblings: specs/024 (star system), specs/025 (channel), specs/026 (docking), which
this feature builds on and whose final specs are quoted throughout.

**Tests**: Required. SC-004 and Principle II ask for headless tests of the visibility rule, the
title format and fallback, the Trade-at-station derivation, the composed leave→undock transition
(with specs/026 FR-009's exact postconditions), the market intent's interim no-op and the debug
arguments' parsing (contracts, quickstart checks 3–6). The view's visual, VoiceOver, Dynamic Type
and Split View behaviour is visual/platform: exempt from unit tests, validated by the quickstart's
manual checks with observed outcomes recorded (constitution II's exemption path).

**Organization**: tasks are grouped by user story (US1–US5, spec.md's priorities), so that each
story can be implemented and validated on its own.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: which user story the task belongs to (US1–US5)
- Paths are relative to the repository root. `R<n>` refers to research.md, `C<n>` /
  `S<n>`–`M<n>` / `L<n>`–`D<n>` to the contracts/, `check <n>` to quickstart.md.

## Path Conventions

- The screen is `Sources/SwiftSkyPlatform/Screens/DockedScreen.swift` (new) — the only place
  001 FR-007a allows it and the only place 001 check 41's audit looks. It is hosted by
  `Sources/SwiftSkyPlatform/GameSurfaceView.swift`.
- The intents are `Sources/SwiftSkyPlatform/SurfaceEvent.swift` (`leave` already exists from
  specs/025; this feature adds `openMarketRequested`) and the frame loop's drain in
  `Sources/SwiftSkyPlatform/FrameLoop.swift`; the strings are
  `Sources/SwiftSkyPlatform/UserFacingText.swift` + `Resources/Localizable.xcstrings`.
- **Sibling artifacts are named by their contracts, not by invented paths**: specs/025's snapshot
  type, screen model, verification screen and applied-intent log line, specs/026's docked state
  and undock operation, and specs/024's body name/kind accessors landed with the siblings' own
  tasks on this branch. Task T002 pins their actual file paths before anything else changes; the
  contract references (`S1–S6`, `M1–M3`, `L1–L5`, `D1–D4`) hold regardless of the names.
- Tests live where the suites they extend already live: `Tests/SwiftSkyPlatformTests/` (the
  derivations, the model application, the arguments) and `Tests/SwiftSkySimulationTests/` (the
  composed transition, beside specs/026's undock tests).
- `Scripts/verify.sh`, `Scripts/build-instrumented.sh` and `Package.swift` do NOT change (plan,
  Scale/Scope). `swift test` builds Debug, which carries `SWIFTSKY_INSTRUMENTATION`, so the
  argument tests run headless.

---

## Phase 1: Setup

- [x] T001 Run `./Scripts/verify.sh` on the branch before any change and note the baseline: the
  full suite passes (including the siblings' 024/025/026 tests), no `warning:` lines, the
  Release-instrumentation check passes — the before-figure for quickstart check 1, and the
  "before" half of check 16's performance comparison (record the closed-screen idle figures now,
  SC-003's comparable conditions, R9)
- [x] T002 [P] **Reconciliation — pin the sibling artifacts by reading the landed code** (the
  bundle implements 024 → 025 → 026 before this feature): locate and record the actual file
  paths of (a) specs/025's snapshot type and its build/compare site, (b) specs/025's screen model
  and its per-field application, (c) specs/025's verification screen in
  `Sources/SwiftSkyPlatform/Screens/`, (d) specs/025's `leave` case, its drain apply and the
  applied-intent log line, (e) specs/025's `--debug-docked`/`--debug-docked-quiet` parsing and
  its initial condition, (f) specs/026's docked state on the simulation state and its undock
  operation, (g) specs/024's body display-name and kind accessors. Write the pinned paths beside
  the tasks below and verify them against contracts (`S1–S6`, `M1–M3`, `L1–L5`, `D1–D4`) and
  specs/026 FR-007/FR-009; if a sibling's shape differs from the contract's reading, reconcile
  per plan.md's Complexity Tracking row 4 (research R5) — the contracts' guarantees are the
  authority, not the names. No product change in this task.

  **T002 — pinned sibling artifacts** (read from the landed code at HEAD `3cbc818`, 2026-12-14):

  - **(a) 025's snapshot type**: `ScreenSnapshot` — `Sources/SwiftSkyPlatform/ScreenSnapshot.swift`
    (fields `screenOpen`, `shipSpeed`, `hold`; built from the state's latest tick by
    `init(state: SimulationState)`). Build/compare site: the candidate is built in
    `FrameLoop.publishScreenSnapshot()` (`Sources/SwiftSkyPlatform/FrameLoop.swift:461`,
    `candidate: { ScreenSnapshot(state: state) }`); the compare/publish decision is
    `ScreenChannel.decide(stateOpen:candidate:timestamp:)` —
    `Sources/SwiftSkyPlatform/ScreenChannel.swift:61` (S3's build/compare site).
  - **(b) 025's screen model**: `ScreenModel` — `Sources/SwiftSkyPlatform/ScreenModel.swift`
    (properties `isOpen`, `shipSpeed`, `holdCapacity`, `holdCommodityCount`, `holdTons`); the
    per-field application is `apply(_:sequence:)` — `ScreenModel.swift:59` (M1–M3's site).
  - **(c) 025's verification screen**: `Sources/SwiftSkyPlatform/Screens/VerificationScreen.swift`
    (the whole file under `#if SWIFTSKY_INSTRUMENTATION`, D4's retirement target).
  - **(d) 025's `leave` case**: `SurfaceEvent.screenLeaveRequested` —
    `Sources/SwiftSkyPlatform/SurfaceEvent.swift:54` (bare case, no payload, L1's shape). Drain
    apply: `case .screenLeaveRequested:` in `FrameLoop.applyPendingEvents` —
    `Sources/SwiftSkyPlatform/FrameLoop.swift:396–407`, calling `state.closeScreen()` — the
    leave-apply site T015 composes with 026's undock. Applied-intent log line:
    `Instrumentation.recordScreenLeaveApplied()` —
    `Sources/SwiftSkyPlatform/Instrumentation.swift:316` (`screen leave applied`), noted via
    `pendingScreenLeave` (`FrameLoop.swift:145`) and written only when the leave closed the screen.
  - **(e) 025's `--debug-docked`/`--debug-docked-quiet` parsing**: `DebugDockedOption` —
    `Sources/SwiftSkyPlatform/GameSurfaceView.swift:492–499` (argument strings
    `--debug-docked` / `--debug-docked-quiet`), parsed at `GameSurfaceView.swift:256` inside
    `#if SWIFTSKY_INSTRUMENTATION` (D3). Initial condition: the loop's
    `SimulationState(screenOpen: initiallyOpenScreen)` — `FrameLoop.swift:209`, with the quiet
    twin's channel suppression at `FrameLoop.swift:281` (D2).
  - **(f) 026's docked state**: `SimulationState.docked: DockTarget?` —
    `Sources/SwiftSkySimulation/SimulationState.swift:52` (`DockTarget` in
    `Sources/SwiftSkySimulation/Docking.swift:32`). Undock operation: `SimulationState.undock()`
    — `SimulationState.swift:129`, placement by `Docking.undockPlacement(ship:target:)` —
    `Docking.swift:132` (FR-009's postconditions).
  - **(g) 024's body accessors**: `StarSystemBody.name` (display name) and `StarSystemBody.kind:
    BodyKind` — `Sources/SwiftSkySimulation/StarSystem.swift:47`, `:49`; `BodyKind`
    (`.star`/`.planet`/`.station`) — `StarSystem.swift:16`.

  **Reconciliation**: exactly one naming divergence — the contracts and tasks call 025's case
  "`leave`"; the landed case is `screenLeaveRequested` (025 FR-010's own C21 naming). Its shape
  and guarantees match the contracts exactly (bare, no payload; drain-applied `closeScreen()`
  transition; applied-intent line only on an actual close), so per plan.md's Complexity Tracking
  row 4 nothing changes: T006/T015/T016 wire `screenLeaveRequested`, and T014's tests name it.
  Every other artifact matches its contract reading (S1–S6/M1–M3 against the snapshot/model
  shapes; L1–L5 against the drain and log line; D1–D4 against the argument and the verification
  screen; 026 FR-007/FR-009 against `docked`/`undock()`'s documented postconditions).

**Checkpoint**: the branch is green, the baseline recorded, and every sibling artifact this
feature touches has a pinned path.

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: the data and plumbing the screen consumes — the snapshot's docked-screen fields,
the model's properties, the market intent's case, the argument's docked semantics, the strings —
landed as one stroke that keeps the product compiling (research R2, R4, R6; plan, Structure).

**⚠️ CRITICAL**: no user story work can begin until this phase is complete — the story tests name
these shapes.

- [x] T003 Extend specs/025's snapshot type (path from T002) with the docked screen's fields
  (S1–S3, R2): the docked flag (the screen's open state — specs/026's docked state as one bit),
  the docked body's display name (specs/024's validated data, carried as a shared string value so
  build and compare allocate nothing, S3), and the docked body's kind (specs/024's enum). Build
  from the state's latest tick, as 025 FR-001 requires. **Remove the verification screen's
  fields** — the ship's speed and the hold's rows and capacity (R2, R6; contracts,
  "What retires") — updating 025's existing snapshot tests in place so they keep pinning the
  change-and-cadence decision (specs/025 FR-003–FR-005) with the new fields; the publish rules
  themselves change nowhere. Depends on T002
- [x] T004 Extend specs/025's screen model (path from T002) with one stored property per new
  field — `isDocked`, `dockedBodyName`, `dockedBodyKind` (M1–M3) — and remove the speed/hold
  properties; applying a published snapshot writes only the changed properties (specs/025
  FR-007's per-field rule); SwiftUI shows and hides the screen only from `isDocked`. Update 025's
  existing model-application tests to the new fields, keeping their per-field guarantees. Depends
  on T003
- [x] T005 Retire specs/025's verification screen (delete its file from
  `Sources/SwiftSkyPlatform/Screens/`, path from T002): its readers went with T003/T004, and
  this spec's FR-011 points `--debug-docked` at the real screen "rather than adding a second
  one" (R6, D4). The host's open-state wiring stays; nothing is shown while docked until US1's
  layer lands. Depends on T003, T004
- [x] T006 In `Sources/SwiftSkyPlatform/SurfaceEvent.swift` and the drain in
  `Sources/SwiftSkyPlatform/FrameLoop.swift`: add the `openMarketRequested` case — bare, no
  payload (T3, R4) — and handle it at the frame-boundary drain as a **logged no-op**: the state
  is bit-for-bit unchanged and the applied-intent log line (specs/025 FR-010's mechanism, path
  from T002) is written for it in Debug and instrumented Release builds, outside the counted
  stretch (T2). specs/028's tasks later replace the no-op with the market-open transition
  (specs/028 FR-012); nothing here pre-builds it (Principle V). Depends on T002
- [x] T007 Re-point the `--debug-docked` argument (parsing site from T002, instrumented builds
  only, specs/025 FR-012's exclusion unchanged): the simulation **starts** docked — specs/026's
  docked-state transition applied at the dockable body nearest the ship's launch position,
  bypassing only specs/026's docking condition, never the channel (D1, R6, FR-011). Its tests
  land with US1 (T010); `--debug-docked-quiet` keeps its meaning exactly (publishing suppressed,
  D2). Depends on T002
- [x] T008 [P] Add the screen's strings per SKY-15's rule — a catalog key and a member, no
  `defaultValue` — in `Sources/SwiftSkyPlatform/UserFacingText.swift` and
  `Sources/SwiftSkyPlatform/Resources/Localizable.xcstrings`: `docked.title` ("Docked at %@", the
  format precedent is `failure.shipImageUnavailable`'s `String(format:)` member), a
  `dockedTitle(_ name: String)` member and `docked.titleFallback` ("Docked"), `docked.leave`
  ("Leave"), `docked.trade` ("Trade"), and the accessibility labels for the title and both
  actions (R7)

**Checkpoint**: `swift build --build-system swiftbuild` succeeds and `swift test` compiles;
nothing user-visible changed yet — the channel carries the docked screen's fields, the market
intent rides the queue, the argument docks at launch, and the strings wait for their reader.

---

## Phase 3: User Story 1 — Docking opens a screen that says where you are (Priority: P1) 🎯 MVP

**Goal**: the screen itself — a conditional opaque layer over the surface naming the docked
body, with input isolation structural (C1–C4, C9, R1, R8).

**Independent Test**: `swift test --build-system swiftbuild` — the derivation and argument suites
cover quickstart checks 3 and 6; on device, `--debug-docked` shows the screen naming the body and
no tap on it ever logs an `order` line (checks 8, 9).

### Tests for User Story 1

- [x] T009 [P] [US1] Create `Tests/SwiftSkyPlatformTests/DockedScreenTests.swift` (check 3): the
  screen is visible ⇔ `isDocked` — true shows, false does not, any sequence of applied snapshots
  tracks the latest (C1, M1, FR-002); the title derivation formats "Docked at %@" with the
  snapshot's name and falls back to "Docked" alone for an empty or absent name (C4, FR-004) —
  boundary cases: the empty string and the absent name, the contract's two; the per-field
  application writes only the changed property (M2). Written against the contracts; if one
  fails, fix the implementation, not the test
- [x] T010 [P] [US1] Create `Tests/SwiftSkyPlatformTests/DebugDockedOptionTests.swift` (check 6,
  D1–D3, the `DebugWorldGridOptionTests` precedent): `--debug-docked` starts the simulation docked at the
  dockable body **nearest the launch position** — a crafted system with the planet at the origin
  docks there; a crafted system with a station nearer than the planet docks at the station;
  `--debug-docked-quiet` shows the screen with publishing suppressed; the argument strings are
  exactly `--debug-docked` / `--debug-docked-quiet`. The exclusion — neither existing outside
  the instrumentation conditional (D3) — is proven structurally, not in a unit test: quickstart
  check 7d's grep (T023) and check 17's plain-Release launch (T020)

### Implementation for User Story 1

- [x] T011 [US1] Create `Sources/SwiftSkyPlatform/Screens/DockedScreen.swift` (C1–C4, C9, R1,
  R7): a SwiftUI view reading only the screen model and the intent poster (no `Timer`, no clock,
  no tick counter, no direct simulation/loop/renderer reference, FR-007); the opaque full-scene
  layer content with the title from `dockedTitle(_:)`/the fallback member; no animation or
  transition anywhere (C13). The actions' buttons land with their stories (US2 T016, US3 T019);
  the accessibility mechanics land with US4 (T021)
- [x] T012 [US1] Host it in `Sources/SwiftSkyPlatform/GameSurfaceView.swift` (C1, C2, R1):
  `if screenModel.isDocked { DockedScreen(model:poster:) }` as a plain conditional layer over
  the Metal view — never a modal presentation, no presentation state of its own (FR-002); the
  layer is the input isolation (C9, R8) — no filtering code; the surface's VoiceOver-hiding is
  specs/025's existing flag driven by the same model state (C3's premise, FR-003). Depends on
  T003, T004, T008, T011
- [x] T013 [US1] On device, both platforms, run the open-screen half of quickstart check 8 and
  check 9 in full, recording the evidence in `specs/027-docked-screen/quickstart.md` (check 8's
  Leave/Escape/log half lands with US2 and is run in full by T017): instrumented build with
  `--debug-docked` — the screen appears at launch naming the nearest dockable body (the planet at
  the origin, R6); taps and clicks on the screen's background and title produce **no** `order`
  log line — the isolation holds (C9); the surface's 001 FR-009 label is back after the screen
  closes (quit and relaunch to close, until US2's Leave lands). Depends on T009, T010, T012

**Checkpoint**: `swift test` passes with the derivation and argument suites; on device the
screen visibly appears on docking and names the body — the MVP.

---

## Phase 4: User Story 2 — Leave closes the screen and hands back the sky (Priority: P2)

**Goal**: the Leave action posts 025's `leave` intent; its apply is the composed transition —
specs/026's undock operation — and the screen closes only when the publish says so (C7, C8,
C10, L1–L5, R4, R5).

**Independent Test**: `swift test` — the composed-transition suite covers check 4; on device,
Leave (and Escape on macOS) closes the screen with the ship outside the zone at rest and the
`docked`/undock/intent log lines present (check 8, SC-001).

### Tests for User Story 2

- [x] T014 [P] [US2] Create `Tests/SwiftSkySimulationTests/LeaveUndockTransitionTests.swift`,
  beside specs/026's undock tests (check 4, L2, L3, R5): given the ship docked at a body (docking radius
  r, docked at position p, including the docked-at-centre case), applying `leave` yields
  **specs/026 FR-009's postconditions** — placed on the ray from the body's centre through p at
  distance r + 1, velocity and rate of turn exactly zero, heading unchanged, docked state
  cleared, **no order created** — and the screen state is closed; applying `leave` while not
  docked changes nothing (bit-for-bit state comparison, 026's no-op, L3). Boundary: a ship docked
  exactly at the body's centre undocks along its heading (026 FR-009's degenerate rule)

### Implementation for User Story 2

- [x] T015 [US2] Wire the composed transition in the logic layer (leave-apply site from T002,
  R5, plan Complexity Tracking row 4): applying `leave` calls the same undock operation a new
  order triggers (specs/026 FR-004/FR-009), replacing the bare screen-state close specs/025
  shipped when no docking existed; the docked state *is* the screen state (specs/026 Key
  Entities), so one transition clears both; the applied-intent log line still writes (L5). Update
  specs/025's leave tests if they pinned the bare close (their state postconditions now include
  the placement — the reconciliation plan.md Complexity row 4 records). Depends on T014
- [x] T016 [US2] The Leave action in `Sources/SwiftSkyPlatform/Screens/DockedScreen.swift`
  (C7, C8, C10, L1): a button labelled with the `docked.leave` member that posts `leave` through
  the poster and does **nothing else** — no optimistic hide, no local state; on macOS it carries
  the Escape keyboard shortcut (C10, R7). Depends on T011, T015
- [x] T017 [US2] On device, both platforms, run quickstart check 8 fully and record the
  evidence: with `--debug-docked`, Leave closes the screen when the publish arrives and the ship
  sits just outside the docking radius at rest (SC-001); pressing Leave twice posts twice and
  the second applies as 026's no-op (L3); Escape closes it via Leave on macOS; the log shows
  026 FR-013's `docked` line, the applied-intent line and the undock placement. Depends on T016

**Checkpoint**: dock → see → leave works end to end on both platforms; the transition is pinned
headlessly at its exact bounds.

---

## Phase 5: User Story 3 — Trade names the way into the market (Priority: P3)

**Goal**: the Trade entry — offered only at stations (specs/028's delegated decision, R3) —
posts `openMarketRequested`, wired end-to-end as a logged no-op until specs/028 lands (T1–T4,
C5, C6).

**Independent Test**: `swift test` — the derivation and no-op-apply suites cover checks 3 and
5; on device, a real dock at a station shows Trade and its press logs the applied intent, and a
real dock at a planet shows no Trade at all (checks 10, 11).

### Tests for User Story 3

- [x] T018 [P] [US3] Create `Tests/SwiftSkyPlatformTests/TradeEntryTests.swift` (checks 3 and 5,
  C5, C6, T1–T2): the entry is offered ⇔ the published kind is station — a planet kind offers nothing,
  a station kind offers it, and the visibility follows an applied snapshot change with no local
  decision (C6, M2); applying `openMarketRequested` changes no state (bit-for-bit) — the interim
  no-op (T2); the case carries no payload (T3)

### Implementation for User Story 3

- [x] T019 [US3] The Trade entry in `Sources/SwiftSkyPlatform/Screens/DockedScreen.swift`
  (C5, C6, T1, R3): shown iff the model's `dockedBodyKind` is station — the derivation, never a
  local choice; a button labelled with the `docked.trade` member that posts
  `openMarketRequested` through the poster and does nothing else; the entry appears and
  disappears only because the snapshot says so (the user's 2026-12-14 present-and-enabled
  decision holds wherever a market exists). Depends on T011, T018
- [x] T020 [US3] On device, both platforms, run quickstart checks 10, 11 and 17 and record the
  evidence: dock for real at a **station** (tap it; specs/026) — the screen names the station,
  Trade is present and enabled, pressing it logs the applied intent (a no-op until specs/028,
  T2) and changes nothing on screen, Leave then closes and the ship is outside the zone; dock
  for real at a **planet** — the screen names the planet and offers Leave alone, no Trade entry
  (R3); then check 17 in plain Release — `--debug-docked` on the command line does nothing (no
  screen at launch), and a real dock still opens the screen: the screen is a shipping feature,
  only the debug argument is instrumented (FR-011, FR-001, D3). Depends on T019, T017 (Leave
  needed to leave the station case)

**Checkpoint**: the seam specs/028 plugs into exists and is proven at both of its body kinds;
the market's handshake is wired before its screen exists.

---

## Phase 6: User Story 4 — The screen works for every player, on both platforms (Priority: P3)

**Goal**: Principle IV met — VoiceOver labels and reading order, assistive focus moved to the
title on open, Dynamic Type through AX5, Split View to one-third, Reduce Motion with nothing to
reduce (C3, C10–C13, R7).

**Independent Test**: quickstart checks 12–15 on both platforms, observed outcomes recorded
(SC-002) — the view's behaviour is visual/platform, so the quickstart is the validator
(constitution II).

### Implementation for User Story 4

- [x] T021 [US4] Accessibility mechanics in `Sources/SwiftSkyPlatform/Screens/DockedScreen.swift`
  (C3, C11, R7): VoiceOver labels for every element from the catalog members (T008), in the
  visual order the layout gives — this spec fixes no element sequence; assistive focus moved to
  the title when the layer appears (the focus state set as the layer enters, landing on the
  title) so the open is announced rather than silent; platform-default text styles for Dynamic
  Type (no fixed sizes); sufficient contrast from platform-standard controls, nothing conveyed
  by colour alone. Depends on T011, T016, T019
- [x] T022 [US4] Run quickstart checks 12–15 on both platforms and record the evidence in
  `specs/027-docked-screen/quickstart.md` (SC-002): VoiceOver / Accessibility Inspector — focus
  moves to the title on open, every element labelled in reading order, the surface unreachable
  while open and its 001 FR-009 label back after Leave (check 12); Dynamic Type at the largest
  accessibility size — wraps, nothing truncated or clipped, the actions usable, one relayout per
  size change and none per publish (check 13); iPad Split View at one-third width, and a macOS
  live-resize drag with the screen open — fits, stays usable (check 14); Reduce Motion on —
  opening and closing identical to off, no animation exists (check 15). Depends on T021

**Checkpoint**: the screen is reachable, labelled and readable on both platforms at every size
— the ticket's done-when, verified with observed outcomes.

---

## Phase 7: User Story 5 — An open, idle screen costs nothing (Priority: P4)

**Goal**: the performance gate — no per-frame main-thread work while open and unchanged,
`allocs=0` on input-free frames, measured before/after under comparable conditions (FR-008,
SC-003, R9).

**Independent Test**: quickstart checks 7a–7d (structural) and 16 (measurement), the
before-figures from T001, evidence recorded with conditions and uncertainty (Principle III).

- [x] T023 [P] [US5] Structural evidence, quickstart checks 7a–7d, recorded in
  `specs/027-docked-screen/quickstart.md`: read `Sources/SwiftSkyPlatform/Screens/DockedScreen.swift`
  — source only under `Screens/`, reads only the model and the poster, no `Timer`/clock/tick
  counter, no `.animation`/transition, Leave carries the Escape shortcut (7a);
  `grep -rn "isDocked\|dockedBody" Sources/SwiftSkyPlatform/` — the model's docked properties
  are written only by the snapshot application, no second copy of docked state outside the
  logic layer (7b, FR-002, 001 FR-015); the catalog members carry no `defaultValue` (7c);
  `grep -rn "debug-docked" Sources/` — every hit inside `#if SWIFTSKY_INSTRUMENTATION` (7d,
  D3). Can run any time after T016
- [x] T024 [US5] Run quickstart check 16 (R9): instrumented build, both platforms, same machine
  and build mode, **before** (T001's baseline) and **after**: idle 30–40 s each of (a) screen
  closed, (b) `--debug-docked`, (c) `--debug-docked-quiet`; a docked session pressing Leave and
  Trade. Read `allocs=`, `eventallocs=`, `mainworst=`, `mainover=` and frame times from the
  frame summaries (`log stream` on macOS, `xcrun simctl spawn <udid> log stream` in the
  simulator). Expected: steady-state `mainworst` in (b)/(c) at SKY-91's 0.0 ms static-screen
  figure and no worse than (a) — (b) and (c) indistinguishable, a difference is a regression;
  `allocs=0` on frames without input everywhere; the intent frames under `eventallocs=`; frame
  times within budget; the first-layout burst once per launch, first summary only. The frame
  summaries tick throughout the docked idle runs — the simulation demonstrably keeps running at
  its fixed timestep while the screen is open, with no paused flag anywhere (FR-009, SC-003's
  premise, US5-2). Record the conditions and uncertainty with the figures (SC-003, FR-008).
  Depends on T017, T020, T022 (the screen's full behaviour exists to measure)

**Checkpoint**: the open screen's cost is measured and matches the spike's figure on both
platforms.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [x] T025 [P] Append a retirement note to `specs/025-loop-main-screen-channel/quickstart.md`
  (plan, Complexity Tracking row 3): its verification screen and its speed/hold snapshot fields
  retired with this feature (FR-011, R6), its recorded evidence stands as history, and the
  channel machinery and its tests are unchanged — so its checks that name the verification
  screen read correctly after the retirement. **Flagged: writes outside this spec directory —
  confirm with the bundle's owner before running.**
- [x] T026 [P] Update `CLAUDE.md`: add spec 027 to the "Built so far" paragraph (the docked
  screen: a SwiftUI management screen over the surface, visible ⇔ the published docked flag,
  Leave composed with 026's undock, Trade posting `openMarketRequested` — a no-op until specs/
  028 — and `--debug-docked` starting the simulation docked in instrumented builds) and add
  `Sources/SwiftSkyPlatform/Screens/DockedScreen.swift` and the new intent case to Key locations
- [x] T027 Run `./Scripts/verify.sh`, then `swift test --build-system swiftbuild` 10 times in a
  row (quickstart checks 1, 2): all existing and new tests pass, 10 identical passes, no
  `warning:` lines, the Release-instrumentation check passes; then compare the final diff
  against the spec's acceptance criteria (SC-001–SC-004, the FRs) and record in
  `specs/027-docked-screen/quickstart.md` which checks ran with their observed results —
  unrun checks identified as unverified, never reported as passing. Depends on T013–T024
- [x] T028 Mark `.tickets/51.yaml` `status: done`. Depends on T027

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (T001–T002)** → **Foundational (T003–T008)** → stories. T003 → T004 → T005 is one
  stroke (the fields' readers go with the fields); T006, T007 and T008 are independent of it and
  of each other.
- **US1 (T009–T013)** needs the foundation; T009/T010 are independent test files; T012 needs
  T011; T013 needs the story complete.
- **US2 (T014–T017)** needs US1's view (T011) and T015's composed transition for the device
  check; the transition tests (T014) need only the foundation.
- **US3 (T018–T020)** needs T011 and the foundation's intent case (T006); T020's station case
  also needs Leave (T017).
- **US4 (T021–T022)** needs the screen complete (T016, T019).
- **US5 (T023–T024)**: T023 can run any time after T016; T024 needs the full behaviour
  (T017, T020, T022).
- **Polish (T025–T028)** last; T025 and T026 are independent of everything else.

### Within each story

- Tests are written against the contracts and pass once the implementation lands (Principle II
  recommends test-first, does not mandate; 023's precedent). If a test fails, fix the
  implementation, not the test.
- The composed transition (T015) is the two specs' meeting point: its tests (T014) name
  specs/026 FR-009's postconditions exactly, at the boundary cases (docked at the centre, the
  double press, the racing press).

### Parallel opportunities

- T002 and T008 alongside each other in Setup/Foundational (T002 reads only).
- After T003: T004 sequential (same shape), but T006, T007, T008 in parallel (different files).
- After the foundation: T009 and T010 in parallel (different test files), then T014 and T018 in
  parallel once their stories start.
- T023 (structural read) alongside any story after T016; T025 and T026 alongside any phase.

## Parallel Example

```text
Setup:        T001 → T002 (baseline, then pin the sibling paths)
Foundation:   T003 → T004 → T005   |   T006 (SurfaceEvent/FrameLoop)   |
              T007 (argument)      |   T008 (UserFacingText/xcstrings)
After T012:   T009 (derivation tests) | T010 (argument tests) | T014 (transition tests, US2 start) |
              T018 (Trade tests, US3 start) | T023 (structural read, after T016)
Any time:     T025 (025 quickstart note) | T026 (CLAUDE.md)
```

## Implementation Strategy

### MVP first (User Story 1)

1. T001–T008 (the data, the intents, the argument, the strings) → T009–T013 (the screen appears
   and names the body, isolated from input).
2. **Stop and validate**: `swift test` passes with the derivation and argument suites; on
   device the screen appears on docking and no tap on it reaches the game (checks 3, 6, 8, 9).

### Incremental delivery

1. + US2 (T014–T017): Leave closes the screen through the composed undock — the dock-see-leave
   loop is playable (SC-001).
2. + US3 (T018–T020): the Trade seam exists at both body kinds (FR-006).
3. + US4 (T021–T022): the accessibility done-when is verified with observed outcomes (SC-002).
4. + US5 (T023–T024): the open screen's cost is measured at the spike's figure (SC-003).
5. + Polish (T025–T028): the sibling note, the docs, the final verification and the ticket.

## Notes

- [P] tasks touch different files with no dependency on an incomplete task.
- The rendering layer (`Sources/SwiftSkyRendering/`) is completely untouched — the screen is a
  platform-layer view over a surface that draws exactly as before, and the simulation keeps
  running while docked (SKY-95): no logic-layer tick rule changes anywhere in this feature.
- `Scripts/verify.sh`, `Scripts/build-instrumented.sh` and `Package.swift` do not change; the new
  tests join the existing targets and the existing command.
- Sibling reconciliation is T002's job, once, up front: the tasks name specs/025/026's artifacts
  by their contracts (S/M/L/D), and the plan's Complexity Tracking rows 3–4 record the three
  places this feature touches sibling-shipped code (the verification screen's retirement, the
  speed/hold fields' removal, the leave-apply composition) — all pre-authorized by the specs'
  own texts (specs/025's Overview, FR-011; specs/026's Clarifications).
- T025 writes outside this spec directory (specs/025's quickstart) and T026/T028 touch
  `CLAUDE.md` and `.tickets/51.yaml` — house precedent (023's T021, T022, T024); confirm with
  the bundle's owner if the branch's rules have changed since.
- Commit after each phase; stop at any checkpoint to validate a story independently.

> Orchestrator note (2026-12-14): T028 completed by moving SKY-51 to `in-review`
> (implemented, not merged — the bundle's shared PR is not pushed yet), matching SKY-49,
> SKY-92 and SKY-50; `done` arrives with the PR's merge.
