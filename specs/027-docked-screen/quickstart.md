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
| 1 | PASS at the phase-3 gate (T013, 2026-12-14), re-run **PASS at the phase-4 gate** (after T014–T016, 2026-12-14), re-run **PASS at the phase-5 gate** (after T018–T020, 2026-12-14), re-run **PASS at the phase-6 gate** (after T021–T022, 2026-12-14), and re-run **PASS at the final phase-8 gate** (T027, 2026-12-14, after all the screen's code and this phase's doc edits) | `./Scripts/verify.sh` after T009–T013: **VERIFICATION PASSED**, every stage green (design-file identity checks, layer-boundary `swift build`, the headless `swift test` with its metal-device guard — 215 + 159 + 133 tests across the three targets, including the new `DockedScreen` and `DebugDockedOption` suites — both app targets, the instrumented/plain Release split), **zero `warning:` lines**. Re-run after phase 4's code (the composed leave→undock, the Leave button): **VERIFICATION PASSED** again, every stage green, zero `warning:` lines; the headless suite now **221 + 159 + 133** tests (the simulation target +6: T014's `LeaveUndockTransitionTests`). Raw run logs: `/tmp/sky51-p3/verify.log`, the phase-4 gate's console, `/tmp/sky51-p5/verify.log` — the phase-5 re-run: **VERIFICATION PASSED**, every stage green, zero `warning:` lines; the headless suite now **221 + 159 + 140** tests (the platform target +7: T018's `TradeEntryTests`). The phase-6 re-run (after T021's accessibility mechanics): **VERIFICATION PASSED**, every stage green, zero `warning:` lines; the headless suite now **221 + 159 + 142** tests (the platform target +4: T021's `titleAccessibilityLabel` derivation cases in `DockedScreenTests`). Raw run log: `/tmp/sky51-p6/verify.log`. The final phase-8 re-run (T027): **VERIFICATION PASSED** — every stage green (the identity checks, the layer-boundary build, the headless suite at 221 + 159 + 142, both app targets, the Release-instrumentation split: the instrumented macOS build carries the frame summaries, plain Release carries none), **zero `warning:` lines**. Raw run log: `/tmp/sky51-p8/verify.log` |
| 2 | **PASS — ten identical passes** (T027, 2026-12-14) | `swift test --build-system swiftbuild` run **10 times in a row** on the final tree (after all the screen's code): every run exits 0 with the **identical** result — **221 + 159 + 142 = 522 tests** in 16 + 15 + 24 suites, **all passed, zero failures, zero skipped**, the same per-suite results every time. The one `warning:` line in each raw log is the build system's own `missing creator for mutated node` line — the known exclusion `verify.sh` itself documents and filters (Scripts/verify.sh line 49; not a compiler warning, and absent from `verify.sh`'s own zero-warning log above). Raw logs: `/tmp/sky51-p8/test-1.log` … `test-10.log`, the loop's ten exit codes in `/tmp/sky51-p8/ten-runs.txt` |
| 3, 5, 6 | PASS (T009, T010, T018 — 2026-12-14) | The derivation suite (`DockedScreenTests`: visible ⇔ the latest snapshot's flag, title "Docked at %@" / "Docked" fallback for the empty and absent name, per-field application) and the argument suite (`DebugDockedOptionTests`: parsing, exact strings, the origin launch position, planet-at-origin and nearer-station crafted systems, no-dockable-body degradation) pass headless — 10 tests in `swift test --build-system swiftbuild`; the whole suite green (see the note below). Check 5's suite landed with US3 (T018's `TradeEntryTests`, 7 tests): Trade offered ⇔ kind == station (station/planet/star cases, the kindless snapshot), the visibility tracking an applied kind change with the flag untouched (C6, M2), the bare case's equality and distinctness from the leave (T3), one market event through the queue path in order beside the leave (T1, T4), and the interim apply leaving each of four unlike states bit-for-bit unchanged — the no-op until specs/028 fills the apply (T2) |
| 4 | PASS (T014 — 2026-12-14) | The composed transition suite (`LeaveUndockTransitionTests`, beside 026's undock tests): the ray placement at exactly radius + 1 (four axial cases, bit-exact), the off-axis 3-4-5 case at the rule's own error bound, the docked-at-centre degenerate heading ray (both headings), the not-docked no-op bit-for-bit (three unlike states), the double press (first applies, second bit-identical inert) and the closed-screen state (`docked == nil` — what the publish reads) — 6 tests, green in the phase-4 gate's `swift test` run |
| 7a–7d | PASS (T023, 2026-12-14 — structural reads and greps on the landed phase-6 code) | **7a**: `Sources/SwiftSkyPlatform/Screens/DockedScreen.swift` is the screen's only source file (nothing else under `Screens/` mentions it); its only data sources are `let model: ScreenModel` and `let poster: (SurfaceEvent) -> Void` — no `Timer`, clock, tick counter, or simulation/loop/renderer reference (grep for `Timer\|DispatchSource\|clock\|tick\|CADisplayLink` matches only the doc comment that states their absence), no `.animation`/`.transition`/`withAnimation` anywhere, and Leave carries `.keyboardShortcut(.escape, modifiers: [])` under `#if os(macOS)`. **7b**: `grep -rn "isDocked\|dockedBody" Sources/SwiftSkyPlatform/ --include="*.swift"` gives 24 hits, every **writer** of a docked model property inside `ScreenModel` — `init(initiallyDocked:)` (C15's quiet exception, instrumented-only callers) and `apply(_:sequence:)`'s per-field writes (`ScreenModel.swift:60–62`); `ScreenSnapshot` builds the fields from the simulation state (`ScreenSnapshot.swift:58–68`); the readers are `DockedScreen`'s title/label/Trade derivations (this view alone), `ScreenChannel.decide` (025's publish machinery reading its own published snapshots — no stored copy), the host's single conditional (`GameSurfaceView.swift:74`) and `MetalSurfaceRepresentable`'s `screenOpen:` parameter (025's existing flag) — no second copy of docked state anywhere outside the logic layer. **7c**: all seven screen strings are catalog members — `docked.title`, `docked.titleFallback`, `docked.leave`, `docked.trade`, `docked.title.accessibilityLabel`, `docked.leave.accessibilityLabel`, `docked.trade.accessibilityLabel` — read through `UserFacingText` members (`dockedTitle(_:)`, `dockedTitleAccessibilityLabel(_:)`, the rest computed properties), and `Localizable.xcstrings` carries **no `defaultValue` on any key in the whole catalog** (grep count 0, JSON-checked per key). **7d**: `grep -rn "debug-docked" Sources/` gives 19 hits; every hit that is **executable code** is inside `#if SWIFTSKY_INSTRUMENTATION` — `DebugDockedOption` and both argument strings (`GameSurfaceView.swift:502–503`, inside the conditional spanning 356–533), the parsing and docked model creation (258–263), the `Setup` hand-off and use (107–133, 265–320), and `FrameLoop`'s quiet property and docked convenience initialiser (91–161, 198+). The 4 hits outside any conditional are **doc comments only** (`SimulationState.swift:75`, `Docking.swift:107`, `ScreenModel.swift:41`, `GameSurfaceView.swift:256`) — comments compile to nothing, exactly 023 check 10b's precedent (its one non-conditional hit, the metal fragment, dead code without its pipeline); the exclusion itself is proven behaviourally by check 17's plain-Release launch (argument inert) and verify's instrumented/plain Release split |
| 8 | PASS (T017, 2026-12-14 — check 8 in full, both halves; the open half's evidence below stands) | macOS 27.2.1, Apple silicon, instrumented Release (`./Scripts/build-instrumented.sh both`, rebuilt after phase 4's code), `open -n … --args --debug-docked`, 1139×703-pt window at 2×: the screen appears at launch naming **Cradle** with an `AXButton "Leave"` in the tree; **two tight synthetic clicks** (~11 ms apart) on Leave produce **exactly one** `screen leave applied` line and **zero** `order` lines — the second press applied as 026's not-docked no-op (C8, L3) — and the screen closes with the surface `AXHidden=false`; a probe click then reaches the game (input returned) and hits Cradle's zone from the undock placement → a real re-dock: `order view=(769.5, 351.5) world=(400.000000, 0.000000) dock=3`, `arrived world=(399.935330, 0.000240) ticks=1468`, **`docked body=Cradle ticks=1483`** (026 FR-013's line) — and the screen re-opens by itself through the publish; one **Escape** key press (CGEvent, virtual key 53) then closes it via Leave — a second `screen leave applied` line; the undock placement measured through the camera's hard lock (023): a probe click at view centre+(0, −200) logs `world=(500.999955, 199.904284)` → the ship sat at **(500.99996, −0.0957)**, distance to Cradle's centre (400, 0) = **101.0000007 = radius + 1** exactly — the degenerate heading ray, the real dock having left the ship ≈0.065 from the centre (FR-009's own boundary, exercised on device). iOS (iPhone 18 Pro simulator ACE9EC4D, iOS 27.3, taps through the Device Hub window by synthetic `CGEvent`, mapping re-derived and probe-verified: view = (1.20333·(sy−216.156), −1.20333·(sx−1151.013))): the docked launch shows the cover (framebuffer 98 % mid, title cluster 8977 bright px, the Leave button located by pixel analysis at view (436.9, 220.4)); the Leave tap logs **one** `screen leave applied` (18:47:41.391) with no `order` line, the screen's elements disappear from the AX bridge and the framebuffer is the sky again (58 % dark / 34 % bright), the surface's 001 FR-009 `AXImage` present; the placement probe tap at view centre−(150.33, 0) logs `world=(148.666667, 0.000000)` → the ship sat at **(299.000, 0.000) exactly** — the ray from Cradle's centre through the launch docked position (0, 0), at radius + 1, world y exactly zero, heading unchanged. Raw logs and captures: `/tmp/sky51-p4/mac-ch8-full.log`, `mac-open/closed/reopened/escape-closed.png`, `*-ax.txt`, `ios-ch8-full.log`, `ios-open/closed.png`, `ios-*-ax.txt`; the honest caveats below |
| 9 | PASS (T013, 2026-12-14) | iPhone 18 Pro simulator (ACE9EC4D, iOS 27.3), instrumented Release (`simctl install`/`launch` with `--debug-docked`), taps through the Device Hub window by synthetic `CGEvent` — the mapping re-derived this session with two probe taps on a plain launch and verified exactly (view = (1.2048·(screen.y−216.3), −1.2048·(screen.x−1150.7)): probe (900, 500) → `view=(341.666667, 302.000000)`, probe (1000, 400) → `view=(221.333333, 181.666667)`); the plain-launch control produced 3 order lines, then the docked launch: three taps on the open screen produce **no** `order` line and no non-launch `eventallocs` — the opaque layer is the isolation; the framebuffer captures show the cover (99 % cover-gray, title bright pixels — readable) and the AX bridge lists `AXStaticText "Docked at Cradle"`; quit + relaunch plain: the bridge lists `AXImage "swiftSky game surface" AXHidden=false` — the FR-009 label is back (Leave does not exist yet — quit and relaunch close, per T013's text). Caveats 2–4 below. Raw: `/tmp/sky51-p3/ios-docked2.log`, `ios-docked2-*.png`, `ch9-ios-*-ax.txt` |
| 10–11 | PASS (T020, 2026-12-14 — both platforms, both body kinds) | **Station (check 10)**. macOS 27.2.1, instrumented Release, plain launch, real dock by tapping Cradle: `order view=(369.5, 351.5) world=(400.000000, 0.000000) dock=3`, `arrived ticks=10967`, **`docked body=Cradle ticks=10982`** — the screen names the station (`AXStaticText "Docked at Cradle"`), **`AXButton "Trade" AXEnabled=true`** beside Leave; pressing Trade logs **`market open requested`** (the interim no-op, T2), the AX tree after is identical (title, Trade, Leave, surface hidden) and **zero** `order` lines appear — the press changed nothing on screen; Leave then logs `screen leave applied`, the surface is `AXHidden=false` again, and a probe click reads the ship at **(500.99, −1.18)** — distance to Cradle's centre **101.00 = radius + 1** exactly, outside the zone, at rest (the placement T014 pins headless). iOS (iPhone 18 Pro sim ACE9EC4D, instrumented, real dock by tap: `world=(400.000000, 0.000000) dock=3`, **`docked body=Cradle ticks=19368`**): the bridge lists `Docked at Cradle`, **`Trade AXEnabled=true`**, `Leave`; the Trade tap (located through the re-derived tap→view map, view (437, 199)) logs **`market open requested`** with the tree unchanged; Leave logs `screen leave applied`, and the placement probe at the view centre reads the ship at **(500.99, 1.37)** — distance **101.0** again. **Planet (check 11)**. The shipped system has no dockable planet (both planets orbit, no radius — 024/026 data), so the planet leg ran against a **crafted system substituted into the built app bundle's `star-systems.json`** (fixed dockable planet Thistle at (400, 0), radius 150, the station moved to (4000, 0) — a device-level substitution, no repo change): macOS `docked body=Thistle ticks=458` → the screen shows `AXStaticText "Docked at Thistle"` and **Leave alone, no Trade button anywhere in the tree**; iOS `docked body=Thistle ticks=1593` → `Docked at Thistle` + Leave only, Leave's bridge frame 20 pt higher than the station case (the stack without Trade); Leave closes both. Caveats: (a) the planet docking is against the crafted system — shipped data cannot produce it; (b) iOS bridge frames stay in their unrotated space (p4's caveat), so the button taps were located through the re-derived map and confirmed by their unique log lines; (c) the sim's rendered layer was not capturable by `screencapture` this session (the mirror captures white), so the iOS evidence is the AX bridge + the persisted unified log, no framebuffer captures. Raw: `/tmp/sky51-p5/mac-ch10-11-17-full.log`, `ios-ch10-11-full.log`, `mac-ch10-*.png`, `mac-ch11-*.png`, `*-ax.txt` |
| 12–15 | PASS for 12, 13 and 15 with honest caveats; **14 partial** — the macOS live-resize and the iPad rotation legs PASS, the iPad Split View ⅓ leg attempted and **recorded as unverified, never as passing** (T021–T022, 2026-12-14, US4) | **Check 12 (labels, order, surface)** — macOS (instrumented Release, `--debug-docked`, the AX API Accessibility Inspector reads): `AXStaticText "Docked at Cradle"` → `AXButton "Open the market"` → `AXButton "Undock and return to flight"` — every element labelled from the catalog's accessibility members (T008), in the layout's visual order (frames y 478.2 → 523.0 → 571.0); the surface `AXImage "swiftSky game surface"` **AXHidden=true** while open and **AXHidden=false** after Leave, with the screen's elements gone from the tree and one `screen leave applied` (19:23:45). iOS (iPhone 18 Pro sim): the bridge lists the same three labels in reading order (y 320.7 → 366.7 → 407.7); the Leave tap (view (437, 244.3) located by pixel analysis + the re-derived tap map, probe taps landing exactly on p3's figures) logs one `screen leave applied` (19:27:24), the elements disappear and the surface's `AXImage` is back. The iPad bridge shows the same three labels in portrait and after rotation. **Caveats**: VoiceOver's own audio was not run on any platform (p3's standing caveat 3 — it cannot be launched from the harness); the focus move (C3) is `@AccessibilityFocusState` set in the layer's `onAppear`, landing on the title — a keyboard `@FocusState` was measured first and left the AX focus on the window, never the title, so the assistive-focus API was chosen deliberately; VoiceOver's cursor is not observable without VoiceOver (`kAXFocusedUIElement` reads the window either way), so the focus evidence is the API's documented behaviour plus the structural onAppear set; the iOS bridge still does not surface the hidden flag (p3's standing caveat 2) — the surface's non-reachability on iOS rests on the same tested mapping macOS proves. **Check 13 (Dynamic Type AX5)** — iOS: `simctl ui content_size accessibility-extra-extra-extra-large` with the screen open re-fits the layout once — title one line at view y 84–124 (40-pt glyphs), Trade y 174–212, Leave y 262–299, all centred at x 437 inside the 874×402 view with ≥100-pt margins, nothing truncated or clipped (`ios-ch13-ax5.png`, pixel analysis); Leave tapped at its AX5 position logs `screen leave applied` (19:28:50) — usable; content size restored to `extra-extra-large` after. One relayout per size change and none per publish: the summaries adjacent to the size change carry the transient (`mainworst` 302.8/365.1/203.5 ms at the launch/size-change/restore bursts, `mainover` 15/1/2 — the sim under this harness's own load, heavier than SKY-91's 28–39 ms figure) and **every steady summary reads `mainworst=0.000000`**. macOS half: honest caveat — the system text size has no harness-settable key found (`AppleTextSize` absent; `com.apple.universalaccess` write-protected), so the macOS evidence is structural: the screen's only font is the platform text style `.title2` (Dynamic Type by construction), exercised at every window size of check 14. **Check 14 (Split View ⅓ / resizes)** — macOS **PASS**: three live-resize drags with the screen open (1139×703 → 1412×820 → 640×392, the app's minimum), the elements present and inside the window at every stop, and 012's method over the drags: the app's own code **5 of 389 busy main-thread samples (1.3% < 5%)** (`main-thread-share.py` PASS). iPad (iPad Air 11-inch M4, iPadOS 27.3): a real system-driven scene-size change with the screen open — the DeviceHub rotate (820×1180 → 1180×820): all three elements present and re-laid-out after the change (bridge + pixels, nothing clipped), Trade's probe presses log `market open requested`, Leave closes through the publish (`screen leave applied` 19:38:40) — fits and stays usable through the change. The **Split View ⅓ leg itself: attempted, not verified** — (a) dock-reveal + long-press drag-out of a second app through the DeviceHub's synthetic events (several hold/drop variants; the OS opened the second app fullscreen once and ignored the other drops), (b) App Switcher card pairing (the drag moved the card, no pair opened), (c) DeviceHub resize mode (the control is disabled for this canvas). It is identified as unverified, not reported as passing; the rotation and live-resize legs carry what is checkable from this harness (C12's fit-and-stay-usable). **Check 15 (Reduce Motion)** — iOS **PASS**: `ReduceMotionEnabled` written and verified in the sim, a docked open and a Leave close under it — the AX tree identical to the off run (same frames) and the open/close framebuffer profiles identical; restored to 0 after. macOS: honest caveat — `com.apple.universalaccess` refused the harness's write (protected domain), so Reduce Motion could not be enabled on the Mac; the requirement holds by construction: no `.animation`/`.transition`/`withAnimation` exists anywhere in `DockedScreen.swift` or `SwiftSkyPlatform` (grep, C13), so insertion and removal are single-frame state changes whatever the setting — the macOS open/close cycle of check 12 is that same single-frame change. Raw logs, captures and probes: `/tmp/sky51-p6/` (`mac-ch12-*-ax.txt`, `mac-ch14-sample.txt`, `mac-ch14-narrow-ax.txt`, `ios-ch12/13/15-*`, `ipad-landscape*`, `verify.log`) |
| 16 | PASS (T024, 2026-12-14 — after-figures measured this session, before-figures T001's baseline; conditions and caveats below) | Same machine and build mode as the baseline (Principle III): Apple M1 Pro, macOS 27.2.1, instrumented Release rebuilt from HEAD `41970d1` via `./Scripts/build-instrumented.sh both` after phase 6's code; iPhone 18 Pro simulator ACE9EC4D, iOS 27.3. Idle 40 s (macOS) / 32 s (iOS) each of (a) screen closed, (b) `--debug-docked`, (c) `--debug-docked-quiet`, no input; then a docked session pressing Trade and Leave. Frame summaries read from the **persisted unified log** (`log show` / `simctl spawn … log show` with each run's exact time window, 008's predicate). **macOS (a) closed**: 40 summaries — `allocs=0 eventallocs=0` on every steady frame, steady mean 0.207–0.266 ms, worst frame 3.64 ms (budget 8.333), steady `mainworst=0.000000` on all but two steady summaries (1.521 / 0.046 ms host-load blips), first-layout burst once in the first summary alone (`mainworst=31.063 mainover=1`), `dropped=0 skipped=0`. **(b) docked**: 39 summaries — identical: `allocs=0 eventallocs=0` everywhere, steady mean 0.185–0.259, worst 1.44 ms, steady `mainworst=0.000000` (two sub-ms blips), burst 16.160 once, first summary only, `dropped=0`. **(c) quiet**: 40 summaries — `allocs=0 eventallocs=0` everywhere, steady mean 0.201–0.229, steady `mainworst=0.000000` (two sub-ms blips), burst 6.703 once, first summary only; **one dropped frame** (`dropped=1`, worst 13.08 ms over the 8.333 budget once, ~23 s in) — a single host-load blip whose own summary reads `mainworst=0.000000`, honest caveat below. **(b)/(c) are indistinguishable from (a) and from the T001 baseline** (steady `mainworst` at SKY-91's 0.0 ms figure in all three; means inside each run's own spread) — no regression. **Docked actions session (macOS)**: ~20 s docked steady (`allocs=0 eventallocs=0 mainworst=0.000000`), then one click on Trade → `market open requested`, its frame reporting `eventallocs=1 allocs=0` (the press transient `mainworst=9.004 mainover=1` — the button's event handling; frame time 3.94 ms, within budget); ~4 s later one click on Leave → `screen leave applied`, its frame `eventallocs=1 allocs=0 mainworst=4.344 mainover=0`; steady again after; **zero `order` lines** — both presses landed on the screen, never the surface. **iOS (a) closed**: 10 summaries — launch burst in the first summary alone (`allocs=32 allocframes=4 eventallocs=4520 mainworst=150.854 mainover=6` — heavier than the baseline's 11.812: the first launch after a fresh install, the sim under this harness's load, the standing sim caveat), steady `allocs=0 eventallocs=0`, mean 0.215–0.234, `mainworst=0.000000` steady (0.237 / 0.011 blips), worst 12.13 ms (budget 16.667), `dropped=0`. **(b) docked**: 12 summaries — burst `allocs=29 eventallocs=4440 mainworst=11.157` first summary only, then `allocs=0 eventallocs=0` on every frame, steady mean 0.220–0.310 (settling from launch), steady `mainworst=0.000000`, worst 14.02 ms. **(c) quiet**: 11 summaries — burst `allocs=31 eventallocs=1459 mainworst=7.656` first summary only, then `allocs=0 eventallocs=0` everywhere, steady mean 0.236–0.250, steady `mainworst=0.000000`, worst 2.84 ms. **iOS docked actions session** (~62 s docked then the presses): ~21 steady docked summaries all `allocs=0 eventallocs=0 mainworst=0.000000` (mean 0.206–0.230) — the open, idle screen costs nothing for a full minute; the Trade tap (located by pixel analysis of the DeviceHub mirror at view (437, 194), the mapping re-derived per session: view = (1.2033·(sy−216.04), −1.2033·(sx−1151.0)), probe taps verified exactly) logs `market open requested`, its frame `eventallocs=1 allocs=0 mainworst=114.445 mainover=1` (the sim's own press-burst scale — check 13 recorded 302 / 365 ms launch/size bursts in the same sim, SKY-91's 28–39 ms figure is native-hardware; frame time 8.78 ms, within budget); the Leave tap (view (437, 244)) logs `screen leave applied`, its frame `eventallocs=1 allocs=0 mainworst=8.865 mainover=0`; steady after; zero `order` lines. **The burst never repeats on later opens**: the phase-4 session's real re-dock (same machine and build mode, `/tmp/sky51-p4/mac-ch8-full.log`) re-opened the screen at 18:43:59.7 inside a summary reading `allocs=0 eventallocs=0 mainworst=7.277 mainover=0` — a single sub-budget transient, nothing like that session's 28.416 launch burst. **The simulation demonstrably keeps running while docked**: the frame summaries tick throughout every docked idle run (macOS (b): `ticks=65 → 2285` over the 40 s; every iOS docked summary carries advancing ticks), and no paused flag exists anywhere — FR-009, SC-003's premise, US5-2. Raw logs: `/tmp/sky51-p7/{mac-a-closed,mac-b-docked,mac-c-quiet,mac-d-actions,ios-a-closed,ios-b-docked,ios-c-quiet,ios-d-actions}.log`, the probe-tap log and the hub capture `hub-docked.png` beside them. Uncertainty and caveats: single runs per configuration; the sub-ms `mainworst` blips and the one dropped frame are host load, not app work (their own summaries read `mainworst=0`); the iOS launch bursts vary widely run to run (11.157–150.854 ms across this session's four launches) — sim-load dependent, and first-summary-only in every case, so the comparison rests on the steady state, which is 0.0 in all six idle runs on both platforms |
| 17 | PASS (T020, 2026-12-14 — both platforms) | Plain Release (`.build/release-check`, the executable carries no `dropped=`/`worst=` instrumentation text). **macOS**: `open -n … --args --debug-docked` → the AX tree at launch is the surface alone (`AXImage "swiftSky game surface" AXHidden=false`) — no docked screen, the argument inert (D3); a real dock (tap Cradle) then opens the screen unaided: `AXStaticText "Docked at Cradle"`, **`AXButton "Trade" AXEnabled=true`**, `Leave` — the screen is a shipping feature and the argument the only instrumented part (FR-011, FR-001). **iOS**: plain Release installed and launched with `--debug-docked` → the bridge lists the surface alone at launch; a real dock (two taps along the session's map) opens `Docked at Cradle` with Trade and Leave. Plain Release writes no log lines — the AX bridge is the observable, and the screen's appearance after the real dock is the dock's own proof. Raw: `/tmp/sky51-p5/mac-ch17-arg-launch.png`, `mac-ch17-realdock-open.png` |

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

### Phase 7 measurement run (T024 — check 16), 2026-12-14, 19:42–19:49 CET

**Conditions (Principle III)**: the after-figures in check 16's row were measured on the same machine
as T001's baseline (Apple M1 Pro, macOS 27.2.1, 1139×703-pt default window at 2× on macOS; iPhone 18
Pro simulator ACE9EC4D, iOS 27.3) and the same build mode — instrumented Release
(`./Scripts/build-instrumented.sh both`, rebuilt from HEAD `41970d1` after phase 6's code, i.e. with
the complete screen: Trade, accessibility mechanics and all). Workload: idle, no input, no launch
arguments beyond the leg's own; 40 s per macOS leg, 32 s per iOS leg, one run each of (a) closed,
(b) `--debug-docked`, (c) `--debug-docked-quiet`, then one docked session per platform pressing
Trade then Leave (real OS event path: `CGEvent` clicks on the app window / through the frontmost
DeviceHub mirror, the mapping re-derived this session from two probe taps and verified exactly:
view = (1.2033·(sy−216.04), −1.2033·(sx−1151.0)), agreeing with p4's to 0.1 pt). Method: frame
summaries read from the **persisted unified log** (`log show` on macOS, `simctl spawn … log show` in
the simulator) with each run's exact start/end window and 008's predicate — the reliable source; the
live `log stream` of the earlier phases died when backgrounded (their standing caveat). The
before-figures are T001's baseline above, recorded on the same machine with the same script before
any of this feature's tasks.

**Honest caveats**:

1. Single runs per configuration (as the baseline was); the comparison is like-for-like but
   unreplicated. The steady state is unambiguous — `mainworst=0.000000` and `allocs=0 eventallocs=0`
   on every input-free frame in all six idle runs on both platforms — so the conclusion does not
   rest on the noisy tails.
2. Sub-budget `mainworst` blips (0.011–1.661 ms) appear on isolated summaries in every leg, and the
   macOS quiet leg dropped exactly one frame (worst 13.08 ms, one over the 8.333 budget, ~23 s in).
   These are host-load, not app work: the blip summaries themselves read `allocs=0 eventallocs=0`,
   and the same blips appear in the T001 baseline (2.763 / 4.640 ms). Neither (b) nor (c) shows any
   pattern (a) lacks — indistinguishable, no regression.
3. The iOS launch burst varies widely run to run (7.5–150.9 ms `mainworst` across this session's
   four launches vs the baseline's 11.8) — first-launch-after-install and sim-load dependent. It is
   first-summary-only in every run on both platforms, so the before/after comparison excludes it
   (first-burst excluded, as the check's protocol says).
4. The intent frames are transients by design: the Trade/Leave presses report under `eventallocs=1`
   with `allocs=0` (the event's own allocations, counted, not the frame's), and their one-frame
   `mainworst` (9.0 / 4.3 ms macOS; 114.4 / 8.9 ms iOS) is input handling — the same class as the
   launch and size-change bursts check 13 recorded in this simulator (302 / 365 ms), not steady
   cost. Frame times stayed within budget on both platforms' press frames (3.94 / 8.78 ms).
5. The macOS actions session's log window opened ~2 s after launch, so its own first-layout burst
   fell outside the capture; the burst is measured in legs (b)/(c) instead (16.160 / 6.703 ms, first
   summary only). The `allocs=4 mainworst=24.856` summary ~5 s into that session is the AX probe's
   own tree walk (an external accessibility query), not the screen's cost.
6. The "never on later opens" half of the burst rule is evidenced from the phase-4 session's log
   (`/tmp/sky51-p4/mac-ch8-full.log`, same machine and build mode one phase earlier): the real
   re-dock's re-open landed in a summary reading `allocs=0 eventallocs=0 mainworst=7.277
   mainover=0` — no burst repeat. This session's actions sessions close the screen but do not
   re-open it, so the re-open evidence is that log's.

### Phase 8 final verification and the acceptance-criteria diff audit (T025–T027), 2026-12-14

**Checks 1 and 2 (the gates)**: `./Scripts/verify.sh` on the final tree — **VERIFICATION PASSED**,
every stage green, zero `warning:` lines, the Release-instrumentation split passing (row 1); then
`swift test --build-system swiftbuild` **ten times in a row** — ten identical passes, 221 + 159 +
142 = 522 tests, all green, zero failures (row 2). Raw logs: `/tmp/sky51-p8/`.

#### The acceptance-criteria diff audit — against the final diff (`3cbc818..5e5235b` + this phase's doc edits)

Scope read: the seven implementation commits' full diff (42 files, +1,980/−648 — **no rendering-layer
file touched**, and `Scripts/verify.sh`, `Scripts/build-instrumented.sh` and `Package.swift`
unchanged, exactly as the plan requires), each FR and SC checked against the landed code and the
recorded evidence above. **Every check below was actually run; anything not run is named.**

- **FR-001 (a management screen under 001 FR-007a, opaque full-scene)**: `DockedScreen.swift` is the
  only new source file, under `Screens/` alone; the host's `.overlay` conditional is the whole
  presentation — never a modal; the `Color(white: 0.12).ignoresSafeArea()` cover is full-scene and
  opaque (check 9's framebuffer: 98–99 % cover-gray, the world not visible behind it). Verified:
  code read (7a), device captures (checks 8–9), the real-dock opens of checks 10/17 — a shipping
  feature, not an instrumented one.
- **FR-002 (visibility ⇔ the published docked flag)**: `GameSurfaceView` reads
  `ready.screenModel.isDocked` in one conditional and nothing else shows, hides or dismisses the
  screen; the model's docked properties are `private(set)`, written only by `apply(_:)`; the
  channel publishes a docked-flag change under 025's rules (check 3's last-change-wins tests).
  Verified: code read (7a/7b), the headless derivation suite, the device open/close cycles of
  checks 8–11 — including the real re-dock of check 8 re-opening the screen through the publish
  alone.
- **FR-003 (the surface unreachable, input isolated)**: the opaque layer's own hit-testing; the
  surface's `AXHidden=true` while open, `false` after (macOS end-to-end, check 12); taps on the
  open screen produce zero `order` lines on both platforms (checks 8–9), and a probe click after
  Leave reaches the game. Verified on device; the iOS bridge caveat is recorded (its AX bridge does
  not surface the hidden flag — the mapping macOS proves carries it).
- **FR-004 (the title names the body, "Docked" fallback)**: `dockedBodyName` from the snapshot,
  the `docked.title`/`docked.titleFallback` catalog members; verified headlessly (the empty and
  absent-name cases) and on device (Cradle, Thistle — checks 8, 10–11).
- **FR-005 (Leave = the composed undock)**: the button posts `screenLeaveRequested`; the drain
  applies `undock()` (026 FR-009); headless: the ray placement at radius + 1 bit-exact, the
  double press bit-identical inert, the not-docked no-op (check 4); device: one `screen leave
  applied` per press, the placement measured at radius + 1 on both platforms (check 8), Escape
  closing it on macOS, and no Leave reachable while undocked (the host's conditional is the only
  path to it).
- **FR-006 (Trade at stations, the interim no-op)**: `openMarketRequested` — a bare case, logged
  no-op apply, state bit-for-bit unchanged (check 5); Trade offered ⇔ kind == station headlessly
  (checks 3, 5); on device: the station case shows Trade enabled and its press logs `market open
  requested` changing nothing (check 10), the planet case shows Leave alone, no Trade anywhere
  (check 11 — against a crafted system, the shipped data having no dockable planet, the caveat
  recorded in that row).
- **FR-007 (everything from the channel, nothing scheduled)**: the screen's only data sources are
  `model` and `poster`; no `Timer`, clock, tick counter, simulation/loop/renderer reference, no
  `.animation`/`withAnimation` anywhere (7a); no second copy of docked state outside the logic
  layer (7b); per-field application so a flag-only publish re-renders nothing (check 3).
- **FR-008 (no steady cost)**: check 16 PASS — steady `mainworst=0.000000` and
  `allocs=0 eventallocs=0` on every input-free frame in all six idle runs on both platforms,
  indistinguishable from the closed baseline (T001, same machine and build mode); publishing
  outside the counted stretch (025's existing hop, `FrameLoop` read); frame times within budget,
  the press frames included; the Dynamic Type relayout transient allowance exercised and confined
  to the size-change bursts (check 13).
- **FR-009 (the simulation keeps running)**: the frame summaries tick throughout every docked
  idle run (check 16, macOS `ticks=65 → 2285` over the 40 s; every iOS docked summary advancing);
  no paused flag, no loop special case — `FrameLoop`'s diff touches only the drain's composed
  apply and the debug launch construction.
- **FR-010 (accessibility)**: every element carries its catalog accessibility label in the
  layout's order, assistive focus set to the title in `onAppear` (check 12, both platforms);
  Dynamic Type AX5 wraps without truncation, Leave usable (check 13, iOS; macOS structural — no
  harness-settable text size exists, the caveat recorded); Reduce Motion identical by construction
  (check 15, iOS run; macOS structural — the domain is write-protected, no animation exists);
  keyboard Leave on macOS (Escape, check 8); **iPad Split View at one-third width: attempted,
  NOT VERIFIED** — check 14's row records the three failed harness attempts and the legs that do
  carry the fit-and-stay-usable rule (the macOS live-resize and the iPad rotation). It is recorded
  as unverified, never as passing.
- **FR-011 (`--debug-docked`, instrumented only)**: re-pointed at the real screen, never a second
  one — `DebugDockedOption` (025's case, both arguments kept) now makes the simulation **start
  docked** at the nearest dockable body (`Docking.nearestDockTarget`, pure, the same eligibility
  and tie rules as the hit-test); the quiet twin suppresses the channel and creates the model
  docked (C15's exception). Verified: the argument suite headlessly (parsing, the crafted systems,
  the no-instrumentation guard — check 6), the device launches (checks 8–9: the screen appears at
  launch naming Cradle), and the plain-Release launch where the argument is inert (check 17, both
  platforms; 7d's grep — every executable hit inside `#if SWIFTSKY_INSTRUMENTATION`).
- **SC-001**: opens exactly on docking (checks 10–11's real docks), closes exactly on undocking
  (check 8's Leave cycle through the publish; the launch-docked state of checks 8–9 shows the same
  rule from the other side), across window sizes (macOS live-resize) and scene sizes (iPad
  rotation) — **except the iPad Split View ⅓ leg, unverified** (above). **SC-002**: labels, order,
  focus and the unreachable surface verified with the recorded caveats; VoiceOver's own audio was
  NOT RUN on any platform (the standing caveat — it cannot be launched from this harness); the
  evidence is the AX tree VoiceOver and the Accessibility Inspector both read. **SC-003**: check
  16 PASS, before/after on the same machine and build mode (Principle III), conditions and
  uncertainty recorded in that row and the phase-7 note. **SC-004**: checks 1–6 PASS — the
  visibility rule, the intents and their idempotence, the per-field skipping and the argument's
  parsing and placement rule all covered headlessly, the whole suite green in `verify.sh` and ten
  identical passes.
- **Sibling reconciliation (the plan's Complexity rows)**: 025's verification screen deleted
  (`Screens/VerificationScreen.swift`, −110) and its speed/hold snapshot fields retired with it —
  the retirement note appended to 025's quickstart (T025, pre-authorized by the orchestrator: its
  recorded evidence stands as history; the channel machinery and its tests unchanged); `leave`'s
  apply composed with 026's `undock()` (one transition, no order created); the `openMarketRequested`
  no-op seam as recorded. `CLAUDE.md` names spec 027, `DockedScreen.swift` and the new intent case
  (T026, edited on top of the branch's pre-existing uncommitted constitution-sync hunks, which are
  untouched).

**Audit verdict**: the implementation matches the spec's acceptance criteria; the checks that
could not be run are named above with their reasons (the iPad Split View ⅓ leg, VoiceOver's own
audio, the macOS Dynamic Type and Reduce Motion settings, the shipped-data planet case), recorded
as unverified wherever they stand, and none of the rest is reported as passing on their behalf.

### Phase 4 device run (T017 — check 8 in full), 2026-12-14, 18:43–18:48 CET

Machine, build and method as the phase-3 run above (Principle III): Apple-silicon Mac, macOS 27.2.1,
instrumented Release rebuilt from this branch after phase 4's code (`./Scripts/build-instrumented.sh
both`), both apps clean; iPhone 18 Pro simulator ACE9EC4D, iOS 27.3. Every input was the OS's real
event path — synthetic `CGEvent` clicks and (macOS) one Escape key press (virtual key 53) on the app
window, taps through the Device Hub window on iOS (mapping re-derived this session from probe taps
and verified exactly: view = (1.20333·(sy−216.156), −1.20333·(sx−1151.013)); the first probe tap was
consumed by window activation, an inactive window's first click — the mapping solved from the two
that reached the app agrees with p3's to 0.25 pt). The Leave button on iOS was located by pixel
analysis of the simulator framebuffer (2622×1206 at 3×: the button cluster at view (436.9, 220.4)),
not from the bridge's frames — see the standing caveat below. Headless half: the phase-4 gate's
`swift test --build-system swiftbuild` run — 221 + 159 + 133 tests across the three targets, all
green, including the new `LeaveUndockTransitionTests` suite; `./Scripts/verify.sh` **VERIFICATION
PASSED** after T014–T016 (zero `warning:` lines beyond the build system's known one, which
`verify.sh` itself excludes).

**What ran, in order (macOS)**: docked launch (AX dump open, capture) → two tight clicks on Leave
(~11 ms apart — both inside one publish round trip) → exactly one `screen leave applied`, zero
`order` lines, the screen closed and the surface `AXHidden=false` (capture) → a probe click at view
centre+(200, 0) (input returned; the tap landed inside Cradle's zone from the undock placement,
so it became the real re-dock leg) → `order … world=(400.000000, 0.000000) dock=3`, `arrived`,
`docked body=Cradle` — the screen re-opened by itself through the publish (AX dump, capture) →
one Escape press → closed, the second `screen leave applied` → the placement probe at view
centre+(0, −200): `world=(500.999955, 199.904284)` → ship at (500.99996, −0.0957), 101.0000007
from Cradle's centre. **(iOS)**: docked launch (framebuffer cover, button located) → the Leave tap
→ one `screen leave applied`, no `order` line, the elements gone from the bridge, the framebuffer
the sky again with the surface `AXImage` present → the placement probe at view centre−(150.33, 0):
`world=(148.666667, 0.000000)` → ship at (299.000, 0.000) exactly.

**The undock placement, on both platforms, through the camera's hard lock (023: the camera centre
is the ship's drawn position, 1 world unit = 1 point, no smoothing)**: a click at a known view
offset from the view centre logs the world point under it, and at rest that world point is
ship + offset — so the logged `world=` of a probe order measures the ship's position exactly.
Both measurements land on FR-009's rule: iOS (299, 0) is the ray from (400, 0) through the launch
docked position (0, 0) at radius + 1, world y exactly zero; macOS (500.99996, −0.0957) is 101.0000007
from the centre — the **degenerate heading ray**, because the real dock had left the ship ≈0.065
from Cradle's centre and the arrival heading was +x. The two device legs between them exercise
both of FR-009's placement rules; the bit-exact postconditions (velocity and rate of turn exactly
zero, heading unchanged, no order created, the double press bit-identical) are pinned headlessly
by T014's suite — no log line prints the velocity figure itself.

**Caveats (honest):**

1. The launch docking logs no `docked` line by design (T007: it was not a dock order, 026
   FR-013), so this run's FR-013 `docked` line comes from the real re-dock leg — exactly as the
   check's wording allows ("the `docked` (026 FR-013) and applied-intent lines appear in the log").
2. The macOS log evidence was read from the **persisted unified log** (`log show` with the
   session's time range), not a live stream: the live `log stream` died mid-session (p3's
   caveat 7 repeating — backgrounded streams do not survive); the persisted log is the same data,
   read after the fact, and every line cited above is in `/tmp/sky51-p4/mac-ch8-full.log`.
3. The double press and the Escape paths were run on **macOS only** (Escape is macOS's alone,
   C10; iOS has no dismissal key), and the double press is additionally pinned headlessly
   (T014's second-apply case, bit-for-bit). The iOS leg proves the Leave tap, the applied line,
   the closure through the publish and the placement.
4. The iOS AX bridge still does not surface UIKit's `accessibilityElementsHidden` and its
   element **frames are not in screen space** (p3's standing caveat 2, extended: the bridged
   button frame maps outside the app's view) — the closure evidence is the screen's elements
   disappearing from the bridge plus the framebuffer returning to the sky, and the button was
   located by pixel analysis instead.
5. The placement measurements rest on the ship being at rest with the camera hard-locked when
   the probe click lands (left ~2 s after each leave) and on the click's ±0.5-pt precision; the
   measured distances match radius + 1 to 7 × 10⁻⁷ (macOS) and exactly at the view's ⅓-pt
   rounding (iOS) — the residual sub-0.1-unit offsets are the drawn-pose blend and click
   precision, not the placement.
6. The clicks were given with the app window active (009 FR-003's `acceptsFirstMouse` is false by
   design; the first Device Hub probe tap was consumed by activation — noted above).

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
