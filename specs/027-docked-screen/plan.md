# Implementation Plan: The Docked Screen

**Branch**: `sky-49/model-a-star-system-with-planets-and` (the bundle's branch — all SKY-48-bundle
tickets share it; the setup script reports the feature-dir name) | **Date**: 2026-12-14 | **Spec**:
[spec.md](./spec.md)

**Input**: Feature specification from `/specs/027-docked-screen/spec.md`

## Summary

The first management screen under 001 FR-007a lands: while the ship is docked (SKY-50, specs/026),
a SwiftUI **docked screen** appears over the Metal surface as an opaque full-scene layer — a plain
conditional view in the surface host, no modal presentation, no animation — naming the docked body
and offering **Leave** and **Trade**. The screen owns no state: it is visible exactly when the
published docked flag says so (025's channel, publishing the open-state change on the applying
frame), every piece of content comes from the snapshot's per-field data, and both actions leave
as `SurfaceEvent` intents through the loop's one queue. Leave reuses 025's `leave` case, whose
apply is composed with 026's undock operation; Trade posts a new bare `openMarketRequested` case —
a logged no-op until specs/028 fills in the market-open transition. Trade is offered **only at a
station** (the decision specs/028 delegates to this plan); at a planet the screen names the body
and offers Leave alone. 025's verification screen retires with its speed/hold snapshot fields, and
its `--debug-docked` argument is re-pointed at the real screen: the simulation starts docked at
the nearest dockable body. The simulation keeps running while docked (SKY-95); steady state costs
nothing — the docked screen's data is structurally static, so the channel publishes nothing at all,
and SKY-91's 0.0 ms static-screen figure is the budget the quickstart measures against.

**Technical approach** (decision record in [research.md](./research.md)):
- **The layer, not a modal** (R1): `if screenModel.isDocked { DockedScreen(…) }` in the surface
  host — visibility structurally a function of the model, no dismissal affordance, no animation.
- **The data** (R2): snapshot fields docked flag + body name + body kind; per-field model
  properties; 025's speed/hold fields retire with the verification screen; the name is a shared
  string value so build/compare still allocate nothing.
- **Trade at stations only** (R3): `tradeOffered ⇔ kind == station`, a pure derivation of
  published data — specs/028's delegated decision.
- **The intents** (R4, R5): Leave posts 025's `leave`; its apply calls 026's undock operation (the
  composed transition this feature tests). One new bare case, `openMarketRequested`, a logged
  no-op until specs/028.
- **The argument** (R6): `--debug-docked` kept and re-pointed (start docked at the nearest
  dockable body); `--debug-docked-quiet` unchanged; both instrumented builds only.
- **Accessibility** (R7): catalog strings, assistive focus to the title on open, Escape on Leave,
  platform-default text styles, no animation for Reduce Motion to remove; the surface's
  VoiceOver-hiding is 025's existing mechanism, consumed.
- **Isolation** (R8): the opaque layer is the input isolation — no new filtering code.
- **Evidence** (R9): 011's check 25 plus 012's probe, both platforms, before/after, screen closed
  vs `--debug-docked` vs quiet, idle A/B, live-resize drag.

## Technical Context

**Language/Version**: Swift 6.4, Swift 6 language mode, strict concurrency; SwiftUI from the
platform SDK. Unchanged.

**Primary Dependencies**: none new. SwiftUI (platform SDK) for the screen — the dependency SKY-89
chose and SKY-90 wrote into 001 FR-007a. No third-party package.

**Storage**: N/A.

