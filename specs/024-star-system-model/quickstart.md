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
| 11a–11c | *pending* | |
| 12–16 | *pending* | |
| 17 | *pending* | |
