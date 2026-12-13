# Quickstart & Validation Guide: The Camera Follows the Ship

How to verify every success criterion. Shapes are in [data-model.md](./data-model.md), the guarantees in
[contracts/camera-follows-ship.md](./contracts/camera-follows-ship.md), the reasons in
[research.md](./research.md). 001–022's checks still apply, unchanged.

## Prerequisites

- Xcode 27, the Metal toolchain, a clean checkout of this branch, an iPhone 17 simulator and an
  iPad Pro 11-inch (M5) simulator (iOS 27.3), and a Mac.
- Read logs with `/usr/bin/log` (in zsh a bare `log` is a shell builtin). In the simulator `log show`
  returns nothing, so stream instead (011).
- `OUT` is any scratch folder for the logs and screenshots: `OUT=$(mktemp -d)`.
- Surface sizes used below: iPhone 17 in landscape is 874 × 402 pt at 3×; the macOS window opens at
  1280 × 720 pt (001 clarifications). Confirm the simulator's size from a screenshot (pixels ÷ 3) before
  using it in check 9.
- The iPhone app is landscape-only, so turning an iPhone never changes the surface's size. The rotation
  check uses the iPad, which supports every orientation (SKY-103).

## One-command verification

```bash
./Scripts/verify.sh
```

Runs every headless suite, including the new and changed camera, placement, overlay, order, log-line,
grid and switch tests, builds both apps, and the Release strings check (now including
the switch).

## Setting up the before/after (Principle III)

The baseline is the instrumented build of the commit before the first code change on this branch. Build
it in a separate worktree, so no branch is switched and both builds stay available. Do this **before**
the first code commit, or from the recorded sha at any time:

```bash
BASE=$(git rev-parse HEAD)          # at implementation start; 8884608 when this plan was written
git worktree add .claude/worktrees/sky-42-baseline "$BASE"
(cd .claude/worktrees/sky-42-baseline && ./Scripts/build-instrumented.sh both)
```

The "after" build, on this branch:

```bash
./Scripts/build-instrumented.sh both      # prints each app's path
```

Paths (the script builds into `.build/instrumented/` under the checkout it runs in):

| | iOS simulator | macOS |
|---|---|---|
| after | `.build/instrumented/Build/Products/Release-iphonesimulator/swiftSky.app` | `.build/instrumented/Build/Products/Release/swiftSky.app` |
| baseline | `.claude/worktrees/sky-42-baseline/.build/instrumented/Build/Products/Release-iphonesimulator/swiftSky.app` | `.claude/worktrees/sky-42-baseline/.build/instrumented/Build/Products/Release/swiftSky.app` |

Remove the worktree when the numbers are recorded: `git worktree remove .claude/worktrees/sky-42-baseline`.

### Running a build (iOS simulator)

```bash
xcrun simctl boot "iPhone 17" 2>/dev/null; open -a Simulator
xcrun simctl install booted <app>
xcrun simctl spawn booted log stream --style compact \
  --predicate 'subsystem == "com.swiftsky.app" AND category == "frame"' > "$OUT/<name>.log" &
xcrun simctl launch booted com.swiftsky.app [--debug-world-grid]
# ... tap in the Simulator window; screenshots: xcrun simctl io booted screenshot "$OUT/<name>.png"
xcrun simctl terminate booted com.swiftsky.app; kill %1
```

### Running a build (macOS)

`open -n` brings the window to the front; a covered window pauses the loop (012).

```bash
open -n <app> [--args --debug-world-grid]
# ... click in the window
/usr/bin/log show --last 3m --style compact \
  --predicate 'subsystem == "com.swiftsky.app" AND category == "frame"' > "$OUT/<name>.log"
pkill -f "<app>/Contents/MacOS/swiftSky"      # the path stops only this build, never another
```

Screenshots on macOS need Screen Recording permission for the process that takes them; ⌘⇧5 works without
it (001 quickstart, check 2).

## Validation matrix

### Automated (headless)

| # | Check | Expected | Criterion |
|---|-------|----------|-----------|
| 1 | `./Scripts/verify.sh` | Exits 0; no `warning:` lines; every 005, 007, 008, 014 test passes with its expected values unchanged (call sites gained `centre: .zero`) | SC-005, FR-003 |
| 2 | `swift test --build-system swiftbuild --filter Camera`, then `--filter ShipSpritePlacement`, `--filter OrderOverlay`, `--filter MoveOrderRequest`, `--filter WorldGrid`, `--filter OrderLogLine` | Pass. Story 3's four scenarios are among them: the centre maps to the surface centre and to (0, 0); origin-centred results equal 005's; the round trip is within 1e-9 at scales 1, 2, 3 and odd sizes for coordinates and centres up to ±10⁶; a non-finite centre gives no camera | SC-001, SC-003, SC-005, FR-016 |
| 3 | The Release strings check inside `verify.sh`; by hand, after `verify.sh` has built Release into `.build/release-check`: `strings -a .build/release-check/Build/Products/Release/swiftSky.app/Contents/MacOS/swiftSky \| grep -c 'debug-world-grid'` | `0` | SC-006, FR-013 |
| 4 | The same `strings` on the instrumented macOS executable: `strings -a .build/instrumented/Build/Products/Release/swiftSky.app/Contents/MacOS/swiftSky \| grep -c 'debug-world-grid'` | at least `1` (so check 3 cannot pass for the wrong reason) | FR-013 |

