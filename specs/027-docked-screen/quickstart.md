# Quickstart & Validation Guide: The Docked Screen

**Feature**: `027-docked-screen` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

How to verify every success criterion. The screen's guarantees are in
[contracts/docked-screen.md](./contracts/docked-screen.md), its data in
[contracts/snapshot-and-model.md](./contracts/snapshot-and-model.md), its actions and the
verification arguments in [contracts/intents-and-verification.md](./contracts/intents-and-verification.md);
shapes in [data-model.md](../data-model.md), reasons in [research.md](../research.md). The earlier
features' checks still apply, unchanged — including 025's channel checks and 026's docking checks,
which this feature builds on.

---

## Prerequisites

- Xcode 27 with the iOS 26 / macOS 26 SDKs and the Metal toolchain component.
- For the allocation and stall checks (check 16): the method in
  `specs/011-draw-allocation-counter/quickstart.md`, and a checkout of the bundle branch
  **before this feature's tasks** to measure the "before" figures on (same machine, same build).
- The bundle's earlier tickets implemented: 024's star system, 025's channel, 026's docking (the
  screen has nothing to show otherwise).

## One-command verification

```sh
./Scripts/verify.sh
```

Unchanged in usage: it builds every destination, runs the whole headless suite (now covering the
docked screen's derivations, the composed leave→undock transition, the market intent's no-op apply
and the debug arguments), and re-checks the instrumented/plain Release split. It is also the CI job
body — the required `verify` check runs it on every pull request (`.github/workflows/verify.yml`).

## Try it

```sh
./Scripts/build-instrumented.sh            # both platforms; prints each app's path
open -n .build/instrumented/Build/Products/Release/swiftSky.app --args --debug-docked
```

The screen appears at launch, naming the body the ship is docked at. Leave closes it and the sky
returns. On the iOS simulator: `xcrun simctl launch <device> <bundle> --debug-docked`. To see the
station case (Trade present), dock for real: tap the station — the ship flies there and docks
(specs/026), and the screen names the station with a Trade entry.

## Validation matrix

### Automated (headless)

| # | Check | Expected | Covers |
|---|-------|----------|--------|
| 1 | `./Scripts/verify.sh` | Exits 0; every existing and new test passes; no `warning:` lines; the instrumented/plain Release check still passes | SC-004 |
| 2 | `swift test --build-system swiftbuild` 10 times in a row | 10 identical passes | SC-004 |
| 3 | Derivation tests: visible ⇔ `isDocked`; Trade offered ⇔ kind == station (planet and station cases); title "Docked at %@" with a name, "Docked" alone for empty/absent | Each rule holds exactly; per-field model writes touch only the changed property | SC-004, FR-002, FR-004, FR-006, US1, US3 |
| 4 | Composed transition tests (simulation): docked at a body → apply `leave` → specs/026 FR-009's postconditions (ray placement, radius + 1, exact zero velocity, heading unchanged, no order created) and the screen state closed; `leave` while undocked → no change | The undock happens once, the screen closes only through the state | SC-004, FR-005, US2-1, US2-3, US2-4 |
| 5 | `openMarketRequested` tests: posting through the queue path; applying changes no state (the interim no-op, contracts/intents-and-verification.md T2) | One event, state bit-for-bit unchanged | SC-004, FR-006, US3-1 |
| 6 | Argument tests: `--debug-docked` docks at the nearest dockable body from launch (crafted systems: planet at origin; a station nearer than the planet); `--debug-docked-quiet` suppresses publishes; neither parses without the instrumentation conditional | Docks at the nearest dockable body only; quiet is publish-free; the Debug-argument precedent holds | SC-004, FR-011, US1, research R6 |

### Structural

| # | Check | Expected | Covers |
|---|-------|----------|--------|
| 7a | Read `Sources/SwiftSkyPlatform/Screens/DockedScreen.swift` | Source only under `Screens/`; reads only the model and the intent poster; no `Timer`, no clock, no tick counter, no direct simulation/loop/renderer reference; no `.animation`/transition anywhere; Leave carries the Escape shortcut (macOS) | FR-001, FR-007, FR-010, research R1/R7/R8 |
| 7b | `grep -rn "isDocked\|dockedBody" Sources/SwiftSkyPlatform/ --include="*.swift"` | The model's docked properties are written only by the snapshot application; the screen and its derivations are the only readers of the name/kind; no second copy of docked state outside the logic layer | FR-002, FR-007, 001 FR-015 |
| 7c | Read `UserFacingText.swift` + `Localizable.xcstrings` | Every screen string is a catalog member with a key (`docked.title`, `docked.titleFallback`, `docked.leave`, `docked.trade`, the labels) and no `defaultValue` | FR-004, SKY-15 |
| 7d | `grep -rn "debug-docked" Sources/` | Every hit inside `#if SWIFTSKY_INSTRUMENTATION` (025 FR-012's pattern, 023 check 10b's precedent) | FR-011 |

### Manual (running app, instrumented build unless said)

