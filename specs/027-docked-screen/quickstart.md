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
| 1 | PASS at the phase-3 gate (T013, 2026-12-14) — full-suite re-run pending for the final record (T028) | `./Scripts/verify.sh` after T009–T013: **VERIFICATION PASSED**, every stage green (design-file identity checks, layer-boundary `swift build`, the headless `swift test` with its metal-device guard — 215 + 159 + 133 tests across the three targets, including the new `DockedScreen` and `DebugDockedOption` suites — both app targets, the instrumented/plain Release split), **zero `warning:` lines**. Raw run log: `/tmp/sky51-p3/verify.log` |
| 2 | *pending* | |
| 3, 6 | PASS (T009, T010 — 2026-12-14) | The derivation suite (`DockedScreenTests`: visible ⇔ the latest snapshot's flag, title "Docked at %@" / "Docked" fallback for the empty and absent name, per-field application) and the argument suite (`DebugDockedOptionTests`: parsing, exact strings, the origin launch position, planet-at-origin and nearer-station crafted systems, no-dockable-body degradation) pass headless — 10 tests in `swift test --build-system swiftbuild`; the whole suite green (see the note below). Checks 4–5 are US2's/US3's suites — *pending* |
| 7a–7d | *pending* | |
| 8 | PASS on the open half (T013, 2026-12-14) — the Leave/Escape/log half lands with US2 (T017) | macOS 27.2.1, Apple silicon, instrumented Release (`./Scripts/build-instrumented.sh macos`), `open -n … --args --debug-docked`: the screen appears at launch naming the nearest dockable body — **Cradle**, the station at (400, 0), the shipped system's only dockable body (see caveat 1) — as an opaque full-scene cover (pixel analysis: 99 % cover, the world's sprites not visible behind, `ch8-macos-final-open.png`); the AX tree holds `AXStaticText "Docked at Cradle"` with the surface `AXImage "swiftSky game surface" AXHidden=true`; four synthetic `CGEvent` clicks on the open screen (background, upper area, the title itself, near the window edge) produce **zero** `order` lines and no `eventallocs` movement in any of the run's 11 frame summaries — the isolation holds (C9), the screen still open after; the same two click points on a plain launch the same session order twice (`order view=(310.000000, 231.000000) …`, `order view=(710.000000, 131.000000) …`) — the harness is proven to reach the game when the screen is not there; quit + relaunch without the argument: `AXImage "swiftSky game surface" AXHidden=false` — the 001 FR-009 label is back. Raw logs and captures: `/tmp/sky51-p3/mac-final-*.log`, `ch8-macos-final-*.txt/png` |
| 9 | PASS (T013, 2026-12-14) | iPhone 18 Pro simulator (ACE9EC4D, iOS 27.3), instrumented Release (`simctl install`/`launch` with `--debug-docked`), taps through the Device Hub window by synthetic `CGEvent` — the mapping re-derived this session with two probe taps on a plain launch and verified exactly (view = (1.2048·(screen.y−216.3), −1.2048·(screen.x−1150.7)): probe (900, 500) → `view=(341.666667, 302.000000)`, probe (1000, 400) → `view=(221.333333, 181.666667)`); the plain-launch control produced 3 order lines, then the docked launch: three taps on the open screen produce **no** `order` line and no non-launch `eventallocs` — the opaque layer is the isolation; the framebuffer captures show the cover (99 % cover-gray, title bright pixels — readable) and the AX bridge lists `AXStaticText "Docked at Cradle"`; quit + relaunch plain: the bridge lists `AXImage "swiftSky game surface" AXHidden=false` — the FR-009 label is back (Leave does not exist yet — quit and relaunch close, per T013's text). Caveats 2–4 below. Raw: `/tmp/sky51-p3/ios-docked2.log`, `ios-docked2-*.png`, `ch9-ios-*-ax.txt` |
| 10–11 | *pending* | |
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

### Phase 3 device run (T013 — checks 8 open half and 9), 2026-12-14, 18:31–18:36 CET

Machine, build and method as the baseline above (Principle III): Apple-silicon Mac, macOS 27.2.1,
instrumented Release rebuilt from this branch (`./Scripts/build-instrumented.sh both`) after phase
3's code, both apps clean; iPhone 18 Pro simulator ACE9EC4D, iOS 27.3. Every input was the OS's
real event path — a synthetic `CGEvent` click on the app window (macOS) and through the Device Hub
window (iOS, mapping re-derived per session exactly as 026's method requires) — never an in-app
hook. Logs via `/usr/bin/log stream --predicate 'subsystem == "com.swiftsky.app"'` (macOS) and
`xcrun simctl spawn booted log stream` (iOS), 008's predicate; the AX evidence via a purpose-built
probe (`/tmp/sky51-p3/axprobe.swift`, compiled with `swiftc`) that walks the process's
accessibility tree — the same AX UIElement API the Accessibility Inspector reads, printing role,
label, `AXHidden` and frame; pixel analyses with `/tmp/sky51-p3/pixels.swift` / `crop.swift`.
Headless half: `swift test --build-system swiftbuild` green — 215 + 159 + 133 tests across the
three targets, including the new `DockedScreen` and `DebugDockedOption` suites; `./Scripts/verify.sh`
re-run at the phase gate (check 1's row).

**What ran, in order**: macOS plain launch (negative control, 2 clicks → 2 `order` lines) → macOS
`--debug-docked` launch (AX dump open, capture, 4 clicks on the open screen → 0 `order` lines, AX
dump unchanged, screen still open) → macOS quit + plain relaunch (AX: surface `AXHidden=false`) —
then the same three legs on iOS (probe-tap calibration on the plain launch, 3 taps → 3 `order`
lines; docked launch with 3 taps → 0 `order` lines and no non-launch `eventallocs`; plain relaunch
AX). The macOS docked leg ran twice — the first instance's evidence was discarded (see caveat 5)
and everything recorded above is from the final binary.

**Caveats (honest):**

1. **The nearest dockable body is a station, not the planet at the origin.** R6's parenthetical and
   T013's text assume the SKY-40 planet sits at the launch position; the *shipped*
   `star-systems.json` has no dockable planet — both planets orbit and carry no docking radius, so
   the only dockable body is the station Cradle at (400, 0), and `--debug-docked` names "Cradle".
   The nearest-dockable rule itself is what R6/FR-011 specify and it is pinned headlessly for both
   shapes (T010's crafted systems: planet-at-origin docks at the planet; nearer-station docks at
   the station); the planet case on device is check 11's real dock, which lands with US3.
2. The iOS AX bridge does **not** surface UIKit's `accessibilityElementsHidden` — the raw tree
   keeps listing the surface while the screen is open (`ch9-ios-open-ax.txt`), so VoiceOver
   non-reachability on iOS rests on Apple's documented behaviour of the same tested mapping that
   macOS proves end to end (`AXHidden=true` open / `false` closed, `ch8-macos-final-*-ax.txt`) —
   025 check 12's standing caveat, same probe, same result.
3. VoiceOver's own audio was NOT RUN on either platform (it cannot be launched from here); the
   recorded evidence is the AX tree VoiceOver and the Accessibility Inspector both read.
4. Check 8's Leave/Escape and applied-intent half does not exist yet (US2, T017); the launch docking
   logs no `docked` line by design (T007: it was not a dock order, 026 FR-013), so the docked run's
   log carries frame summaries only — exactly as specified.
5. **A deviation found and fixed during the run**: the first build rendered the title in the
   inherited appearance's primary colour — black, unreadably, on the fixed dark cover (the iOS
   simulator runs light mode; caught by pixel analysis: title crop `minL=0.0 maxL=31.0`, no bright
   pixels). The screen now declares `.colorScheme(.dark)` for its content — the cover is a fixed
   dark colour whatever the appearance, so its text must stay light whatever the appearance — and
   every capture and log recorded above was retaken from the rebuilt, fixed binary (title crop
   `minL=31.0 maxL=255.0`, 8977 bright pixels).
6. The clicks were given with the app window active (`acceptsFirstMouse` is false by design, 009
   FR-003, so a click on an inactive window only brings it to front); the negative controls ran the
   same way, so the comparison is like for like.
7. An aborted first attempt read a dead log stream as "no order lines" (the stream had stopped when
   its app instance quit); the recorded runs each used a fresh stream per launch, and each leg's
   negative control proves the stream and the click path both work.
