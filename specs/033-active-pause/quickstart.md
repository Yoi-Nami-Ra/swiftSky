# Quickstart: validate Active Pause (033)

## Setup

```sh
./Scripts/verify.sh
./Scripts/build-instrumented.sh both
/usr/bin/log stream --predicate 'subsystem == "com.swiftsky.app"'                   # macOS
xcrun simctl spawn booted log stream --predicate 'subsystem == "com.swiftsky.app"'  # iOS
```

Launch macOS with `open -n <app> --args --no-save`; on iOS pass `--no-save` to `simctl launch`.

## Automated (SC-001, SC-002, SC-005)

`verify.sh` passes: the pause tests, placement tests, key, string and model tests; Release has no
`no-pause-hud` string.

## By hand, macOS (SC-003)

| # | Do | Expect |
|---|---|---|
| 1 | Order a flight, press Space, wait 10 s, press Space | ship, bodies and overlay numbers hold, "Paused" top centre; no jump at either press; flies on from the same spot |
| 2 | Hold Space for 3 s | one toggle |
| 3 | Pause at rest, click a point, wait, resume | path and marker drawn while paused, nothing moves; then flies |
| 4 | Pause, click the station, resume | brackets drawn while paused; docks on arrival |
| 5 | Dock, press Space | nothing; after Leave the game is not paused |
| 6 | Past 6,000 units press `j`; pause while turning, then again mid-fade | each holds, then continues and arrives |
| 7 | Pause, press `j` past 6,000, resume | accepted while paused; turns and jumps on resume |
| 8 | Damage is not reachable in the game | shields: automated test only |
| 9 | Pause, quit, relaunch without `--no-save` | loads unpaused, same place |
| 10 | Pause, minimise or switch app for 30 s, come back, resume | still paused; no catch-up |

## By hand, iOS simulator

| # | Do | Expect |
|---|---|---|
| 1 | Tap the top-right button in flight | pauses, resume symbol, "Paused"; no order logged |
| 2 | Tap elsewhere while paused, then tap the button | order logged and drawn; flies on resume |
| 3 | Dock | no button |
| 4 | Rotate; try an iPhone with a Dynamic Island and an iPad in narrow split view | inside the safe area, label and button never overlap |
| 5 | `xcrun simctl ui booted content_size accessibility-extra-extra-extra-large` while paused, then `large` | label grows and shrinks at once, stays sharp and readable over the star |
| 6 | Hardware keyboard (I/O > Keyboard > Connect Hardware Keyboard), Space | toggles |
| 7 | Read the accessibility tree (simulator `inspect`, or Accessibility Inspector) | surface label; value "Paused" only while paused |
| 8 | Accessibility Inspector on the surface | action Pause / Resume works; announcement "Paused" / "Resumed" |
| 9 | VoiceOver on a device, if one is at hand (the simulator has none) | announcements, magic tap, direct tap on the button |

macOS too: Accessibility Inspector shows the value and the Pause / Resume action.

## Performance (SC-004)

Instrumented build, `--no-save`, a long flight order: summaries show `allocs=0 allocframes=0` flying and
paused, on both platforms. Note `worst=` and `dropped=` against `main` for the same flight (iOS draws one
quad more). With `--no-pause-hud` on iOS, `specs/021-ios-gpu-frame-capture/probe.sh` still passes.

## Results, 2026-12-25

iOS simulator (iPhone 17, iOS 27.3, landscape), instrumented build:

- Button in mid-turn: paused, value "Paused", tick count, heading and turn rate unchanged 6 s later; no order
  logged for that tap. A dock order given while paused was drawn and logged, and after Space it was flown and docked.
- Hardware Space resumed. Space on the docked screen did nothing: after Leave the game was not paused.
- Text size accessibility-XXXL and back to large while paused: the label followed at once, and stayed sharp.
- Rotated by 180°: button and label stayed inside the safe area.
- `allocs=0 allocframes=0` flying and paused, from the second or third summary (start-up allocates in the first).
- The plate's opacity went from 0.6 to 0.8: over the star the text was hard to read.

macOS: instrumented build launched and quit cleanly, `allocs=0` in every summary, no HUD while running.

Not done: Space, the label and the accessibility action on macOS (needs a person at the keyboard); pausing
mid-jump by hand (tested automatically); an iPad window; VoiceOver speech and the magic tap (need a device).
`probe.sh` of 021 exits 1: lldb attaches while the app is still starting. It failed before this feature too.
