# Implementation Plan: A Star System with Planets and Stations

**Branch**: `sky-49/model-a-star-system-with-planets-and` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/024-star-system-model/spec.md`

## Summary

The world gains its contents. The logic layer gets a **star system** as plain value types — a
system, bodies (star, planet, station) with a kind, a size and a placement (a fixed world position
or a circular orbit) — loaded once at launch from a bundled data file following the commodity list's
pattern, validated whole with one error per rule, so new systems are data, not code. A body's
position is a pure closed-form function of the simulation's tick count, with the tick reduced
modulo the period first (an exact integer step), so orbits are deterministic, drift-free and
testable headlessly at tick 10⁹. The frame loop computes a `DrawnBodies` value once per frame
(fixed-capacity inline storage, ≤ 16 slots, allocation-free) and hands it to the renderer, which
draws every body with its SKY-87 sprite — three 1,024² textures, byte-identical with the design
files — through the **ship's** sprite pipeline: no new shader, no new pipeline state, one 32-byte
`setVertexBytes`, one texture bind and one 4-vertex draw per body, between the debug grid and the
order overlay, below the ship. No gravity, no collision, no input change: the ship flies over
bodies. An instrumented-only `--no-bodies` argument keeps 001's and 002's black-surface checks
alive, and SKY-40's never-built landmark planet is superseded by the launch system's star at the
world origin.

**Technical approach** (decision record in [research.md](./research.md)):
- **The model** (R1, R2): `StarSystem.swift` — `BodyKind`, `Orbit`, `BodyPlacement`,
  `StarSystemBody` (with `position(atTick:)`), `StarSystem` (with `drawnBodies(atTick:)`),
  `DrawnBody`/`DrawnBodies`; `StarSystemList.swift` — the validated list, `StarSystemListError`,
  `load()`/`load(from:)` (the layer's second `Foundation` file, launch-time only).
- **The data** (R2): `Resources/star-systems.json` — one system (`haven`): Ember the star (600,
  fixed at (0, 0)), Thistle and Marrow the planets (200/150, orbits of radius 1,800/4,800, periods
  21,600/216,000 ticks), Cradle the station (60, fixed at (400, 0) — the user-decided fixed dockable
  body).
- **Positions** (R3): `steps = t mod period` exactly, then `centre + radius·(cos, sin)` of
  `phase + 2π·steps/period`; bit-identical to `position(atTick: t mod T)` at any tick.
- **Ownership and hand-off** (R4, R5, R6): loaded once in `GameSurfaceView.buildSetup()` (log once
  on failure, the commodity precedent), passed as `Setup.launchSystem`, kept immutable on the loop;
  step 4d builds `DrawnBodies` from `state.tickCount` and `render` gains `bodies:`.
- **Placement** (R7): `BodySpritePlacement` — pure, axis-aligned, size-parameterized, whole-pixel
  centre; 007's placement is not touched.
- **Drawing** (R8, R9): three textures through the ship's pipeline and the shared texture-creation
  helper; `ShipImageBitmap(contentsOf:expectedSize:)`; missing art →
  `RendererError.bodyImageUnavailable` (`body_image_unavailable`); art shipped byte-identical and
  checked by three new `verify.sh` stages.
- **The switch** (R10): `DebugBodiesOption` (`--no-bodies`), instrumented only, `drawsBodies`
  beside `drawsShip`.
- **Evidence** (R12): 011's check 25 before/after on both platforms, bodies on and off.

## Technical Context

**Language/Version**: Swift 6.4, Swift 6 language mode, strict concurrency; `InlineArray` is the
standard library's (SE-0453), already used in all three layers. No new Metal Shading Language code.

**Primary Dependencies**: none new. No third-party package; the bodies draw through the existing
sprite pipeline and fragment shader (`Shaders.metal:156-161`), so `Shaders.metal` is untouched.

**Storage**: `Resources/star-systems.json` in the logic layer (the layer's second bundled data
file, beside `commodities.json`); three `.copy` PNGs in the rendering layer's resources.

**Testing**: Swift Testing, headless, in the existing `SwiftSkySimulationTests`,
`SwiftSkyRenderingTests` and `SwiftSkyPlatformTests` targets, run by `./Scripts/verify.sh` — the
single checked-in command, wired into CI as the required `verify` check, so it gates merges.

**Target Platform**: iOS 26+ and macOS 26+. Unchanged.

**Project Type**: Cross-platform application with shared layer libraries and thin app targets.
Unchanged.

**Performance Goals**: 001's frame budget; zero app heap allocations per frame with the bodies
drawn (011's check 25, SC-004). Added per frame: three orbits' worth of `cos`/`sin` (six calls), a
~600-byte stack value, and at most 16 × (one `BodySpritePlacement`, one 32-byte `setVertexBytes`,
one texture bind, one 4-vertex draw) — the `encodeShip` shape (`Renderer.swift:258-283`). Nothing
per tick at all: positions are a function of the tick count, computed once per frame.

**Constraints**:
- **Exactness**: orbits match the closed form within 1e-9 world units of real arithmetic within
  10⁶ units of the origin, and bit-identically to the reduced double evaluation out to the
  documented limits (10⁹ ticks, 10⁹-unit coordinates) — `position(atTick: t)` ≡
  `position(atTick: t mod T)` (FR-003, amended this session, research R3); fixed bodies
  bit-identical at every tick (FR-004); ten runs byte-identical.
- **No partial loads**: a file that breaks any rule fails whole, with an error naming it (FR-007);
  a launch failure logs once and runs with no bodies (FR-008).
- **No interaction**: 004/005/006/008/009/023 all unchanged — no gravity, no collision, no input
  change (FR-014).
- **Visible output**: bodies are drawn in every build, plain Release included; only the
  instrumented `--no-bodies` hides them, so 001/002's black-surface checks keep working (FR-016).

**Scale/Scope**: 2 new logic-layer source files + 1 data file; 2 new rendering source files
(`BodySpritePlacement.swift`, `BodySprites.swift`) + 3 resource PNGs, and 4 changed
(`ShipImageBitmap.swift`, `ShipSprite.swift` (helper extraction), `RendererError.swift`,
`Renderer.swift`); 2 changed platform files (`FrameLoop.swift`, `GameSurfaceView.swift`); 3 new
test files; `Package.swift` and `Scripts/verify.sh` gain resource and identity stages;
`CLAUDE.md` gains a line for spec 024.

## Constitution Check
*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Evaluated against `.specify/memory/constitution.md` v1.2.0.

### Initial evaluation (pre-design)

| Principle | Gate | Status |
|-----------|------|--------|
| I. Architecture Discipline | Layers separate; unidirectional flow; one shared immutable frame context | **PASS**. The model is logic-layer pure values with no Metal or UI dependency (FR-001); the renderer receives `DrawnBodies` through the hand-off and never computes orbits (FR-009); the loaded system is built once by the platform setup and handed down as an immutable value — the loop computes the frame's `DrawnBodies` once and hands the one value to every consumer, the same discipline as 023's frame camera; input is untouched, so frame-relative input conversion keeps using the last presented context unchanged. |
| II. Test Coverage Discipline | Tests for non-trivial logic, contract boundaries and numeric extremes; defensible ranges; one command; CI gates | **PASS**. Decoding, every validation rule, orbit positions and the placement maths are pure and headless, with tolerances and limits stated where they are defensible (SC-002, SC-003). The tolerance analysis (research R3) found the spec's original 1e-9-at-10⁹-coordinates promise not defensible in doubles and amended FR-003/FR-007/SC-003 this session — the contract now says exactly where each guarantee holds. Visual drawing is exempt-but-validated: quickstart checks 12–16. `./Scripts/verify.sh` is the single command and a required CI check. |
| III. Performance & Resource Efficiency | Frame budget; no hot-path allocation; comparable before/after evidence | **PASS**. Bodies are drawn every frame in every build — the hottest path — so the feature states its structural case (inline storage, setup-time textures, per-frame encoder calls only, research R12) and owes the before/after measurement: 011's check 25 on both platforms, same build, workload and method (SC-004, quickstart check 17). No per-tick work exists at all. |
| IV. Accessibility & Platform UX | Reduced motion; HIG; accessible UI | **PASS**. No UI chrome is added; bodies add nothing to the surface's accessibility description (007's precedent) and no user-facing strings exist (names are data, shown by 027 later). Orbit motion is slow ambient world movement (six minutes per revolution at fastest), not an interaction effect, so Reduce Motion has nothing extra to turn off — the camera hard-lock (023) is unchanged. |
| V. Simplicity & YAGNI | Simplest solution; no speculative abstraction | **PASS**. Three body kinds, fixed-point orbit centres, no interpolation, no culling, no retrograde option; bodies reuse the ship's pipeline, vertex shader, sampler and texture-creation path rather than gaining any of their own; `--no-bodies` reuses `--no-ship`'s exact rules. The deviations that add structure are recorded in Complexity Tracking with their rejected simpler alternatives. |

**Gate result: PASS.** Proceed to Phase 0.

### Post-design re-evaluation (after Phase 1)

| Principle | Status after design | Change from initial |
|-----------|--------------------|---------------------|
| I | **PASS** | Strengthened. The bodies cross into rendering exactly once, as the frame's one `DrawnBodies` value built in step 4d (C17–C21) — the same structural fact 023's R5 made for the camera; the loaded system is one immutable value on the loop thread with no lock, queue or reload (R4). The logic layer's per-frame file imports only `Darwin` (R1). |
| II | **PASS** | Strengthened. The amendment (R3) makes the numeric contract defensible — 1e-9 of real arithmetic where doubles can hold it, bit-identity to the reduced closed form where they cannot, and the exact `t mod T` test at tick 10⁹ as the boundary case; the validator's one-error-per-rule shape gives every rule its own headless test (R11). |
| III | **PASS** | Unchanged. The structural case holds after design: nothing per tick, ~600 bytes per frame, encoder calls only (R5, R6, R12). |
| IV | **PASS** | Unchanged. |
| V | **PASS** | R7 keeps 007's tested placement untouched and pays ~40 mirrored lines for it; R8 adds zero shaders and zero pipelines by reusing the ship's; R2 rejects per-system files, version fields and a placement discriminator enum; R6 rejects culling. Each is the simplest thing that satisfies its FR. |

**Gate result: PASS.**

## Project Structure

### Documentation (this feature)

```text
specs/024-star-system-model/
├── plan.md              # This file
├── research.md          # Phase 0 output: decision record R1–R12
├── data-model.md        # Phase 1 output: the model, the data, the hand-off, the placement
├── quickstart.md        # Phase 1 output: validation guide, checks 1–17
├── contracts/
│   ├── star-system.md   # The model, the data file, validation, positions: C1–C16
│   └── body-drawing.md  # The hand-off, placement, drawing, --no-bodies: C17–C33
├── checklists/
│   └── requirements.md  # Spec quality checklist (from /speckit-specify)
└── tasks.md             # Phase 2 output (/speckit-tasks, NOT created here)
```

### Source Code (repository root)

```text
Sources/
├── SwiftSkySimulation/
│   ├── StarSystem.swift             # NEW: BodyKind, Orbit, BodyPlacement, StarSystemBody,
│   │                                 #   position(atTick:), StarSystem, DrawnBody/DrawnBodies —
│   │                                 #   imports Darwin only, no Foundation
│   ├── StarSystemList.swift         # NEW: StarSystemList, StarSystemListError, load()/load(from:)
│   │                                 #   (the layer's second Foundation file, launch-time only)
│   └── Resources/
│       └── star-systems.json         # NEW: the launch system (SKY-49, the demo data)
├── SwiftSkyRendering/
│   ├── BodySpritePlacement.swift    # NEW: the pure axis-aligned placement (tested)
│   ├── BodySprites.swift             # NEW: the three textures + encodeBodies (ship's pipeline)
│   ├── ShipImageBitmap.swift         # CHANGED: + init(contentsOf:expectedSize:), existing init
│   │                                 #   delegates with 80 — 007 untouched
│   ├── ShipSprite.swift              # CHANGED: texture creation extracted into the shared helper
│   ├── RendererError.swift           # CHANGED: + bodyImageUnavailable(reason:) →
│   │                                 #   "body_image_unavailable"
│   ├── Renderer.swift                # CHANGED: render(…, bodies:); + bodyTextures; drawsBodies
│   │                                 #   (instrumented, beside drawsShip); encodeBodies between
│   │                                 #   the grid and the order overlay
│   └── Resources/
│       ├── star.png                  # NEW: byte-identical with design/sprites/star.png
│       ├── planet.png                # NEW: same, planet
│       └── station.png               # NEW: same, station
└── SwiftSkyPlatform/
    ├── FrameLoop.swift               # CHANGED: Setup.launchSystem; step 4d builds DrawnBodies;
    │                                 #   render(…, bodies:)
    └── GameSurfaceView.swift         # CHANGED: StarSystemList.load() once (log once on failure);
                                      #   DebugBodiesOption, parsed in buildSetup (instrumented)

