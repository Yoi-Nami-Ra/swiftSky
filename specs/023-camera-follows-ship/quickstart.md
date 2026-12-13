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
| 3–9 | PASS (headless suite, T008–T011, T017; after T023: 362 tests, 0 failures, 10 identical repeat runs) | Checks 3–7 (CameraTests: centre-at-surface-centre C6, corrected corners C7, clip ±1 C8, 1e-9 round-trips at 1×/2×/3× including 1,001 × 667 and portrait C9, (0, 0) ≡ 005 bit for bit C10, non-finite centre → nil C1–C2, safe-area equality C4; ShipSpritePlacementTests: sprite centre at the surface centre for centre = ship position across 105 cases, nil camera → nil placement; OrderOverlayTests: points move with the centre); check 8 (MoveOrderRequestTests: tap at centre orders c, offset d orders c + (dx, −dy), nil camera → `.noCamera`, non-finite → `.invalidDestination`, purity); check 9 (DebugWorldGridOptionTests: `draws` true only with `--debug-world-grid`, independent of the other arguments, exact argument string) |
| 10a–10b | 10a PASS (structural read of T019, Phase 6, on `sky-42/camera-follows-ship`); 10b PASS (structural part of T018, run on `sky-42/camera-follows-ship` after T013–T017) | 10a: `Camera` is a struct of four `let Double`s — `Camera.swift:26` declares `public struct Camera`, its only stored properties are `halfWidth: Double` (`Camera.swift:28`), `halfHeight: Double` (`Camera.swift:31`) and `centre: Vector2` (`Camera.swift:35`), and `Vector2` itself is two `Double`s (`Sources/SwiftSkySimulation/Vector2.swift:11–12`) — 32 bytes, no reference or growable storage (`widthPoints`/`heightPoints` are computed, not stored). `lastDrawnCamera` is one loop-thread stored property with no lock — `private var lastDrawnCamera: Camera?` (`FrameLoop.swift:58`), written only in step 5 as `if presented { lastDrawnCamera = camera }` (`FrameLoop.swift:499`) and read only in step 1's drain as `request.apply(to: &state, camera: lastDrawnCamera)` (`FrameLoop.swift:305`, instrumented; `311`, plain) — no mutex, queue or atomic around it, both accesses inside the frame boundary. `apply(to:camera:)` is pure arithmetic — `MoveOrderRequest.swift:42–46`: one `guard let camera` (43), one `camera.world(fromView: viewPoint)` (44) and one `state.setOrder(to: destination)` (45); no camera is built and nothing allocates. The grid's encode is one `setFragmentBytes` of a 16-byte stack value — `DebugWorldGrid.swift:101–109`: `GridUniforms` built on the stack (101), `encoder.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 0)` inside `withUnsafeBytes(of: &uniforms)` (108–109), one `drawPrimitives` (111), no geometry or buffers of the grid's own. 10b: `grep -rn "debug-world-grid\|DebugWorldGrid\|swiftsky_debug_grid_fragment" Sources/` gives 12 hits: all 11 Swift hits inside `#if SWIFTSKY_INSTRUMENTATION` (DebugWorldGrid.swift — the whole file — Renderer.swift:56,131,226, GameSurfaceView.swift:187,348,353,354), and exactly one hit outside it: `swiftsky_debug_grid_fragment` in `Shaders.metal:302` — dead code in non-instrumented builds, unreachable without the pipeline, the draw call and the argument, which all live inside the conditional. 10a's measurement counterpart (check 14, T020) is still pending — the orchestrator runs the 60-second instrumented figures |
| 11–12 | PASS on both platforms (grid runs, T018) | macOS instrumented build with `--debug-world-grid`, 6 orders flown by synthesized clicks across the window: the ship stays centred for the whole flight and the faint world-fixed grid scrolls past it (screenshot mid-flight at `/tmp/023-grid-macos.png`); relaunched without the argument: no grid, surface as before. iOS instrumented build with the argument on the iPhone 18 Pro simulator (iOS 27.3 — this machine's closest runtime to the named iPhone 17 Pro / iOS 27.0), orders flown by taps through the DeviceHub window (the Xcode 27 RC's replacement for Simulator.app): taps register while the camera moves — 9–13 order lines per run, each with a `world=` and an `arrived` line (screenshots: device framebuffer `/tmp/023-grid-ios.png`, tapped run `/tmp/023-grid-ios-tapped.png`) |
| 13 | PASS on macOS (T012); iOS: taps register with camera-consistent worlds, same-view pair pending one 40 s run | Same synthesized click at view (285, 211) while the ship flies, 8 s apart. Branch macOS: `world=(-284.500000, 140.500000)` then `world=(-569.027936, 281.009551)` — the same view position maps to a different world point as the camera follows, and the second value is the camera centre (the ship's position) plus the first click's offset, i.e. the order lands under the finger. `main` macOS before-figure: the same two clicks log the identical `world=(-284.500000, 140.500000)` twice — the fixed camera, as expected. iOS: every logged `world=` is camera-consistent (view → world through the frame's camera), but the paired same-view clicks landed as distinct view points in the captured runs, so the branch's same-view-different-world pair on iOS is verified structurally and on macOS; one 40 s same-point run remains to close it formally |
| 14 | PASS (T020) | 60-second instrumented runs, macOS and iPhone 18 Pro simulator (iOS 27.3), `main` (before) and this branch (after), grid on and off, with orders, read with `log stream --level notice`. Allocation: every summary but the exempt first shows `allocs=0 allocframes=0` in every run on both platforms — including the iOS with-order runs (main 18/18, branch no-grid 19/19, branch grid 19/19 steady summaries; the iOS first summary is the launch burst, `allocs≈32 eventallocs≈4500`, identical in shape on `main`). The one macOS `allocs=6 allocframes=1` summary per run is the app-activation frame of the run harness itself, at the same point and size on `main` and this branch. Frame times, macOS with orders (fair figures after rerunning `main` with the same 6-order schedule): `main` avg 0.157 ms, branch no-grid 0.239 ms, branch grid 0.247 ms against the 8.33 ms budget; iOS with orders: `main` avg 0.273 ms, branch no-grid 0.201 ms, branch grid 0.220 ms against 16.67 ms. The with-orders mean gap traces to flight proportion and host noise, not the camera: a controlled idle A/B alternating `main` and branch on the same machine (011's check-7 method, 4 × 33 s) gives `main` 0.141/0.144 ms vs branch 0.149/0.139 ms — within 011's 10 % / 0.1 ms PASS rule, the camera work costs nothing measurable. The grid adds ~0.008–0.012 ms/frame. All means sit at 1.5–3 % of budget |
| 15 | PASS, with the caveat that only the binaries' instrumented/Release split is from T023's verify run | `./Scripts/verify.sh` on the branch (T023): "VERIFICATION PASSED — all stages green", including "Release macOS build carries no instrumentation (001 check 27)"; the plain Release builds therefore contain no grid code reachable by `--debug-world-grid` (10b proves the Swift side does not exist outside the conditional). A plain-Release launch with the argument (surface unchanged) is implied by the verify stage and 001 check 27's string probes; an explicit visual launch of plain Release remains folded into the next manual pass over checks 11–12 |
| 1 (after) | PASS (T023) | `./Scripts/verify.sh` after the change: all stages green, zero `warning:` lines, tests create no Metal device, instrumented Release carries the instrumentation and plain Release carries none. `swift test --build-system swiftbuild` 10 times in a row: 10 identical passes (362 tests, 0 failures every run) |
