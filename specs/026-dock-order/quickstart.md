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
| 12 (before-figures only) | macOS instrumented Release + iPhone 18 Pro simulator (iOS 27.3) instrumented Release, Apple silicon, macOS 27.2.1 | 2026-12-14 | Before-figures recorded on both platforms under the closest workload the pre-change build can fly (launch, one move order, idle) — figures and conditions in [Notes → Baseline (T001)](#baseline-t001--sequencing-guard-and-before-figures); the check itself PASSES or FAILS only once the after-figures land (T023) |
| 8 | macOS 27.2.1, Apple silicon, instrumented Release (`./Scripts/build-instrumented.sh macos`, `open -n`), 1139×703-pt window at 2× | 2026-12-14 | PASS (T014) — docking completes and is observable; lines, pixels and caveats in [Notes → Phase 3 device run (T014)](#phase-3-device-run-t014--checks-8-and-10). Two runs, both with synthetic `CGEvent` clicks on the app window and `/usr/bin/log stream --predicate 'subsystem == "com.swiftsky.app"'` (008's predicate, raw log `/tmp/sky26p3/check8-final.log`): the dock order line carries `dock=3` (`order view=(819.599976, 450.500000) world=(400.000000, 0.000000) dock=3 predicted=(399.920754, 0.030794) ticks=9950 points=255 arrives=yes`), the arrival line still fires (`arrived world=(399.920754, 0.030794) ticks=9950`), and exactly one `docked body=Cradle ticks=9967` per run — 17 ticks after arrival, the order still active while the speed decayed, then docking (FR-007, C16). The ship stopped dead inside the zone (arrival at (399.92, 0.03), the station's centre); the order overlay (ring, marker, remaining path) is present mid-flight and gone in the docked screenshot — cleared by docking, not arrival. The debug overlay's order line reads `docked` with the station's name: `order   docked Cradle`, glyph-read from the screenshot (the `--no-bodies` run's clean black background), against `order   none` at launch. Caveats: the 17-tick (~0.3 s) arrived-but-not-yet-docked window was not captured frame-by-frame — the log's tick gap and the bracketing screenshots are the evidence the order outlived arrival; the overlay text was read in the `--no-bodies` run because the star's disc sits behind the text block in the bodies-drawn run (the text renders there too, but the glyph reading needed the clean background) |
| 10 | macOS 27.2.1, Apple silicon, instrumented Release (`./Scripts/build-instrumented.sh macos`, `open -n`), same window | 2026-12-14 | PASS (T014) — the star is a plain move order. The click, inside the star's art (view (719.5, 252.5) → world (150, 99), within the star's 600-unit square, outside every zone), logged `order view=(719.500000, 252.500000) world=(150.000000, 99.000000) predicted=(149.931419, 98.953155) ticks=8906 points=203 arrives=yes` — **no `dock=` field**, a plain move order byte-identical in shape to the pre-026 order line (C3, C15); the ship flew it and arrived at (149.93, 98.95), over the star's art, no `docked` line in that leg. The overlay's ring, marker and path were visible mid-flight (13,700 white pixels in the ship's ring annulus in `/tmp/sky26p3/star-flight.png`), and the marker is the plain circle — the dock marker's own shape (corner brackets) is check 7, Phase 5 (T019), so the two markers' side-by-side comparison is recorded there |
| —     | —                | —    | (filled in as checks are run) |

## Notes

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
