# Implementation Plan: Camera Follows the Ship

**Branch**: `sky-42/camera-follows-ship` | **Date**: 2026-12-13 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/023-camera-follows-ship/spec.md`

## Summary

The world becomes bigger than one screen. `Camera` (005) gains a **centre**: a required, world-space
parameter with no default, so every caller states which world point sits at the centre of the whole
surface. All three mappings subtract the centre; a centre of (0, 0) reproduces every 005 result
bit for bit; a non-finite centre gives no camera, like an unusable surface. The frame loop sets the
centre every frame to the ship's blended position from 013 (position only — the view never rotates),
builds the frame's camera once per frame, hands it to the renderer, and keeps the camera the last
frame was **drawn** with, which is what a tap or click now converts through. An
instrumented-builds-only `--debug-world-grid` launch argument draws a faint grid fixed to the world,
procedurally in a fragment shader over the background quad — built once, no buffers, no per-frame CPU
work — so movement is visible before the planet exists.

**Technical approach** (decision record in [research.md](./research.md)):
- **The centre on `Camera`** (R1, R2): `init?(surface:centre:)`, the old initialiser replaced; the
  centre stored as a `Vector2`, non-finite → `nil`; every mapping one more subtract per axis.
- **The frame's camera** (R3, R4): built once per frame in `FrameLoop` after the blended pose
  (step 4c), handed down to `render`; the last **drawn** frame's camera kept on the loop thread, no
  locking — input converts at a frame boundary on the same thread (FR-031 discipline).
- **Drawing through the handed camera** (R5): `render` takes the camera; `ShipSpritePlacement` and
  `OrderOverlay` receive it instead of building one; `nil` camera → no world content, the frame
  still draws (007 FR-012's precedent).
- **Input through the drawn camera** (R6): `MoveOrderRequest.apply(to:camera:)` — the camera value
  is the exact transform the player saw; the surface parameter goes away.
- **The grid in the shader** (R7, R8): one new fragment function reusing the quad's vertex shader,
  uniforms per frame via `setFragmentBytes`; spacing 100 world units, faint grey, world (0, 0) on a
  line crossing.
- **The argument** (R9): `DebugWorldGridOption` in `GameSurfaceView.swift`, parsed where the existing
  debug arguments are, `#if SWIFTSKY_INSTRUMENTATION` only.

## Technical Context

**Language/Version**: Swift 6.4, Swift 6 language mode, strict concurrency; Metal Shading Language
for one new fragment function. Unchanged.

**Primary Dependencies**: none new. No third-party package; the grid is a fragment shader in the
existing `Shaders.metal` (research R7; the CPU-line alternative was rejected there).

**Storage**: N/A.

**Testing**: Swift Testing, headless, in the existing `SwiftSkyRenderingTests` and
`SwiftSkyPlatformTests` targets, run by `./Scripts/verify.sh` — the single checked-in command, wired
into CI (`.github/workflows/verify.yml` runs it on every pull request and push to `main`, and its
result is a required status check, so it gates merges).

**Target Platform**: iOS 26+ and macOS 26+. Unchanged.

**Project Type**: Cross-platform application with shared layer libraries and thin app targets.
Unchanged.

**Performance Goals**: 001's frame budget; zero app heap allocations per frame (011's check 25,
SC-003). Added per frame: one 32-byte `Camera` value (four divisions and a store), one extra
argument to `render`, and — with the grid on — one extra draw call whose fragment work is two
`fmod`s and an `fwidth` per pixel. The camera is rebuilt, never mutated (FR-010).

**Constraints**:
- **Exactness**: with centre c, the world point c maps to the surface centre; view → world → view
  round-trips within 1e-9 points at 1×, 2×, 3×, including odd sizes; centre (0, 0) reproduces 005
  bit for bit (FR-002–FR-004).
- **No camera, no transform**: an unusable surface or a non-finite centre gives no camera, and
  nothing divides by zero or propagates a non-finite offset (FR-005).
- **Reduce Motion**: the hard lock means the view never moves independently of the ship — nothing
  extra to turn off (Principle IV, FR-006).
- **Visible output**: unchanged in plain Release; the grid and its argument exist only in
  instrumented builds (FR-009).

**Scale/Scope**: 1 new source file (`Debug/DebugWorldGrid.swift`, instrumented only) and 1 new test
file; 8 changed source files across the rendering and platform layers (the logic layer is
untouched); 4 changed test files; 1 new fragment function in `Shaders.metal`. No change to
`Package.swift`, `Scripts/verify.sh` or `Scripts/build-instrumented.sh`. `CLAUDE.md` gains a line for
spec 023.

## Constitution Check
*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Evaluated against `.specify/memory/constitution.md` v1.1.0.

