# Implementation Plan: Dock at a Planet or Station

**Branch**: `sky-49/model-a-star-system-with-planets-and` (the SKY-48 bundle's shared branch; this
feature's directory is `specs/026-dock-order`) | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/026-dock-order/spec.md`

## Summary

The ship learns to dock. A tap or click whose world point lies inside a dockable body's zone becomes
a **dock order** instead of a move order: `MoveOrder` (006) gains an optional `DockTarget` — the
body's index, its fixed position, its docking radius — with the body's position as the destination,
so the autopilot, its phases, the path prediction and the input conversion are all unchanged. The
docked condition — inside the radius and at or under the **docking speed, 0.1 u/s**, both bounds
inclusive — is evaluated at every tick boundary from the state the tick is evaluated from (020's
precedent), only while a dock order is active; when it holds, the ship **docks**: order and path
cleared, velocity and turn rate set to exactly zero, and `SimulationState.docked` — the logic-layer
fact SKY-92's snapshot and SKY-51's screen will read — records the body. **Undocking** places the
ship on the ray it docked along, one **undock margin** (1 unit) beyond the radius, at exact rest with
its heading kept; any new order while docked undocks first, and 027's Leave intent will call the same
operation later. The order overlay's marker becomes **corner brackets** for a dock order — distinct by
shape, not colour — and stops clearing at arrival, clearing at docking instead; the log gains one
`docked` line per order and the debug overlay names the dock order and the docked body.

**Technical approach** (decision record in [research.md](./research.md)):
- **The dock decision in the logic layer** (R1): `SimulationState.setOrder(to:system:)` beside today's
  `setOrder(to:)`; `MoveOrderRequest.apply(to:camera:system:)` hands in the loaded system the frame
  loop owns (024's shared immutable context), exactly as it hands in the camera.
- **A dock target on `MoveOrder`** (R2): one optional field; the law reads only the destination, so
  006, 010 and 020 are untouched by construction.
- **The check in `advance`'s loop, not in `tick`** (R3): per boundary, before the tick; prediction
  never docks; remaining ticks are no-ops; the tick count still advances.
- **Index identity, value snapshots** (R4): the target carries the body's data-order index, so no
  order or transition allocates (FR-014), whatever id type 024 chooses.
- **Data, not code** (R6): 024's body data gains an optional `dockingRadius` with load-time
  validation; the launch system's station gets 100; a bad radius fails the load whole — 024's failure
  mode (logged once, no bodies, nothing dockable).
- **Brackets on the existing pipelines** (R7): one new vertex function sharing the overlay's
  distance-field fragment, a third pipeline instance built once.

## Technical Context

**Language/Version**: Swift 6.4, Swift 6 language mode, strict concurrency; Metal Shading Language
for one new vertex function. Unchanged.

**Primary Dependencies**: none new. No third-party package; the marker reuses the order overlay's
pipelines and fragment shader (014).

**Storage**: the docking radius rides 024's bundled system data file in the logic layer's resources
(022's checked-in-data pattern). No other storage.

**Testing**: Swift Testing, headless, in the existing `SwiftSkySimulationTests`,
`SwiftSkyRenderingTests` and `SwiftSkyPlatformTests` targets, run by `./Scripts/verify.sh` — the
single checked-in command, wired into CI as the required `verify` check (018, SKY-102), so it gates
merges.

**Target Platform**: iOS 26+ and macOS 26+. Unchanged.

**Project Type**: Cross-platform application with shared layer libraries and thin app targets.
Unchanged.

**Performance Goals**: 001's frame budget; zero app heap allocations per frame (011's check 25,
FR-014, SC-004). Added per tick while a dock order is active: one optional-field read, two
subtractions, a square root, a speed norm and two comparisons — the arithmetic `AutopilotLaw` already
does (AutopilotLaw.swift:63–70). Added per order: a walk of at most 16 bodies (024 FR-005). The
transitions write fields. Nothing allocates.

**Constraints**:
- **Inclusive bounds, pinned**: docked at distance exactly the radius and speed exactly 0.1; not
  docked just outside either (FR-006, FR-005); undock at exactly radius + 1 on the docked ray,
  velocity exactly zero (FR-009).
- **Determinism**: every rule a pure function of its inputs; bit-identical states across runs
  (001 FR-033, SC-013), compared through `StateBits`.
- **Fixed dockables only** (user decision 2026-12-14): an orbiting body carries no docking radius and
  fails the load if given one; the dock target's position snapshot can never go stale.
- **Layers**: docking is logic-layer state; the platform layer passes values and logs; the rendering
  layer draws what it is handed; no new `SurfaceEvent` case, no screen (025/027 own those).
- **Visible output**: plain Release gains only the dock marker (gameplay UI, every build); the log
  lines and overlay fields stay under `SWIFTSKY_INSTRUMENTATION` (C20).

**Scale/Scope**: 1 new logic source file (`Docking.swift`) and 1 new logic test file; 1 new vertex
function; ~12 changed source files across the three layers plus 024's not-yet-written system file and
data file (extended once SKY-49 lands, research R10). No change to `Package.swift`, `verify.sh` or
`build-instrumented.sh`. `CLAUDE.md` gains a line for spec 026.

## Constitution Check
*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Evaluated against `.specify/memory/constitution.md` v1.2.0.

### Initial evaluation (pre-design)

| Principle | Gate | Status |
|-----------|------|--------|
| I. Architecture Discipline | Layers separate; unidirectional flow; one shared immutable frame context; input against the last presented frame | **PASS**. The dock decision, the condition, the docked state and undocking are logic-layer facts on `SimulationState` (025's "screen state in the logic layer"); the platform layer only passes the loaded system by value — the camera precedent (MoveOrderRequest.swift:44–56) — and logs; the rendering layer draws the overlay it is handed. Input still converts through `lastDrawnCamera` (023 FR-008); the hit-test runs after conversion, on the logic layer's own data. No new event case, no second owner of the docked fact. |
| II. Test Coverage Discipline | Tests for non-trivial logic and contract boundaries; headless; one command; CI gates merges | **PASS**. Every rule is headless: the condition at both exact inclusive bounds and just outside, the hit-test's boundary/tie/star cases, the undock placement and its degenerate ray, the frozen ship, the validation rejections (SC-002, quickstart checks 1–6). The marker's shape distinction is visual-only → quickstart checks 7–11 record it (constitution II's exemption clause). `verify.sh` is the single command and a required CI check. |
| III. Performance & Resource Efficiency | Frame budget; no hot-path allocation; comparable before/after evidence | **PASS**. The per-tick check and the transitions touch stored Doubles only (FR-014, R4); the marker's pipeline is built once. The feature touches the hottest path, so quickstart check 12 measures check 25 and frame times before and after — one build mode, one method, both platforms, the closest comparable workload before (docking cannot exist on the pre-change build) and the full workload after, the dock frames reported as the feature's own cost, with conditions and uncertainty recorded (constitution III's v1.2.0 evidence rules; R11). |
| IV. Accessibility & Platform UX | Reduced motion; HIG; not colour alone; platform input conventions | **PASS**. The dock distinction is by shape, never colour alone (FR-011); no animation is added (the overlay stays static as 014 is, so Reduce Motion has nothing new). Tap (008) and click (009) behaviour is unchanged apart from the order a hit produces. No new user-facing text outside the debug surfaces; the later docked screen's accessibility is 027's scope. |
| V. Simplicity & YAGNI | Simplest solution; no speculative abstraction | **PASS**. No dock-state machine beyond two transitions; no undock UI (027's); no intent case (025's); one optional field instead of an order enum (R2); the radius's presence is the dockability flag; the constants are three named numbers. What the design bends — direct state mutation at the transitions — is spec-mandated and recorded in Complexity Tracking. |

**Gate result: PASS.** Proceed to Phase 0.

### Post-design re-evaluation (after Phase 1)

| Principle | Status after design | Change from initial |
|-----------|--------------------|---------------------|
| I | **PASS** | Strengthened. The system crosses into the order entry exactly once, by value, from the one owner 024 names (C13); the dock target's position snapshot means the per-tick check reads no shared context at all (R3), so the tick stays pure. `SimulationState.docked` is the single fact 025 publishes and 027 shows (C19) — no copy of it exists anywhere else. |
| II | **PASS** | Strengthened. The condition's evaluation state is pinned to the boundary's pre-tick state (C6, 020's precedent), the degenerate undock ray is pinned to the heading (C8), and the validation floor is a closed-form number (`max(2, size·√2/2)`, C11) — every clause has an exact-bound test target. |
| III | **PASS** | Unchanged. R4's index identity removes the last possible allocation (a copied id string of unknown type); R11 records the check's arithmetic and the measurement's conditions. |
| IV | **PASS** | Unchanged. The brackets-vs-circle distinction is the shape rule made concrete (C18); nothing moves that did not move before. |
| V | **PASS** | R2 keeps the diff to 006 at one optional field; R6 keeps dockability in data; R7 reuses the overlay's fragment. The two recorded rows in Complexity Tracking are the whole cost. |

**Gate result: PASS.**

## Project Structure

### Documentation (this feature)

```text
specs/026-dock-order/
├── plan.md              # This file
├── research.md          # Phase 0 output: decision record R1–R12
├── data-model.md        # Phase 1 output: DockTarget, the state extensions, the data rules
├── quickstart.md        # Phase 1 output: validation guide, checks 1–12
├── contracts/
│   ├── docking.md       # The logic-layer rules C1–C12
│   └── frame-docking.md # The frame, log, overlay and boundary rules C13–C21
├── checklists/
│   └── requirements.md  # Spec quality checklist (from /speckit-specify, all passing)
└── tasks.md             # Phase 2 output (/speckit-tasks, NOT created here)
```

### Source Code (repository root)

Names marked ⊕ belong to 024 and do not exist on this checkout yet; this feature extends them once
SKY-49 lands (research R10) — the tasks reconcile the real names then.

```text
Sources/
├── SwiftSkySimulation/
│   ├── Docking.swift                # NEW: DockTarget, dockSpeed/undockMargin/minimumRadius,
│   │                                #   the hit-test, the condition, the undock placement
│   ├── Autopilot.swift              # CHANGED: MoveOrder gains dockTarget: DockTarget? (default nil)
│   ├── SimulationState.swift        # CHANGED: docked: DockTarget?, setOrder(to:system:), undock()
│   ├── Simulation.swift             # CHANGED: per-tick dock check in advance's loop; the
│   │                                #   explicit-input advance steps no tick of a docked ship
│   ├── StarSystem.swift             # ⊕ CHANGED (024's): Body gains dockingRadius: Double?,
│   │                                #   the loader validates it (C11)
│   └── Resources/systems.json       # ⊕ CHANGED (024's): the station gains "dockingRadius": 100
└── SwiftSkyRendering/
    ├── OrderOverlay.swift           # CHANGED: dock orders survive arrived; the dock marker's
    │                                #   style fields; OrderOverlay gains the dock flag
    ├── OrderOverlayPipelines.swift  # CHANGED: the brackets pipeline (built once)
    ├── Shaders.metal                # CHANGED: + the dock marker's vertex function (shares
    │                                #   swiftsky_overlay_fragment)
    └── Debug/DebugOverlay.swift     # CHANGED: the order line's dock flag and docked state,
                                     #   body names beside the commodity names (022)

Sources/SwiftSkyPlatform/
├── MoveOrderRequest.swift           # CHANGED: apply(to:camera:system:); the outcome carries
│                                    #   the dock target
├── OrderLogLine.swift               # CHANGED: the dock order's fields
├── FrameLoop.swift                  # CHANGED: hand the system to apply; note the docked line
│                                    #   beside the arrival flag
└── Instrumentation.swift            # CHANGED: recordDocked, beside recordArrival

Tests/
├── SwiftSkySimulationTests/
│   ├── DockingTests.swift           # NEW: the condition's bounds, the hit-test, undock,
│   │                                #   order-while-docked, the validation rejections
│   └── SimulationTests.swift        # CHANGED: dock-order flights, bit-exact docking states,
│                                    #   the frozen ship under explicit input
├── SwiftSkyRenderingTests/
│   ├── OrderOverlayTests.swift      # CHANGED: a dock order survives arrived; the marker fields
│   └── DebugOverlayTests.swift      # CHANGED: DebugOverlayShip's dock flag and docked state
└── SwiftSkyPlatformTests/
    ├── MoveOrderRequestTests.swift  # CHANGED: the system parameter, dock outcomes, no-camera
    │                                #   and non-finite drops unchanged
    └── OrderLogLineTests.swift      # CHANGED: the dock fields

CLAUDE.md                             # CHANGED: mention spec 026
```

**Structure Decision**: the existing flat one-file-per-concept layout is kept. The docking rules and
their constants live in one new logic file (`Docking.swift`), beside `AutopilotLaw.swift`'s
tuning-constant precedent; the state's transitions live where the state lives
(`SimulationState.swift`, `Simulation.swift`); the marker's style joins `OrderOverlayStyle`, its
pipeline joins `OrderOverlayPipelines`, its vertex function joins the overlay's in `Shaders.metal`;
the log line joins `OrderLogLine` and `Instrumentation` beside the arrival line they already write.
Nothing in 024's layout is invented here — its file names are its plan's to fix (R10).

## Complexity Tracking

> The Constitution Check passes; the rows below record what the check and the constitution ask to be
> recorded, none of which is an unjustified violation.

| Item | Why Needed | Simpler Alternative Rejected Because |
|------|------------|-------------------------------------|
| The dock and undock transitions set the ship's position, velocity and rate of turn directly, not through a control input (bends 004/006's "the autopilot affects the ship only through its control input", the ground 020 cited for rejecting zero-on-arrival) | The ticket fixes docking and undocking as state transitions: "once inside the docking radius and nearly at rest the ship is docked"; "undocking puts the ship back just outside the radius at rest" (spec FR-007, FR-009). A moored ship is not flying; there is no input that lands it exactly at rest exactly one margin outside the zone. | Flying the transitions through the autopilot (an undock manoeuvre, a brake-to-rest on docking): it cannot produce the exact at-rest placement without a new autopilot mode contradicting 006's contract, it takes seconds where the ticket specifies a placement, and 020's rejection was about a mid-flight arrival's Newtonian continuity, not a moored state. |
| `DockTarget` identifies the body by its index in the system's data order, not by copying 024's stable id (Principle III/V note) | FR-014 forbids allocation in the hit-test and the transitions, and the docked state copies with every state copy; 024's id type is its implementation's to choose, and a heap `String` id would allocate per order (research R4). The id and name resolve through the system at the edges — the log line, the overlay, 025's snapshot, 027's screen (C19). | Storing the id (or the name) in the target and state: it makes an order-event allocation conditional on a sibling's type choice, against an FR. |
| This plan extends 024's loader and data file, whose names are not yet fixed anywhere (specs/024-star-system-model/plan.md is still the empty template; no star-system source exists on this checkout) — a sequencing record, not a violation (Principle V: no duplicate model invented) | The bundle shares one branch and SKY-49 is in progress; the integration boundary is fixed by 024's final spec (bodies, sizes, positions, the loader and its failure mode), so the plan and contracts name the boundary, and the tasks reconcile file and type names when SKY-49 lands (research R10). | Inventing this feature's own body model or system file: it would duplicate 024's settled contract and collide with its implementation on the shared branch. |
| CI status, recorded per constitution II: the repository HAS a remote and CI IS wired | `./Scripts/verify.sh` runs as the required `verify` check on every pull request and push to `main` (018, SKY-102's ruleset), so this feature's tests gate merges; CodeQL and dependency-review also run on pull requests. | Not a violation — the clause is satisfied; recorded because 005's plan recorded the opposite (no remote) and the fact has since changed. |
