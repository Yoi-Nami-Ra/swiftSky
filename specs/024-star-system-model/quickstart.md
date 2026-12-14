# Quickstart & Validation Guide: A Star System with Planets and Stations

**Feature**: `024-star-system-model` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

How to verify every success criterion. The model's API and guarantees are in
[contracts/star-system.md](./contracts/star-system.md), the drawing side in
[contracts/body-drawing.md](./contracts/body-drawing.md), shapes in [data-model.md](./data-model.md),
design reasons in [research.md](./research.md). The earlier features' checks still apply, unchanged
(except that 001's and 002's uniformly-black surfaces now need `--no-bodies` beside `--no-ship`,
in instrumented builds only).

---

## Prerequisites

- Xcode 27 with the iOS 26 / macOS 26 SDKs and the Metal toolchain component.
- For the allocation check (check 14): the method in
  `specs/011-draw-allocation-counter/quickstart.md`, and a `main` checkout to measure the "before"
  figures on.

## One-command verification

```sh
./Scripts/verify.sh
```

Unchanged in usage: it builds every destination, runs the whole headless suite (now covering the
system data, its validation, the orbit positions, the body placement and `--no-bodies`), checks the
three body sprites byte-identical to their design files, and re-checks that the instrumented macOS
build carries the instrumentation and plain Release does not. It is also the CI job body — the
required `verify` check runs it on every pull request (`.github/workflows/verify.yml`).

## Try it

```sh
./Scripts/build-instrumented.sh            # both platforms; prints each app's path
open -n .build/instrumented/Build/Products/Release/swiftSky.app
```

The star fills the screen at launch — the ship spawns at the world origin, on it (004), and the
camera is locked on the ship (023). Order the ship to the right: within a few hundred units the
star's edge slides past, and the station (60 units, fixed at (400, 0)) comes into view. Keep flying
and ordering around: the two planets crawl on their six-minute and one-hour orbits. Relaunch with
`--args --no-bodies`: the world is empty again, the ship, overlay and grid exactly as before. On
the iOS simulator, launch via Xcode's scheme arguments or `xcrun simctl launch <device> <bundle>`.

## Validation matrix

### Automated (headless)

| # | Check | Expected | Covers |
|---|-------|----------|--------|
| 1 | `./Scripts/verify.sh` | Exits 0; every existing and new test passes; no `warning:` lines; the three art-identity stages pass; the Release-instrumentation check still passes | SC-002 |
| 2 | `swift test --build-system swiftbuild` 10 times in a row | 10 identical passes | SC-002, SC-003 |
| 3 | The bundled file loads: four bodies, `haven` first and only system; the star fixed at (0, 0), the station fixed at (400, 0), planets orbiting; kinds and sizes as shipped | Decodes; structure exact | SC-002, FR-006, US2-1 |
| 4 | Every validation rule: missing file, malformed JSON, both/neither placement keys, empty list, 9 systems, 17 bodies, duplicate id, empty id, empty name, 0 and 2 stars, non-positive size/radius/period, phase ≥ 2π, `1e999` | The matching `StarSystemListError`, and never a partial list | SC-002, FR-005, FR-007, US2-2 |
| 5 | `position(atTick:)` fixed bodies: ticks 0, 1, 10⁹ | The stored position, bit-identical | SC-003, FR-004, US3-1 |
| 6 | `position(atTick:)` orbits: t = 0, 1, T/4, T (back at the phase position); positions out near 10⁶ units | Within 1e-9 world units of the exact real closed form | SC-003, FR-003, US3-2 |
| 7 | `position(atTick: 10⁹)` vs `position(atTick: 10⁹ mod T)`, for several periods including 1 | Bit-identical (the exact reduction test); same tick across ten runs byte-identical | SC-003, FR-003, US3-2, US3-3 |
| 8 | `drawnBodies(atTick:)`: data order, count, kind/size/position per slot; the empty value | Order and content exact; empty draws nothing | SC-002, FR-009, US1 |
| 9 | `BodySpritePlacement`: sizes 60, 150, 200, 600 at backing scales 1, 2, 3, positions across and beyond any screen, odd sizes | A square of exactly the size in points at 1×, centred on the camera's view position, whole-pixel centre, axis-aligned; `nil` camera → `nil` | SC-002, FR-010, US1 |
| 10 | `DebugBodiesOption` with and without `--no-bodies`, mixed with the other debug arguments | `hidesBodies` true only with the argument; independent of the others; exact string | FR-016, US1 |

