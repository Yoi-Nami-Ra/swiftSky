# Quickstart: Loop-to-Main Screen Channel

How to prove [spec.md](./spec.md) end to end. Logic contracts are proven headlessly by the single
test command (checks 1–4); everything visual, interactive and performance-shaped is proven with the
instrumented build (checks 5–14) and recorded here with the observed outcomes, per the
constitution's split (Principle II, III). Contracts are referenced as C-numbers
([contracts/](./contracts/)); measurements follow 011's "The Method"
(specs/011-draw-allocation-counter/quickstart.md) and 012's drag procedure.

**Prerequisites**: macOS with Xcode 27 and the iOS simulator; `./Scripts/verify.sh` green on `main`
before the change (the before-half of every comparison below).

**Builds**: `./Scripts/build-instrumented.sh both` (019) — the optimised build with the allocation
counter, the frame summaries and the debug launch arguments. All frame-time and allocation
measurements come from it, never from Debug (011 R12). Launch the macOS app with `open -n <app>`
so the window comes to the front; read the log with `/usr/bin/log show --last 1m --predicate
'subsystem == "com.swiftsky.app"'` (on the simulator: `xcrun simctl spawn <udid> log stream` —
`log show` returns nothing there).

## Headless checks (the single test command)

**Check 1 — `./Scripts/verify.sh`** passes: the new suites below join it, run headlessly, no GPU,
no simulator UI (SC-005).

