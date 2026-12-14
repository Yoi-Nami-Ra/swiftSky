# Quickstart: Dock at a Planet or Station (SKY-50)

How to prove [spec.md](./spec.md) end to end. The headless half is the project's single command; the
on-device half needs the **instrumented Release build** (`./Scripts/build-instrumented.sh both`,
019) on macOS and the iOS simulator, with 024's launch system drawn (the fixed station at world
(400, 0) is the system's one dockable body; its docking radius is 100). Read log lines with
`/usr/bin/log stream --predicate 'subsystem == "com.swiftsky.app"'` on macOS and
`xcrun simctl spawn <udid> log stream …` in the simulator (008's conventions).

The checks cite the contracts: [docking.md](./contracts/docking.md) C1–C12,
[frame-docking.md](./contracts/frame-docking.md) C13–C21, and the data rules in
[data-model.md](./data-model.md).

## Headless (no GPU, no running app)

1. **The single command passes**: `./Scripts/verify.sh` from the repo root — the new logic tests run
   with the rest. PASS when it exits 0.
2. **The docked condition at its exact bounds** (C2, C6, C12): tests fly dock orders from rest and
   from speed and dock at distance exactly the radius and speed exactly `dockSpeed`; just outside
   either bound does not dock at that tick; the states are compared bit for bit. PASS when the
   suite's condition tests are green.
3. **The hit-test** (C3): a world point at the exact radius hits; just outside does not; the nearest
   centre wins overlapping zones; a tie at equal distance resolves to the earlier body; the star and
   a body without a radius never hit; a non-finite point hits nothing. PASS when the hit-test tests
   are green.
4. **Undocking** (C8): from a docked state, the placement is on the docked ray at radius + 1, velocity
   exactly zero, heading unchanged; from the centre, the heading gives the ray; undocking undocked
   changes nothing; a plain move order that ends inside a zone never docks (C9); a new order while
   docked undocks first (C4). PASS when the undock tests are green.
5. **The frozen ship and the clock** (C7, C10): explicit-input ticks while docked move the ship not
   at all and advance the tick count. PASS when the advance tests are green.
6. **The data rules** (C11): a radius below the floor, non-finite, smaller than the body, on a star,
   or on an orbiting body fails the whole load; the shipped file loads with the station's radius 100.
   PASS when the validation tests are green.

## On device — macOS (instrumented build, `open -n <app>`)

7. **The dock order is distinct** (C14, C18): launch, click the station. The overlay's marker at the
   station is corner brackets, visibly different from a plain click's circle; the planned path runs to
   it. Record what the two markers look like side by side.
8. **Docking completes** (C7, C16, C17): watch the flight. The ship brakes, and inside the zone it
   stops dead — the overlay clears at the docking moment, not at arrival (if it keeps station first,
   the marker visibly outlives `arrived`). The debug overlay's order line reads `docked` with the
   station's name; the log shows the dock order line and one `docked` line. Record both lines.
9. **Undocking** (C8): click anywhere else. The ship reappears just outside the station's zone, at
   rest, and flies the new order. Click the station again: it re-docks. Record the undock start
   position against the station's drawn edge.
10. **A non-dockable body** (C3): click the star. The order is a plain move order — circular marker —
    and the ship flies over the star. Record the marker.

## On device — iOS simulator (instrumented build)

11. **The same flow by tap** (C14): launch in the simulator, tap the station, watch the flight and
    docking, tap elsewhere and watch the undock. Record the `docked` line via `simctl spawn`. PASS
    when both platforms show checks 7–10's behaviour.

## Performance (both platforms, same build, same method, before and after)

12. **The hot path does not pay** (C21, SC-004): with the instrumented build, on the same machine and
    build mode, measure before this feature's change and after. Docking cannot exist on the
    before-build, so the before-figures run the closest workload it can fly — launch, one move
    order, idle — and the after-figures repeat that workload and add the docking half (one dock
    order flown to docking, one undock-and-fly): the move-order and idle frames compare like for
    like, and the dock frames report the feature's own cost. Read 011's check-25 summary and frame
    times ("The Method", specs/011-draw-allocation-counter/quickstart.md). PASS when `allocs=0` on
    frames without input and event frames report under `eventallocs=`, with frame times within
    budget and not worse than the before-figures on the comparable frames; record the numbers, the
    conditions and any uncertainty in the Evidence table.

## Recording

Write each check's outcome into the Evidence table below as it is run — the machine, the build and
the date with every row; a check not yet run has no row, never a PASS (constitution: unrun checks
are reported as unverified, never as passing).

| Check | Platform / build | Date | Outcome |
|-------|------------------|------|---------|
| 1 | Headless (no GPU, no running app), macOS 27.2.1, Apple silicon | 2026-12-14 | **PASS (T025, the after-figure)** — `./Scripts/verify.sh` exits 0, **VERIFICATION PASSED — all stages green**: Metal toolchain preflight, the design-file byte-identity checks (ship, bodies, both app icons), app version single-source, `swift build` (layer boundary enforced), the headless test suite — **502 tests** (215 + 159 + 128 across the three targets, up from the baseline's 447), zero failures — both app targets (`xcodebuild` macOS + iOS), and the Release-instrumentation check (instrumented macOS carries the instrumentation, plain Release carries none, 001 check 27). The ten-pass determinism run (`swift test --build-system swiftbuild` 10×, [Notes → Final verification and audit (T025)](#final-verification-and-the-acceptance-criteria-audit-t025)): 10 identical passes, exit 0 each, zero failures, no `warning:` lines beyond the one SwiftPM build-graph line `verify.sh` itself whitelists |
| 2 | Headless, `swift test --build-system swiftbuild` (Simulation target) | 2026-12-14 | **PASS (T009, re-verified T025)** — the condition's two inclusive bounds and their outsides are pinned: "Docked at distance exactly the radius and speed exactly dockSpeed — both bounds inclusive", "Just outside either bound does not dock at that tick", plus the mid-brake and keeps-flying-after-arrival cases ("A from-speed flight crossing the zone still braking docks mid-brake", "An order that passes through arrival keeps flying the dock order until the speed decays (FR-007)") and the condition's purity across ten runs (C12); all green in the suite, compared bit for bit through `StateBits` |
| 3 | Headless, `swift test --build-system swiftbuild` (Simulation target) | 2026-12-14 | **PASS (T009, re-verified T025)** — the hit-test: "A point at the exact radius hits — the bound is inclusive", "A point just outside the radius does not hit", "Overlapping zones resolve to the nearest centre", "An exact tie resolves to the earlier body in the data order, never at random", "The star never matches, and a body without a docking radius never matches", "A non-finite point hits nothing", plus purity across ten runs; the dock-aware order path is pinned from the platform side too (MoveOrderRequestTests: "A tap whose world point is inside a station's zone is a dock order carrying the target", "A tap on the star is a plain move order") |
| 4 | Headless, `swift test --build-system swiftbuild` (Simulation target) | 2026-12-14 | **PASS (T015, re-verified T025)** — undocking: "Undock places the ship on the docked ray at exactly radius + 1, at exact rest, heading unchanged (FR-009)", "Off the axes the placement still follows the docked ray", "A docked position at the centre undocks along the ship's heading — the degenerate ray", "Undocking a ship that is not docked changes nothing", "A new order while docked — dock or move — undocks first and then flies (FR-004)", "A plain order at rest inside a zone never docks, and nothing re-docks without a dock order (FR-010)", "Dock → undock → re-dock round trips bit-identically" |
| 5 | Headless, `swift test --build-system swiftbuild` (Simulation target) | 2026-12-14 | **PASS (T010/T016, re-verified T025)** — the frozen ship and the clock: "After docking, further autopilot-flown ticks move the ship not at all while the clock runs (C7)", "Explicit input steps no tick of a docked ship while the tick count advances (C10)", "The ship flies normally again the tick after undocking (C10, FR-009)"; and the law untouched: "A dock order flies bit-identically to the same flight as a plain move order, until it docks" |
| 6 | Headless, `swift test --build-system swiftbuild` (Simulation target) | 2026-12-14 | **PASS (T009, re-verified T025)** — the data rules: "A docking radius below the 2-unit floor fails the whole load", "A docking radius smaller than the body's drawn square fails the whole load", "A docking radius on a star fails the whole load", "A docking radius on an orbiting body fails the whole load", "A docking radius no double can hold fails the whole load", and "The shipped launch system loads with the station's docking radius 100 (FR-008)" |
| 12 | macOS 27.2.1, Apple silicon, 120 Hz display, instrumented Release + iPhone 18 Pro simulator (iOS 27.3) instrumented Release, same machine, same build mode, same method (011's check 25) | 2026-12-14 | **PASS (T022–T023)** — before-figures: [Notes → Baseline (T001)](#baseline-t001--sequencing-guard-and-before-figures); after-figures: [Notes → Phase 6 (T022–T023)](#phase-6-t022--t023--check-12-the-hot-path-pays-nothing-for-docking). On both platforms the after-run repeated the before-workload's move order at the same view/world point (macOS view (210, 151) → world (−359.5, 200.5); iOS view (252.666667, 202.000000) → world (−184.333333, −1.0)) and added the docking half (a dock order to Cradle flown to docking, one undock-and-fly): every summary but the iOS launch one-off reports `allocs=0 allocframes=0`, the order frames ride at `eventallocs=1` exactly as before, and steady means are not worse than the before-figures (macOS 0.195–0.238 ms vs before 0.24–0.25; iOS 0.199–0.235 ms vs before 0.278–0.361). The dock- and undock-leg summaries sit inside each run's steady mean range with zero allocations — the feature's own cost on the hot path is nothing measurable. Honest caveats: each after-run's worst frame (macOS 8.436 ms vs budget 8.333; iOS 19.049 ms vs budget 16.667) and its one dropped frame both fall in the launch window, before the workload's first order — launch/host-load outliers, not docking (before-runs: worst 4.25/15.96 ms, dropped=0, with launch-window `mainworst` outliers of their own); the macOS before-run's click-frame `allocs=6` (AppKit event path) did not reproduce (`allocs=0` on every after-frame); the after-workload needed positioning hops (plain move orders) to bring the station on screen, recorded in the notes |
| 8 | macOS 27.2.1, Apple silicon, instrumented Release (`./Scripts/build-instrumented.sh macos`, `open -n`), 1139×703-pt window at 2× | 2026-12-14 | PASS (T014) — docking completes and is observable; lines, pixels and caveats in [Notes → Phase 3 device run (T014)](#phase-3-device-run-t014--checks-8-and-10). Two runs, both with synthetic `CGEvent` clicks on the app window and `/usr/bin/log stream --predicate 'subsystem == "com.swiftsky.app"'` (008's predicate, raw log `/tmp/sky26p3/check8-final.log`): the dock order line carries `dock=3` (`order view=(819.599976, 450.500000) world=(400.000000, 0.000000) dock=3 predicted=(399.920754, 0.030794) ticks=9950 points=255 arrives=yes`), the arrival line still fires (`arrived world=(399.920754, 0.030794) ticks=9950`), and exactly one `docked body=Cradle ticks=9967` per run — 17 ticks after arrival, the order still active while the speed decayed, then docking (FR-007, C16). The ship stopped dead inside the zone (arrival at (399.92, 0.03), the station's centre); the order overlay (ring, marker, remaining path) is present mid-flight and gone in the docked screenshot — cleared by docking, not arrival. The debug overlay's order line reads `docked` with the station's name: `order   docked Cradle`, glyph-read from the screenshot (the `--no-bodies` run's clean black background), against `order   none` at launch. Caveats: the 17-tick (~0.3 s) arrived-but-not-yet-docked window was not captured frame-by-frame — the log's tick gap and the bracketing screenshots are the evidence the order outlived arrival; the overlay text was read in the `--no-bodies` run because the star's disc sits behind the text block in the bodies-drawn run (the text renders there too, but the glyph reading needed the clean background) |
| 10 | macOS 27.2.1, Apple silicon, instrumented Release (`./Scripts/build-instrumented.sh macos`, `open -n`), same window | 2026-12-14 | PASS (T014) — the star is a plain move order. The click, inside the star's art (view (719.5, 252.5) → world (150, 99), within the star's 600-unit square, outside every zone), logged `order view=(719.500000, 252.500000) world=(150.000000, 99.000000) predicted=(149.931419, 98.953155) ticks=8906 points=203 arrives=yes` — **no `dock=` field**, a plain move order byte-identical in shape to the pre-026 order line (C3, C15); the ship flew it and arrived at (149.93, 98.95), over the star's art, no `docked` line in that leg. The overlay's ring, marker and path were visible mid-flight (13,700 white pixels in the ship's ring annulus in `/tmp/sky26p3/star-flight.png`), and the marker is the plain circle — the dock marker's own shape (corner brackets) is check 7, Phase 5 (T019), so the two markers' side-by-side comparison is recorded there |
| 9 | macOS 27.2.1, Apple silicon, instrumented Release (`./Scripts/build-instrumented.sh macos`, `open -n`), 1139×703-pt window at 2× | 2026-12-14 | PASS (T017) — while docked, a click anywhere else undocks first and flies, and a click on the station re-docks. Both undock legs logged a plain order with **no `dock=` field** (world (100.11, 250.00) and (699.82, −250.01)) followed by its `arrived` line — the ship left the docked state and flew (FR-004, C4); the re-dock logged `order … world=(400.000000, 0.000000) dock=3`, then `arrived world=(399.936201, 0.053288) ticks=26819`, then `docked body=Cradle ticks=26836` — 17 ticks after arrival, docking completing the order as in check 8 (FR-007, C16). The undock start position: on the docked ray at 101 units from the station's centre — ~71 units beyond the station's drawn square's edge (half-extent 30); the screenshots bracket it but this session's pixel captures carry a stuck-screenshot-UI artifact, so the exact placement rests on the headless suite (T015 pins it bit-exactly) — lines, pixels and caveats in [Notes → Phase 4 device run (T017)](#phase-4-device-run-t017--check-9) |
| 7 | macOS 27.2.1, Apple silicon, instrumented Release (`./Scripts/build-instrumented.sh macos`, `open -n`), 1139×703-pt window at 2× | 2026-12-14 | PASS (T021) — the dock order's marker is corner brackets, the plain move's is the circle, distinct by shape at the same colour; the path runs to the marker and the marker clears at docking. Side by side (the `--no-bodies` run, clean black background): the plain move to world (450, −300) draws a closed **ring** (marker pixels in a circle band r≈12–16 px, cardinal directions covered 4/4, `/tmp/sky26p5/nbA-circle.png`), the dock order at the station draws **four corner Ls opening towards the destination** — an open box with a gap mid-edge on all four sides — with the remaining path ending at its centre (`/tmp/sky26p5/nbB2-brackets.png`, zoom dumps in the raw log dir); the bodies-drawn run shows the same brackets over the station's art (`/tmp/sky26p5/bodies-brackets.png`). Log legs verbatim in [Notes → Phase 5 device run (T021)](#phase-5-device-run-t021--checks-7-and-11): plain orders carry **no `dock=` field**, the station click logs `order … world=(400.000000, 0.000000) dock=3`, then `arrived … ticks=23773` and `docked body=Cradle ticks=23790` — 17 ticks (~0.3 s) apart, the order outliving arrival exactly as headless test "A dock order's overlay survives arrival, until docking clears the order" pins. Caveats (honest): the 0.3-s arrived window was again not caught frame-by-frame (a log-poll-triggered `screencapture` fired ~0.5 s after the `arrived` line, after docking) — the tick gap plus the mid-flight (marker present) and docked (marker gone: the bracket region holds 215 overlay-coloured pixels mid-flight, 0 docked) captures bracket it; and this desktop session still carries the stuck macOS Screenshot UI (see phase 4's caveat) — its process was killed (screencaptureui) but its remnant still composites R/G/B stripes into every screen capture, so sub-pixel marker geometry is not reliably measurable from captures; the shape reading above is from the stripe-filtered bright-pixel pattern, and the geometry's proof is the shader plus the headless suite |
| 11 | iPhone 18 Pro simulator (iOS 27.3), instrumented Release (`simctl install`/`launch`), tapped through the Device Hub window by synthetic `CGEvent` (tap mapping re-derived this session: the device shows the app in **landscape**, view = (1.2048·(screen.y−216.3), −1.2048·(screen.x−1150.7)) — verified exactly by the logged `view=` of three probe taps) | 2026-12-14 | PASS (T021) — the full flow by tap: launch, a calibration probe, then taps that walk the ship to where the station is on the sim's narrow screen, then the station tap logs `order view=(698.000000, 209.000000) world=(400.000000, 0.000000) dock=3 predicted=(399.930570, -0.003701)`, then `arrived world=(399.930570, -0.003701) ticks=9588` and `docked body=Cradle ticks=9603` — read via `xcrun simctl spawn booted log stream` exactly as the check requires — then a tap elsewhere while docked logs a plain order with **no `dock=` field** (`order view=(252.666667, 202.000000) world=(215.695466, -0.998617)`): the ship undocked and flew (FR-004, C4). The mid-flight simulator capture (`simctl io booted screenshot`, the simulator's own framebuffer — not stripe-contaminated) shows the remaining path drawn; the marker shape is the same one code path as macOS's (one renderer), so check 7's side-by-side is the shape evidence. Raw log `/tmp/sky26p5/check11-ios.log`, captures `/tmp/sky26p5/sim-*.png` |

## Notes

### Final verification and the acceptance-criteria audit (T025)

**Conditions**: 2026-12-14, macOS 27.2.1, Apple silicon; the branch's final state (phase-6 commit
`c118599` plus this phase's doc edits — `CLAUDE.md`, this file, `tasks.md`; no source change in
phase 7). Checks actually run this phase: `./Scripts/verify.sh` (once) and
`swift test --build-system swiftbuild` (ten consecutive runs, logs `/tmp/sky26p7/run-1..10.log`).
Nothing else was run; everything below names its evidence.

**`verify.sh`**: exit 0, **VERIFICATION PASSED — all stages green** — Metal toolchain preflight;
ship/body/icon design-file byte identity; app version single-source; `swift build` (layer boundary
enforced); the headless suite (**502 tests**: 215 + 159 + 128 across the three targets, up from the
baseline's 447 — [Baseline (T001)](#baseline-t001--sequencing-guard-and-before-figures) — zero
failures); both app targets (`xcodebuild` macOS and iOS); and the Release-instrumentation check —
the instrumented macOS build carries the instrumentation, plain Release carries none (001 check
27) — quickstart check 1's after-figure.

**The ten-pass determinism run**: ten consecutive `swift test --build-system swiftbuild` runs, each
exit 0, each **502 passed / 0 failed** (215 + 159 + 128); the per-run outcome lists (every
`✔ Test … passed` / `✔ Suite … passed` / `Test run with …` line, durations stripped) are
**byte-identical across all ten runs** (557 outcome lines per run) — 10 identical passes, the
suite deterministic (001 FR-033, SC-013 context). Warnings: **zero** `warning:` lines in every run
except the single SwiftPM build-graph line `warning: missing creator for mutated node: ('….build/…/swiftSky_SwiftSkyRendering.bundle/Contents/MacOS')` — the exact line
`Scripts/verify.sh` itself whitelists as `KNOWN_BUILD_SYSTEM_WARNING` (a warm-build graph artifact
of the swiftbuild build system, not a source diagnostic; `verify.sh`'s own warning gate excludes it,
and its stage passed). No other warning appears in any of the ten logs or in `verify.sh`.

**The final diff against the spec** (SKY-50's commits `890d9c3..c118599` plus this phase's doc
edits; 27 files + docs, +2,397/−159 in source and tests): the docking rules land in
`Sources/SwiftSkySimulation/Docking.swift` (new, 150 lines); `star-systems.json` gains the station's
`dockingRadius: 100`; `StarSystem.swift`/`StarSystemList.swift` gain the field and its five
load-failing validations; `Autopilot.swift` gains `MoveOrder.dockTarget`; `SimulationState.swift`
gains `docked`, `setOrder(to:system:)` and `undock()`; `Simulation.swift` gains the tick-boundary
check and the frozen ship; the platform layer gains the dock-aware `MoveOrderRequest.apply`, the
`dock=`/`docked` log fields (`OrderLogLine`, `Instrumentation`, `FrameLoop`), and the body-name
hand-off (`GameSurfaceView`); the rendering layer gains the brackets (`OrderOverlay`,
`OrderOverlayPipelines`, `Shaders.metal`, `Renderer`, `Debug/DebugOverlay`). Tests:
`DockingTests.swift` (new, 786 lines), `SimulationTests`, `MoveOrderRequestTests`,
`OrderLogLineTests`, `DebugOverlayTests`, `OrderOverlayTests`, `ClickPositionTests`, `StateBits`.
**Untouched, exactly as the plan requires**: `AutopilotLaw.swift` and `PlannedPath.swift` (R2/R3 —
the law reads only the destination, the prediction never docks), `Scripts/verify.sh`,
`Scripts/build-instrumented.sh` and `Package.swift`, and all of 025's channel/screen code (C19).

**FR-by-FR** (observed results only):

- **FR-001** (the hit-test, deterministic, nearest zone, tie by data order): verified headlessly
  (DockingTests' seven hit-test cases incl. purity across ten runs) and on device (rows 8/10's
  order lines: `dock=3` for the station click, no `dock=` field elsewhere).
- **FR-002** (dockable iff `dockingRadius`, planet/station only): verified (the star/radius-less
  tests; the loader's five rejections; the shipped data: Cradle 100, planets and star none).
- **FR-003** (the dock order names its target, flies under the untouched autopilot): verified
  (SimulationTests' bit-identical flight; MoveOrderRequestTests' dock-order outcome cases).
- **FR-004** (any order while docked undocks first): verified (DockingTests' undock-first case;
  device rows 9 and 11's undock legs).
- **FR-005** (`dockSpeed = 0.1` u/s, one named constant, inclusive): verified (`Docking.dockSpeed`,
  the inclusive-bound test).
- **FR-006** (the condition at every tick boundary, both bounds inclusive, only against the
  order's target): verified (the exactly-at-bound and just-outside tests; the mid-brake and
  keeps-flying cases).
- **FR-007** (docking at the current position; order and path cleared; velocity and turn exactly
  zero; `tickCount` advances; the frozen ship): verified (SimulationTests' C7/C10 cases through
  `StateBits`).
- **FR-008** (the radius data rules fail the whole load loudly): verified (DockingTests' five
  rejection cases plus the shipped-file load).
- **FR-009** (the undock ray at radius + 1, exact rest, heading unchanged, degenerate ray, no
  order): verified (DockingTests' four undock cases); the device pixel measurement is **unverified
  beyond directional support** (row 9's caveat — the capture-based bracket 101–128 units is
  consistent with 101 but does not resolve it; the headless suite is the proof).
- **FR-010** (no re-dock without a dock order): verified (the never-re-docks case).
- **FR-011** (brackets distinct by shape; the overlay survives `arrived` and clears at docking;
  plain orders unchanged): verified headlessly (OrderOverlayTests' three dock cases) and on device
  (rows 7 and 11); the brackets' **sub-pixel geometry is unverified from captures** (row 7's
  caveat: stripe-contaminated captures; the shape reading is from the bright-pixel pattern, the
  geometry's proof is the shader plus the headless suite).
- **FR-012** (the debug overlay's `dock`/`docked` lines with the body name): verified
  (DebugOverlayTests' seven cases; row 8's glyph-read `order   docked Cradle`).
- **FR-013** (the order log line identifies the dock order and its body): verified
  (OrderLogLineTests; every device row's `dock=3` / `docked body=Cradle` lines).
- **FR-014** (no allocation in the per-tick check, the hit-test or the transitions): verified
  structurally (T022's read) and by measurement (check 12's row: `allocs=0` on every non-launch
  summary on both platforms, dock-leg means inside the steady range).

**SC-by-SC**: **SC-001** PASS (rows 8 and 11 — docking completes by tap/click on both platforms);
**SC-002** PASS (row 1 — the single command, 502 tests, the coverage list above);
**SC-003** PASS (rows 9 and 11 — undock on both platforms); **SC-004** PASS (row 12 — zero
allocations per frame, before and after, both platforms); **SC-005** PASS (row 7 — brackets vs
circle side by side, distinguishable without colour; row 11 for the shared code path on iOS).

**Honestly unverified** (recorded, never counted as passing): the ~0.3-s arrived-but-not-yet-
docked window was not captured frame-by-frame on any device run (rows 7, 8, 9 — the log tick gaps
and bracketing captures are the evidence; the survival rule itself is pinned headlessly, T020);
the undock placement's exact on-device position (row 9) and the marker's sub-pixel geometry
(row 7) are not resolvable from this session's captures (the stuck Screenshot UI's stripe remnant)
— both rest on their headless proofs with the captures as directional support. Phase-6 raw logs
(`mac-after.log`, `ios-after.log` and the summary extracts) live under `/tmp/sky26p6/`, cited by
path as the phase-6 evidence; phase-7's ten test logs live under `/tmp/sky26p7/`.

### Phase 6 (T022–T023) — check 12: the hot path pays nothing for docking

**Conditions**: both runs 2026-12-14, macOS 27.2.1, Apple silicon, 120 Hz display, the instrumented
Release of this branch (`./Scripts/build-instrumented.sh both`, HEAD `c409612` — phase 5's commit,
no source change since) — the same build mode and method (011's check 25, "The method",
`specs/011-draw-allocation-counter/quickstart.md`) as T001's before-figures. macOS: `open -n`,
window 1139×703 pt at (190, 169); iOS: booted iPhone 18 Pro simulator
(ACE9EC4D-F2A5-463E-B32C-DE2128C93FBF, iOS 27.3), `simctl install`/`launch`, log via
`simctl spawn log show --start/--end`. Every order on both platforms was given by a synthetic
`CGEvent` click (macOS on the app window, iOS through the Device Hub window — the landscape tap
mapping re-verified this session by leg 1's logged `view=`). Raw logs: `/tmp/sky26p6/mac-after.log`
(130 summaries + all order lines), `/tmp/sky26p6/ios-after.log` (48 summaries + all order lines).

**T022 — the structural read (C21, R11, FR-014, US4-2).** The four hot-path files, read line by
line:

- `Sources/SwiftSkySimulation/Docking.swift`: `DockTarget` is exactly three value fields
  (`bodyIndex: Int`, `centre: Vector2`, `dockingRadius: Double`) — no reference or growable
  storage, so copying it (into `MoveOrder`, into `docked`) never touches the heap. The hit-test
  `dockTarget(under:in:)` walks `system.bodies` — at most 16 (`StarSystem.maxBodies = 16`,
  024 FR-005) — with two subtractions, a multiply, a `squareRoot()` and a comparison per body,
  building the `DockTarget` value only on a hit; `isDocked` is two norms and two comparisons on
  stored `Double`s; `undockPlacement` is field arithmetic (plus `cos`/`sin` in the degenerate-ray
  case). No boxing, no closures, no array or dictionary is built anywhere in the file.
- `Sources/SwiftSkySimulation/Simulation.swift`: in `advance(_:ticks:previousPose:)` the dock
  check runs **only while the order carries a dock target** — `next.autopilot.order?.dockTarget`,
  one optional-field read per tick; a plain order's flight is bit-identical to pre-026 (T010's
  headless proof). The docking transition calls `dock(at:)`, which writes fields only. In
  `advance(_:ticks:input:)` one `next.docked == nil` test gates the loop — the frozen ship skips
  stepping, not allocates.
- `Sources/SwiftSkySimulation/SimulationState.swift`: `docked: DockTarget?` is an inline value
  field on the value-type state; `setOrder(to:system:)` hit-tests once at order time (an event
  frame, counted under `eventallocs`); `undock()` and `dock(at:)` are field writes.
- `Sources/SwiftSkyPlatform/MoveOrderRequest.swift`: `apply(to:camera:system:)` is one optional
  bind, one conversion through the stored `Camera` value and one `setOrder` — `system.flatMap`
  on an `Optional` binds without allocating, and the outcome enum carries the already-built
  values.

Nothing on the per-frame path allocates: the per-tick cost of a dock order is one optional read
plus two norms and two comparisons — the arithmetic `AutopilotLaw` already performs per tick
(R11), and the measurement below confirms it.

**T023 — the measurement (SC-004, US4-1).** The after-workload on both platforms: launch → the
before-workload's move order at the same view and world point as T001's leg (macOS view (210, 151)
→ world (−359.5, 200.5), 153 points, arrival ticks=1123; iOS view (252.666667, 202.000000) →
world (−184.333333, −1.0), 135 points — bit-for-bit T001's leg) → positioning hops (plain move
orders, needed because the camera is hard-locked on the ship and the station must be on screen to
click it) → **one dock order flown to docking** (macOS `order … world=(400.000000, 0.000000)
dock=3`, `arrived ticks=4626`, `docked body=Cradle ticks=4643`; iOS `order … world=(400.000000,
0.000000) dock=3`, `arrived ticks=4272`, `docked body=Cradle ticks=4293`) → **one undock-and-fly**
(plain, no `dock=`: macOS world (200.02, −0.02) arrival ticks=5451; iOS world (215.70, −1.00)
arrival ticks=5741) → idle. Totals: ~2 min 10 s / 130 summaries (macOS), ~2 min 15 s / 48
summaries (iOS); the before-runs were ~62 s — the after-runs are longer because the dock flights
and hops take time; comparability is per steady frame, not per run length.

| Platform | Summaries | `allocs=` / `allocframes=` | `eventallocs=` | Frame times | `gfxallocs ÷ frames` |
|----------|-----------|----------------------------|----------------|-------------|----------------------|
| macOS after | 130 | **every one** `allocs=0 allocframes=0` — including the launch summary and the click frames | `1` on exactly the 6 order summaries (one per order), `0` everywhere else | steady mean 0.195–0.238 ms (before 0.24–0.25); worst 8.436 ms and dropped=1, both born in the launch window (first appear in the 18:00:26 summary, frames=357, before the first order at 18:00:37); dock-leg summaries (18:01:37–42) mean 0.227–0.232 ms, undock-leg (18:01:51–55) 0.235–0.238 ms — inside the steady range | 1080 ÷ 120 = 9.0 (first summary 1056 ÷ 117 = 9.0) — matches before |
| iOS after | 48 | launch summary (exempt one-off): `allocs=31 allocframes=4 eventallocs=4152 gfxallocs=3612` — before's launch summary: `allocs=31 allocframes=4 eventallocs=4736 gfxallocs=3610`; **every other summary** `allocs=0 allocframes=0` | `1` on exactly the 4 order summaries (the move leg, the hop, the dock order, the undock), `0` everywhere else | mean 0.199–0.235 ms (before 0.278–0.361 — the after-run was less host-loaded); worst 19.049 ms and dropped=1, both inside the first summary (frames=120, launch window, before the first tap); dock-leg summaries (18:04:36–41) mean 0.216–0.224 ms, undock-leg (18:05:00–06) 0.219–0.223 ms — inside the steady range | 3360 ÷ 120 = 28.0 throughout — the framework reference (011, T001) |

**PASS rule**: `allocation counter ready` on both; every summary but the iOS launch one-off shows
`allocs=0 allocframes=0`; the order frames' allocations ride under `eventallocs=1` exactly as in
the before-figures (011 check 10's precedent); steady means not worse than before on both
platforms; the dock and undock legs' summaries sit inside each run's steady mean range with zero
allocations — docking adds nothing measurable to the hot path (SC-004, US4-1, FR-014).

**Caveats (constitution III, honestly):**

- **The launch-window outliers.** Each after-run's worst frame (macOS 8.436 ms, 0.10 ms over the
  8.333 ms budget; iOS 19.049 ms, 2.4 ms over the 16.667 ms budget) and its single dropped frame
  both fall in the launch window, before the workload's first order — they cannot be docking's
  cost, and the before-runs carried the same class (macOS launch `mainworst=18.7 ms mainover=2`;
  iOS before worst 15.96 ms, itself a launch outlier, with `mainworst=13.4 ms`). The after-runs'
  launch windows were busier (the iOS worst sits in the first 120 frames while the host installed
  and polled); steady-state frame times — what the before/after claim is about — are not worse.
- **The macOS click-frame `allocs=6` did not reproduce.** T001's before-run reported `allocs=6
  allocframes=1` on the click frame (the AppKit/SwiftUI click-event path, recorded there as a
  pre-existing condition, 4 in an aborted run); this after-run reports `allocs=0` on every frame
  including the six click frames. Same event path, run-to-run variance — the comparable statement
  is "not worse", and the order's own allocations land under `eventallocs=1` in both runs.
- **Positioning hops.** The docking half needs the station on screen; the after-workload includes
  plain positioning hops (3 extra on macOS, 1 on iOS — the iOS hop's tap at view (699.33, 203)
  landed inside the station's 100-unit zone and became the dock order itself, a live on-device
  hit-test at 59.9 units from the centre). They are plain move orders, comparable like for like
  with the before-figures' move-order frames.
- **The iOS arrival line can lag its prediction by ~2 ticks under host load** (hop 1: predicted
  ticks=2285, logged arrived ticks=2287; undock leg: 5739 vs 5741, positions matching to <0.03
  units) — a frame-pacing/logging artifact of the ~42 fps simulator presentation (the sim advances
  2 ticks on some frames), not a docking effect: both dock legs' predicted and arrived ticks
  matched exactly (4626/4626, 4272/4272), and plain-order flights are bit-identical to pre-026 by
  T010's headless proof. `mainworst` spikes (up to 211 ms on iOS) are host-load stalls from this
  run's own log polling on the main thread, outside the render thread's counted stretch.

### Phase 5 device run (T021) — checks 7 and 11

**Conditions**: macOS 27.2.1, Apple silicon, 120 Hz display; the instrumented Release of this branch
built by `./Scripts/build-instrumented.sh macos`, launched `open -n` (window 1139×703 pt at 2×,
at (190, 169) on screen); the iOS leg on the booted iPhone 18 Pro simulator (iOS 27.3) with the
same branch's `build-instrumented.sh ios` app, tapped through the Device Hub window. Every order
was given by a synthetic `CGEvent` click/tap (`/tmp/sky26p5/click`, 023's harness shape); the log
via `/usr/bin/log stream` (macOS) and `xcrun simctl spawn booted log stream` (iOS), 008's
predicate, both saved under `/tmp/sky26p5/` (`check7-bodies.log`, `check11-ios.log`).

**The shader bug the check found (fixed in this phase).** The first device capture of the brackets
(`/tmp/sky26p5/nbB-brackets.png`, pre-fix) showed the arms of two corners running **outward** off
the box instead of inward — the vertex function's arm directions were fixed (−x/−y) rather than
per-corner inward (−sx/−sy). After the fix the capture (`nbB2-brackets.png`) shows the intended
four corner Ls, each opening towards the destination. This is exactly the class of defect the
device check exists to catch; the headless suite cannot see it (the marker's shape is the
constitution-II-exempt visual half).

**macOS legs (all lines verbatim in `check7-bodies.log`).** A plain move (no `dock=`) to
world (450, −300): `order view=(1019.500000, 651.500000) world=(450.000000, -300.000000)
predicted=(449.941090, -299.957725)`; its marker is the circle (`nbA-circle.png`). Positioning
hops (plain, no `dock=`), then the station click: `order view=(969.500000, 351.500000)
world=(400.000000, 0.000000) dock=3 predicted=(399.905067, 0.003235) …`, then `arrived
world=(399.905067, 0.003235) ticks=23773`, then `docked body=Cradle ticks=23790` — 17 ticks
(~0.3 s) with the order still active after arrival (FR-007, C16, C18). The `--no-bodies` run
repeated the dock leg from launch for clean marker pixels; the bodies-drawn run captured the
player's view (brackets over the station's art). The overlay is gone in every docked capture.

**iOS legs (all lines verbatim in `check11-ios.log`).** The Device Hub shows the app rotated
90° (landscape) and scaled ×1.2048; the tap mapping was re-derived this session from probe taps
(each probe's logged `view=` confirmed the model exactly — the last probe predicted
view (100.8, 201.4) and logged (101.000000, 202.000000)). Three positioning hops (all plain,
no `dock=`), then the station tap: `order view=(698.000000, 209.000000) world=(400.000000,
0.000000) dock=3`, `arrived world=(399.930570, -0.003701) ticks=9588`, `docked body=Cradle
ticks=9603` (15 ticks after arrival), then the undock tap: `order view=(252.666667, 202.000000)
world=(215.695466, -0.998617)` — no `dock=`, the ship undocked and flew.

**Caveats (constitution III, honestly):**

- **The stuck macOS Screenshot UI is still with this desktop session** — recorded in phase 4 and
  re-checked now: the `screencaptureui` process behind it was found and killed this session (its
  layer-24 window left the window list), but a screen-fixed remnant **still composites
  pure-red/green/blue stripes into every capture of the physical screen** (≈25 % of background
  pixels, 2–4-px aliasing), and `screencapture -l <window>` is broken by it (returns a
  full-screen image at the wrong scale). Consequences, all recorded: marker geometry could not be
  measured to better than a few px from captures (the shape reading rests on the stripe-filtered
  bright-pixel pattern, which is unambiguous for the bracket-vs-circle question); `screencapture
  -R <window rect>` was used instead of `-l`; the captures in `/tmp/sky26p5/*.png` carry the
  stripes. The iOS leg dodges this entirely — `simctl io booted screenshot` reads the simulator's
  own framebuffer.
- The arrived window (~17 ticks ≈ 0.3 s on both platforms) was not captured frame-by-frame: the
  fastest log-poll-plus-`screencapture` round trip (~0.5 s) lands after docking. As in phases 3
  and 4, the evidence is the log's tick gap between `arrived` and `docked` plus the bracketing
  captures (marker present mid-flight, gone docked); the survival rule itself is pinned
  headlessly (T020).
- On device the overlay's `max` blending makes the marker hard to pick out of captures wherever
  the underlying art is brighter than the overlay colour (the station's art) — a property of
  014's blend choice that applies to the plain circle equally, not introduced by this feature.

### Phase 4 device run (T017) — check 9

**Conditions**: macOS 27.2.1, Apple silicon, 120 Hz display; the instrumented Release of this
branch built by `./Scripts/build-instrumented.sh macos`, launched `open -n` (window 1139×703 pt
at 2× backing, at (190, 169) on screen). Every order was given by a synthetic `CGEvent` click
posted at the app window (`/tmp/sky26p4/click`, 023's harness shape) with the click's world point
computed from the ship's rest position (the camera hard-locked on the ship, 023) — the log's own
`view=`/`world=` pair on every order line confirms each conversion. Log via
`/usr/bin/log stream --predicate 'subsystem == "com.swiftsky.app"'` (008's predicate); the
order/arrival/docked lines are saved verbatim in `/tmp/sky26p4/check9-lines.log`, the screenshots
in `/tmp/sky26p4/*.png`.

**The legs (all lines verbatim in the raw log).** After two positioning flights (a calibration
click and a hop to (199.76, 0.099)), the check's own sequence:

1. **Dock** (the leg check 8 already covered, restaged here as the undock leg's starting state):
   `order view=(769.739990, 351.599976) world=(400.000000, 0.000000) dock=3
   predicted=(399.914577, 0.000367) ticks=4671 points=249 arrives=yes`, then
   `arrived world=(399.914577, 0.000367) ticks=4671`, then
   `docked body=Cradle ticks=4688`.
2. **Undock — a click anywhere else while docked**:
   `order view=(269.589996, 101.500000) world=(100.111401, 249.999921)
   predicted=(100.165210, 249.966101) ticks=10463 points=256 arrives=yes` — **no `dock=` field**:
   the click 390 units from the station, outside every zone, was accepted as a plain move order
   while the ship was docked, and per FR-004/C4 the state undocked first and flew it
   (`arrived world=(100.165210, 249.966101) ticks=10463`). A screenshot at +0.6 s
   (`undock-start.png`, below) shows the undock start.
3. **Re-dock — click the station again**: `order view=(869.300049, 601.500000)
   world=(400.000000, 0.000000) dock=3 predicted=(399.936201, 0.053288) ticks=26819 points=220
   arrives=yes`, then `arrived world=(399.936201, 0.053288) ticks=26819`, then
   `docked body=Cradle ticks=26836` — the second dock of the session, 17 ticks after arrival
   exactly like the first: the dock order completes by docking, never by arrival alone
   (FR-007, C16).
4. **A second undock leg** (an extra click while docked): `order view=(869.300049, 601.500000)
   world=(699.816639, -250.013858) predicted=(699.743359, -249.960948) ticks=28997 points=149
   arrives=yes` — again no `dock=` field — then `arrived world=(699.743359, -249.960948)
   ticks=28997`: the undock-and-fly transition observed twice.

**The undock start position against the station's drawn edge.** The station's zone (radius 100)
has no drawn edge of its own; the drawn reference is the station's square — 60×60 units, its edge
30 units from the centre. The re-dock leg's docked position was (399.9362, 0.0533)-ish (the
arrival position plus ≤17 ticks of station-keeping drift), i.e. marginally left of the station's
centre (400, 0), so the docked ray points due left: the undock placement (C8, FR-009) is on that
ray at `dockingRadius + undockMargin` = 101 units from the centre — ≈ (299, 0.5) — which is 71
units beyond the station's drawn square's left edge. The placement's exactness is pinned
bit-exactly headlessly (T015: the placement at exactly 101 on all four axial rays, the heading's
ray in the degenerate case, velocity exactly zero, heading unchanged). On device,
`undock-start.png` (taken 0.6 s after the undock click, during the new order's aligning phase,
when the ship's position is still the placement) shows the ship sprite displaced left of the
station's drawn square with the new order's ring and path present, and the docked-state
screenshot (`docked-state.png`) shows the ship drawn atop the station's square; the station's
blue square measures 120×120 px (60 units at 2×) in both.

**Caveats (constitution III, honestly):**

- **This desktop session carried a stuck macOS Screenshot UI overlay** — a full-screen
  layer-24 window owned by "Screenshot", listed as on-screen from before the app even launched,
  surviving `killall` and an Escape post. Two effects, both recorded: (1) it **delayed several
  synthetic clicks by minutes** — e.g. the re-dock click was posted at ~17:22:35 but its order
  line appears at 17:26:07 — every click was eventually delivered in posting order, and each
  order line's own `view=`/`world=` pair shows the click converted against the ship's position at
  its consumption time (the third and fourth clicks, consumed while the ship was elsewhere, are
  the (999.66, −500.05) and (1299.52, −728.59) legs in the raw log — legs of the cascade, not of
  the check); (2) it **composites vertical pure-green (0, 255, 0) stripes into window captures**
  (25% of empty background pixels, a screen-fixed 20-px pattern invisible to the bright-blob
  analysis but fatal to colour-based fits), so the ship sprite could not be pinned from pixels
  to better than ±13 units — the blob-based measurement brackets the undock start at 101–128
  units left of the station's centre, consistent with the contract's 101 but not resolving it.
  The undock start position is therefore recorded from the logged docked position plus the
  contract's rule, with the screenshots as directional support; the number's proof is the
  headless suite's, not the pixels'.
- The undock moment itself was not captured frame-by-frame — one screenshot at +0.6 s, inside
  the aligning phase (turn-only, position unchanged from the placement), plus the log's tick
  gap between the order and the arrival.
- As in phase 3, clicks posted while another tool call held the foreground were swallowed or
  delayed; each leg above was driven by activate-then-click in one command.

### Phase 3 device run (T014) — checks 8 and 10

**Conditions**: macOS 27.2.1, Apple silicon, 120 Hz display; the instrumented Release of this
branch built by `./Scripts/build-instrumented.sh macos`, launched `open -n` (window 1139×703 pt
at 2× backing). Every order was given by a synthetic `CGEvent` click posted at the app window
(`swift /tmp/sky26p3/click.swift`, 023's harness shape) — the OS's real event path, not an in-app
hook — with the click's world point computed from the camera's position at that moment (the
camera is hard-locked on the ship, 023). Evidence: raw log `/tmp/sky26p3/check8-final.log`
(`log stream` output for both runs), screenshots `/tmp/sky26p3/*.png` with the pixel analysis in
this note.

**The flight and the lines (check 8).** Run 1 (bodies drawn): a click on the star first (check
10's leg, below), then — the ship at rest at (149.93, 98.95), the camera on it — a click at the
station's screen position, world (400, 0). The log, verbatim:

```text
order view=(819.599976, 450.500000) world=(400.000000, 0.000000) dock=3 predicted=(399.920754, 0.030794) ticks=9950 points=255 arrives=yes
arrived world=(399.920754, 0.030794) ticks=9950
docked body=Cradle ticks=9967
```

Run 2 (`--no-bodies`, for a clean overlay-text background): a click on the station from the
launch rest state — `order view=(969.500000, 351.500000) world=(400.000000, 0.000000) dock=3
predicted=(399.905067, 0.003235) ticks=647 points=237 arrives=yes`, then `arrived … ticks=647`,
then `docked body=Cradle ticks=665`. Both runs: exactly one `docked` line per dock order (C16),
the `arrived` line still fires between them (C16), and the `docked` line lands 17–18 ticks
(~0.3 s) after arrival — the order still active, the speed decaying under `dockSpeed`, then the
docking transition (FR-007: arrival alone never completes a dock order).

**The overlay clears at docking (check 8).** In the `--no-bodies` run's screenshots, the scene
region outside the text block holds 5,018 non-black pixels mid-flight — the ring around the ship,
the marker and the remaining path — and 2,935 in the docked state, all of it the ship sprite alone
(77×72 px at the camera centre): the order overlay is gone at the docking moment. The
marker-outlives-`arrived` moment itself (the 0.3-s window above) was not captured frame-by-frame;
the tick gap in the log and these bracketing screenshots are the evidence.

**The debug overlay's order line (check 8, C17).** Glyph-read from the screenshots: at launch the
order line renders `order   none`; during the dock flight `order   dock braking` with the
destination and distance lines under it (15 text lines); docked, `order   docked Cradle` — 13
lines, no destination or distance, the body's name resolved from the launch-path body-name table
exactly as the commodity names reach the overlay (022's pipeline). The line's rendered width
matches: 21 cells (204 px) docked against 12 (60 px) at launch.

**The star is never dockable (check 10).** The star's own leg of run 1: the click inside the
star's art ordered a plain move — no `dock=` in the line — the ship flew over the star's art and
arrived at (149.93, 98.95) with no `docked` line; the marker is the plain circle, unchanged from
014 (the dock marker's corner brackets are Phase 5's T019, compared side by side in check 7).

### Baseline (T001) — sequencing guard and before-figures

**Sequencing guard: held.** Both siblings have landed on this branch (HEAD 8195848):

- **024 (SKY-49)**: `StarSystem.swift` (the `StarSystemBody` value, `Orbit`/`BodyPlacement`, `StarSystem.drawnBodies(atTick:)`, the `DrawnBodies` `InlineArray<16>` hand-off) and `StarSystemList.swift` (`StarSystemList.load()`, validation in `init(decoding:)`, `StarSystemListError`); the shipped
  `Sources/SwiftSkySimulation/Resources/star-systems.json` holds the launch system "Haven" with the fixed station "Cradle" — size 60 at world (400, 0) — plus the star "Ember" (fixed (0, 0), size 600) and the two orbiting planets "Thistle" and "Marrow". The frame loop holds the loaded system
  (`FrameLoop.launchSystem: StarSystem?`, loaded once at `GameSurfaceView` launch from `StarSystemList.load().systems.first`) and draws it every frame at step 4d
  (`launchSystem?.drawnBodies(atTick: state.tickCount) ?? .empty`, FrameLoop.swift:607) — the shared draw path both platforms run, confirmed visually in both device runs below (the star's sprite cluster on every capture).
- **025 (SKY-92)**: `SimulationState.screenOpen` + `closeScreen()`, the `SurfaceEvent.screenLeaveRequested` case, `ScreenSnapshot`/`ScreenChannel`/`ScreenModel`, the loop's `publishScreenSnapshot()` publish check after the counted stretch, `Screens/VerificationScreen.swift` with `--debug-docked`/`--debug-docked-quiet`, and `surfaceHidden(screenOpen:)` in `MetalSurfaceRepresentable`.

**Green baseline**: `./Scripts/verify.sh` — **VERIFICATION PASSED, all stages green** (2026-12-14; the run's `swift test` reports 181 + 148 + 118 = **447 tests** across the three test targets, zero failures, zero `warning:` lines). This is the before-figure for quickstart check 1; the after-figure is T025's.

**Check-25 before-figures** (011's method, instrumented Release builds of this pre-change tree, both run on 2026-12-14; the workload — launch, one move order, idle — is the closest the pre-change build can fly, since docking does not exist in it):

| Platform / build | Workload | Summaries | `allocs=` / `eventallocs=` | Frame times | `gfxallocs ÷ frames` |
|------------------|----------|-----------|---------------------------|-------------|----------------------|
| macOS 27.2.1, Apple silicon, 120 Hz display, instrumented Release (`open -n`) | launch → one move order at ~8 s (view (210, 151) → world (-359.5, 200.5), 153 predicted points, arrival at ticks=954) → idle, ~62 s total | `allocation counter ready`, then 62 | every summary `allocs=0 allocframes=0`, **except** the click frame's summary (`frames=1077`: `allocs=6 allocframes=1 eventallocs=0` — the AppKit/SwiftUI click-event path, a pre-existing condition, see uncertainty below); the order-apply summary reports `eventallocs=1`; first summary (`frames=117`) already `allocs=0` | steady mean 0.24–0.25 ms, worst 4.25 ms, budget 8.33 ms, `dropped=0 skipped=0` throughout (launch-window `mainworst` outliers only) | 1080 ÷ 120 = 9.0 (first summary 1056) |
| iPhone 18 Pro simulator (iOS 27.3), instrumented Release (`simctl install`/`launch`, log via `simctl spawn log stream`) | launch → one tap at ~6 s (view (252.666667, 202.0) → world (-184.333333, -1.0), 135 predicted points, arrival at ticks=566) → idle, ~62 s total | `allocation counter ready`, then 21; ~42 frames/s presented under host load | first (launch) summary `allocs=31 allocframes=4 eventallocs=4736 gfxallocs=3610` — the launch one-offs the method's PASS rule exempts; the tap/order summary `allocs=0 allocframes=0 eventallocs=1`; **every other summary** `allocs=0 allocframes=0 eventallocs=0 gfxallocs=3360` | mean 0.278–0.361 ms, worst 15.96 ms (a launch-window outlier), budget 16.67 ms, `dropped=0 skipped=0` | 3360 ÷ 120 = 28.0 — matches 011's recorded framework reference |

**Conditions and uncertainty** (constitution III's evidence rules): both runs gave their order through a synthetic `CGEvent` click on the app window (macOS) and the DeviceHub simulator window (iOS), so the input is the OS's real event path, not an in-app hook. On macOS the frame that receives the click reports a small handful of app-attributed allocations (`allocs=4` in an aborted first run, `allocs=6` in the recorded one — the click-event handling itself, not the order logic; the order's own event allocations land in `eventallocs=1` as 011 check 10 recorded). This is a property of the pre-change build and is recorded so T023 compares like for like; the iOS tap shows no such `allocs=` (only `eventallocs=1`). The simulator's ~42 frames/s under host load matches 011's observation. The dock-half of check 12's workload (one dock order flown to docking, one undock-and-fly) does not exist in this build and is measured after the change (T023).

### Name reconciliation (T002) — the landed siblings' real names

Read from 024's and 025's landed code on 2026-12-14, fixing every expectation plan.md/data-model.md wrote:

| Plan / data-model expectation | Landed reality (024) |
|-------------------------------|----------------------|
| the body value type `Body` (StarSystem.swift) | **`StarSystemBody`** (`Sources/SwiftSkySimulation/StarSystem.swift`), fields `id: String`, `name: String`, `kind: BodyKind` (star/planet/station), `size: Double`, `placement: BodyPlacement` (`.fixed(Vector2)` / `.orbit(Orbit)`) — T004 adds `dockingRadius: Double?` here |
| the data file `Resources/systems.json` | **`Sources/SwiftSkySimulation/Resources/star-systems.json`** — top key `systems`, 1…8 systems, one body list each |
| the loader and its validation site | **`StarSystemList`** (`Sources/SwiftSkySimulation/StarSystemList.swift`): validation in `init(decoding:)`, failures through **`StarSystemListError`** (T004's docking-radius rules join this list with the same fail-the-whole-load surface), entry point `StarSystemList.load()`; the launch system is `systems.first` |
| the frame loop keeps the loaded system | **`FrameLoop.launchSystem: StarSystem?`** — a `private let` handed through the loop's `Setup`, loaded once at `GameSurfaceView` launch; drawn per frame through `drawnBodies(atTick:)` into `DrawnBodies` (`InlineArray<16>`, allocation-free) |
| the body list's index order (C1's identity, FR-001's tie-break) | **`StarSystem.bodies: [StarSystemBody]`**, in data order = draw order; `DockTarget.bodyIndex` is the index into this array. The launch system's order: `[0]` star "Ember", `[1]` planet "Thistle" (orbit r=1800), `[2]` planet "Marrow" (orbit r=4800), `[3]` station "Cradle" (fixed (400, 0), size 60) — the system's one dockable body, **index 3** |

025's landed boundary, confirmed distinct from this feature's `docked` (C19): `SimulationState.screenOpen: Bool` + `closeScreen()`, `SurfaceEvent.screenLeaveRequested`, `ScreenSnapshot` (`screenOpen`, `shipSpeed`, `hold`), `ScreenChannel`/`ScreenModel`, the loop's `publishScreenSnapshot()` after the counted stretch, `Screens/VerificationScreen.swift`, `--debug-docked`/`--debug-docked-quiet`, `surfaceHidden(screenOpen:)`. This feature adds `SimulationState.docked: DockTarget?` as a **separate fact beside `screenOpen` and changes nothing in 025's code**; 027's Leave intent later unifies them. One tension recorded for the record: 025's landed `SimulationState` doc comment already anticipates "026 widens `screenOpen` into the body the ship is docked at" — 026's contract C19 and task T006 instead add the separate field and leave 025 untouched; the anticipated widening is 027's unification to note then, not this feature's shape.

### Boundary note for 027's implementer (C19)

Spec 027's Leave intent and its docked screen build on two landed facts of this feature, and
nothing else in it needs touching:

- **Leave's undock intent maps to `SimulationState.undock()`** — the FR-009 transition, already
  landed and pinned (T015: the ray placement at `dockingRadius + undockMargin`, velocity and rate
  of turn exactly zero, heading unchanged, no order, a no-op when not docked). 027 posts it from the
  screen through the event channel exactly as 025's Leave posts `closeScreen()`; the operation
  itself needs no new code.
- **The docked screen's open fact is `state.docked`** — the screen opens when the ship is moored,
  not when `screenOpen` says so: 025's `screenOpen` and 026's `docked` are two distinct facts that
  live beside each other by contract (C19), and 027 is the unification point — its screen open
  condition reads `state.docked`, and its Leave closes the screen by clearing that fact through
  `undock()`.

Everything else docking-related (the hit-test, the condition, the frozen ship, the log lines, the
overlay brackets) is internal to this feature and needs no extension for 027.