Tests/
├── SwiftSkySimulationTests/
│   └── StarSystemTests.swift         # NEW: decode, validation, positions, drawnBodies
├── SwiftSkyRenderingTests/
│   └── BodySpritePlacementTests.swift # NEW: the placement contract C22–C24
└── SwiftSkyPlatformTests/
    └── DebugBodiesOptionTests.swift # NEW: --no-bodies parsing

Package.swift                          # CHANGED: star-systems.json + the three PNGs as .copy;
                                       #   the logic target's Foundation comment names two files
Scripts/verify.sh                      # CHANGED: three byte-identity stages beside the ship's
CLAUDE.md                              # CHANGED: mention spec 024
```

The frame ordering in `specs/001-metal-app-shell/contracts/frame-loop.md` gains step 4d (build the
frame's `DrawnBodies`), 023's precedent for its step 4c; no other spec's contracts change. The
sibling contracts named at the boundaries: 026's dock order extends this loader's validator and
calls `position(atTick:)` (`specs/026-dock-order/spec.md:68-70, 134`); 027 reads the body names
(`specs/027-docked-screen/spec.md:39, 307`); 028 keys market prices by the station id
(`specs/028-station-market/spec.md:64-65`) and will add a second station to the launch system as
data — a pure data edit FR-006's no-code rule carries, with "exactly one" binding only the star
(FR-002); 025's snapshot is untouched — the system is not simulation state, so nothing new
publishes.

**Structure Decision**: the existing flat one-file-per-concept layout is kept. The model lives in
the logic layer split in two — the hot, `Foundation`-free file and the launch-time loader — beside
`Commodity.swift`'s precedent; the placement mirrors `ShipSpritePlacement.swift`; the textures and
their encode live in one new file beside `ShipSprite.swift`; the option type sits in
`GameSurfaceView.swift` with its four siblings, parsed in the same place.

## Complexity Tracking

> The Constitution Check passes; the rows below record what the check and the constitution ask to
> be recorded, none of which is an unjustified violation.

| Item | Why Needed | Simpler Alternative Rejected Because |
|------|------------|-------------------------------------|
| A second pure placement type (`BodySpritePlacement`) instead of generalizing `ShipSpritePlacement` (Principle V: near-duplicated corner arithmetic) | Bodies need a variable size and no rotation — a different contract from 007's pinned 40-unit, heading-rotated, heavily documented and tested one (`ShipSpritePlacement.swift:65`); parameterizing the shipped type would touch its tests and guarantees for no ship-side gain (research R7). | Generalizing `ShipSpritePlacement.init` with a `size:` parameter: churn on a proven contract (its 007 FR-006a/FR-007/FR-008 guarantees are per-ship) to save ~40 mirrored lines a different feature owns. |
| Three per-kind textures bound per draw, no atlas (Principle V: three textures, not one) | Three 1,024² images, at most three texture binds per frame — free — and one texture per kind is the data's own shape (research R8). | A texture atlas with UV offsets: speculative machinery (packing, coordinate mapping, a second decode path) for three images that Metal binds natively. |
| Orbits recomputed every frame even when no tick advanced (Principle V: no cache) | `drawnBodies(atTick:)` is a pure function of the tick count; six `cos`/`sin` calls per frame are nothing, and no cache means no state to invalidate or guard (research R3). | Caching positions until the tick changes: hot-path state whose only saving is six trig calls, against FR-003's "no accumulated state". |
| **Spec amendment, recorded per Principle II**: FR-003/FR-007/SC-003/US3-2 and the large-tick edge case were tightened during planning (2026-12-14) | The original wording promised 1e-9 **absolute** at coordinates of 10⁹ units, where a double's own ulp is ~2.2 × 10⁻⁷ — a promise no implementation can keep, which Principle II forbids making. The amendment says where each guarantee holds: 1e-9 of real arithmetic within 10⁶ units of the origin, bit-identity to the reduced double evaluation out to the 10⁹ limits, plus the exact `position(atTick: t) ≡ position(atTick: t mod T)` test, and a phase bound of [0, 2π) in validation (research R3). | Keeping the original wording and testing only near the origin: an acceptance test written to the letter of FR-003 would fail at the documented limit — the defect had to be fixed in the contract, not hidden in the test. |
| **CI status, recorded per Principle II**: the repository HAS a remote and CI IS wired | `./Scripts/verify.sh` runs as the required `verify` check on every pull request and push to `main` (`.github/workflows/verify.yml`, spec 018), so this feature's tests — and its three new art-identity stages — are gated by it. | Not a violation — recorded for continuity with 023's plan, which recorded the same fact. CodeQL and dependency-review also run; none scan the Metal shader, which this feature does not touch. |