| # | Check | Expected | Covers |
|---|-------|----------|--------|
| 8 | macOS with `--debug-docked` | The screen appears at launch naming the nearest dockable body; Leave closes it and input returns; Escape closes it via Leave; the `docked` (026 FR-013) and applied-intent lines appear in the log | SC-001, FR-002, FR-005, US1, US2 |
| 9 | iOS simulator with `--debug-docked`; tap the screen's background and buttons | No `order` log line ever appears from a tap on the screen — the opaque layer is the isolation; the surface's 001 FR-009 label returns after Leave | SC-001, FR-003, US1-3 |
| 10 | Real dock at a **station** (tap it; 026): screen content, Trade | The screen names the station; Trade is present and enabled; pressing it logs the applied intent (a no-op until specs/028); Leave then closes the screen and the ship is outside the zone at rest | SC-001, FR-004, FR-005, FR-006, US3 |
| 11 | Real dock at a **planet** | The screen names the planet; **no Trade entry** — title and Leave alone (research R3, specs/028's delegated decision) | FR-006, US3 |
| 12 | VoiceOver / Accessibility Inspector, both platforms, screen open and closing | Focus moves to the title when the screen appears; every element labelled in reading order; the surface unreachable while open and reachable again after Leave | SC-002, FR-003, FR-010, US4-1, US4-6 |
| 13 | Dynamic Type at the largest accessibility size, both platforms | Text wraps; nothing truncated or clipped; Leave and Trade stay usable; one relayout per size change and none per publish | SC-002, FR-010, FR-008's transient allowance |
| 14 | iPad Split View at one-third width (and size changes while open) | The screen fits and stays usable through the change; on macOS a live-resize drag with the screen open keeps the app's own code under 5% of busy samples (012 SC-016) | SC-001, SC-002, FR-010, US4-3 |
| 15 | Reduce Motion on, both platforms | Opening and closing look identical to Reduce Motion off — no animation exists | FR-010, US4-5 |
| 16 | Performance, before/after, same machine and build mode: idle 30–40 s each of (a) screen closed, (b) `--debug-docked`, (c) `--debug-docked-quiet`; a docked session pressing Leave and Trade; read `allocs=`, `eventallocs=`, `mainworst=`, `mainover=`, frame times | Steady-state `mainworst` with the screen open matches the closed baseline and SKY-91's 0.0 ms static-screen figure; `allocs=0` on frames without input in every configuration; the intent frames report under `eventallocs=`; frame times within budget; the first-layout burst appears once per launch, first summary only, never on later opens; the frame summaries tick throughout the docked idle runs — the simulation demonstrably keeps running while the screen is open (FR-009); conditions and uncertainty recorded | SC-003, FR-008, FR-009, US5, research R9 |
| 17 | Plain Release build, both platforms, with `--debug-docked` on the command line, then a real dock | No argument effect (the screen does not appear at launch); a real dock still opens the screen — the screen is a shipping feature, only the debug argument is instrumented | FR-011, FR-001 |

## Evidence

Record results below as checks are run.

| # | Result | Notes |
|---|--------|-------|
| 1 | *pending* | |
| 2 | *pending* | |
| 3–6 | *pending* | |
| 7a–7d | *pending* | |
| 8–11 | *pending* | |
| 12–15 | *pending* | |
| 16 | *pending* | |
| 17 | *pending* | |

## Notes

### Baseline (T001 — green branch and check 16's before-figures)

**Check 1's baseline** — `./Scripts/verify.sh` run on the branch before any change (HEAD `3cbc818`,
2026-12-14): **VERIFICATION PASSED**, every stage green (design-file identity checks, layer-boundary
`swift build`, the headless `swift test` with its metal-device guard, both app targets, the
instrumented/plain Release split), **zero `warning:` lines**, and the Release-instrumentation check
passed (the instrumented macOS build carries the frame summaries, plain Release carries none — 001
check 27). The headless suite: **502 tests passed, 0 failed** (215 + 159 + 128 across the three test
targets), including the siblings' 024/025/026 suites. Raw run log: `/tmp/sky51-t001-verify.log`.

**Check 16's before-figures — the closed-screen idle, condition (a)** (SC-003's comparable
conditions, R9's method, 011 check 25: instrumented Release, frame summaries read from the unified
log, same machine and build mode the after-run (T024) must repeat):

- **macOS** 27.2.1, Apple M1 Pro, `./Scripts/build-instrumented.sh` + `open -n`, 1139×703-pt window
  at 2×, **no launch arguments, no input**, 45 s idle — 45 frame summaries, 41 steady after the
  launch window: `allocs=0 allocframes=0 eventallocs=0` on **every** steady frame; steady mean
  0.218–0.252 ms; worst frame 6.62 ms (budget 8.333); steady `mainworst=0.000000 ms` on all but two
  summaries (2.763 / 0.272 ms host-load outliers); the first summary alone carries the one-time
  first-layout burst (`mainworst=28.542 ms mainover=2`); `dropped=0 skipped=0` throughout.
- **iOS** iPhone 18 Pro simulator (iOS 27.3, `simctl install`/`launch`), **no launch arguments, no
  input**, 30 s idle — 15 frame summaries: `allocs=0 allocframes=0 eventallocs=0` on every steady
  frame; steady mean 0.214–0.225 ms; worst frame 12.17 ms (budget 16.667); `mainworst=0.000000 ms`
  on every summary after the launch window (the launch summary's `allocs=31 allocframes=4
  eventallocs=4540 mainworst=11.812 ms` is the first-layout burst; one 4.640 ms outlier at summary
  3); `dropped=0 skipped=0` throughout.
- Raw logs: `/tmp/sky51-p1/mac-closed.log`, `/tmp/sky51-p1/ios-closed.log` (captured via
  `/usr/bin/log stream --predicate 'subsystem == "com.swiftsky.app"'` on macOS and
  `simctl spawn … log show --start/--end` on iOS, 008's predicate, 026's method).
- Uncertainty (Principle III): single runs per platform; the two sub-budget `mainworst` outliers
  (2.763 ms macOS, 4.640 ms iOS) are host-load blips, not app work — both platforms' steady state
  sits at SKY-91's 0.0 ms static-screen figure, which is the budget the docked-screen after-runs
  (T024, conditions (b)/(c)) must match, not exceed.