Note for 3: the shader library in the Release bundle still holds the compiled grid function (research
R9). That is the stated boundary of FR-013, not a failure; do not grep the library.

### iOS simulator, `--debug-world-grid` on

Use the **after** build. Give orders by tapping in the Simulator window at points well away from the
ship, in all four directions.

| # | Check | Expected | Criterion |
|---|-------|----------|-----------|
| 5 | Launch with no arguments except `--no-debug-overlay`, no order. Screenshot, then the same with the **baseline** build | The ship is at the same pixel in both, to the pixel (US1 scenario 1). With `--no-ship --no-debug-overlay` and no grid, the surface is uniformly black as before | SC-001, 001/002 |
| 6 | Launch with `--debug-world-grid --no-debug-overlay`. Order the ship towards an edge, ten times in a row, in different directions, each flown to arrival or replaced | The ship stays at the centre in every frame without jitter and turns to its heading; the grid scrolls against its motion at its speed and does not turn; +y stays up. Take screenshots mid-flight: the ship's centre pixel is the same in each | SC-001, SC-006, US1 |
| 7 | During one long flight, watch the marker and path; screenshot three times | The marker stays on its world point and approaches against the ship's motion; the path starts at the ship and ends at the marker; the ring stays around the ship | SC-002 |
| 8 | On the **iPad** simulator, turn the device between landscape and portrait mid-flight, far from the origin | The ship is at the new centre; nothing scales; the grid keeps its spacing (100 units = 100 pt) | SC-001, US1 scenario 4 |
| 9 | Ten orders given **while the ship is moving**, each tap somewhere new. For each, read the `order view=(vx, vy) world=(x, y) … centre=(cx, cy)` line from the log and check `x = cx + (vx − 437)` and `y = cy + (201 − vy)` (874 × 402 pt: half-extents 437 and 201) within 0.1 | 10 of 10 agree; each marker appears under the finger. In particular the first order after the ship has stopped far from the origin lands where tapped | SC-003, SC-004, FR-018 |
| 10 | Launch **without** `--debug-world-grid`, order and fly | No grid at all; everything else as before | US4 scenario 2 |
| 11 | With the grid on and an order flown, take a screenshot in which a grid line crosses the path or the marker ring. Read the pixels along the middle of that stroke, at the crossing and away from it | The two are the same cyan-green (within 1/255 per component); only the stroke's faint fringe may differ (research R8). Read the PNG's pixel values, not by eye | SC-006 |

### macOS, `--debug-world-grid` on

Use the **after** build, launched with `open -n … --args --debug-world-grid`.

| # | Check | Expected | Criterion |
|---|-------|----------|-----------|
| 12 | First frame, with `--no-debug-overlay`: screenshot and compare with the baseline build's | Ship at the same pixel (the window opens at 1280 × 720 pt) | SC-001 |
| 13 | Ten flights in different directions, then a live resize and a full screen, mid-flight | The ship stays at the centre, without jitter, through the resize; the grid covers the whole window, including full screen; nothing scales | SC-001, SC-006 |
| 14 | Marker, path and ring, as check 7 | As check 7 | SC-002 |
| 15 | Ten clicks while the ship is moving, each checked against its log line as in check 9, with the window's content size in points (1280 × 720 unless resized, so half-extents 640 and 360; otherwise a screenshot's size divided by the display's scale) | 10 of 10 within 0.1; the marker appears under the pointer. Control-click still gives no order; a first click on an inactive window only activates it (009) | SC-003, SC-004 |
| 16 | The overlay's colour over the grid, as check 11 | As check 11 | SC-006 |

### Release

| # | Check | Expected | Criterion |
|---|-------|----------|-----------|
| 17 | Build Release as `verify.sh` does and launch it with the switch: `open -n .build/release-check/Build/Products/Release/swiftSky.app --args --debug-world-grid`; order the ship around. For iOS: `xcodebuild build -project swiftSky.xcodeproj -scheme 'swiftSky (iOS)' -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/release-ios CODE_SIGNING_ALLOWED=NO -quiet`, install the `.app` under `.build/release-ios/Build/Products/Release-iphonesimulator/`, and launch it with `xcrun simctl launch booted com.swiftsky.app --debug-world-grid` | No grid; no switch's effect. The view follows the ship, and with no order flown nothing on screen shows it moves, which the spec accepts until SKY-35 or SKY-40 | SC-006, FR-013, Assumptions |