### Initial evaluation (pre-design)

| Principle | Gate | Status |
|-----------|------|--------|
| I. Architecture Discipline | Layers separate; logic free of Metal and UI; unidirectional flow | **PASS**. The centre is a world point on a rendering-layer value; the frame loop (platform) sets it from the blended pose the logic layer already produces; the renderer consumes the camera it is handed and writes nothing back; the grid shader and pipeline stay inside the rendering layer; the logic layer is untouched. |
| II. Test Coverage Discipline | Tests for non-trivial logic; headless; one command; CI once a remote exists | **PASS**. The mappings, the (0, 0) equivalence, the non-finite rule, the tap conversion and the argument parsing are all logic with no GPU need; each gets headless tests (SC-004). `./Scripts/verify.sh` is the single command; the remote exists and CI runs it as a required check — the v1.1.0 CI clause is satisfied (recorded in Complexity Tracking). |
| III. Performance & Resource Efficiency | Frame budget; no hot-path allocation; before/after measurement | **PASS**. The camera is a 32-byte value rebuilt per frame without allocating; the grid draws from a pipeline built once with no buffers at all (FR-009, FR-010). The feature touches the hottest path, so 011's check 25 and frame times are measured before and after (SC-003, quickstart check 14). |
| IV. Accessibility & Platform UX | Reduced motion; HIG; no new gameplay UI | **PASS**. The hard lock is the accessibility decision: no smoothing or lead means the view never moves independently of the ship, so Reduce Motion has nothing extra to turn off (FR-006). No new user-facing UI; the grid is a developer aid that cannot reach Release players (FR-009). |
| V. Simplicity & YAGNI | Simplest solution; no speculative abstraction | **PASS**. No dead zone, smoothing, lead or zoom (decided against in the ticket); no camera-state object or updatable camera — it stays a plain value; no per-space wrapper types (005 R2 carries over). The one new pipeline is the debug grid's, justified in Complexity Tracking. |

**Gate result: PASS.** Proceed to Phase 0.

### Post-design re-evaluation (after Phase 1)

| Principle | Status after design | Change from initial |
|-----------|--------------------|---------------------|
| I | **PASS** | Strengthened. The camera crosses into rendering exactly once, as a plain `Camera` argument built by the frame loop (R3, R5); `ShipSpritePlacement` and `OrderOverlay` stop building their own cameras, so "the same camera with the same centre" (FR-007) is a structural fact, not a convention. The frame's camera reaches input as a value on the loop thread, adding no lock, queue or channel (R4). |
| II | **PASS** | Strengthened. The shader-drawn grid moves the whole grid question out of test scope; what remains — the mappings, the tap conversion, the parsing — is pure and headless (R10). |
| III | **PASS** | Unchanged. R11 records the structural case and the required before/after measurement. The grid adds no per-frame CPU work at all (R7). |
| IV | **PASS** | Unchanged. |
| V | **PASS** | R5 keeps `nil` camera handling where 007 already had it; R7 rejects the CPU-line grid as more code and more hot-path work; R8 keeps one spacing, one colour, no axes emphasis. |

**Gate result: PASS.**

## Project Structure

### Documentation (this feature)

```text
specs/023-camera-follows-ship/
├── plan.md              # This file
├── research.md          # Phase 0 output: decision record R1–R11
├── data-model.md        # Phase 1 output: the extended Camera, the frame's camera, the grid
├── quickstart.md        # Phase 1 output: validation guide, checks 1–15
├── contracts/
│   ├── camera.md        # The extended Camera: API and guarantees C1–C13
│   └── frame-camera.md  # The frame's camera: render, input, and the grid argument C14–C19
├── checklists/
│   └── requirements.md  # Spec quality checklist (from /speckit-specify)
└── tasks.md             # Phase 2 output (/speckit-tasks, NOT created here)
```

### Source Code (repository root)