### Structural

| # | Check | Expected | Covers |
|---|-------|----------|--------|
| 11a | Read `StarSystem.swift`, `StarSystemList.swift`, `FrameLoop.swift`, `Renderer.swift` | The model is structs of `Double`s and small enums; `DrawnBodies` is `InlineArray<16, _>` with a hand-written `Equatable`; the loop stores `launchSystem` once and builds `DrawnBodies` in step 4d — a `nil` launch system (the load-failed launch) yields the empty value and nothing draws (FR-008); the body images load once at setup and a failure maps to `RendererError.bodyImageUnavailable` (FR-012); no new pipeline state or shader function exists — bodies reuse the ship's | FR-001, FR-008, FR-009, FR-012, FR-017, US4-2 |
| 11b | `grep -n "no-bodies\|DebugBodiesOption\|drawsBodies\|bodySprites" Sources/` | Every hit is inside `#if SWIFTSKY_INSTRUMENTATION` — in plain Release the flag, the parsing and the string do not exist | FR-016, 007 FR-015 |
| 11c | `cmp` the three shipped sprites against `design/sprites/` (or read `verify.sh`'s stages) | Byte-identical; `.copy`, never `.process` | FR-011 |

### Manual (running app, instrumented build)

| # | Check | Expected | Covers |
|---|-------|----------|--------|
| 12 | macOS instrumented build: launch, order the ship right ~500 units, then around the system; resize the window | The star at the origin, the station fixed at (400, 0), the two planets on their orbits; every body above the background and below the ship and the order overlay; sizes constant across resizes (one unit, one point) | SC-001, US1-1, US1-2 |
| 13 | iOS simulator instrumented build: same flights with taps | As on macOS; taps register and land on world points exactly as before, over any body | SC-001, FR-014, US1-4 |
| 14 | Idle long enough (a minute suffices at 6 min/rev for the inner planet), both platforms | The orbiting planets are seen to move on their circles; the star and the station stay fixed | SC-001, FR-003, US3-4 |
| 15 | Relaunch with `--no-bodies`; then with `--no-ship --no-debug-overlay --no-bodies` | No bodies, surface otherwise unchanged; then the uniformly black surface of 001/002's checks | FR-016 |
| 16 | Plain Release build on both platforms, with `--no-bodies` | No effect: bodies are drawn (the argument does not exist); no behaviour change | FR-016 |
| 17 | 011's check 25 by "the method", 60 s with orders, macOS and iOS, **before (`main`) and after (this branch)**, bodies on and `--no-bodies` | `allocs=0 allocframes=0` in every steady summary on both platforms with the bodies drawn; frame times within budget and not worse than `main` under the same conditions | SC-004, FR-017, US4-1 |

## Evidence

Record results below as checks are run.

| # | Result | Notes |
|---|--------|-------|
| 1 | *pending* | |
| 2–10 | *pending* | |
| 11a–11c | 11a PASS (T022, 2026-12-14); 11b PASS (T017, 2026-12-14); 11c *pending* | 11a: PASS by direct read of the four files. `StarSystem.swift` imports Darwin only, no Foundation; the model is structs of `Double`s and small enums (`BodyKind`, `Orbit`, `BodyPlacement`, `StarSystemBody`, `StarSystem`, `DrawnBody`), and `DrawnBodies` is `InlineArray<16, DrawnBody>` fixed-capacity stack storage (`StarSystem.swift:129`) with the hand-written slot-by-slot `==` (`StarSystem.swift:147`) — ~600 bytes on the stack, never allocating; `drawnBodies(atTick:)` fills it in place. `StarSystemList.swift` is the layer's second Foundation file, launch-time only (loaded once in `buildSetup`, nothing of it on the frame path). `FrameLoop.swift:67` stores `launchSystem` once as a `private let`, and step 4d (`FrameLoop.swift:484`) builds the frame's `DrawnBodies` inside the counted stretch (`sky_alloc_frame_begin`/`end` wrap `drawFrame`), with `?? .empty` for the load-failed launch (FR-008). `Renderer.swift:32,144` builds the three body textures once at init, every failure mapped to `RendererError.bodyImageUnavailable` (FR-012, C28); the per-frame encode (`BodySprites.swift:107–138`) is stack placement plus one 32-byte `setVertexBytes`, one texture bind and one 4-vertex draw per body through the ship's `pipelineState` — an empty `DrawnBodies` runs the loop zero times, a `nil` camera skips each body; no pipeline state, shader function or sampler of the bodies' own exists anywhere (no `makeRenderPipelineState` in `BodySprites.swift`, and `Shaders.metal` is byte-identical to `main`). 11b: `grep -rn "no-bodies\|DebugBodiesOption\|drawsBodies\|bodySprites" Sources/` gives 7 hits, all inside `#if SWIFTSKY_INSTRUMENTATION` — `Renderer.swift:94,98` (the `drawsBodies` declaration, inside the instrumented block), `Renderer.swift:297` (the `guard drawsBodies` inside `encodeBodies`'s conditional), `GameSurfaceView.swift:210` (the parse, inside `buildSetup`'s conditional) and `GameSurfaceView.swift:389,395,396` (the `DebugBodiesOption` type and its string, inside the file's instrumented block). The texture holder is named `bodyTextures` (plan.md's Project Structure), so no `bodySprites` hit exists at all. |
| 12 | PASS (T017, 2026-12-14, macOS instrumented build, observed by pixel analysis of screenshots) | Launch: the star's disc fills a 1,094-px box centred on the surface centre where the ship spawns (99.7% non-black, mean level 686/765 in a 200-px centre crop), the station fixed at (400, 0) exactly — its 120-px quad measured at the predicted position, 800 px right of the star's centre on the same line — with black space around (0.0% non-black in an empty-region crop): bodies above the background, below the ship drawn at the camera centre. Ordered the ship right ~500 units with synthetic clicks (CGEvent): the star's edge slides past, the station comes into view; clicks over the star logged `order view=(364,542) world=(0.03,−0.002)` — input converts to world points over a body exactly as before. The inner planet Thistle was flown to and photographed at its tick-computed position: a 400-px (200-unit) box centred within ±20 px of the deterministic position held a 66%-filled planet sprite (66.2% non-black, 105,887 px) — the orbit position law seen on device. The outer planet Marrow was chased but not caught on screen before the pass ended; it draws through the identical kind→texture path (C25), and its positions are pinned headlessly by US3. Window resized 1728×1084 → 1200×800 pt via System Events: the star's disc stayed ~1,094 px (one unit, one point) and the station kept its exact +800 px offset. All frame summaries during the flights read `allocs=0 allocframes=0` with bodies drawn (mean frame ~0.27 ms, budget 8.33 ms). The debug overlay's *text* did not appear in macOS screenshots; the pre-change HEAD (phase-2 worktree build) shows the same absence with `--debug-text`, so it is pre-existing on this Mac and not a 024 regression (the overlay text does render on the iOS simulator — see check 13). |
| 13 | PASS (T017, 2026-12-14, iPhone 18 Pro simulator ACE9EC4D-F2A5-463E-B32C-DE2128C93FBF, iOS instrumented build; simulator evidence, no physical device exists) | Launched via `simctl launch`: the star fills the view at the world origin (56.8% of the 2,622×1,206-px landscape surface non-black, bright-centred) above the black background, with the debug overlay's text rendering on the simulator. Taps/flights were **not** performed on the simulator — `simctl` has no synthetic-tap API — so the tap-lands-as-before half of the check is evidenced on macOS (check 12's synthetic clicks, including clicks over bodies) plus the unchanged input path (C33); recorded as simulator evidence without taps. |
| 14 | PASS (T021, 2026-12-14, macOS instrumented build + iPhone 18 Pro simulator ACE9EC4D-F2A5-463E-B32C-DE2128C93FBF, iOS instrumented build; observed by pixel analysis of screenshots) | macOS — the star and the station stay put: an idle pair at spawn 60.06 s apart (τ=8.31 → 68.37 of the launch, ~3,604 ticks) is pixel-identical — the star's disc (970×972-px blob, centroid (1727.5, 1085.6) = the surface centre) and the station (105×104-px blob at (2527.4, 1083.2), world (400, 0), exactly +799 px right of the star's centre) unchanged to 0.1 px, camera never moved (no orders). The planets move: the ship was ordered up ~1,800 units with synthetic clicks (CGEvent) to a vantage on Thistle's circle, and Thistle's 400-px sprite photographed at τ=162.29 and τ=188.27 — measured displacement (−806.5, +75.5) world units vs the tick law's predicted (−806.5, +66.6) for the 25.98-s interval: magnitude 810.0 vs 809.2 units (the chord of 26.0° of its 360°/360 s revolution, 0.1%), direction 0.6° apart, counter-clockwise at the top of the circle exactly as predicted. Marrow — the planet phase 3 never caught on screen — was then caught at a second vantage: its 300-px sprite photographed at τ=470.02 and τ=486.54 of a fresh launch, measured displacement (−93.5, −103.0) units vs predicted (−92.9, −102.6): magnitude 139.1 vs 138.4 units (the chord of 1.65° of its 360°/3,600 s revolution, 0.5%), direction 0.06° apart. Both orbiting planets seen to move on their circles while the fixed bodies stayed put. iOS simulator — the star and the station stay put: an idle pair 62.0 s apart (τ=9.37 → 71.37, ~3,720 ticks) is pixel-identical — 0 differing pixels in the star's 600×600-px centre region and the station's 200×200-px region (the station's 161×158-px blob at (2510.4, 602.2), its predicted screen position (2511, 603) within a pixel); the only differing pixels are the debug overlay's text block, and one counter line there gained a fourth digit glyph between the shots — the tick count crossing from three digits (~560) to four (~4,280) at 60/s, i.e. the simulation demonstrably advanced while the fixed bodies' pixels did not change. The orbiting planets could not be *seen* on the simulator: the camera is locked on the ship at the origin and no input path can order it away (no Simulator.app exists in the Xcode 27.3.0-RC install, `simctl` has no synthetic-tap API — `simctl io screenConfig geometry` rejects every size — and no physical device exists; phase 3's finding unchanged), and the planets never come within 1,800 units of the origin, always outside the ±437×±201-pt view. Their motion is verified on macOS above and pinned bit-exactly headlessly (checks 5–7, T020); recorded as simulator evidence without planet observation, in phase 3's precedent. |
| 15 | PASS (T017, 2026-12-14, macOS instrumented + iOS simulator) | macOS, `--no-bodies`: the whole window interior is black apart from the ship's small blob at the camera centre (6.4% non-black, all of it the ship, window edges and the Dock strip) — the surface otherwise unchanged. macOS, `--no-ship --no-debug-overlay --no-bodies`: the interior is uniformly black (1.3% non-black, and every non-black pixel is the OS Dock strip across the bottom, y 2,103–2,129 px of the window — no game content at all): the 001/002 black surface. iOS simulator, `--no-bodies`: 1.3% non-black — the ship and the debug overlay's text only, no bodies. |
| 16 | PASS (T017, 2026-12-14, macOS plain Release) | The plain Release executable contains zero occurrences of the string `no-bodies` (`strings -a` count 0). Launched with `--no-bodies`: bodies are drawn — the star fills its box at the origin (99.7% non-black, mean 686) and the station sits at (400, 0) (40.2% in its exact 120-px box), pixel-identical figures to the default instrumented launch: the argument has no effect and there is no behaviour change. |
| 17 | PASS (T023, 2026-12-14) | "The method of SKY-3" (011 quickstart), 60-second runs, instrumented optimised builds (`./Scripts/build-instrumented.sh`, Release + `SWIFTSKY_INSTRUMENTATION`) of `main` 3fb19f4 (before) and this branch (after), read with `log stream --predicate 'subsystem == "com.swiftsky.app" AND category == "frame"'` — the same platform, build mode, workload and method on both sides (constitution III). **macOS with orders** (Apple-silicon Mac, 120 Hz, 8.33 ms budget; three synthesized CGEvent-click orders per run, each flown to arrival — the 023 harness): main 62 summaries, branch bodies-on 61, branch `--no-bodies` 61; every steady summary reads `allocs=0 allocframes=0`, and the single non-zero summary per run is the harness's app-activation frame (frames=717: `allocs=6 allocframes=1` on main and on branch-bodies, `allocs=4` on branch-no-bodies — 023's check-14 precedent, the same point and size on both sides); the order-applying summaries read `eventallocs=1`, the drain's event-queue copy reported apart and not gated. Means: main 0.245–0.350 ms (final 0.349), branch bodies-on 0.201–0.264 (final 0.260), branch `--no-bodies` 0.198–0.276 (final 0.267) against the 8.33 ms budget, `dropped=0`, worst steady frame 4.10 ms. **macOS idle A/B** (011's check-7 method, 4 × 33 s alternating): main 0.2175/0.2239 ms vs branch bodies-on 0.2193/0.2347 ms — the bodies' cost ≤ +0.006 ms (+2.9 %), inside 011's 10 % / 0.1 ms PASS rule; every summary including the first reads `allocs=0 allocframes=0` in all four runs. **iOS simulator** (iPhone 18 Pro ACE9EC4D, iOS 27.3, 16.67 ms budget): synthetic taps are impossible on this machine (CGEvent clicks do not reach the simulator through the DeviceHub window; `simctl` has no tap API — phase 3's finding), so the 60-second runs are idle; the branch bodies-on run additionally caught 7 human tap-orders (3 arrivals) at the DeviceHub window mid-run, every one covered by `allocs=0 allocframes=0` summaries. The first (exempt) summary of every iOS run is the launch burst, `allocs=29–33 allocframes=4–5 eventallocs≈4400–4500`, identical in shape on main and branch (023's precedent); every steady summary reads `allocs=0 allocframes=0` in all three configurations. Means: main 0.188–0.242 ms (final 0.188), branch bodies-on 0.242–0.280 (final 0.263, the run with the incidental orders), branch `--no-bodies` 0.208–0.227 (final 0.213); idle A/B 2 × 60 s each: main 0.171/0.258 vs branch 0.186/0.192 — host noise dominates the simulator (~42 presented fps under load, 011's finding), and the branch sits inside 011's 0.1 ms allowance of main in every pairing. **gfxallocs** (the framework reference, reported apart): ~1080 per macOS run and 3360 per iOS run, front-loaded in the first summary, unchanged between main and branch. **Uncertainty:** run-to-run host noise (±0.05–0.09 ms on the simulator, and the with-orders means differing by flight proportion) exceeds any measurable bodies cost — the with-orders macOS gap favours the branch here, as it did for 023, which is why the idle A/B isolates the feature: ≤ +0.006 ms/frame. SC-004 and FR-017 hold: `allocs=0 allocframes=0` in every steady summary with the bodies drawn, on both platforms, frame times within budget and not worse than `main` under the same conditions. |