### Cost: before and after (Principle III)

Method: "the method of SKY-3" (`specs/011-draw-allocation-counter/quickstart.md`), on the instrumented
builds above. Each run is 60 s with no arguments but the ones named, an order given by tap or click every
5–8 s so the ship is flying for most of it, and each order allowed to run for a few seconds. Record, from
the summaries: `allocation counter ready`, every summary's `allocs=` and `allocframes=` (must be 0 in all
but the first of the run), `eventallocs=` (as reported), `mean=`, `worst=`, `budget=` and
`gfxallocs ÷ frames` (lowest and highest).

| # | Run | Expected | Criterion |
|---|-----|----------|-----------|
| 18 | **Baseline**, iOS and macOS, no grid (the baseline build) | Recorded as the reference: `allocs=0`, and the frame figures | SC-007 |
| 19 | **After**, iOS: first without the switch, then with `--debug-world-grid` | `allocation counter ready`; `allocs=0 allocframes=0` in every summary but the first, including each summary that covers an `order …` or `arrived …` line | SC-007, FR-014 |
| 20 | **After**, macOS: first without the switch, then with `--debug-world-grid` | The same | SC-007, FR-014 |
| 21 | The comparison: a table of baseline against after for each platform, with and without the grid | `worst` under `budget` in every run; `mean` reported against the baseline, any rise over 0.1 ms explained; `gfxallocs ÷ frames` unchanged without the grid | SC-007 |

If a summary shows `allocs` above 0, find the source with lldb as the method's step 6 says
(`breakpoint set -n sky_alloc_app_allocation`), fix it and repeat from the build.

### Edge cases

| # | Check | Expected | Criterion |
|---|-------|----------|-----------|
| 22 | On one platform each of: `--debug-ship-spin`; `--no-ship`; `--no-interpolation`; hide the window (macOS: minimise) mid-flight, show it and order at once; two taps in quick succession; a tap on the ship itself | Spin: the view neither moves nor turns while the ship turns. `--no-ship`: the view still follows (only the sprite is missing). `--no-interpolation`: the grid and the ship move with the tick, the ship still at the centre. After hide and show: the order lands under the pointer, converted with the last frame drawn. Quick taps: the last wins. Tap on the ship: an order to its own position, the ship overshoots and returns (006) | Edge Cases |

## Results

To be filled in during implementation: the baseline sha, then each check's date, build and outcome, and
the comparison table of check 21.

### Baseline (Phase 1, 2026-12-13)

- `BASE` = `107da12b5e31fae45bf67123825632f4520cf436` (HEAD before any code change).
- `git diff --stat 8884608 "$BASE" -- Sources Tests Scripts Package.swift swiftSky.xcodeproj` is empty. Only
  spec, plan and tasks files under `specs/023-camera-follows-ship/` (and the design documents of the commit)
  differ from 8884608; no code.
- `./Scripts/verify.sh` on that tree: VERIFICATION PASSED, all stages green, no `warning:` lines. Tests:
  139 + 127 + 80 = 346 tests in 41 suites, all passed (three SwiftPM test targets).
- Baseline worktree (detached, git-ignored): `.claude/worktrees/sky-42-baseline` at `BASE`. Built with
  `./Scripts/build-instrumented.sh both`; both apps exist:
  - iOS simulator: `.claude/worktrees/sky-42-baseline/.build/instrumented/Build/Products/Release-iphonesimulator/swiftSky.app`
  - macOS: `.claude/worktrees/sky-42-baseline/.build/instrumented/Build/Products/Release/swiftSky.app`

### Phase 2 (checks 1 and 2, part; 2026-12-13)

- `./Scripts/verify.sh`: VERIFICATION PASSED, all stages green, no `warning:` lines in its output. Tests:
  139 + 139 + 85 = 363 (simulation, rendering, platform), all passed; the baseline had 346.
- Filtered runs (`swift test --build-system swiftbuild --filter …`): `Camera` 24, `ShipSpritePlacement` 15,
  `OrderOverlay` 16, `MoveOrderRequest` 17 tests, all passed. SwiftPM itself prints `warning: missing
  creator for mutated node: …swiftSky_SwiftSkyRendering.bundle…` on a `swift test` run; it is not a compiler
  warning and `verify.sh` does not report it.
- Existing expected values are unchanged: the test diffs only add `centre: .zero` / `camera:` arguments and
  new cases. Removed tests (no longer writable, covered once in `CameraTests`): `ShipSpritePlacementTests`
  `noPlacementWithoutCamera` and `placementWithCamera`, and `OrderOverlayTests` `noCamera`.

### Phase 3 (checks 5, 7, 8, 9, 10 and 22, iPhone part; 2026-12-13)

