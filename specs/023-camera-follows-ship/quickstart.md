# Quickstart & Validation Guide: Camera Follows the Ship

**Feature**: `023-camera-follows-ship` | **Date**: 2026-12-13 | **Spec**: [spec.md](./spec.md)

How to verify every success criterion. The API and its guarantees are in
[contracts/camera.md](./contracts/camera.md) and [contracts/frame-camera.md](./contracts/frame-camera.md),
shapes in [data-model.md](./data-model.md), design reasons in [research.md](./research.md). The
earlier features' checks still apply, unchanged.

---

## Prerequisites

- Xcode 27 with the iOS 26 / macOS 26 SDKs and the Metal toolchain component.
- For the allocation check (check 14): the method in `specs/011-draw-allocation-counter/quickstart.md`,
  and a `main` checkout to measure the "before" figures on.

## One-command verification

```sh
./Scripts/verify.sh
```

Unchanged in usage: it builds every destination, runs the whole headless suite (now covering the
centre mappings, the tap conversion and the grid argument), and re-checks that the instrumented
macOS build carries the instrumentation and plain Release does not. It is also the CI job body —
the required `verify` check runs it on every pull request (`.github/workflows/verify.yml`).

## Try it

```sh
./Scripts/build-instrumented.sh            # both platforms; prints each app's path
open -n .build/instrumented/Build/Products/Release/swiftSky.app --args --debug-world-grid
```

Order the ship around: it stays at the centre of the window while the grid slides past; the world
(0, 0) crossing drifts off as the ship flies away from the origin. Relaunch without
`--debug-world-grid`: the grid is gone, the behaviour otherwise identical. On the iOS simulator,
launch with the argument via Xcode's scheme arguments or `xcrun simctl launch <device> <bundle>
--debug-world-grid`.

## Validation matrix

### Automated (headless)

| # | Check | Expected | Covers |
|---|-------|----------|--------|
| 1 | `./Scripts/verify.sh` | Exits 0; every existing and new test passes; no `warning:` lines; the Release-instrumentation check still passes | SC-004 |
| 2 | `swift test --build-system swiftbuild` 10 times in a row | 10 identical passes | SC-004 |
| 3 | `Camera` centre tests: the world point c at (w/2, h/2); c ± half-extents at the view corners and clip (±1, ±1); centres far from the origin | Exact centres; edges exactly ±1 per axis | SC-004, FR-002, US1-1 |
| 4 | Round-trip tests with non-zero centres (grid of positions within ±10⁶ points), at 1×, 2×, 3×, on 1,001 × 667 and odd/portrait sizes | view → world → view within 1e-9 points per axis | SC-004, FR-003, US1-2 |
| 5 | `centre: .zero` runs of the 005 expectations, and the same input mapped by a (0, 0) camera versus the 005 formulas | Bit for bit equal: FR-004's equivalence, tested not assumed | SC-004, FR-004, US1-3 |
| 6 | Non-finite centres: NaN, +∞, −∞ in either coordinate, and a finite centre with an unusable surface | `nil` every time; no camera maps anything | SC-004, FR-005 |
| 7 | `ShipSpritePlacement` with centre = ship position, for ship positions across and beyond any screen, headings at many angles | The sprite's centre is the surface centre for any position; square at every heading; `nil` camera → `nil` placement | SC-004, FR-007, US1-4, US1-5 |
| 8 | `MoveOrderRequest.apply` with a camera of centre c: a tap at the surface centre; taps at offsets d; `nil` camera; a non-finite world point | Orders c; orders c + (dx, −dy); `.noCamera` with state unchanged; `.invalidDestination` as in 008 | SC-004, FR-008, US2-1, US2-2 |
| 9 | `DebugWorldGridOption` with and without `--debug-world-grid`, mixed with the other debug arguments | `draws` true only with the argument; independent of the others | SC-004, FR-009, US3 |

### Structural

| # | Check | Expected | Covers |
|---|-------|----------|--------|
| 10a | Read `Camera.swift`, `FrameLoop.swift`, `MoveOrderRequest.swift` | `Camera` is four `let Double`s (32 bytes), no reference or growable storage; `lastDrawnCamera` is one loop-thread var with no lock; `apply` is pure arithmetic | FR-010, US4-2, research R4 |
| 10b | `grep -n "debug-world-grid\|DebugWorldGrid\|swiftsky_debug_grid_fragment" Sources/` | Every Swift hit is inside `#if SWIFTSKY_INSTRUMENTATION` (rendering or platform); the only hit outside it is the fragment function in `Shaders.metal`, which the shared metallib compiles for every build — unreachable in non-instrumented builds because its pipeline, its draw call and the argument all live inside the conditional (plan, Complexity Tracking) | FR-009, US3-3 |

### Manual (running app, instrumented build)

| # | Check | Expected | Covers |
|---|-------|----------|--------|
| 11 | macOS instrumented build with `--debug-world-grid`: order the ship across the window in every direction, including long flights far from the origin | The ship stays centred for the whole flight; the grid scrolls past and its lines stay world-fixed; the (0, 0) crossing is visible near the start. Without the argument: no grid | SC-001, US1, US3-1, US3-2 |
| 12 | iOS simulator instrumented build with the argument: fly orders with taps | As on macOS; taps register while the camera moves | SC-001 |
| 13 | Tap/click while the camera is moving, on both platforms; read the order line with `/usr/bin/log show --last 1m --style compact --predicate 'subsystem == "com.swiftsky.app" AND category == "frame"'` | The logged `world=` is the point under the finger at the time of the frame the player saw — while the ship flies, the same view position logs different `world=` values as the camera moves | SC-002, US2-3 |
| 14 | 011's check 25 by "the method", 60 s with orders, macOS and iOS, **before (`main`) and after (this branch)**, grid on and off | `allocs=0 allocframes=0` in every summary on both platforms; frame times within budget and not worse than `main` | SC-003, FR-010, US4-1 |
| 15 | Plain Release build on both platforms, with the argument | No grid, no behaviour change; the surface is as before | FR-009, US3-3 |

## Evidence

Record results below as checks are run.

| # | Result | Notes |
|---|--------|-------|
| 1 | PASS (baseline, before any change — run in T001 on `sky-42/camera-follows-ship`) | `./Scripts/verify.sh` exited 0, all stages green (headless suite, iOS + macOS app builds, instrumented and plain Release); no `warning:` lines; instrumented macOS build carries the instrumentation, Release carries none. To be re-run at T023 for the after-figure |
| 2 | *pending* | |
| 3–9 | *pending* | |
| 10a–10b | 10b PASS (structural part of T018, run on `sky-42/camera-follows-ship` after T013–T017) | `grep -rn "debug-world-grid\|DebugWorldGrid\|swiftsky_debug_grid_fragment" Sources/` gives 12 hits: all 11 Swift hits inside `#if SWIFTSKY_INSTRUMENTATION` (DebugWorldGrid.swift — the whole file — Renderer.swift:56,131,226, GameSurfaceView.swift:187,348,353,354), and exactly one hit outside it: `swiftsky_debug_grid_fragment` in `Shaders.metal:302` — dead code in non-instrumented builds, unreachable without the pipeline, the draw call and the argument, which all live inside the conditional. 10a *pending* (T019, Phase 6) |
| 11–13 | *pending* | |
| 14 | *pending* | Record the `main` figures alongside this branch's |
| 15 | *pending* | |
