# Implementation Plan: The Camera Follows the Ship

**Branch**: `023-camera-follows-ship` | **Date**: 2026-12-13 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/023-camera-follows-ship/spec.md` (SKY-42, `.tickets/42.yaml`)

## Summary

The camera gets a world-space centre, required and with no default. Every frame the frame loop hands
the renderer the ship's drawn position as that centre; the renderer builds **one** `Camera` from the
surface and the centre and passes that value to everything that belongs to the world: the ship's
placement, the order overlay and, in instrumented builds, a debug grid. The loop also remembers the
centre of the last frame that was actually drawn and uses it to turn a tap or click into a world
point. A launch switch, `--debug-world-grid`, draws the grid, compiled only under
`SWIFTSKY_INSTRUMENTATION`.

**Technical approach** (decision record in [research.md](./research.md)):
- **Camera** (R1): `init?(surface:centre:)`, a stored `centre`; the centre is subtracted before the
  half-extent is added, so the centre maps exactly to the surface centre.
- **One camera per frame** (R2): `Renderer.render` builds it once and passes the value to
  `ShipSpritePlacement`, `OrderOverlay` and the grid. They stop building their own.
- **The rule "centre = drawn position"** (R3): stated once, in `FrameLoop`, and passed in as
  `cameraCentre:`, as `poseTick` is.
- **Orders** (R4, R5): `lastDrawnCentre`, a stored property of the loop; `MoveOrderRequest.apply`
  takes the centre as a required argument.
- **Precision** (R6): the GPU only ever sees positions relative to the camera; the grid's phase is
  reduced modulo the spacing in `Double` on the CPU.
- **Grid** (R7, R8): one full-screen quad with a fragment shader (reusing the background's vertex
  function and buffer), `max` blending, grey sRGB 0.12, 1 pt lines every 100 units.
- **Release boundary** (R9): the Swift code, the switch and every string are absent from plain Release;
  the compiled shader function is not, and `verify.sh` can only check the executable. Stated plainly.
- **Documentation** (R13): the pointers and stale-comment fixes FR-017 asks for.

## Technical Context

**Language/Version**: Swift 6.4 (Xcode 27), Swift 6 language mode, strict concurrency; Metal Shading
Language. The macOS app code and the layers it links must also compile with Xcode 26.5 (CodeQL, see
`CLAUDE.md`): nothing here uses an API newer than what the tree already uses (R12).

**Primary Dependencies**: Metal. None new.

**Storage**: N/A.

**Testing**: Swift Testing, headless, in `SwiftSkyRenderingTests` and `SwiftSkyPlatformTests`, run by
`./Scripts/verify.sh`. No test creates a Metal device. Tests of debug-only code sit under
`#if SWIFTSKY_INSTRUMENTATION`, like `DebugShipOptionsTests`.

**Target Platform**: iOS 26+ and macOS 26+. Unchanged.

**Project Type**: Cross-platform application with shared layer libraries and thin app targets.
Unchanged.

**Performance Goals**: 001's frame budget; zero heap allocations per frame (011 check 25), with and
without the grid. Added per frame: one `Camera` (four `Double`s, on the stack), one `Vector2`
assignment in the loop, and, only with the switch, one 48-byte `setFragmentBytes` and one 4-vertex draw
that covers the surface. Without the switch nothing is added to the GPU's work.

**Constraints**:
- No `for … in` over ranges in code that runs inside the counted stretch (011 R12). The new per-frame
  code has no loop at all.
- Log lines are written after the counted stretch (011): the order line's new `centre=` is part of the
  line `OrderLogLine` already defers.
- The grid blends with `max` and is at most 0.15 in every sRGB component, so it and the overlay
  compose as 014 R5 assumes (R8).
- 001's checks that expect a black surface are unaffected: the grid is off unless asked for.

**Scale/Scope**: no logic-layer change. Rendering: 5 changed files (`Camera.swift`,
`ShipSpritePlacement.swift`, `OrderOverlay.swift`, `Renderer.swift`, `Shaders.metal`) and 2 new ones
under `Debug/`. Platform: 5 changed files (`FrameLoop.swift`, `MoveOrderRequest.swift`,
`OrderLogLine.swift`, `Instrumentation.swift`, `GameSurfaceView.swift`). `Scripts/verify.sh`
gains one word in a `grep` and one positive check. No change to `Package.swift`.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Evaluated against `.specify/memory/constitution.md` v1.1.0.

### Initial evaluation (pre-design)

| Principle | Gate | Status |
|-----------|------|--------|
| I. Architecture Discipline | Layers separate; logic free of Metal and UI; unidirectional flow; no global mutable state | **PASS**. The camera lives in rendering and only reads the drawn pose (FR-015). The logic layer is not touched. The last drawn centre is a private field of `FrameLoop`, owned by the loop thread (FR-015, 001 FR-015). |
| II. Test Coverage Discipline | Tests for non-trivial logic; headless; one command | **PASS**. The camera's mappings, both placements, the order conversion, the grid's phase and the switch parsing are pure and tested (FR-016). The shader and the encoding are render code, exempt. |
| III. Performance & Resource Efficiency | Frame budget; no hot-path allocation; before/after measurement | **PASS, with a gate**. Nothing allocates (R12). Check 25 and the frame times are measured before and after, on both platforms, with and without the grid (quickstart checks 18–21). |
| IV. Accessibility & Platform UX | Reduced motion; not colour alone; platform input conventions | **PASS**. The view moves only as the ship the player ordered moves; there is no added effect (spec Assumptions). Input conversion is shared and the platforms' recognisers are untouched. |
| V. Simplicity & YAGNI | Simplest solution; no speculative abstractions | **PASS**. No camera protocol, manager, zoom hook or option. The new types are the grid's (`WorldGrid` and its pipeline, R7) and the switch's parser (R10). |

