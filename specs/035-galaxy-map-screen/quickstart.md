# Quickstart: validate the Galaxy Map Screen (035)

## Setup

```sh
./Scripts/verify.sh
./Scripts/build-instrumented.sh both
/usr/bin/log stream --predicate 'subsystem == "com.swiftsky.app"'                   # macOS
xcrun simctl spawn booted log stream --predicate 'subsystem == "com.swiftsky.app"'  # iOS
```

Only one swiftSky app may run at a time on the Mac, the simulator's included: check and quit before each launch.
macOS: `open -n <app> --args --no-save`. iOS: pass the arguments to `simctl launch`. Quote a `|`, as in
`'--debug-chart=vesper|anvil:unknown'`. Haven to Anvil costs 26 + 27 = 53 fuel.

## Automated (SC-001, SC-002, SC-003, SC-006)

`verify.sh` passes, with the route, save, channel, wording, layout and placement tests; Release has no
`debug-chart` string.

## By hand, macOS (SC-004)

| # | Do | Expect |
|---|---|---|
| 1 | Order a flight, press `m`, wait 10 s, close with Escape; again with `m` | ship and bodies hold, no catch-up; Space does nothing on the map |
| 2 | Select Anvil (drawing, then list) | two legal legs, 53 fuel; the ship does nothing until confirmed |
| 3 | Fly route | map closes; flies out, jumps to Vesper, flies out, jumps, arrives at Anvil; plate follows |
| 4 | `--debug-jump-fuel=30`, plot Anvil, fly | warning on the map; stops at Vesper with the reason on the plate; route stays |
| 5 | `--debug-jump-fuel=10`, plot Anvil, fly | refused with the reason; the map stays open |
| 6 | While flying a route, click a point; then press `j` | flies to the point, route kept; `j` resumes the route |
| 7 | While flying a route, open the map, select Quill, close | the old route is still flown; confirming instead replaces it |
| 8 | Dock at Cradle, open by button and by `m`, Escape | map over the docked screen; Escape closes the map only, the ship stays docked |
| 9 | Docked, plot Vesper, Fly route | button says it undocks; it does, and flies |
| 10 | Without `--no-save`: quit while leaving, while aligning and mid-jump, relaunch each | flight goes on; map closed |
| 11 | Press `j` with no route | refused: no route plotted |
| 12 | `'--debug-chart=vesper|anvil:known-unlicensed,quill:unknown'` | dashed lane, leg to Anvil "unlicensed", "Unknown system" without a name |
| 13 | `'--debug-chart=vesper|anvil:unknown'`, select Anvil | named, no known lanes, no Fly route |
| 14 | `--debug-chart=quill:story-hidden` | "Withheld system", its lane not drawn |
| 15 | Pause, open the map, close | still paused |

## By hand, iOS simulator

| # | Do | Expect |
|---|---|---|
| 1 | Tap the map button left of pause; Close | opens and closes; no order logged; the ship holds |
| 2 | Rows 2 to 5 and 9, by touch | as on macOS; the plate names no key |
| 3 | Dock | no map button on the surface; the docked screen's button opens the map |
| 4 | Rotate; Dynamic Island iPhone; narrow iPad split view | inside the safe area; label and both buttons never overlap |
| 5 | `xcrun simctl ui booted content_size accessibility-extra-extra-extra-large` with the map open | nothing clipped, the screen scrolls; the plate and label grow |
| 6 | Reduce Motion on, quit mid-route, relaunch | the next jump is the short fade |

## Accessibility (both platforms)

Read the accessibility tree (simulator `inspect`, Accessibility Inspector):

- Focus lands on the title; the surface and the screens under the map are absent.
- Each system reads name, chart state, and "ship is here" or "selected"; each leg reads both ends, fuel, legality.
- The drawing is absent; the list carries the same systems.
- The surface offers "Open galaxy map"; a refusal and a fuel stop are announced.
- Without colour (grayscale filter) every state is told apart by symbol shape, line style and words.
- VoiceOver speech needs a device, if one is at hand.

## Performance (SC-005)

Instrumented build, `--no-save`, fly Haven to Anvil with no input: summaries show `allocs=0 allocframes=0`,
both arrivals included, on both platforms. Allocations on publish-driven plate frames count as `eventallocs`.
Note `worst=` and `dropped=` against `main` for a flight of the same length.

## Results

2026-12-31, instrumented Release build, always with `--no-save`. macOS on an Apple silicon Mac (120 Hz), driven by synthetic
clicks and keys; iOS 27.3 simulator, iPhone 17 (landscape) and iPad mini (portrait).

**macOS**: rows 1 to 9 and 11 to 15 pass; row 13's `--debug-chart=vesper|anvil:unknown` was run with two more states set.
After the last code cleanup only the map, pause and boost keys, plotting, flying and replacing a route in flight were run again. Row 10 (quit and relaunch) was not run,
since it writes the real save; the unit tests cover its states.

**iOS**: rows 1 and 2 pass; opening and closing the map, plotting and the 10-fuel refusal were run after that cleanup, the rest before. In row 3 the docked button was used. Row 5 passes: at the largest text size the map and the docked
screen scroll and nothing is clipped. Row 4: landscape iPhone and portrait iPad only, no rotation and no split view. Row 6 was not run.

**Accessibility**: read from the accessibility tree, not heard. Systems, legs, total, warning and actions read as in the list above and
the drawing is absent. Three defects were found and fixed: the surface stayed in the tree under any open screen, on both platforms; every
licensed system had the "selected" trait from its check mark symbol; Leave was out of reach at the largest text size on the docked
screen. Focus on the title, the announcements and grayscale were not checked.

**Performance**: Haven to Anvil flown on both platforms, both arrivals included: `allocs=0 allocframes=0` in every summary of the flight,
`dropped=0`; `worst=` 2.3 ms on macOS (budget 8.3 ms) and 2.8 ms on iOS (budget 16.7 ms). Not compared with `main`. Outside a flight, one frame
allocated on macOS when the window was first captured by the test tool (none in a run without a capture), and four in the first
seconds after launch on iOS.