```text
Sources/
├── SwiftSkySimulation/               # unchanged
├── SwiftSkyRendering/
│   ├── Camera.swift                  # CHANGED: + centre, init?(surface:centre:), mappings subtract it
│   ├── ShipSpritePlacement.swift     # CHANGED: init?(position:heading:camera:surface:) — handed the camera
│   ├── OrderOverlay.swift            # CHANGED: init?(…, camera:, surface:) — handed the camera
│   ├── Renderer.swift                # CHANGED: render(…, camera:); + drawsWorldGrid (instrumented)
│   ├── Debug/
│   │   └── DebugWorldGrid.swift      # NEW (instrumented only): style constants + pipeline + encode
│   └── Shaders.metal                 # CHANGED: + swiftsky_debug_grid_fragment and its uniforms
└── SwiftSkyPlatform/
    ├── FrameLoop.swift               # CHANGED: build the frame's camera (step 4c), lastDrawnCamera,
    │                                 #   hand it to render and to MoveOrderRequest.apply
    ├── MoveOrderRequest.swift        # CHANGED: apply(to:camera:) — the last drawn frame's camera
    └── GameSurfaceView.swift         # CHANGED: DebugWorldGridOption, parsed in buildSetup
                                        #   (instrumented only)

Tests/
├── SwiftSkyRenderingTests/
│   ├── CameraTests.swift            # CHANGED: centre variants; (0, 0) keeps every 005 expectation
│   ├── ShipSpritePlacementTests.swift # CHANGED: centre = ship position → surface centre; nil camera
│   └── OrderOverlayTests.swift      # CHANGED: camera passed in
└── SwiftSkyPlatformTests/
    ├── MoveOrderRequestTests.swift   # CHANGED: tap at centre orders c; offset d orders c + (dx, −dy)
    └── DebugWorldGridOptionTests.swift # NEW: --debug-world-grid parsing

CLAUDE.md                             # CHANGED: mention spec 023
```

The frame ordering in `specs/001-metal-app-shell/contracts/frame-loop.md` gains the blended-pose
step (013's, never yet recorded in 001's sequence), step 4c (build the frame's camera) and the
input-conversion rule, so the normative sequence stays accurate; no other
spec's contracts change.

**Structure Decision**: the existing flat one-file-per-concept layout is kept. The camera's centre
lives where the camera lives (`Camera.swift`); the frame's camera lives with the frame's state
(`FrameLoop.swift`); the grid's style and pipeline go in one new file under `Debug/`, where the other
instrumented-only drawing aids live (`DebugOverlay.swift`, `DebugTextPattern.swift`), following the
`DebugCargoOption` / `DebugMainStall` precedent for the argument's parsing.

## Complexity Tracking

> The Constitution Check passes; the rows below record what the check and the constitution ask to
> be recorded, none of which is an unjustified violation.

| Item | Why Needed | Simpler Alternative Rejected Because |
|------|------------|-------------------------------------|
| One new render pipeline for the debug grid (Principle V: a debug aid gains a shader) | FR-009 asks for a world-fixed grid with 011's check-25 rules — built once, no per-frame allocation. A procedural fragment shader satisfies all three trivially: no geometry, no buffers, no per-frame CPU work (research R7). | CPU-computed line vertices through the order overlay's line pipeline: more code (capacity math tied to surface sizes, inline arrays, per-frame loops on the hottest path) for the same picture, and it is the alternative with the *higher* hot-path cost. |
| The grid's fragment function (`swiftsky_debug_grid_fragment`) stays in the shared metallib for every build (Principle V: an unreferenced function in non-instrumented builds) | FR-009's exclusion is enforced on the Swift side — the argument, its parsing, the pipeline and the draw call all live under `#if SWIFTSKY_INSTRUMENTATION`, so the function is unreachable in non-instrumented builds. SwiftPM compiles `Shaders.metal` into one metallib per target with no per-configuration Metal compile to hang a condition on, and `Scripts/verify.sh:50-58` records the repo's position that changing the shader build machinery is not worth it (there, to silence a build warning); the debug text pattern sets the same precedent — instrumented-only Swift code drawing through shaders the shared metallib carries for every build (`DebugTextPattern.swift:8`, research R7). | A second, instrumented-only metal source compiled by a custom build step: new build machinery for a function that can never be called, against a position the repo already weighed and rejected. |
| A second stored value in `FrameLoop` (`lastDrawnCamera`) | FR-008: input converts through the camera the last frame was drawn with. The camera value (32 bytes, `Sendable`) *is* that transform exactly — surface and centre in one value — and lives on the loop thread, so no lock, queue or channel is added (research R4). | Passing only the centre and rebuilding against the current surface: a resize in the same event drain would convert the tap against geometry the player never saw, which is the bug FR-008 exists to prevent. |
| **CI status, recorded per Principle II v1.1.0**: the repository HAS a remote (`origin: github.com/Yoi-Nami-Ra/swiftSky.git`) and CI IS wired | `./Scripts/verify.sh` runs as the required `verify` check on every pull request and push to `main` (`.github/workflows/verify.yml`, spec 018, SKY-102 ruleset), so it gates merges. This plan's tests join that command and are gated by it. | Not a violation — the constitutional clause is satisfied; recorded here because 005's plan recorded the opposite (no remote) and the fact has since changed. CodeQL and dependency-review also run on PRs; none of them scan the Metal shader (`.github/CI.md`), which is where the grid's code lives. |
