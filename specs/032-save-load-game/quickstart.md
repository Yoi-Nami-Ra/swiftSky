# Quickstart: validate Save and Load (032)

## Setup

```sh
./Scripts/verify.sh
./Scripts/build-instrumented.sh both
MAC="$HOME/Library/Application Support/com.swiftsky.app"
IOS="$(xcrun simctl get_app_container booted com.swiftsky.app data)/Library/Application Support/com.swiftsky.app"
/usr/bin/log stream --predicate 'subsystem == "com.swiftsky.app"'                 # macOS
xcrun simctl spawn booted log stream --predicate 'subsystem == "com.swiftsky.app"'  # iOS
```

Start each list with `--reset-save` once. Launch macOS with `open -n <app>`.

## Automated (SC-001, SC-002, SC-003, SC-006)

`verify.sh` passes: round trips (free, move order, dock order, aligning, transitioning, docked), the
essential-keys fixture, every rejection, rename-aside and no overwrite, rename failure disables saving,
orphan checkpoint, triggers, argument parsing, Release has no `no-save`/`reset-save` string.

## By hand, on macOS and on the iOS simulator (SC-005)

| # | Do | Expect |
|---|---|---|
| 1 | Dock, buy cargo, quit (mac: Cmd-Q; iOS: home, then `simctl terminate`), relaunch | docked screen, market closed, same credits and hold |
| 2 | Order a flight, quit mid-way, relaunch | same place and speed, no jump from the origin, flies on |
| 3 | Same with a dock order | docks on arrival |
| 4 | mac: switch to another app, `kill -9`. iOS: go home, `simctl terminate` | resumes from that moment |
| 5 | Fly past 6,000, press `j`, quit while turning, relaunch | turns and jumps |
| 6 | Quit during the one-second transition | in the destination at its edge, at rest, no fade |
| 7 | Leave the dock after a trade | `checkpoint.json` is docked and has the trade; `resume.json` is flying |
| 8 | Quit while flying | `checkpoint.json` unchanged |
| 9 | Close the window (mac) instead of Cmd-Q; repeat 2 | same as 2 |
| 10 | Quit at once after a tap | the order is in `resume.json` |

## Bad files (FR-014 to FR-017)

| # | Do | Expect |
|---|---|---|
| 11 | Write `{` to `resume.json`; launch | new game, both slots renamed aside, one `save` line each |
| 12 | Set `"version": 2`; then twice over | `-rejected-1`, `-2`; nothing overwritten |
| 13 | `chmod 555` the folder with a bad file; launch, dock | file untouched, nothing written |
| 14 | `chmod 555` with a good file; dock | one line per failed write, old file whole, game goes on |
| 15 | `--no-save`, dock, quit | folder unchanged |
| 16 | `--reset-save` | new game, saving works; with `--no-save` too, nothing touched |

Run the 021 probes and confirm the folder is unchanged.

## Measured (SC-004)

Instrumented build, both platforms: fly, dock, leave, then leave it alone. Summaries show `allocs=0`
and `allocframes=0` with and without a save having happened; dock and undock frames add no app
allocations to the counted stretch; `worst=` and `mainworst=` stay as before apart from the save
moment. Time the quit: Cmd-Q to exit, and the `drain` line, well under 1 s.

## Evidence, 2026-12-25 (instrumented Release; macOS 27.2, iPhone 18 Pro simulator iOS 27.3)

- Rows 1-3, 7, 8, 10 on iOS by hand: docked, bought 1 t of water (988 cr), home, terminated,
  relaunched docked with the market closed and the water aboard; Leave put the docked state with the
  water into `checkpoint.json` and the flying one into `resume.json`; a tapped order, home, terminate
  and relaunch flew on and arrived. The save lands when the app enters the background, up to about 2 s
  after the home press in the simulator.
- Rows 2-6 and 8 on macOS from written save files: a dock order flew on, docked and wrote both slots; a
  flight kept its place and speed over two quits; an aligning jump turned on and jumped; a transitioning
  one loaded arrived in Vesper; `kill -9` after another app came to the front kept the state.
- Rows 11-16 on macOS: every bad file (corrupt, newer version twice, unknown id) set aside under a new
  number with one log line; read-only folder: bad file untouched and nothing written, good file whole
  with one line per failed write; `--no-save` and `--debug-docked` left the folder alone.
- Not run by hand: row 9 (closing the window ends the app through the same path as Cmd-Q); trading and
  Leave on macOS (same shared code as iOS); quits on macOS were `NSRunningApplication.terminate`.
- SC-004: macOS `allocs=0 allocframes=0 eventallocs=0` in every summary, also those with the dock save;
  iOS `allocs=0 allocframes=0` from the second summary on. The first iOS summary has start-up
  allocations (4 frames), with `--no-save` too.
- Quit took 86-165 ms once warm (685 ms on the first launch), the drain 1-10 ms.
- The 021 probes ran with `--no-save` and left the save folders unchanged. Their own checks fail for an
  older reason: since 024 five bodies are drawn and the probes do not pass `--no-bodies` (6 draws per
  frame on macOS). The iOS probe's lldb did not attach.