**Check 2 — The snapshot and the channel** (C1–C10): the snapshot's exact equality and its
heap-free shape (the embedded hold's 16-slot bound and slot-validity omission, C3); the decision
rules — equal candidate → no publish (C4); closed screen → one `Bool` compare, no candidate, no
publish (C5); open-state change → publish now (C6); data change inside 1.0 s of the last publish →
wait, at or past it → publish (C7); an open publish re-anchors the cadence (C8); the sequence
counter increments per publish (C9). **PASS**: every case covered at the bounds (exactly 1.0 s
included; the first publish from a nil anchor).

**Check 3 — The model** (C11–C16): `apply` with a stale or equal sequence changes nothing (C14);
a newer snapshot writes only the fields that differ (C13); the initial state is closed (C15);
the quiet-mode creation exception (C15); SwiftUI visibility is `isOpen` only (C16 — the pure
mapping, tested as a function of the model's field). **PASS**: all cases; `@MainActor` tests run
headlessly in `SwiftSkyPlatformTests`.

**Check 4 — Screen state and intents** (C17–C26): `SimulationState(screenOpen: true)` starts open;
`closeScreen()` from open → closed, from closed → no change bit for bit; the state is untouched
beside (ship, order, autopilot, hold identical — `StateBits` covers the new field); the
`screenLeaveRequested` case exists with no payload; the accessibility mapping
(`surfaceHidden`, C33) returns hidden only while open. **PASS**: every transition and the mapping
covered in `SwiftSkySimulationTests` and `SwiftSkyPlatformTests`.

## Instrumented-build checks

**Check 5 — The screen opens from the logic layer** (SC-001, C30): launch the macOS instrumented
app with `--debug-docked`. The verification screen appears over the surface within 0.25 s of
launch (a frame or two — the launch edge case), showing its title, the ship's speed and the hold's
rows and capacity. **PASS**: the screen appears without perceptible delay and before any input;
without the argument it never does.

**Check 6 — Live data at the cadence** (FR-004, SC-001): order the ship to fly (tap or click) with
the screen open. The speed readout updates while the ship accelerates and turns — at most once per
second — and the hold rows never re-render (static fields). Come to rest (coasting at constant
velocity): the updates stop entirely once the speed is constant. **PASS**: updates are visible,
roughly 1 Hz while the speed changes, and none at all while it is constant.

**Check 7 — Leave reaches the simulation** (SC-002, C23–C25): press Leave. The screen closes; the
log shows `screen leave applied` in category `frame`; the frame summary that covers it reports the
event under `eventallocs=` (a leave frame is an event frame). Pressing Leave again with the screen
already closed logs nothing — a leave applied to a closed state changes nothing. **PASS**: the log
line appears exactly once per applied leave and the close follows it, never precedes it.

**Check 8 — Idempotence and racing** (FR-009, C23): double-press Leave rapidly; order a move while
Leave is in flight. The screen closes once; the move order flies exactly as before — leave touches
nothing else (bit-for-bit state equality covers this headlessly; on device confirm the order
overlay still draws). Hide the macOS window with the screen open and show it again: the screen is
unchanged on return (no frames ran hidden, so nothing published), and a leave posted while hidden
closes the screen on the first resumed frame — the paused loop still drains its queue on the 0.1 s
run-loop turns (012 R13, the spec's paused-loop edge case). **PASS**: no stuck state, no lost order,
no second close, and the hidden-window round trip behaves exactly as stated.

**Check 9 — The allocation counter holds** (SC-003, C10): run the instrumented app on macOS and the
iOS simulator, idle 60 s in three configurations — screen closed, screen open (`--debug-docked`)
with the ship at rest, and screen open while flying (check 6's run). Read the frame summaries.
**PASS**: `allocs=0` on frames without input in every configuration (the leave frame excepted,
reported under `eventallocs=`), 011's check 25 still PASS on both platforms, and the figures match
the before-change run recorded from `main` under the same conditions (Principle III: same
platform, build mode, workload, method — record them with the figures).

**Check 10 — The main thread holds** (SC-004, FR-015): same three configurations, read
`mainworst=`/`mainover=`. **PASS**: with the screen open and unchanged, steady-state `mainworst`
matches the screen-closed baseline (SKY-91's open-but-static figure was 0.0 ms; the closed-screen
baseline was max 0.4 ms, avg 0.1 ms on the simulator); while flying (a publish roughly once a
second) no busy stretch attributable to the publish exceeds one frame interval outside user
interaction, and no 200 ms-class idle stretch occurs in any configuration. The one-time
launch/first-layout burst (135–346 ms on the simulator, SKY-91) appears at most once, in the first
summary interval only. Record every figure with its device/build and note the simulator-vs-hardware
uncertainty — SKY-91's device runs are still open and gate Phase 1 shipping.

**Check 11 — The A/B isolation** (FR-012, C31): launch with `--debug-docked-quiet`. The screen is
shown with publishing suppressed — the model created open, the channel silent — and 60 s idle
`mainworst` figures match the screen-closed baseline (SKY-91's quiet run: 0.0 ms steady state).
**PASS**: the screen visible, zero publishes (no `screen leave`-class activity, no cadence work),
baseline figures. This is the measurement that separates the screen's cost from the channel's.

**Check 12 — VoiceOver and the hidden surface** (SC-006, C32–C33): on the iOS simulator with
VoiceOver (or the Accessibility Inspector) and on macOS: with the screen open, the surface's label
is not reachable and the screen's elements (title, speed, rows, Leave) are, labelled and in reading
order; after Leave, the surface's 001 FR-009 description is reachable again. Change Dynamic Type
while the screen is open: the screen relayouts once, per change — never per publish (SKY-91 measured
28–39 ms per change on the simulator; once, user-caused, is the budget). **PASS**: reachability
swaps exactly with the open state, and the relayout count equals the user's changes. Record the
observed outcomes here.

**Check 13 — Live resize with the screen open** (FR-015): on macOS, drag a live resize for ~10 s
with the screen open, per 012's procedure (specs/012-main-thread-stall-probe/quickstart.md). The
summaries covering the drag report the app's own code under 5% of the main thread's busy samples
(001 SC-016 as amended). **PASS**: under 5%, the drag smooth, no publish-driven main-thread work
added to it.

**Check 14 — Nothing in Release** (FR-012): `Scripts/verify.sh` already fails the build if any
instrumentation string reaches plain Release (001 check 27, 019 FR-008); confirm both new argument
names and every verification-screen string are compiled only under `SWIFTSKY_INSTRUMENTATION`.
**PASS**: `verify.sh` green, and a Release launch shows neither argument having any effect.

## Recording

Record each check's result — date, machine, build, observed figures, PASS/FAIL — in this file
below the check, as 001's quickstart does. A check that cannot be run (no device connected) is
recorded as NOT RUN with its reason, never as passing.