- Code: `./Scripts/verify.sh` passed with no `warning:` lines; the instrumented iOS build
  (`./Scripts/build-instrumented.sh ios`) was the app under test. Device: iPhone 17 simulator (iOS 27.3),
  landscape, surface 874 x 402 pt (2622 x 1206 px screenshots, 3 px per point). Files in the session
  scratchpad `p3/` (screenshots, `log.txt`, the analysis scripts), not in the repo.
- Check 5 (T021, SC-001): after and baseline builds, `--no-debug-overlay`, no order, `xcrun simctl io
  screenshot`: the two PNGs are pixel-identical (`ImageChops.difference` bbox `None`); the ship's bounding box
  is (1253, 548, 1369, 658) in both, centred on (1311, 603), the surface centre. `--no-ship
  --no-debug-overlay`: both builds are uniformly black (`getbbox()` is `None`).
- Check 9 (T023, SC-003, SC-004, FR-018): 27 `order … centre=(cx, cy)` lines over the whole run, 27 of 27
  within 0.1 of `x = cx + (vx - 437)`, `y = cy + (201 - vy)` (every residual below 0.001). Eleven of them were
  given while the ship was moving (centres drifting between taps, e.g. (343.1, 145.2), (339.6, 313.9),
  (463.4, -153.6)); the first order after the ship stopped at (1024.6, 332.3), 1077 units from the origin,
  landed at the tapped point (world (810.6, 393.9) from view (223.0, 139.3)). No `order dropped` line.
- Checks 7 and 8, iPhone part (T022): ten flights to different edges (one tap each from rest, a screenshot
  1.5 s in, then waiting for arrival). The ring's centre was within 0.003 px of the surface centre (1311, 603) in
  all ten, radius 83.99 px, fitted with the angles where the path line crosses it left out. The marker's world point,
  recovered from its pixel position and the ring centre, put the ship on the straight line from its start to
  the destination within 0.05 to 2.5 world units (the marker centre is estimated from the line's end, about
  1 unit per 3 px), moving 47 to 233 units from the start: the marker stays on its world point and approaches
  against the ship's motion, the path starts at the ring and ends at the marker. The ring stays around the
  ship. The iPad rotation part is below.
- Check 10 and the iOS parts of check 22 (T024): `--debug-ship-spin`: three screenshots differ, all changes
  inside the ship's footprint around the centre, nothing else drawn, the view does not move.
  `--no-ship`: no ship drawn (all black before the order); after a tap the ring is centred at (1311.2, 602.2)
  and the marker moves with the world. `--no-interpolation`: the ring within 0.003 px of the centre, flight to
  (-325.6, -133.6) arrived; the per-tick movement itself is not visible in a still image and was not
  measured. Two quick taps: both lines logged (world (371.3, 145.3) then (371.3, -161.3)), the arrival is at
  (371.27, -161.31): the last wins. A tap on the ship (view (437.0, 200.7)): order to world (371.37, -161.01),
  the ship at (371.37, -161.35): it arrived back at (371.37, -161.35) after the overshoot. No grid exists
  yet (re-check in Phase 4).
