# Contract: The Frame's Camera and the Debug World Grid

**Feature**: `023-camera-follows-ship` | **Modules**: `SwiftSkyPlatform`, `SwiftSkyRendering`

How the moving camera reaches the renderer, the input path and the debug grid. The camera value
itself is in [camera.md](./camera.md); shapes in [data-model.md](../data-model.md), reasons in
[research.md](../research.md). This extends 001's `contracts/frame-loop.md` (step 4c below joins
its normative sequence).

## The frame's camera (`FrameLoop`, platform layer)

| # | Guarantee |
|---|-----------|
| C14 | Every frame, after the blended pose (013 step 4b) and before the draw, the loop builds `Camera(surface:centre:)` with `centre = shipPose.position` — the blended position only, position only: the heading never rotates the view (FR-006, FR-007). |
| C15 | The camera is built once per frame and handed to `renderer.render(…, camera:)`; the ship sprite, the order overlay and the debug grid are all drawn through that one value (FR-007). A `nil` camera (non-finite centre — cannot happen from a finite ship) draws no world content; the frame still presents. |
| C16 | The loop keeps the camera of the most recent **presented** frame (`lastDrawnCamera`), on the loop thread, with no lock, queue or atomic: written in step 5 on `render`'s `true`, read at the step-1 frame boundary. A skipped frame does not update it. `nil` until the first presented frame. |

## Input through the drawn camera (`MoveOrderRequest`, platform layer)

```swift
func apply(to state: inout SimulationState, camera: Camera?) -> MoveOrderOutcome
```

| # | Given | Then |
|---|-------|------|
| C17 | a camera with centre c drawn last frame, and a tap at the surface centre | the order's world point is c (FR-008, US2-1) |
| C18 | the same camera, and a tap at view offset d = (dx, dy) from the surface centre, x right, y down | the order's world point is `c + (dx, −dy)` (FR-008, US2-2) — y flipped, x right |
| C19 | `camera == nil` (no frame drawn with a camera yet), or a world point that cannot be an order (006) | the request is dropped, `state` unchanged: `.noCamera` / `.invalidDestination` as in 008; pure and allocation-free |

A tap converts through the camera of the frame the player **saw**, even if a later frame (or a
same-drain resize) would give a different world — the spec's "tap between frames" edge case calls
this the intended behaviour.

## The debug world grid (instrumented builds only)

```swift
// SwiftSkyRendering, under SWIFTSKY_INSTRUMENTATION
renderer.drawsWorldGrid: Bool            // false by default; set once before the loop starts

// SwiftSkyPlatform, under SWIFTSKY_INSTRUMENTATION
DebugWorldGridOption(arguments:).draws   // true only for "--debug-world-grid"
```

| # | Given | Then |
|---|-------|------|
| C20 | an instrumented build launched with `--debug-world-grid` | a faint grid fixed to the **world** — lines at multiples of 100 world units, world (0, 0) on a crossing — scrolls past the centred ship; the grid lines' world positions stay put while the camera moves (FR-009, US3-1) |
| C21 | the same build launched without the argument | no grid; the surface is as before (FR-009, US3-2) |
| C22 | a non-instrumented build, with or without the argument | neither the parsing nor the grid exists; the argument has no effect and the string is absent from the binary (FR-009, US3-3; 001 check 27) |
| C23 | the grid on, any surface, any distance flown, 011's check 25 running | zero app allocations per frame: the pipeline is built once in `Renderer.init`, there is no geometry or buffer, and the per-frame cost is one 16-byte `setFragmentBytes` (FR-009, FR-010) |