**Gate result: PASS.** Proceed to Phase 0.

### Post-design re-evaluation (after Phase 1)

| Principle | Status after design | Change from initial |
|-----------|--------------------|---------------------|
| I | **PASS** | `cameraCentre` crosses into rendering as a plain argument beside `shipPose` (R3). The platform layer still names the camera only through `MoveOrderRequest`, as since 008. |
| II | **PASS** | `OrderOverlay` and `ShipSpritePlacement` lose their no-camera branch (the camera is now an argument); that case is covered once, in `CameraTests` (R2). |
| III | **PASS, gate open** | The design adds no allocation. The measurement is still to be taken at implementation time; the baseline is the commit before the first code change. |
| IV | **PASS** | Unchanged. |
| V | **PASS** | The grid reuses the background's vertex function and vertex buffer and needs no vertex data of its own (R7). |

**Gate result: PASS.** No violations; Complexity Tracking is empty.

## Project Structure

### Documentation (this feature)

```text
specs/023-camera-follows-ship/
├── plan.md                         # This file
├── research.md                     # Phase 0 output: decision record R1–R14
├── data-model.md                   # Phase 1 output: Camera, WorldGrid, order, log line
├── quickstart.md                   # Phase 1 output: validation guide, checks 1–22
├── contracts/
│   └── camera-follows-ship.md      # C1–C12: camera, placements, render, loop, order, grid, switch
├── checklists/
│   └── requirements.md             # Spec quality checklist (from /speckit-specify)
└── tasks.md                        # Phase 2 output (/speckit-tasks, NOT created here)
```

### Source Code (repository root)

```text
Sources/
├── SwiftSkyRendering/
│   ├── Camera.swift                  # CHANGED: centre; init?(surface:centre:); the three mappings; doc
│   ├── ShipSpritePlacement.swift     # CHANGED: init(position:heading:camera:surface:), no longer failable
│   ├── OrderOverlay.swift            # CHANGED: init?(state:shipPose:poseTick:camera:surface:)
│   ├── Renderer.swift                # CHANGED: render(…, cameraCentre:, …); one camera; encodeWorldGrid
│   ├── Shaders.metal                 # CHANGED: swiftsky_grid_fragment; header lists the grid
│   └── Debug/
│       ├── WorldGrid.swift           # NEW (#if SWIFTSKY_INSTRUMENTATION): placement value + style
│       └── WorldGridPipeline.swift   # NEW (#if SWIFTSKY_INSTRUMENTATION): the pipeline state, built once
└── SwiftSkyPlatform/
    ├── FrameLoop.swift               # CHANGED: cameraCentre, lastDrawnCentre, apply(…, centre:)
    ├── MoveOrderRequest.swift        # CHANGED: apply(to:on:centre:); doc
    ├── OrderLogLine.swift            # CHANGED: + centre
    ├── Instrumentation.swift         # CHANGED: recordOrder writes centre=(…)
    └── GameSurfaceView.swift         # CHANGED: DebugWorldGridOption; wiring in buildSetup

Tests/
├── SwiftSkyRenderingTests/
│   ├── CameraTests.swift             # CHANGED: call sites (centre: .zero) + centre cases
│   ├── ShipSpritePlacementTests.swift# CHANGED: call sites + centred-ship cases
│   ├── OrderOverlayTests.swift       # CHANGED: call sites + following cases
│   └── WorldGridTests.swift          # NEW (#if SWIFTSKY_INSTRUMENTATION): phase and line positions
└── SwiftSkyPlatformTests/
    ├── MoveOrderRequestTests.swift   # CHANGED: call sites + centre cases
    ├── ClickPositionTests.swift      # CHANGED: call sites only (it calls apply)
    ├── OrderLogLineTests.swift       # CHANGED: centre
    └── DebugWorldGridOptionTests.swift # NEW (#if SWIFTSKY_INSTRUMENTATION)

Scripts/verify.sh                     # CHANGED: Release strings check also looks for the switch; the
                                      #          instrumented check requires it (FR-013)
CLAUDE.md, earlier specs' pointers    # CHANGED: R13
```

**Structure Decision**: the rendering layer's one-file-per-concept layout is kept (`WorldGrid.swift` is
the tested placement, like `OrderOverlay.swift`; `WorldGridPipeline.swift` the GPU state, like
`OrderOverlayPipelines.swift`), and both sit in `Debug/` next to the other instrumented-only rendering
code.

## Complexity Tracking

No violations. `WorldGrid` keeps the grid's placement out of the encoder so it can be tested (R7).

CI exists (018), so Principle II's remote clause is met: `verify` gates merges.
