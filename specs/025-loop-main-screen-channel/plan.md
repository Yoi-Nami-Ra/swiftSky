# Implementation Plan: Loop-to-Main Screen Channel

**Branch**: `sky-49/model-a-star-system-with-planets-and` (the Phase-1 bundle's shared branch) | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/025-loop-main-screen-channel/spec.md`

## Summary

The general mechanism SKY-51's screens need, built once: data can finally cross between the frame
loop and the main thread, in both directions, one way each (Principle I). **Loop → main**: a small
`Sendable` **snapshot** — the screen's open state, the ship's speed, the cargo hold, the hold
embedded as the existing `CargoHold` value so building and comparing allocate nothing — published by
a pure **channel** value on the loop thread: change-driven (an equal snapshot is never published,
and a closed screen is not watched in detail at all), data publishes at most once per 1.0 s
(SKY-91's cadence), open-state changes published on the frame that applies them (decided
2026-12-14), each hop one `Task { @MainActor }` carrying a monotonic sequence number, and the whole
check running *after* the frame's counted stretch so 011's counter still reads `allocs=0` on frames
without input. **Main → loop**: `SurfaceEvent.screenLeaveRequested` — a bare case through the
existing queue, applied at the frame-boundary drain as `SimulationState.closeScreen()`, logged
after the stretch like the order lines. **Screen state** lives in the logic layer
(`SimulationState.screenOpen`), opened only as an initial condition, closed only by the applied
intent; SwiftUI shows and hides screens only from the published snapshot. The surface is hidden
from VoiceOver while a screen is open, driven by a pure mapping at the representable level. An
instrumented-builds-only **verification screen** (`--debug-docked`, `--debug-docked-quiet`) proves
the whole loop before SKY-51 builds the real docked screen on it.

**Technical approach** (decision record in [research.md](./research.md)):
- **The snapshot** (R2): three fields, `CargoHold` embedded — its `InlineArray<16, Int>` is already
  the bounded, heap-free row carrier FR-002 asks for; built from the frame's final state, never the
  drawn pose.
- **The channel** (R1, R3, R4): a pure value on the loop thread, checked once per frame *after*
  `sky_alloc_frame_end()` beside `writePendingLogLines()`, unconditional on the frame's outcome
  (events apply before the renderability guard, so a leave on a skipped frame still publishes);
  cadence against the frame's existing step-3 timestamp; a single `Bool` compare while the screen is
  closed on both sides.
- **The hop and its order** (R5): one `Task { @MainActor }` per publish with a `UInt64` sequence —
  unstructured tasks give no FIFO, so the model drops any sequence it has met or passed.
- **The model** (R6): `@MainActor @Observable`, created once in `buildSetup` (where `CommodityList`
  is already loaded once on main), carried on `Setup` into both the loop and the views;
  per-field compare-then-write so unchanged fields re-render nothing.
- **The state and the intent** (R7, R8): `SimulationState.screenOpen` + `closeScreen()` beside
  `setOrder(to:)`; a bare `SurfaceEvent` case applied in the existing drain, its log line noted in
  the stretch and written after it, `OrderLogLine`'s exact shape.
- **The screen, arguments and hiding** (R9, R10, R11): `Screens/VerificationScreen.swift` under
  `#if SWIFTSKY_INSTRUMENTATION`; both arguments parsed beside `DebugWorldGridOption`; quiet mode
  suppresses the channel and creates the model open (the one exception, measurement-only);
  `accessibilityElementsHidden`/`setAccessibilityElementsHidden` from the representable, driven by
  the model's open field through a pure mapping.

## Technical Context

**Language/Version**: Swift 6.4, Swift 6 language mode, strict concurrency (`@MainActor`,
`@Observable` from the `Observation` framework the platform layer already reaches through SwiftUI).
Unchanged.

**Primary Dependencies**: none new. No third-party package; the channel is platform-layer Swift
over the existing `SurfaceEvent` queue and the logic layer's `CargoHold`.

**Storage**: N/A.

**Testing**: Swift Testing, headless, in the existing `SwiftSkySimulationTests` and
`SwiftSkyPlatformTests` targets, run by `./Scripts/verify.sh` — the single checked-in command, wired
into CI as the required `verify` check (018), so it gates merges.

**Target Platform**: iOS 26+ and macOS 26+. The mechanism is shared by both; the ticket's platform
(macOS) leads the interactive evidence, both platforms carry the allocation evidence (FR-015).

**Project Type**: Cross-platform application with shared layer libraries and thin app targets.
Unchanged.

**Performance Goals**: 001's frame budget; `allocs=0` on frames without input on both platforms
(011's check 25); steady-state `mainworst` with an open, unchanged screen matching the screen-closed
baseline (SKY-91: 0.0 ms static, 0.4/0.1 ms closed baseline on the simulator); no publish-caused
busy stretch over one frame interval outside user interaction; no 200 ms-class idle stretch in any
configuration. Added per frame: one `Bool` compare while closed (the common case), one
heap-free snapshot build-and-compare while open, one `Task` per publish at most once a second — all
after the counted stretch.

**Constraints**:
- **One way each direction** (FR-011, C24): state flows out only as snapshot copies; intents flow
  back only as queue events; nothing on the main thread mutates simulation state.
- **Draw path unchanged** (FR-006, C10): the check and hop run after `sky_alloc_frame_end()`; the
  per-frame check allocates nothing; the hop allocates once per publish, never per frame.
- **Change-driven, cadenced, prompt on open/close** (FR-003–FR-005): equal snapshot → never; data →
  ≥ 1.0 s apart; open state → on the applying frame.
- **VoiceOver** (FR-014): the surface hidden while a screen is open, its 001 FR-009 label intact.
- **Visible output unchanged in plain Release** (FR-012): neither argument, nor the screen, nor its
  strings exist outside instrumented builds — `verify.sh`'s Release strings check enforces it.

**Scale/Scope**: 4 new source files (`ScreenSnapshot.swift`, `ScreenChannel.swift`,
`ScreenModel.swift`, `Screens/VerificationScreen.swift` — the last instrumented only) and three new
`SimulationState` members (the `screenOpen` field, its init entry point, `closeScreen()`); 7
changed source files across the platform and logic layers (the rendering layer is untouched); 6 new
test files and 1 changed (`StateBits.swift`); new catalog keys in `Localizable.xcstrings`; no change to
`Package.swift`, `Scripts/verify.sh` or `Scripts/build-instrumented.sh`. `CLAUDE.md` gains a line
for spec 025, and 001's frame-loop contract sequence gains the after-stretch publish step.

## Constitution Check
*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Evaluated against `.specify/memory/constitution.md` v1.2.0.

### Initial evaluation (pre-design)

| Principle | Gate | Status |
|-----------|------|--------|
| I. Architecture Discipline | Layers separate; unidirectional flow; one constructed per-frame context; input uses the last presented context | **PASS**. The snapshot is a presentation copy built by its one owner (the channel) and passed immutable to its one consumer (the model) — the constitution's shared-context clause, applied to the publish. The loop → main path is output, not a new input into the simulation: everything that mutates simulation state still arrives as a `SurfaceEvent` through the one queue, applied at a frame boundary. Screen state is logic-layer (`SimulationState`), the renderer never sees it, and `lastDrawnCamera`'s input contract is untouched. Every cross-thread type is compiler-checked `Sendable` (001 FR-030). |
| II. Test Coverage Discipline | Tests for non-trivial logic and contract boundaries; headless; one command; CI gates | **PASS**. The channel's decision rules (change, cadence at exactly 1.0 s, prompt open/close, closed-screen skip, sequence), the model's per-field apply and staleness, the state transitions, the intent case and the accessibility mapping are all pure and headless (SC-005, quickstart checks 2–4). The visual, VoiceOver and performance outcomes are quickstart scenarios with recorded observations (checks 5–14). `./Scripts/verify.sh` is the single command and CI runs it as a required check (018). |
| III. Performance & Resource Efficiency | Frame budget; no hot-path allocation; comparable before/after evidence | **PASS**. The per-frame check is one `Bool` compare while closed and a heap-free build-and-compare while open, both after the counted stretch; the hop allocates once per publish at most once a second, stated in the spec (FR-006) and recorded in Complexity Tracking. The quickstart's checks 9–10 fix the before/after method: same platform, build, workload and instrumented build, figures recorded with conditions (011's check 25 and 012's `mainworst`). |
| IV. Accessibility & Platform UX | VoiceOver, Dynamic Type, platform conventions | **PASS**. The surface is hidden from VoiceOver while a screen is open and restored after (FR-014, C32–C33); the verification screen meets Principle IV through the SwiftUI path SKY-89 chose for exactly this reason (FR-013); every user-facing string goes through the catalog (SKY-15); numeric text uses fixed-width digits so unchanged values do not relayout (FR-004). |
| V. Simplicity & YAGNI | Simplest solution; no speculative abstraction | **PASS**. One snapshot, one model, one channel, one intent case, one screen — the pattern 027 and 028 follow, not a framework over them (research R12). `leave` is the only intent; `trade` is SKY-51's. The hold is embedded rather than re-modelled; the docked-at-body widening is left to 026 (C19). The sequence guard is four lines, justified in Complexity Tracking. |

**Gate result: PASS.** Proceed to Phase 0.

### Post-design re-evaluation (after Phase 1)

| Principle | Status after design | Change from initial |
|-----------|--------------------|---------------------|
| I | **PASS** | Strengthened. The closed-screen skip (C5) makes "closed ⇒ silent" structural — no publish path runs at all without a consumer, so the loop→main channel cannot become ambient load. The 026 seam (C19) is named at the exact field, so the bundle's docked state lands as a widening, not a rework; 027's spec already reads this channel "by behaviour, with 025's wording winning". |
| II | **PASS** | Strengthened. Every decision rule is a pure value's branch, so the contract boundaries SKY-91 left as advice (change-driven, 1 Hz, per-field) are testable assertions (quickstart check 2), including the exact 1.0 s bound and the nil-anchor first publish. |
| III | **PASS** | Unchanged. C10's placement is measured, not hoped: the counter's bracket (steps 1–5) excludes the publish by construction, and check 9 re-proves `allocs=0` in three configurations on both platforms. |
| IV | **PASS** | Unchanged. The quiet-mode exception (C15) is instrumented-only and cannot reach any player. |
| V | **PASS** | R5 rejects the actor-mailbox alternative for the hop; R2 rejects new row types and name strings; R12 records what 028 will add by pattern rather than what this plan pre-builds. |

**Gate result: PASS.**

## Project Structure

### Documentation (this feature)

```text
specs/025-loop-main-screen-channel/
├── plan.md                  # This file
├── research.md              # Phase 0 output: decision record R1–R12
├── data-model.md            # Phase 1 output: snapshot, channel, model, state, intent, screen
├── quickstart.md            # Phase 1 output: validation guide, checks 1–14
├── contracts/
│   ├── screen-snapshot.md   # The value and the publish decision C1–C10
│   ├── screen-model.md      # The main-thread landing C11–C16
│   ├── screen-intents.md    # Screen state and the leave intent C17–C26
│   └── verification-screen.md # The debug screen, arguments, VoiceOver hiding C27–C33
├── checklists/
│   └── requirements.md      # Spec quality checklist (from /speckit-specify; re-validated in /speckit-clarify-auto)
└── tasks.md                 # Phase 2 output (/speckit-tasks, NOT created here)
```

### Source Code (repository root)

```text
Sources/
├── SwiftSkySimulation/
│   └── SimulationState.swift        # CHANGED: + screenOpen (default false),
│                                    #   init(tickCount:ship:screenOpen:), closeScreen() (C17–C20)
├── SwiftSkyRendering/              # unchanged — nothing in this feature draws
└── SwiftSkyPlatform/
    ├── ScreenSnapshot.swift        # NEW (every build): the Sendable, Equatable value —
    │                               #   open state, speed, CargoHold embedded (C1–C3)
    ├── ScreenChannel.swift         # NEW (every build): the publish decision value —
    │                               #   lastPublished, cadence anchor, sequence, suppressed (C4–C9)
    ├── ScreenModel.swift           # NEW (every build): @MainActor @Observable — per-field
    │                               #   apply, sequence guard, initial state (C11–C16)
    ├── SurfaceEvent.swift          # CHANGED: + case screenLeaveRequested (C21)
    ├── FrameLoop.swift             # CHANGED: holds the model reference; the channel; the publish
    │                               #   check after sky_alloc_frame_end() (C10); the leave case in
    │                               #   applyPendingEvents + its pending log line (C23, C25);
    │                               #   the initial screenOpen under the debug argument (C20)
    ├── GameSurfaceView.swift       # CHANGED: Setup gains the model (+ CommodityList names once);
    │                               #   DebugDockedOption parsed in buildSetup (C30–C31); the
    │                               #   screen overlay when open (C27); the surface-host reads
    │                               #   isOpen only (C16)
    ├── MetalSurfaceRepresentable.swift # CHANGED: the pure surfaceHidden mapping (C33);
    │                               #   updateUIView/updateNSView set the surface's
    │                               #   accessibilityElementsHidden from the model (C32)
    ├── UserFacingText.swift        # CHANGED: + the verification screen's strings (SKY-15)
    ├── Resources/Localizable.xcstrings # CHANGED: + the new catalog keys
    └── Screens/
        └── VerificationScreen.swift # NEW (instrumented only): title, speed, hold rows,
                                      #   Leave — model data only, Principle IV (C27–C29)

Tests/
├── SwiftSkySimulationTests/
│   ├── StateBits.swift             # CHANGED: + the screen-state bits (C17)
│   └── ScreenStateTests.swift      # NEW: open/closed transitions, leave idempotence,
│                                    #   the state untouched beside (C18–C19)
└── SwiftSkyPlatformTests/
    ├── ScreenSnapshotTests.swift   # NEW: equality, heap-free shape, the hold's slot bounds (C1–C3)
    ├── ScreenChannelTests.swift    # NEW: change-driven, closed-skip, cadence at the 1.0 s bound,
    │                               #   prompt open/close, cadence re-anchoring, sequence (C4–C9)
    ├── ScreenModelTests.swift      # NEW: per-field apply, stale-sequence drop, initial state,
    │                               #   the quiet-mode exception (C13–C16)
    ├── DebugDockedOptionTests.swift # NEW: --debug-docked / --debug-docked-quiet parsing (C30–C31)
    └── SurfaceAccessibilityTests.swift # NEW: the surfaceHidden mapping's branches (C33)

CLAUDE.md                           # CHANGED: mention spec 025
```

The frame ordering in `specs/001-metal-app-shell/contracts/frame-loop.md` gains the publish step —
once, after the counted stretch, beside the pending log lines, unconditional on the frame's outcome
— so the normative sequence stays accurate, as 023's plan did for its step 4c; no other spec's
contracts change. 027 and 028 read this feature's behaviour through their own specs; their
screens, fields and cases plug in beside, not into, these files.

**Structure Decision**: the existing flat one-file-per-concept layout is kept. The snapshot, the
channel and the model are new concepts with new files in the platform layer (the channel shaped like
`DisplayIntervalLearner`, the log line like `OrderLogLine` — the layer's established
pure-value-for-testability pattern); the screen state lives with the state it belongs to
(`SimulationState`); the screen is the first file in `Screens/`, the location 001 FR-007a fixes for
it and the audit (001 check 41) reads; the arguments follow `DebugWorldGridOption` in
`GameSurfaceView.swift`, where every debug launch argument is parsed. The rendering layer is
untouched — the channel draws nothing and the world is unaware a screen exists.

## Complexity Tracking

> The Constitution Check passes; the rows below record what the check and the constitution ask to
> be recorded, none of which is an unjustified violation.

| Item | Why Needed | Simpler Alternative Rejected Because |
|------|------------|-------------------------------------|
| The publish hop allocates: one `Task { @MainActor }` per publish, at most once a second on a change, plus the rare prompt open/close publish (Principle III: an allocation in the frame callback) | The ticket itself names the trade and asks which side is taken; the spec states it (FR-006): the hop runs outside the frame's counted stretch (011 brackets steps 1–5, FrameLoop.swift:370–380), so the draw path and every input-free frame stay exactly as clean as before — `allocs=0` is re-proved, not assumed (quickstart check 9). | Making publishing allocation-free: the hop itself is the allocating part (the POC's measured mechanism, 18e52a9); an allocation-free crossing needs a pre-allocated mailbox plus a main-thread drain — more machinery than the thing it replaces, for a rate of ≤1 Hz outside the counted stretch. |
| The sequence-number guard (`UInt64` on the channel, highest-applied on the model) | FR-005: a published snapshot must never be overwritten by an older one. Unstructured `Task`s enqueued from the loop thread give no FIFO guarantee, so two publishes close together (an open-state prompt and the next cadence tick) could apply out of order and leave stale data installed until the next change. Four lines make the ordering a structural fact, pure and headless-testable (C14, quickstart check 3). | Fire-and-forget hops (the POC's shape): the bug is rare but real, silently shows stale data, and its fix later would cost more than the guard now. |
| The quiet-mode exception: `--debug-docked-quiet` creates the model with `isOpen = true` instead of learning it from a publish (C15 vs C16) | A suppressed channel cannot carry the opening, yet the screen must show for the A/B measurement FR-012 requires (SKY-91's publish-off run). The initial value still comes from the logic layer's initial condition, not from SwiftUI; the exception exists only in instrumented builds and cannot reach any player. | Letting the open-state publish through in quiet mode and suppressing only data: it un-suppresses part of the channel the mode exists to isolate, and the "publish off" A/B figures would no longer mean publish-off. |
| A second reference `FrameLoop` holds beside `lastDrawnCamera`: the `@MainActor` screen model (a new cross-thread reach from the loop) | The loop is the publisher: it owns the channel and must hand each snapshot to the main thread. The reference is `Sendable` by `@MainActor` isolation (001 FR-030, compiler-checked), created once in `buildSetup` where every other one-time device-shaped object is made (R6), and touched only inside the hop (C12). | A `@Sendable` publish closure injected at construction: allocates at setup, hides the model's contract behind a function type, and saves nothing — the loop still needs a stored reach to publish through. |
| **CI status, recorded per Principle II**: the repository HAS a remote (`origin: github.com/Yoi-Nami-Ra/swiftSky.git`) and CI IS wired | `./Scripts/verify.sh` runs as the required `verify` check on every pull request and push to `main` (`.github/workflows/verify.yml`, spec 018, the ruleset on `main`), so it gates merges, and this plan's tests join it. | Not a violation — the constitutional clause is satisfied; recorded here because the clause asks for the record. CodeQL and dependency-review also run; none of them scan the two new pure-value files' concerns beyond Swift itself. |
