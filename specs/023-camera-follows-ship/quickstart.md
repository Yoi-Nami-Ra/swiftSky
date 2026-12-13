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