- Check 8, iPad part (T022): iPad Pro 11-inch (M5) simulator, instrumented after build, `--no-debug-overlay`,
  surface 834 x 1210 pt in portrait (1668 x 2420 px, 2 px per point) and 1210 x 834 pt in landscape (the
  log's world positions give w/2 = 417, h/2 = 605). Two flights of about 500 units first took the ship to
  (784.0, 1026.0), 1291 units from the origin. Ring centre fitted by a circle fit with the pixels around the
  path line's crossing left out (15 degrees either side), from `xcrun simctl io screenshot`, each taken with
  an order still being flown (the path line and marker are drawn), and the surface centre it is compared with:

  | Turn | Shot | Ring centre (px) | Surface centre (px) | Ring radius (px) |
  |---|---|---|---|---|
  | landscape to portrait (order from (385.5, 445.0)) | before, landscape | (1209.5, 833.5) | (1210, 834) | 56.01 |
  | landscape to portrait | after, portrait | (833.49, 1209.5) | (834, 1210) | 56.01 |
  | portrait to landscape (order from (976.0, 43.5)) | before, portrait | (833.5, 1209.5) | (834, 1210) | 56.01 |
  | portrait to landscape | after, landscape | (1209.5, 833.5) | (1210, 834) | 56.01 |

  The half pixel is the table's convention only: it numbers pixels by index, so the middle index of an even
  width is half a pixel below width / 2. Measured about the middle index, the ring is within 0.003 px of the
  centre in every shot, and its radius is the same in both orientations: nothing scales and the ship is at
  the new centre. A first attempt, ordered in portrait at
  (784.0, 1026.0) (portrait shot: ring (833.5, 1209.5), radius 56.01), had arrived before the rotated shot
  (the flight took about 18 s), so it was repeated with the shots taken straight after the tap and the rotation.
  Orders: portrait at rest after the rotation, view (818.5, 1195.5), centre (976.05, 43.47): world
  (1377.55, -547.03) = (976.05 + 818.5 - 417, 43.47 + 605 - 1195.5), residual below 0.001 in x and y.
  Landscape, view (1195.5, 818.5), centre (385.52, 445.00): world (976.02, 43.50) = (385.52 + 1195.5 - 605,
  445.00 + 417 - 818.5), residual below 0.001. T022 passes (iPhone and iPad parts).


### Phase 4 (checks 3, 4, 6, 10, 11 and 17, iOS; 2026-12-13)

- Code and gate: `./Scripts/verify.sh` passed with no `warning:` lines; `swift test` runs 139 + 145 + 89 tests
  (the new `WorldGrid` and `DebugWorldGridOption` suites included), all passing. Files in the session
  scratchpad `p4/` (screenshots, `grid.log`, `ipad.log`, the analysis scripts), not in the repo.
- Checks 3 and 4 (T033, SC-006, FR-013): `strings -a` for `debug-world-grid` on the Release macOS executable
  (`.build/release-check`) gives 0; on the instrumented macOS executable (`.build/instrumented`) gives 1. The
  Release iOS executable (`.build/release-ios`) gives 0 too.
- Check 6 (T034), iPhone 17 simulator, instrumented build, `--debug-world-grid --no-debug-overlay`, surface 874 x 402
  pt, 3 px per point. At rest at the origin the vertical lines are 300 px apart, at pixel coordinate 1311 + 300 k
  (the surface centre), the horizontal ones at 603 + 300 k: measured centroids equal the prediction (0.000 px).
  Ten flights in different directions (taps at ten spread points), each with two screenshots 0.5 s apart
  mid-flight and one after arrival. In each mid-flight shot the ship's world position was recovered from the
  destination marker's pixel centre (a circle fit, radius 21.00 px = 7 pt x 3, in all 20 shots) and the grid's
  line centroids (read in linear light) compared with `x = W/2 + 3 (100 k - cx)`, `y = H/2 - 3 (100 k - cy)`:
  largest error 0.027 px (0.009 pt) in 19 of 20 shots; the other shot (flight 5, first) 0.254 px in y, because
  the system's home indicator covers the lower half of the marker there and skews its ring fit, and one flight-7 reading (298 px) is a line cut by the left edge of the image
  (column 0), not a placement error. Spacing 300.0 px in every shot; the lines at the top and bottom rows are in the
  same columns and at the left and right edges in the same rows (axis-aligned while the ship turned: no
  rotation). The ship moved between the two shots by (121.9, 38.0), (-71.0, 25.6), (62.8, -27.3), (-74.9, 33.2),
  (1.6, -33.6), (29.7, 11.6), (-64.0, -4.0), (70.7, -2.0), (-7.2, 27.2) and (-24.1, -12.1) pt (flights 1 to 10), and
  the grid lines landed where the new position puts them in both shots, so they scrolled by the opposite of each
  displacement (+y up, 100 units = 100 pt). After arrival the lines are within 0.5 px (0.17 pt) of the position
  in the `arrived` log line; that gap is the ship settling after arrival, not the grid: with the overlay on,
  one rest shot (overlay `pos 176.04, -111.36`, log line 175.946, -111.300) matches the lines to 0.003 px in x and
  0.027 px in y (position rounded to 0.01).
- iPad Pro 11-inch (M5), instrumented build, ship at (544.41, 306.45) at rest after a flight, 2 px per point:
  landscape (2420 x 1668 px) lines 200.0 px apart, largest deviation from the prediction 0.26 px in x and 0.14 px in
  y (the same settling); after turning to portrait (1668 x 2420 px) the same 0.26 / 0.14 px, spacing 200.0 px: the
  grid keeps its spacing and its world positions across the rotation. Turned back to landscape afterwards.
- Check 10 (T024's re-check, US4 scenario 2): iPhone, launched with `--no-debug-overlay` and no switch, before and
  after a tap and a flight: no grid pixel at row 12 or column 12 of either screenshot (a grid line always
  crosses each of them with the switch on); the order overlay and ship are drawn as before.
- Check 11 (SC-006): in all 20 mid-flight shots the fully covered stroke pixels (path line, ring, marker) are
  sRGB (83, 225, 190) both off the grid (3,199 to 6,173 pixels per shot) and on a grid line's columns or rows
  (28 to 248 pixels per shot): identical, 0/255 apart per component. The only other values in a shot, (82, 224, 188)
  and one-off neighbours, are the edge fringe and occur both on and off the grid.
- Check 17, iOS (T034): the plain Release iOS app built with the `xcodebuild` command of check 17, installed and
  launched with `--debug-world-grid --no-debug-overlay`: row 12 and column 12 are black before and after a tap and
  a flight (no grid); the switch's string is not in the executable (0 hits). macOS half of check 17: Phase 6.

### Phase 5 (checks 18, 19 and 21, iOS; 2026-12-13)

Logs and scripts are in the session scratchpad `p5/` (`base-noGrid.log`, `after-noGrid.log`, `after-grid.log`,
`an.py`), not in the repo.

- **Setup.** iPhone 17 simulator (iOS 27, the `iPhone 17` device), surface 874 x 402 pt, tap space 1568 x 721,
  optimised instrumented builds (`./Scripts/build-instrumented.sh ios`): the baseline from the worktree
  (`107da12`) and the after build from HEAD `de31f7c`. Logs streamed with `xcrun simctl spawn <udid> log stream
  --style compact --predicate 'subsystem == "com.swiftsky.app" AND category == "frame"'`, started before the
  app. Each run: fresh install, launched with no argument (the third run with `--debug-world-grid`), ten taps at
  the same ten points in the same order (1300,150) (300,600) (1000,620) (200,200) (1400,500) (800,100)
  (500,450) (1200,300) (250,650) (900,400), one every 6 to 7 s (the first within 2 s of launch in the baseline
  run, within about 10 s in the others, because the tap space was reported as changed and a screenshot was
  needed), so the ship flew for most of each run. The baseline run's first tap, 2 s after launch, gave no order
  line (its first `order view=` is the second tap's), hence 9 orders there against 10 in the others. No build and no test ran during a run.
- **What the fields are** (`Instrumentation.swift`, 011): a summary every 120 frames. `frames=`, `mean=`,
  `worst=` and `ticks=` run from launch (so `mean=` of the last summary is the run's mean, and `worst=` the
  worst frame so far); `allocs=`, `allocframes=`, `eventallocs=` and `gfxallocs=` count the 120 frames since the
  previous summary. `gfxallocs ÷ frames` is therefore `gfxallocs ÷ 120`. All figures below are over the first
  21 summaries of each run (2,520 frames), computed with `an.py`. `allocation counter ready` appeared in all
  three runs.

| Run (check) | Orders / arrivals in the 21 summaries | `allocs` first, then the other 20 | `allocframes` first, then the other 20 | `eventallocs` (first; others) | `mean` at 2,520 frames | `worst` so far | `budget` | `gfxallocs ÷ frames` first; others |
|---|---|---|---|---|---|---|---|---|
| Baseline, no grid (18) | 9 / 8 | 1; 0 in all 20 | 1; 0 in all 20 | 4487; 0 or 1 | 0.2448 ms | 5.161 ms | 16.666667 ms | 29.11; 28.00 to 28.01 |
| After, no grid (19) | 10 / 9 | 1; 0 in all 20 | 1; 0 in all 20 | 4436; 0 or 1 | 0.2457 ms | 6.429 ms | 16.666667 ms | 29.11; 28.00 |
| After, `--debug-world-grid` (19) | 10 / 10 | 1; 0 in all 20 | 1; 0 in all 20 | 4702; 0 or 1 | 0.2653 ms | 10.453 ms | 16.666667 ms | 29.11; 28.00 to 28.01 |

- **Check 18 (T040), baseline.** As above: `allocs=0 allocframes=0` in every summary but the first, `skipped=0
  dropped=0`.
- **Check 19 (T040), after.** Without and with the switch: `allocs=0 allocframes=0` in every summary but the
  first (the first, `allocs=1 allocframes=1`, is the one-off start-up allocation; the baseline's first summary
  reads the same). That includes every summary that covers an `order …` or `arrived …` line: 19 order and
  arrival lines fell in the 21 summaries of the second run and 20 in the third, and the summaries holding
  them read `allocs=0 allocframes=0`, with `eventallocs=1` on the summaries that applied an order (the drain's
  own copy of the event queue, as in 011 check 10) and 0 on the others. `skipped=0 dropped=0` in both. No
  lldb search was needed, because `allocs` was 0 outside the first summary in all three runs.
- **The order line** now ends with `centre=(x, y)`, e.g. the first order of the second run:
  `order view=(724.666667, 83.666667) world=(287.666667, 117.333333) … centre=(0.000000, 0.000000)`, and the
  second, given while the ship was flying: `world=(12.652021, -18.527792) … centre=(282.318687, 115.138875)`
  (the world point differs from the baseline's for the same tap, as intended: taps are relative to the ship).
- **Check 21 (T041), comparison** (macOS rows: Phase 6, T045; SC-007):

| Run | `mean` | against baseline | `worst` | `budget` | `worst` under `budget` | `gfxallocs ÷ frames` (after the first summary) |
|---|---|---|---|---|---|---|
| Baseline, no grid | 0.2448 ms | reference | 5.161 ms | 16.67 ms | yes | 28.00 to 28.01 |
| After, no grid | 0.2457 ms | +0.0009 ms | 6.429 ms | 16.67 ms | yes | 28.00: unchanged |
| After, `--debug-world-grid` | 0.2653 ms | +0.0205 ms | 10.453 ms | 16.67 ms | yes | 28.00 to 28.01 |
| macOS, baseline, no grid | 0.2536 ms | reference | 5.373 ms | 8.33 ms | yes | 8.93 to 9.40 |
| macOS, after, no grid | 0.2265 ms | -0.0271 ms | 4.026 ms | 8.33 ms | yes | 8.97 to 9.40: unchanged |
| macOS, after, `--debug-world-grid` | 0.2330 ms | -0.0206 ms | 4.164 ms | 8.33 ms | yes | 8.92 to 9.17 |

  No `mean` rise is over 0.1 ms, so none needs explaining. `worst` is a maximum since launch: in the baseline
  and the no-grid run it is already set by the first summary (the start-up frames), and in the grid run it
  was 5.55 ms to the 19th summary and 10.45 ms from the 20th: one slow frame on a simulator that shares the
  host with these scripts and the screenshot tool, 63% of the budget, and the summaries after it do not
  repeat it (the per-interval means stay in 0.12 to 0.35 ms in every run).
- **The grid run repeated**, because of that frame: the same build, switch and ten taps, with nothing else
  running and no screenshot after the first tap. 44 summaries (5,280 frames), 10 orders, 10 arrivals:
  `worst` 4.976 ms, `mean` 0.2381 ms (0.2299 ms at 2,520 frames), `allocs=0 allocframes=0` in all but the first
  summary, `gfxallocs ÷ frames` 28.00, `skipped=0 dropped=0`. The slow frame did not recur, so it is not the
  grid's cost.

#### T042: the whole-tree gate (2026-12-13, HEAD `de31f7c` plus this phase's documentation and comment edits)

- `./Scripts/verify.sh` (check 1; SC-005, SC-006): VERIFICATION PASSED, every stage PASS, and no `warning:`
  line in its output: Metal compiler; the `ship.png` and both icon byte-identity checks; one
  `MARKETING_VERSION`; `swift build` (layer boundary); no Metal device in the tests; `swift test`;
  `xcodebuild` macOS and iOS; the instrumented macOS build carries the instrumentation (`dropped=` and
  `debug-world-grid`); the plain Release macOS build carries none of 001 check 27's strings nor
  `debug-world-grid`. The script prints no test count; the last count taken (Phase 4) is 139 + 145 + 89, and
  this phase changed no test and no code, only comments.
- SC-005, existing tests: `git diff 107da12 -- Tests` removes only (a) lines whose call gained an argument
  (`apply(to:on:)` to `apply(to:on:centre:)`, `Camera(surface:)` to `Camera(surface:centre:)`,
  `OrderLogLine(…)` and the placement and overlay initialisers likewise), and (b) three tests of the
  placement and the overlay returning `nil` without a camera, which no longer exists as a case there:
  `ShipSpritePlacement`'s initialiser is not failable and `OrderOverlay` takes the camera, so "no camera"
  is now the renderer's case (the zero-area and non-finite-centre cases are tested in `CameraTests`, and
  the `nil` overlay cases that remain are still tested). Everything else in the diff is added cases and added
  arguments.
- `git status`: nothing under `.tickets/` is changed by this feature. The eight modified `.tickets/` files
  (101, 103, 114, 115, 15, 52, 6, 98) were already modified before it began and were not touched. The ticket's
  own file, `.tickets/42.yaml`, changed in 107da12 on purpose.
- Not checked on this machine: it has Xcode 27 only. That the macOS app still compiles with Xcode 26.5 is
  proven by the CodeQL jobs on the pull request (R12), so it is **not yet checked**.

#### Status of every check

| Check | Date | Build | Outcome |
|---|---|---|---|
| 1 (`verify.sh`) | 2026-12-13 | Debug, Release, instrumented | PASS (above) |
| 2 | Phase 2, 2026-12-13 | tests | see Phase 2 |
| 3, 4, 6, 10, 11, 17 (iOS part) | Phase 4, 2026-12-13 | instrumented iOS, Release strings | PASS (see Phase 4) |
| 5, 7, 8, 9, 22 (iPhone part) | Phase 3, 2026-12-13 | instrumented iOS | see Phase 3 |
| 18, 19, 21 (iOS) | Phase 5, 2026-12-13 | instrumented iOS, baseline and after | PASS (above): `allocs=0 allocframes=0` outside each first summary, `worst` under `budget`, `mean` +0.0009 ms (no grid), `gfxallocs ÷ frames` 28.00 unchanged |
| 12, 14, 15 (ten clicks) and the macOS parts of 22 (T043) | Phase 6, 2026-12-13 | instrumented macOS, baseline and after | PASS |
| 15: Control-click; first click on an inactive window (T043) | | macOS | pending user |
| 13 (flights, resized and full-screen window), 16 (by eye) and the macOS half of 17 (T044) | Phase 6, 2026-12-13 | instrumented macOS, Release | PASS |
| 13: no jitter while a window edge is being dragged, and during the full-screen animation (T044) | | macOS | pending user |
| 18 and 20 on macOS, and the macOS rows of 21 (T045) | Phase 6, 2026-12-13 | instrumented macOS, baseline and after | PASS; the baseline run was about 33 s, not 60 s |

### Phase 6 (checks 12 to 18, 20, 21 and 22, macOS; 2026-12-13)

Apple silicon Mac, 120 Hz, budget 8.333 ms; instrumented builds unless said otherwise. "The user" marks runs
clicked by hand and what they saw. "The agent" marks runs driven through the desktop app's background window
control, which sends clicks and menu commands to the app without bringing it forward; its screenshots are
JPEGs at 1 px per point. Logs and scripts are in the session scratchpad `p6/`, not in the repo.

- **The window** was 1139 x 703 pt (the size macOS had saved), not 1280 x 720, so the half-extents are 569.5 and
  351.5. Zoomed and in full screen it was 1728 x 1084 pt (864 and 542).
- **Checks 18 and 20 (T045), the user's runs**, figures from the last summary of each:

  | Run | Orders | Frames | `mean` | `worst` | `allocs` / `allocframes` | `gfxallocs ÷ frames` | `skipped` / `dropped` |
  |---|---|---|---|---|---|---|---|
  | Baseline, no grid (17:48:04 to 17:48:37) | 10 | 3,889 | 0.2536 ms | 5.373 ms | 0 / 0 in every summary | 8.93 to 9.40 | 0 / 0 |
  | After, no grid (17:53:23 to 17:55:15) | 16 | 13,481 | 0.2265 ms | 4.026 ms | 0 / 0 in every summary | 8.97 to 9.40 | 0 / 0 |
  | After, `--debug-world-grid` (17:46:13 to 17:47:15) | 27 | 7,375 | 0.2330 ms | 4.164 ms | 0 / 0 in every summary | 8.92 to 9.17 | 0 / 0 |

  The baseline run lasted about 33 s, not the 60 s the method asks for. The comparison is in check 21's table.
- **Check 15 (T043), the clicks**: all 43 orders of the user's two after runs agree with their log lines: each gives
  half-extents of 569.5 and 351.5. In the grid run 25 of 27 were given before the previous arrival, so while
  the ship was moving.
- **Checks 13, 14 and 16, the user's eyes**, grid run: the ship stayed centred without jitter, and the path and
  marker kept their colour where they crossed grid lines. Check 16 was not measured in pixel values on macOS
  (check 11 was, on iOS).
- **Check 12 (T043), the agent**: `--no-debug-overlay`, no order, baseline and after: the two screenshots are
  byte-identical. macOS had restored the window in full screen, so the comparison is at 1728 x 1084 pt, not at
  1280 x 720.
- **Check 13 (T044), the agent**, `--debug-world-grid`. The ring's centre, by circle fit, in three screenshots taken
  while an order was flown:

  | Shot | Window in the screenshot (px) | Ring centre | Surface centre | Ring radius |
  |---|---|---|---|---|
  | after Window > Zoom, mid-flight | 1139 x 703 | (569.54, 351.48) | (569.5, 351.5) | 28.0 |
  | full screen, mid-flight | 1384 x 868 (0.801 px per point) | (691.71, 434.21) | (692, 434) | 22.43 (28.0 pt) |
  | after minimise and restore | 1139 x 703 | (569.52, 351.46) | (569.5, 351.5) | 28.0 |

  Grid lines are 100 pt apart, within the pixel, in every shot, and reach every edge of the window, in full
  screen too: nothing scales. The window was resized with Window > Zoom, entered and left full screen, each
  while the ship was flying, but no picture was taken during the animations, and no edge was dragged: whether
  the ship jitters then is for the user's eyes.
- **Check 22, macOS (T043), the agent**: minimised mid-flight at about 18:01:23, restored two to three seconds later, then
  ordered within a second of drawing again. Ticks stopped while it was minimised. The order, view (300, 200),
  went to world (-412.19, -175.33) about centre (-142.69, -326.83): half-extents 569.5 and 351.5, the last drawn
  centre. The other five orders of the run, zoomed and full-screen ones included, agree too.
- **Check 17, macOS (T044), the agent**: plain Release from `.build/release-check` with `--debug-world-grid`: no grid,
  before and during a flight; the ring, path and marker are drawn and the ship is centred.
- **Allocations on a resize, not from this feature.** In the agent's grid run two summaries after the first read
  `allocs=6 allocframes=1`: one frame as the control tool attached to the app (the main thread was busy for
  51 ms), and one at the first Window > Zoom. Later resizes in the run read 0. The baseline build, given the same steps, also
  reads `allocs=6 allocframes=1` in the summary that covers its zoom. The source was not looked for. No
  summary of the user's runs, which had no resize, shows any.
- **Still open**: Control-click gives no order; the first click on an inactive window only activates it (the background clicks
  bypass that rule, so they say nothing about it); no jitter while a window edge is dragged or during the
  full-screen animation.