**Testing**: Swift Testing, headless, in the existing `SwiftSkyPlatformTests` (derivations, model
application, argument parsing) and `SwiftSkySimulationTests` (the composed leave→undock
transition, beside 026's undock tests) targets, run by `./Scripts/verify.sh` — the single
checked-in command, wired into CI as the required `verify` check (018), so it gates merges.

**Target Platform**: iOS 26+ and macOS 26+. Unchanged.

**Project Type**: Cross-platform application with shared layer libraries and thin app targets.
Unchanged.

**Performance Goals**: SKY-91's figures are the budget (spec FR-008): steady-state main-thread work
with the screen open and unchanged at the 0.0 ms static-screen figure and no worse than the
screen-closed baseline (`mainworst=`), `allocs=0` on frames without input (011's check 25), frame
times within the learned budget (016), publishing change-driven at most 1 Hz (025) — and
structurally silent while docked, because the ship is at rest and the body cannot change. A
user-driven Dynamic Type change may relayout once, transiently over budget (28–39 ms, SKY-91); no
other relayout trigger may exist. First-layout burst once per launch, first summary interval only.

**Constraints**:
- **State**: visibility is a pure function of the published docked flag — no local presentation
  state, no dismissal gesture, no optimistic close (FR-002); the screen reads only the model and
  never the simulation, loop or renderer (FR-007); no global mutable state (001 FR-015).
- **Data**: everything shown from the snapshot's per-field data, localized through the string
  catalog (SKY-15); the title is the only body data (FR-004).
- **Presentation**: an opaque full-scene cover (decided by the user, 2026-12-14); no entrance or
  exit animation at all; surface hidden from VoiceOver while open (025's mechanism).
- **Simulation**: keeps running while docked — no pause flag, no special clock, no frame-loop
  special case (SKY-95, FR-009).
- **Debug aids**: `--debug-docked`/`--debug-docked-quiet` instrumented builds only (FR-011);
  nothing new reaches plain Release — the screen itself is a shipping feature, reached by real
  docking.

**Scale/Scope**: 1 new source file (`Screens/DockedScreen.swift`); 1 new `SurfaceEvent` case;
3 snapshot fields added and 025's verification-screen fields (speed, hold rows/capacity) retired
with that screen; the surface host gains the layer; the string catalog and `UserFacingText` gain
the screen's members; new tests in the two existing headless targets. No change to
`Package.swift`, `Scripts/verify.sh` or `Scripts/build-instrumented.sh`. `CLAUDE.md` gains a line
for spec 027.

## Constitution Check
*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Evaluated against `.specify/memory/constitution.md` v1.2.0.

### Initial evaluation (pre-design)

| Principle | Gate | Status |
|-----------|------|--------|
| I. Architecture Discipline | Layers separate; unidirectional flow; one shared frame context; no reach-around | **PASS**. The screen lives in the platform layer's `Screens/` (001 FR-007a's mandated path, enforced by 001 check 41's audit); it reads only 025's screen model and posts only `SurfaceEvent` intents through the loop's one queue — data flows one way in each direction, and the simulation state stays private to the loop. The docked state it displays is logic-layer state (026), reached only through 025's published snapshot. No frame-relative input is involved (the screen converts no coordinates), so the presented-frame context rule is untouched. |
| II. Test Coverage Discipline | Tests for non-trivial logic and boundaries; headless; one command; visual via quickstart | **PASS**. The logic this feature adds is pure and headless: the visibility rule, the Trade-at-station derivation, the title fallback, the per-field model application, the composed leave→undock transition (with 026 FR-009's exact postconditions), the market intent's interim no-op, and the argument's nearest-dockable rule — each gets tests in the existing targets, run by `./Scripts/verify.sh` (the single command, CI-gated). The view's visual, VoiceOver, Dynamic Type and Split View behaviour is visual-only: carried by the quickstart's manual checks with observed outcomes recorded (constitution II's exemption path). |
| III. Performance & Resource Efficiency | Frame budget; no hot-path allocation; comparable before/after evidence | **PASS**. The feature adds no per-frame loop work at all: the snapshot's docked fields are static while docked, the change-driven channel therefore publishes nothing in steady state, and the publish hop already sits outside the counted stretch (025 FR-006). SKY-91's 0.0 ms static-screen figure is the stated budget; the quickstart's check 16 runs the before/after measurement (same machine, build mode, workload, method — conditions and uncertainty recorded, v1.2.0's requirement). |
| IV. Accessibility & Platform UX | Dynamic Type, VoiceOver, HIG, reduced motion; no colour-alone | **PASS**. The feature is itself an accessibility deliverable: catalog strings, VoiceOver labels and a reading order, assistive focus moved to the title on open (clarify-auto 2026-12-14), Dynamic Type via platform text styles with AX5 wrapping proof, Escape on Leave (macOS), Split View to one-third width, no animation for Reduce Motion to remove, and no colour-conveyed state (there is none to convey). The surface stays hidden from VoiceOver while the screen is open through 025's built mechanism. |
| V. Simplicity & YAGNI | Simplest solution; no speculative abstraction | **PASS**. One screen file, one new intent case, three snapshot fields. No view-model layer (the per-field model already is one), no confirmation dialog, no multi-screen stack, no generic "entry point" framework for the outfitter and mission board (later tickets plug in beside Trade as their own cases). 025's verification screen is retired rather than kept alongside. The debug argument is re-used, not duplicated. |

**Gate result: PASS.** Proceed to Phase 0.

### Post-design re-evaluation (after Phase 1)

| Principle | Status after design | Change from initial |
|-----------|--------------------|---------------------|
| I | **PASS** | Strengthened. R1 makes the visibility rule structural (the view exists only when the model says docked — no presentation state to bypass), and R4/R5 wire the intents to existing one-way paths only; the composed leave→undock is one logic-layer transition, not a second copy of undocking. The screen's only inputs are the model and the poster (contracts/docked-screen.md). |
| II | **PASS** | Strengthened. R2/R3 turn every content decision into a pure derivation of published data (title, Trade visibility), so the whole content layer is headless-testable; the composed transition test (contracts/intents-and-verification.md, Tests) covers 026 FR-009's boundary exactly where the two sibling specs meet. |
| III | **PASS** | Unchanged, with the measurement method pinned in R9: closed vs `--debug-docked` vs quiet, idle 30–40 s, both platforms, before/after, first-burst excluded and named. The structurally-static snapshot (R2) means the A/B should be indistinguishable — a difference is a regression, not an expectation. |
| IV | **PASS** | Strengthened. R7 fixes the exact mechanics (focus to the title on open, Escape on the Leave button, catalog members with no `defaultValue`), and R3 removes the one control that could have lied (Trade at a planet) — a control that opens nothing is an accessibility defect as much as a UX one. |
| V | **PASS** | R1 rejects the modal presentation as machinery to suppress; R4 rejects a payload the docked state already carries; R6 retires the verification screen instead of keeping a second one; R10 keeps one file in the audited path. The interim no-op intent is the one deliberate seam, recorded in Complexity Tracking. |

**Gate result: PASS.**

## Project Structure

### Documentation (this feature)

```text
specs/027-docked-screen/
├── plan.md                        # This file
├── research.md                    # Phase 0 output: decision record R1–R10
├── data-model.md                  # Phase 1 output: snapshot fields, model properties, intents, transitions
├── quickstart.md                  # Phase 1 output: validation guide, checks 1–17
├── contracts/
│   ├── docked-screen.md           # The view: presentation, content, entries, accessibility C1–C15
│   ├── snapshot-and-model.md      # The data: snapshot fields S1–S6, model properties M1–M3
│   └── intents-and-verification.md # The actions: L1–L5, T1–T4, the arguments D1–D4, the tests
├── checklists/
│   └── requirements.md            # Spec quality checklist (from /speckit-specify, /speckit-clarify-auto)
└── tasks.md                       # Phase 2 output (/speckit-tasks, NOT created here)
```

### Source Code (repository root)

Sibling-bundle features (024's star system, 025's channel, 026's docking) land on the same branch
first; where this tree touches their artifacts it names them by the entities their specs define —
their concrete paths are their plans'/tasks' to place.

```text
Sources/
├── SwiftSkySimulation/                  # 024's system + 026's docking live here
│   ├── SimulationState (026's docked    # CHANGED: the drain-facing composed transition — applying
│   │   state and undock operation)      #   `leave` calls the same undock operation a new order
│   │                                   #   triggers (research R5); nothing else in the logic layer
│   └── (027 adds no new simulation file; the nearest-dockable initial condition is the
│       debug argument's, applied through 026's docked-state transition)
├── SwiftSkyRendering/                   # UNCHANGED — nothing in the world draws differently
└── SwiftSkyPlatform/
    ├── Screens/
    │   ├── DockedScreen.swift           # NEW: the screen — title, Leave, Trade (station only),
    │   │                               #   Escape on Leave, focus-to-title on open, the catalog
    │   │                               #   strings' only reader among views
    │   └── (025's verification screen)  # REMOVED: retired with this feature (research R6)
    ├── (025's screen model and snapshot # CHANGED: + isDocked/dockedBodyName/dockedBodyKind
    │     types)                          #   fields and properties; − speed/hold fields
    ├── SurfaceEvent.swift               # CHANGED: + openMarketRequested (bare); `leave` exists
    │                                    #   from 025
    ├── GameSurfaceView.swift            # CHANGED: the conditional opaque layer over the surface;
    │                                    #   the --debug-docked semantics (start docked at the
    │                                    #   nearest dockable body, parsed where the existing debug
    │                                    #   arguments are, instrumented only)
    └── UserFacingText.swift (+ Resources/Localizable.xcstrings)
                                         # CHANGED: + docked.title, docked.titleFallback,
                                         #   docked.leave, docked.trade, the labels (SKY-15's rule:
                                         #   a key and a member, no defaultValue)

Tests/
├── SwiftSkySimulationTests/             # NEW tests: the composed docked → leave → undocked
│                                        #   transition, beside 026's undock tests
└── SwiftSkyPlatformTests/               # NEW tests: the derivations (visibility, Trade ⇔
                                         #   station, title fallback), per-field model
                                         #   application, openMarketRequested's no-op apply,
                                         #   the --debug-docked/--debug-docked-quiet parsing

CLAUDE.md                                # CHANGED: a line for spec 027
```

**Structure Decision**: the existing layout is kept. The screen is one file in
`Sources/SwiftSkyPlatform/Screens/` — the only place 001 FR-007a allows it and the only place
001 check 41's audit looks (`GameSurfaceView.swift:46-48` documents the rule). The model,
snapshot and intents are extended where 025 put them, the composed transition where 026's undock
lives, and the derivations are pure values testable without a GPU (research R10).

## Complexity Tracking

> The Constitution Check passes; the rows below record what the check and the constitution ask to
> be recorded, none of which is an unjustified violation.

| Item | Why Needed | Simpler Alternative Rejected Because |
|------|------------|-------------------------------------|
| `openMarketRequested`: an intent case whose apply is a logged no-op until specs/028 lands (Principle V: a case that does nothing) | The user decided on 2026-12-14 that Trade is wired end-to-end from day one, and specs/028 FR-012 names this entry as the market's **only** opener — so the handshake must exist before the screen that answers it. The drain's switch must handle every case, so the case ships with an apply that logs and changes nothing; specs/028's tasks replace the no-op with the market-open transition (research R4, contracts T2). | Deferring the case to specs/028: the press would have nowhere to post through 025's channel, and the entry point this spec is required to name (FR-006) would be a comment rather than a contract. |
| Trade offered only at stations, refining spec FR-006's planet case (Principle IV/V: a conditional entry) | specs/028 settles that markets exist only at stations and **delegates** the planet case to this plan ("whether the docked screen even offers Trade at a planet is 027's plan decision", specs/028 Clarifications). An entry that opens nothing at a planet would be permanently dead — a control that lies; hiding it is one comparison on published data, and it follows the visibility-from-state pattern Leave already uses (research R3). The user's present-and-enabled decision is untouched wherever a market exists. | Offering Trade at planets and letting 028's rejection handle it: a guaranteed-forever no-op button; disabling it with an explanation: more strings and chrome to explain an absence (Principle V). Recorded as a Clarifications entry in spec.md so the analyze pass reads FR-006 through it. |
| Retiring 025's verification screen and its snapshot fields (speed, hold rows/capacity) — a sibling feature's shipped artifact | The verification screen existed to prove the channel "before SKY-51 builds the real docked screen on top of it" (specs/025 Overview) — this feature is that screen, and this spec's FR-011 says to point the argument at the real screen "rather than adding a second one". Keeping fields with no reader is dead model state (specs/025's own principle: the snapshot is what an open screen shows; specs/028: "closed means nothing is published for it"). 025's recorded evidence stands as history; the channel machinery and its headless tests are untouched, and the hold returns as specs/028's market fields (research R2, R6). | Keeping the verification screen under a second argument: two screens to maintain, one argument too many, no evidence either needs (FR-011 forbids it). |
| Applying `leave` calls 026's undock operation, which places the ship — reconciling 025 FR-009's "leave … changes nothing else — not the ship" | 025's wording predates docking (its leave closed a bare flag with no docked ship to move); 026's Clarifications already name SKY-51's depart control as posting "the same undock operation", and 026 FR-009 defines the placement. The composition is one transition — no order created, no input applied, the placement is 026's contract — and this feature adds the test that pins the two specs' meeting point (research R5). | A separate "depart" transition distinct from undock: two ways to leave a station, the very duplication 026's clarification forbids; closing the screen state without undocking: the screen state *is* the docked state (specs/026 Key Entities). |
