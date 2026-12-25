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
