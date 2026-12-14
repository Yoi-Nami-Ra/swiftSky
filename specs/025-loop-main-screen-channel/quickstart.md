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

## Evidence

Recorded as the work lands, per the section above.

### Baseline — T001, 2026-12-14, before any change of this feature

Machine: MacBook Pro (Apple M1 Pro, 16 GB), macOS 27.2.1 (26B131), Xcode 27; branch
`sky-49/model-a-star-system-with-planets-and` at `2d798c4` (SKY-49 complete, landed) — the same
machine, build mode and method as 024's figures (Principle III), so every later comparison in
checks 9–11 is against this run.

**`./Scripts/verify.sh`** (15:03 CET): **VERIFICATION PASSED — all stages green**, zero
`warning:` lines (SC-015), the instrumented macOS build carries the instrumentation and plain
Release carries none (001 check 27, 019 FR-008). Test suite: **412 tests passing, 0 failed** —
175 + 148 + 89 across the three test bundles (`swift test --build-system swiftbuild`).
**`./Scripts/build-instrumented.sh both`** (15:04): both apps built clean —
`.build/instrumented/Build/Products/Release/swiftSky.app` (macOS) and
`.../Release-iphonesimulator/swiftSky.app` (iOS).

**macOS, 60 s idle, screen closed** (launch 15:05:06, 68 one-second summaries, 120 Hz, budget
8.333 ms): every summary reads `allocs=0 allocframes=0 eventallocs=0`; `gfxallocs=1103` in the
first (front-loaded), `1080` steady thereafter. Frame times: per-summary mean 0.188–0.245 ms,
worst steady frame 3.837 ms, `dropped=0`. Main thread: `mainworst=0.000000ms mainover=0` in
62/68 summaries; the first summary's `mainworst=42.969ms mainover=1` is the one-time
app-activation burst, and the remaining one-off values (0.051, 0.458, 4.038, 5.093, 16.657 ms)
are activation/teardown edges, `mainover=0` apart from the activation summary itself. **This is
the macOS screen-closed baseline** every later figure is compared against (checks 9–11).

**iOS simulator, 60 s idle, screen closed** (iPhone 18 Pro ACE9EC4D, iOS 27.3; launch 15:07:38,
clean steady window 15:12:01–15:13:01, 23 summaries, budget 16.667 ms): the first summary is the
exempt launch burst — `allocs=30 allocframes=4 eventallocs=4818 gfxallocs=3612
mainworst=82.731ms mainover=6`, the same shape 024 recorded (`allocs=29–33 allocframes=4–5
eventallocs≈4400–4500`); every steady summary reads `allocs=0 allocframes=0 eventallocs=0` with
`gfxallocs=3360`. In the clean window: `allocs=0 allocframes=0 eventallocs=0` and
`mainworst=0.000000ms mainover=0` in all 23, per-summary mean 0.2266–0.2343 ms, ~44 presented
fps, `dropped=4` process-lifetime (all four in the launch minutes). The retained process-max
`worst=140.7765ms` dates from the launch minutes under concurrent host load, not from the
steady window. **This is the simulator's screen-closed baseline** (checks 9–11).

Method note: `xcrun simctl spawn <udid> log stream` lost its buffer into the redirect when
killed on this machine; `xcrun simctl spawn <udid> log show --start … --end … --predicate
'subsystem == "com.swiftsky.app"'` proved reliable and is how these figures were read — prefer
`log show` windows on the simulator here.

### Anchor reconciliation — T002, 2026-12-14

All of SKY-49's landed anchors match what this task list assumes; **no task below needs its
anchor adjusted**.

- `Sources/SwiftSkyPlatform/GameSurfaceView.swift`: `buildSetup()` (line 165) loads the star
  system once on the launch path (`StarSystemList.load().systems.first`, line 181) and sets
  `setup.launchSystem` on **both** build paths — line 212 inside `#if SWIFTSKY_INSTRUMENTATION`,
  line 221 in the `#else`; the commodity-names load this feature reuses sits in the same
  function, inside the instrumentation conditional (line 198).
- `Sources/SwiftSkyPlatform/FrameLoop.swift`: step 4c (the camera, line 473) is followed by
  024's step 4d (`launchSystem?.drawnBodies(atTick: state.tickCount) ?? .empty`, lines 479–484),
  between 4c and the step-4a arrival block, before step 5's draw. The publish check's anchor —
  in `metalDisplayLink(needsUpdate:)`, after the `#if`/`#else` `drawFrame` block
  (`writePendingLogLines()`, line 386; `#else` 387; `#endif` 389), before step 6's switch (line
  392) — is unchanged.
- `Sources/SwiftSkySimulation/SimulationState.swift` and
  `Tests/SwiftSkySimulationTests/StateBits.swift`: untouched by 024 — their last commits are
  SKY-26's (`fbcd6b1`, `9dfce15`, `fd4d67d`); T003/T004 land cleanly on them.
- `specs/001-metal-app-shell/contracts/frame-loop.md`: 024 appended step 4d (lines 49–54) and
  step 5 draws with the bodies from 4d; T028's contract text appends after 4d, as written.

### User story 1 — T019, 2026-12-14, 15:49 CET, checks 5–6

Machine: MacBook Pro (Apple M1 Pro, 16 GB), macOS 27.2.1 (26B131), Xcode 27.3 RC (27.3.0-Release
Candidate); the same machine, build mode and method as the baseline above (Principle III). Build:
`./Scripts/build-instrumented.sh both` from this branch after phase 3 (T013–T018), both apps built
clean. iOS: iPhone 18 Pro simulator `ACE9EC4D-F2A5-463E-B32C-DE2128C93FBF`, iOS 27.3. Evidence
method: `screencapture` (macOS) / `simctl io screenshot` (iOS), read by OCR (the Vision framework)
of the captured PNGs — every claim below is text OCR'd out of a real capture, not inspected
by eye; the captures are kept at `/tmp/sky92-evidence/` for the phase review.

**Check 5 — the screen opens from the logic layer: PASS** (macOS and the iOS simulator; both are
simulator/host runs, not device hardware — SKY-91's device runs stay open and gate Phase 1
shipping).

- macOS, `open -n swiftSky.app --args --debug-docked`, capture 2 s after launch: the verification
  screen is present over the surface, beside the untouched debug overlay — OCR reads the title
  "Verification screen", the speed row "Speed … 0.0 u/s", all hold rows by name (Water, Food, Ore,
  Metals, Machinery, Electronics, …) each "0 t", "Hold capacity: 20 t", and "Leave".
- macOS relaunched without the argument: no screen — OCR finds none of the screen's strings in the
  capture (the surface and overlay only).
- iOS simulator, `simctl launch com.swiftsky.app --debug-docked`: the screen shows (OCR reads
  "Verification screen", "Speed", "0.0 u/s"); relaunched without the argument, OCR finds none of
  them (C30).
- Caveat, the 0.25 s bound: `screencapture` cannot resolve it — a capture ~0.8 s after `open` still
  precedes the OS's app activation and shows no window at all. The bound is structural instead: the
  open-state change publishes on the first frame (C6), including the launch edge case (first
  publish from a nil anchor), which quickstart check 2's headless channel tests cover; the screen
  therefore appears with the app's first drawn frame, and no second frame is needed. Recorded as
  observed-with-caveat, not as an independent 0.25 s measurement.

**Check 6 — live data at the cadence: PASS on macOS** (the interactive half is NOT RUN on the iOS
simulator: this Xcode install has no Simulator.app, so no synthetic taps — check 6's evidence is
the ticket's lead platform, macOS, per the plan).

- With the screen open, one synthetic CGEvent click at the surface's lower-left (the panel takes
  the top-right, the surface stays clickable around it — the click ordered a flight, proving the
  surface remains interactive with the screen over it) ordered the ship ~580 world units away.
  Eleven captures ~0.4 s apart, OCR of the panel's speed row, in order:
  `0.0 → 3.3 → 3.3 → 203.3 → 213.7 → 213.7 → 141.0 → 11.5 → 11.5 → 0.0` u/s, while the debug
  overlay's own per-frame speed line changed in every capture (`46.65, 146.64, 213.67, 213.67,
  191.32, 70.55, 14.42, 0.56, 0.00`). The panel holds each value across at least two ~0.4 s
  captures — never updating inside 1.0 s of the previous value — and the sequence tracks the
  flight (acceleration to ~213 u/s, cruise, deceleration, arrival) roughly once per second: the
  cadence, read visually (FR-004).
- Updates stop entirely once the ship rests: the last captures after arrival all read `0.0` with
  no further change. "No publish while unchanged" is not observable from captures — it is
  structural, the equal-candidate rule (C4) proven headlessly in check 2.
- The hold rows read "0 t" in every capture; "rows never re-render" is likewise not directly
  observable from captures — it is check 3's per-field apply test (C13), which proves a
  speed-only publish writes no hold field.

### User story 2 — T020–T022, 2026-12-14, 15:54–15:58 CET, checks 7–8

Machine, build and method as T019 above (Principle III): `./Scripts/build-instrumented.sh both`
rebuilt from this branch after phase 4's code, both apps clean; synthetic CGEvent clicks (down+up
1 ms apart, several points a few ms apart), `screencapture` + Vision OCR, and
`/usr/bin/log show --start … --style compact --predicate 'subsystem == "com.swiftsky.app" AND
category == "frame"'`. Captures: `/tmp/sky92-evidence/leave-01…13*.png`, `ios-docked-phase4b.png`.
Headless half: the two T021 leave-boundary tests pass — `swift test --build-system swiftbuild`
**443 tests passing, 0 failed** (181 + 148 + 114; the phase's +2 over phase 3).

**Check 7 — leave reaches the simulation: PASS on macOS** (the iOS press is NOT RUN — T019's
standing caveat: this Xcode install has no Simulator.app, so no synthetic taps; the instrumented
iOS binary carries the line — `strings` finds `screen leave applied`, plain Release finds nothing,
FR-012 — and the screen shows on the new build, OCR reading "Verification screen" and "Speed"; the
Leave control sits below the small capture's OCR-visible area, as in T019's iOS capture).

- `--debug-docked` launch, screen up (OCR: the title, the speed row, the hold rows, "Leave").
  One click on Leave: the log shows exactly one `screen leave applied` (15:54:12.590); the frame
  summary covering it (15:54:13.231, frames=11757) reports `eventallocs=1` — the leave frame is an
  event frame (C26); the capture 1.3 s later OCRs none of the screen's strings.
- The close follows the line, never precedes it: structurally, `writePendingLogLines()` runs before
  the publish check in the same callback, and the screen closes only through the publish (C24); as
  observed, the line at 12.590 precedes the closed capture (~13.9).
- "Pressing Leave again with the screen closed logs nothing" cannot be a physical press — the
  button is gone once the screen closed (measured: within ~17 ms of the applied leave). Its proof
  is the 4 ms double press below: the second leave applies to an already-closed state and writes
  no line.
- Observed caveat: the covering summary carried `mainworst=100.16ms mainover=2` — the click's own
  one-time main-thread teardown of the SwiftUI screen (user interaction, once per leave); the
  steady-state main-thread figures are check 10's, compared against the baseline there.
- Failed attempt recorded: a leave-and-move double post 3 ms apart applied the leave but the surface
  click did not land (no order line); 6 ms worked (below). Not evidence, a calibration note.

**Check 8 — idempotence and racing: PASS on macOS** (iOS NOT RUN, same reason as check 7; the
state-level idempotence is proven headlessly by T021's closed-state leave test).

- True double press — two clicks 4 ms apart, both on the still-open button: exactly one
  `screen leave applied` (15:54:58.548), no second line — the second leave applied to a closed
  state changes nothing and logs nothing (FR-009, C23) — the covering summary reports
  `eventallocs=1`, the screen closed once, and the steady summaries after read `allocs=0`.
  A 20 ms variant instead landed the second press on the already-cleared surface, turning it into
  a move order: one leave line, one order line, screen closed once — also no stuck state.
- A move ordered while a leave is in flight — click Leave, then the surface 6 ms later:
  `screen leave applied` at 15:55:48.615, `order view=(210, 391) world=(-359.5, −39.5) …
  arrives=yes` at 48.623 — the order posted while the leave's publish was still in flight, applied
  at the next boundary, and the ship flew to exactly its predicted end: `arrived
  world=(−359.401421, −39.482255) ticks=471` (15:55:53.761), matching the order line's prediction.
  The covering summary reports `eventallocs=2` (both event frames). The leave touched nothing
  else (FR-009) — pinned bit-for-bit by T021 headlessly. Caveat: "the order overlay still draws"
  is not OCR-verifiable (the planned path is a drawn line, not text); the flight and the exact
  arrival are the recorded proof.
- Hidden window, no leave — hide (`System Events set visible … to false`) with the screen open:
  frame summaries stop (one at the pause, then a 7-second gap — no frames ran hidden, nothing
  published). Show: the screen is unchanged on return — OCR reads the title, the hold rows and
  "Leave" (`leave-12…front.png`). The first capture after show caught the Vibe window because
  unhide does not force frontmost; frontmosted and recaptured, the unchanged screen is the
  recapture.
- A leave posted while hidden — AXPress on the verification screen's Leave button via System
  Events (`click button 1 of group 1 of group 1 of window 1`) with the app hidden: the paused
  loop's 0.1 s-turn drain applies it — `screen leave applied` at 15:57:10.361 with no frame
  summaries in the window (012 R13's paused drain) — and the screen stays up while hidden (the
  paused loop does not publish). On show, the first resumed frame publishes the closed state and
  the screen is gone (`leave-13`, 0 screen strings). Observed caveat: the resumed-first-frame
  summary carries the show's one-time burst (`allocs=6 allocframes=1 eventallocs=1 gfxallocs=1090`),
  the same class as the launch burst check 10 exempts; the steady summaries after read
  `allocs=0 eventallocs=0`.

### User story 3 — T023–T025, 2026-12-14, 16:00–16:12 CET, check 12

Machine, build and method as T019 above (Principle III): `./Scripts/build-instrumented.sh both`
rebuilt from this branch after phase 5's code, both apps clean. The AX evidence was taken with a
purpose-built probe (`/tmp/sky92-evidence/ax.swift`, compiled with `swiftc`) that walks a process's
accessibility tree through the same AX UIElement API the Accessibility Inspector reads, printing
every element's role, label and `AXHidden` attribute, and can `AXPress` a button; captures
`/tmp/sky92-evidence/ch12-*.png` and `ch12-*-ax.txt`. Headless half: the T023 mapping suite passes —
`swift test --build-system swiftbuild` **447 tests passing, 0 failed** (181 + 148 + 118; the
phase's +4 over phase 4), `./Scripts/verify.sh` **VERIFICATION PASSED, all stages green, zero
`warning:` lines** (run at 16:05 CET).

**A deviation the contract should absorb**: C32 names `setAccessibilityElementsHidden(true)` on
the `NSView`, but AppKit has no such method — the SDK's headers and the compiler both reject it
(`value of type 'MetalSurfaceView' has no member 'setAccessibilityElementsHidden'`; AppKit's
accessibility-hidden attribute is `setAccessibilityHidden`). `updateNSView` therefore applies the
same tested mapping through `setAccessibilityHidden`, AppKit's own spelling of "hidden from
assistive technology", which surfaces as the `AXHidden` attribute verified below. The iOS spelling
C32 names, `accessibilityElementsHidden` on the `UIView`, exists and is used as written.

**Check 12 — macOS: PASS, end to end** (instrumented Release, `--debug-docked`):

- Screen open (launch 16:04): the AX tree holds the screen's labelled elements in reading order —
  `AXHeading "Verification screen"`, the Speed row, the sixteen hold rows ("Water: 0 t" … "?:
  0 t"), `AXStaticText "Hold capacity: 20 t"`, `AXButton "Leave"` — and the surface is
  `AXImage "swiftSky game surface" AXHidden=true` (ch12-macos-open-ax.txt): hidden from assistive
  technology exactly while open, its 001 FR-009 label and image role otherwise unchanged.
- After Leave (AXPress on the Leave button — a real accessibility action, not a synthetic pointer
  event): the screen's elements are gone from the tree and the surface reads
  `AXImage "swiftSky game surface" AXHidden=false` (ch12-macos-closed-ax.txt): the 001 FR-009
  description is reachable again, exactly as before the screen (FR-014, acceptance scenario 2).
  Reproduced twice (ax-macos-open/closed.txt from the first run at 16:03, then the ch12 captures).
- Caveat: VoiceOver's own audio run was NOT RUN (it cannot be launched from here; the recorded
  evidence is the AX tree VoiceOver and the Accessibility Inspector both read).

**Check 12 — iOS simulator (iPhone 18 Pro ACE9EC4D, iOS 27.3): PASS on the wiring, with honest
caveats on what the simulator can prove.**

- Screen open (ch12-ios-open-ax.txt, via the Xcode 27 simulator host's AX bridge — this Xcode has
  no Simulator.app; DeviceHub hosts the device window): the screen's elements are exposed,
  labelled and in reading order — `AXHeading "Verification screen"`, `Speed "0.0 u/s"`, the hold
  rows, `AXButton "Leave"` — beside the surface's `AXImage "swiftSky game surface"`.
- Caveat 1: the bridge does NOT surface UIKit's `accessibilityElementsHidden` — the raw tree keeps
  listing the element either way, so the AX dump alone cannot prove VoiceOver non-reachability on
  iOS. The wiring itself was proven with a temporary one-line probe (built, run, then reverted and
  rebuilt clean; captures axprobe-ios-log.txt): `updateUIView screenOpen=false
  elementsHidden=false` at launch, then `screenOpen=true elementsHidden=true` after the first
  publish — the representable applies the same tested mapping on iOS, at the same update point.
  The hiding semantics rest on Apple's documented `accessibilityElementsHidden` behaviour.
- Caveat 2: VoiceOver itself was NOT RUN on iOS (enabling it needs Settings taps; no synthetic
  taps on iOS — T019's standing rule), and the Leave round trip was NOT RUN on iOS for the same
  reason; the closed state was verified by a plain launch instead (ch12-ios-closed-ax.txt: no
  screen elements, the FR-009 surface label present). The open→Leave→closed swap is proven
  end-to-end on macOS above, through the same shared mapping and representable.
- Dynamic Type (`xcrun simctl ui … content_size`, no taps): with the screen open, each change
  relayouts the screen once — the title's AXSize grows 148.4×21.1 (extra-extra-large) →
  161.5×23.0 (extra-extra-extra-large) → 232.6×104.2 (accessibility size, wrapped)
  (ch12-ios-dt-*-ax.txt), and at a fixed content size the AXFrame/AXSize of the title and the
  Speed row are bit-identical 4 s apart. Caveat 3: in that window the published data was unchanged
  (speed 0.0 u/s, ship at rest) and the channel is change-driven (C5), so no publishes fired to
  observe "never per publish" live; that half is the C16 invariant — the host reads `isOpen` only,
  so a data publish cannot re-evaluate it — pinned by the headless model tests (check 3) and the
  macOS swap above. The content size was restored to extra-extra-large after the check.

### User story 4 — T026–T027, 2026-12-14, 16:10–16:30 CET, checks 9–11 and 13

Machine: MacBook Pro (Apple M1 Pro, 16 GB), macOS 27.2.1 (26B131), Xcode 27.3 RC; the same
machine, build mode and method as the T001 baseline every figure below is compared against
(Principle III). Build: `./Scripts/build-instrumented.sh both` from this branch after phase 5,
both apps clean (zero `warning:` lines). Method: 011's "The Method" — 60 s runs of the instrumented
optimised build, frontmost and untouched except where a check names input; macOS read with
`/usr/bin/log stream`, the iOS simulator (iPhone 18 Pro ACE9EC4D, iOS 27.3) read with
`xcrun simctl spawn <udid> log show --start … --end …` (T001's method note). Input is synthetic
CGEvent on macOS (the phase-4 helper class, `/tmp/sky92-evidence/p6/`); screen presence is proven by
Vision OCR of mid-run captures (`ch9-*`, `ch11-*`). `./Scripts/verify.sh` green at 16:34 CET (all
stages, zero `warning:` lines); `swift test --build-system swiftbuild` 447 tests passing, 0 failed
(181 + 148 + 118 — unchanged from phase 5; this phase changes no code).

**Check 9 — the allocation counter holds: PASS on macOS and the iOS simulator** (the iOS
open-while-flying configuration is NOT RUN — no synthetic taps reach the simulator, T019's and
024's standing finding; the flying configuration is measured on macOS below, the at-rest and
closed ones on both platforms).

- **macOS, screen closed (the after-half against T001's baseline)**: 65 one-second summaries,
  every one `allocs=0 allocframes=0 eventallocs=0` — including the first; `gfxallocs=1080` steady
  (9.0 per frame at 120 Hz), `dropped=0`, per-summary mean 0.179–0.241 ms, worst steady frame
  3.150 ms. Main thread: `mainworst=0.000000ms mainover=0` in 60/65; the first summary's
  42.156 ms `mainover=1` is the one-time activation burst (baseline: 42.969), the remaining
  one-offs (0.940, 3.738, 0.137, 1.076 ms) all `mainover=0`, the baseline's activation/teardown-edge
  class. **This matches the baseline** (mainworst 0.000 in 62/68 there, 60/65 here).
- Recorded for honesty: a first closed run taken while the simulator was mid-boot (concurrent
  host load) showed the same all-zero allocations but two system-side one-off main-thread
  stretches (53.455 ms activation, 22.068 ms `mainover=1` at ~16 s in) — host-load noise, the class
  012's results record from window-server work; the quiet-host run above is the comparison figure.
- **macOS, screen open (`--debug-docked`), ship at rest** (two runs; run 2 OCR-verified mid-run —
  "Verification screen", "Speed", "Hold capacity: 20 t", "Leave"): 66 summaries, every one
  `allocs=0 allocframes=0 eventallocs=0`, `dropped=0`, mean 0.216–0.265 ms. The screen-open static
  panel costs the counted path nothing: identical all-zero allocation summaries to the closed run.
- **macOS, screen open while flying**: two synthetic-click orders, each flown to arrival
  (`order view` at 16:16:58.885 → `arrived` at 16:17:03.602; 16:17:41.249 → 16:17:45.431). Every
  summary reads `allocs=0 allocframes=0` except the first order's second, which carries the click
  frame (`eventallocs=1`, the event-queue drain's copy — lldb on `sky_alloc_app_allocation` put it
  in `applyPendingEvents`'s `removeAll(keepingCapacity:)` COW copy) and the run harness's
  one-time app-activation frame (`allocs=6 allocframes=1` — the exact size and class 023's check 14
  and 024's check 17 recorded at the same point **on `main`**, not gated). The second order's
  summary is pure `allocs=0 allocframes=0 eventallocs=1`. During the flights — a data publish
  roughly once per second while the speed changes, then none at rest — every summary stays
  `allocs=0 allocframes=0`: the publish path allocates nothing inside the counted stretch, by
  construction (the check runs after `sky_alloc_frame_end()`, C10, FR-006). Mean 0.193–0.259 ms,
  `dropped=0`.
- **iOS simulator, screen closed**: 21 summaries; the first is the exempt launch burst
  (`allocs=31 allocframes=4 eventallocs=4238 mainworst=77.394ms mainover=6` — the baseline's shape:
  30/4818/82.731/6); every steady summary `allocs=0 allocframes=0 eventallocs=0`, `gfxallocs=3360`
  (28 per frame), mean 0.240–0.350 ms, `mainworst=0.000000ms mainover=0` in 19/21 (one 0.912 ms
  `mainover=0`), `dropped=1` process-lifetime (launch minutes), worst retained process-max
  22.994 ms dating from the launch window. **011's check 25 still PASSes** — the PASS rule holds
  with the first summary exempt.
- **iOS simulator, screen open (`--debug-docked`), at rest** (OCR-verified mid-run): 22 summaries;
  the first exempt (`allocs=29 allocframes=4 eventallocs=4465`, the baseline's shape), every steady
  summary `allocs=0 allocframes=0 eventallocs=0`, mean 0.154–0.215 ms,
  `mainworst=0.000000ms mainover=0` in 20/22 (launch-burst summary 10.076 ms, one-off 0.129 ms,
  both `mainover=0`).
- gfxallocs reference (011's step 5, reported apart): 9.0 per frame steady on macOS (1080 per
  120-frame summary), 28 on the iOS simulator (3360), front-loaded launch intervals higher
  (macOS 1056–1131, iOS 3602–3619) — unchanged from the baseline's shape.

**Check 10 — the main thread holds: PASS** (simulator/host runs, not device hardware — SKY-91's
device runs stay open and gate Phase 1 shipping).

- **Open and static**: steady-state `mainworst=0.000000ms mainover=0` (62/66 summaries at rest,
  run 2; 61/65 in run 1) — **identical to the screen-closed baseline** (60/65 in the after-run,
  62/68 in T001), and SKY-91's quiet figure class (0.0 ms). The open static screen adds no
  measurable main-thread work.
- **While flying** (a publish roughly once per second): every flight summary reads
  `mainover=0`, `mainworst` 0.049–8.214 ms — no publish-caused stretch exceeds one frame interval
  (8.333 ms) outside user interaction. The two over-interval stretches of the run
  (16.759 ms `mainover=1`, 25.650 ms `mainover=1`) sit in the launch-activation summary and in the
  activation-plus-click second (user interaction, once each) — the same one-off class the baseline
  recorded (its own 16.657 ms one-off).
- **No 200 ms-class idle stretch in any configuration** — the largest figure anywhere is the
  53.455 ms activation burst under host load (44 ms on the quiet host).
- **The launch burst is confined to the first summary interval** on both platforms (iOS 77.394 ms
  closed / 10.076 ms open; macOS 42–46 ms), with settling one-offs (all `mainover=0` apart from the
  activation summary itself) inside the first ~5 s — the baseline's recorded class. The frame loop's
  own figures match the baseline with the screen open: worst steady frame 4.990 ms at rest against
  the closed run's 3.150 ms, both under the 8.333 ms budget, `dropped=0` everywhere.
- Uncertainty (Principle III): run-to-run host noise dominates the 0.05–0.1 ms mean differences
  (024's finding on this machine); the simulator-vs-hardware gap stays open until SKY-91's device
  runs.

**Check 11 — the A/B isolation (`--debug-docked-quiet`): PASS on macOS and the iOS simulator.**

- macOS, 60 s: 63 summaries, every one `allocs=0 allocframes=0 eventallocs=0`; zero
  `screen leave` lines, no orders. The screen is visible mid-run (OCR: "Verification screen",
  "Speed", "Hold capacity: 0 t", "Leave") — and the **capacity reading 0 t is itself the zero-publish
  proof**: C15's quiet exception creates the model open with zeroed data fields, and the channel is
  suppressed, so no snapshot ever lands; a single publish would write the real 20 t capacity the
  `--debug-docked` captures read. The suppression rule itself ("a suppressed channel never
  publishes, prompt or cadenced") is pinned headlessly in `ScreenChannelTests`.
  `mainworst=0.000000ms mainover=0` in 59/63 — the two over-interval values (31.919, 8.604 ms) are
  the first two summaries' launch-activation edges; steady state matches the screen-closed baseline
  and SKY-91's quiet run (0.0 ms steady).
- iOS simulator, 60 s: 22 summaries; the first exempt (`allocs=29 allocframes=4 eventallocs=1485`),
  every steady summary `allocs=0 allocframes=0 eventallocs=0`; `mainworst=0.000000ms mainover=0` in
  19/22 (12.505 ms in the launch summary, one-offs 0.039/0.267 ms, all `mainover=0`); the screen
  visible mid-run with the same zeroed-data proof (OCR: "Verification screen", "Speed",
  "Hold capacity: 0 t", "Leave").
- This is the measurement that separates the screen's cost from the channel's: with the screen
  shown and the channel silent, every figure is bit-identical in class to the screen-closed runs.

**Check 13 — live resize with the screen open: PASS** (the app's own code under 5 % of the main
thread's busy samples, 001 SC-016 as amended).

- Per 012's procedure, `--debug-docked` (the screen stays open), instrumented optimised build, a
  synthetic continuous CGEvent drag on the window's bottom-right corner — 1000 dragged moves,
  12 s, growing and shrinking (`drag.swift`, `/tmp/sky92-evidence/p6/`), bracketed by
  `live resize began` 16:28:39.930 → `live resize ended` 16:28:54.232, with `sample <pid> 12`
  spanning the drag: `python3 -I specs/012-main-thread-stall-probe/main-thread-share.py` reports
  **idle 2209, busy 1780, app 13 → 0.7 % — PASS (< 5 %)** (exit 0). Caveat, honestly: the drags are
  synthetic events, not a person's hand — the same accessibility path the phase-4 synthetic clicks
  used, which 012's "a person at the Mac" prerequisite predates; and visual smoothness was not
  independently observed (nobody watched) — the smoothness evidence is the summaries below.
- A second, unsampled 10.8 s drag (16:29:27.662 → 16:29:40.598) for unperturbed summaries: every
  covering summary reads `allocs=0 allocframes=0` (the resize event frames report
  `eventallocs=3–29`, apart as 011 FR-004 intends), `dropped=0`, presentation continuous (120 frames
  per second throughout the drag), `gfxallocs` 1116–1428 per summary (the resize redraws). Mid-drag
  `mainworst` 6.6–23.0 ms with `mainover` 0–5 — the OS-driven mid-drag stretches 012 recorded on
  this machine since macOS 26.7 (9.96–11.1 ms mid-drag on 27.2, the app's own share 1.4 % then);
  with the sampler attached the same drags read 45–105 ms, the perturbation 012 recorded ("only the
  stacks are evidence").
- No publish-driven main-thread work is added to the drag: the ship was at rest, so the
  change-driven channel published nothing during it (C4/C5), and the app's 13 busy samples are the
  resize path (`setFrameSize` class), not the channel's.

### Polish — T028–T030, 2026-12-14, 16:35–16:52 CET, checks 1–2 and 14, the evidence table, the audit

Machine: MacBook Pro (Apple M1 Pro, 16 GB), macOS 27.2.1 (26B131), Xcode 27.3 RC — the same
machine and method as every run above (Principle III). This phase changes no code: its diff is
`specs/001-metal-app-shell/contracts/frame-loop.md` (step 5a, T028), `CLAUDE.md` (T029), the C32
amendment in `contracts/verification-screen.md` (phase 5's disclosed deviation, folded in), and this
file. Logs: `/tmp/sky92-evidence/p7-verify.log`, `/tmp/sky92-evidence/p7-test-1…10.log`.

**Check 1 — `./Scripts/verify.sh`: PASS** (16:40 CET, exit 0, `VERIFICATION PASSED — all stages
green`): headless suite, both app targets, the instrumented build carries the instrumentation, plain
Release carries none (001 check 27). **Zero `warning:` lines** in the log (SC-015; the one
SwiftBuild planner diagnostic this toolchain emits on every build — `missing creator for mutated
node` for the rendering bundle's `MacOS` directory — is `verify.sh`'s own documented, exempted
known diagnostic, matched as a whole line and absent otherwise).

**Check 2 — the ten-pass determinism run: PASS** — `swift test --build-system swiftbuild` ten
times in a row (16:44–16:52 CET), **ten identical passes, 447 tests passing, 0 failed each time**
(181 + 148 + 118 across the three bundles), no differences between passes. Each pass carries exactly
the exempted SwiftBuild diagnostic above and no other `warning:` line. The new suites run in it —
`ScreenSnapshotTests` (7 `@Test` functions), `ScreenChannelTests` (10), `ScreenModelTests` (6),
`DebugDockedOptionTests` (2, parameterized), `SurfaceAccessibilityTests` (4), `ScreenStateTests` (6) —
checks 2–4's contract coverage, green in every pass.

**Check 14 — nothing in Release: PASS on the executable, one honest disclosure, one half NOT RUN.**
Verified directly against the plain-Release app `verify.sh` built (`.build/release-check`):
`strings -a` on the Release executable finds **none** of `--debug-docked`, `--debug-docked-quiet`,
`screen leave applied`, or any verification-screen string (0 occurrences each), while the
instrumented executable finds the argument and the log line — no code path in Release can parse
either argument or show the screen (the view, its `UserFacingText` members and `DebugDockedOption`
are all inside `#if SWIFTSKY_INSTRUMENTATION`). *Disclosure*: the shared
`Localizable.xcstrings` catalog compiles its one `.loctable` for every configuration, so the six
`verification.*` key/value pairs are present in the Release bundle's `Localizable.strings` as inert
data — no Release code references those keys (the members are gated), and the spec's FR-012 governs
the screen, the arguments and the quiet mode, none of which exist in Release. *NOT RUN*: the plain
Release launch showing neither argument having any effect — not launched this phase; recorded
unverified, with the structural evidence above (an argument the executable does not contain cannot be
parsed).

#### Evidence table — every check, its observed result, and where it is recorded

| Check | Result | Recorded |
|-------|--------|----------|
| 1 — `verify.sh` | **PASS** — all stages green, zero `warning:` lines | T001 (baseline), T025 (16:05), T030 (16:40, above) |
| 2 — snapshot and channel | **PASS** — headless suites at the contract's bounds; ten identical passes | T010/T011 (check-2 suites), T030 above |
| 3 — the model | **PASS** — stale/equal sequence, per-field writes, quiet exception | T012, in check 2's run |
| 4 — screen state and intents | **PASS** — open/leave/idempotent-leave bits, the mapping | T009/T018/T021/T023, in check 2's run |
| 5 — screen opens from the logic layer | **PASS** (macOS + iOS simulator; the 0.25 s bound structural, per the caveat) | T019 |
| 6 — live data at the cadence | **PASS on macOS; the iOS interactive half NOT RUN** (no synthetic taps — the standing caveat) | T019 |
| 7 — leave reaches the simulation | **PASS on macOS; iOS press NOT RUN** (same caveat; the iOS binary carries the line, `strings`-verified) | T022 |
| 8 — idempotence and racing | **PASS on macOS; iOS NOT RUN** (state-level idempotence proven headlessly, T021) | T022 |
| 9 — the allocation counter holds | **PASS on both platforms; the iOS open-while-flying configuration NOT RUN** (no synthetic taps) | T026 |
| 10 — the main thread holds | **PASS** — open-static matches the baseline, no publish-caused stretch, no 200 ms-class idle stretch, launch burst confined | T026 |
| 11 — the A/B isolation | **PASS on both platforms** (quiet figures match the closed baseline; the 0 t capacity is the zero-publish proof) | T027 |
| 12 — VoiceOver and the hidden surface | **PASS end-to-end on macOS** (AX tree, AXPress round trip); **iOS: wiring PASS with caveats** (the AX bridge does not surface `accessibilityElementsHidden`; VoiceOver audio NOT RUN on either platform) | T025 |
| 13 — live resize with the screen open | **PASS** — the app's own code 0.7 % of busy samples (< 5 %) | T027 |
| 14 — nothing in Release | **PASS on the executable** (no argument, log line or screen string); catalog-data disclosure and the Release-launch half NOT RUN, above | T030, above |

Standing caveats, not gaps in this feature's evidence: SKY-91's device runs stay open and gate Phase 1
shipping (spec Assumptions); every figure above is a simulator/host run with its conditions named.

#### The acceptance-criteria diff audit — T030, against the final diff (`2d798c4..98a7a32` + this phase's doc edits)

Scope read: the five implementation commits' full diff (21 files, +1,830/−51 — no rendering-layer
file touched, as the plan's Structure Decision requires), each FR and SC checked against the landed
code and the recorded evidence. **Every check below was actually run; anything not run is named.**

- **FR-001/002 (the snapshot)**: `ScreenSnapshot` — three fields, `Sendable`, `Equatable`, the hold
  embedded as `CargoHold` (`InlineArray<16, Int>`), built from the frame's final state (`init(state:)`,
  the latest tick, never the drawn pose), exact equality. Verified: code read; `ScreenSnapshotTests`
  (1-ulp, slot bounds 0/6/16) green in the ten passes.
- **FR-003/004/005 (the decision)**: `ScreenChannel.decide` — equal → nothing; both closed → one
  `Bool` guard, no candidate; open-state change → prompt, clockless; data change → ≥ 1.0 s
  (`publishInterval`, the named constant); every publish bumps `sequence` and re-anchors; suppressed →
  never. Verified: code read; `ScreenChannelTests` at the bounds (exactly 1.0 s, nil anchor) green.
- **FR-006 (the hop)**: `publishScreenSnapshot()` sits after `sky_alloc_frame_end()` and
  `writePendingLogLines()`, before step 6 — outside the counted stretch by construction; the check
  allocates nothing. Verified: `FrameLoop.swift` read; the instrumented runs' `allocs=0` (check 9).
- **FR-007/011 (the model)**: `ScreenModel.apply` — sequence guard first, per-field writes, slots
  compared one by one; `private(set)`; created in `buildSetup()`, no singleton. Verified: code read;
  `ScreenModelTests` green.
- **FR-008/009 (screen state)**: `SimulationState.screenOpen` beside `tickCount`/`ship`, opened only
  by the instrumented init, `closeScreen()` idempotent and touching nothing else; `StateBits`
  extended. Verified: code read; `ScreenStateTests` (whole-state bit comparisons) green.
- **FR-010 (the intent)**: bare `SurfaceEvent.screenLeaveRequested`; drain handler `state.closeScreen()`;
  `screen leave applied` written in `writePendingLogLines()` after the stretch, only for a leave that
  closed a screen. Verified: code read; T022's log evidence on macOS; the covering frame's
  `eventallocs=1`.
- **FR-012/013 (the screen and its arguments)**: `Screens/VerificationScreen.swift`, `DebugDockedOption`
  and the `UserFacingText` members all inside `#if SWIFTSKY_INSTRUMENTATION`; catalog keys per SKY-15;
  title/speed/hold/capacity/Leave, fixed-width digits, no tick counter, Dynamic Type and VoiceOver
  labels; check 14's executable evidence above. Verified: code read, strings run (T030).
- **FR-014 (accessibility)**: pure `surfaceHidden(screenOpen:)` applied in
  `updateUIView` (`accessibilityElementsHidden`) and `updateNSView` (`setAccessibilityHidden` — C32
  amended this phase to the API AppKit actually has). Verified: code read;
  `SurfaceAccessibilityTests` green; T025's AX-tree evidence (macOS end-to-end; iOS wiring with the
  recorded bridge caveat).
- **FR-015 (the evidence)**: checks 9–11 and 13 recorded with machine, build, method and conditions
  (T001/T026/T027), compared against the same-conditions baseline. Verified: this file.
- **SC-001/002**: T019 (the 0.25 s bound structural, the caveat recorded) and T022 (the close follows
  the log line; the round trip proven). **SC-003**: check 9 PASS — **except the iOS
  open-while-flying configuration, NOT RUN** (no synthetic taps reach the simulator — unverified, the
  standing caveat). **SC-004**: checks 10–11 PASS. **SC-005**: the ten-pass run above, 447/447.
  **SC-006**: check 12 — macOS PASS end-to-end; iOS wiring PASS with caveats; VoiceOver's own audio
  NOT RUN (unverified).
- **Contracts**: C1–C33 all land as written **except C32**, amended this phase (the API-name
  deviation disclosed in phase 5, folded in with a one-line amendment note); the spec's FR-014 says
  "or the platform equivalent", so the spec needed no change. T028 appended step 5a to 001's
  frame-loop contract (after the counted stretch, unconditional, fed the step-3 timestamp) with the
  allocation-rule exception stated, so 001 stays accurate; nothing in any other spec's contracts
  changed. CLAUDE.md now names spec 025, the channel's files, `Screens/` and the two arguments (T029).

**Audit verdict**: the implementation matches the spec's acceptance criteria; every unverified check
is named above with its reason (no synthetic taps on the iOS simulator, VoiceOver's own audio not
launchable from here, the plain-Release launch not run), and none of them gates this feature's
completion (the spec's Assumptions assign the device runs to Phase 1 shipping).

### Retirement note — SKY-51, 2026-12-14

The verification screen (`Screens/VerificationScreen.swift`) and its `--debug-docked` screen were
replaced by `specs/027-docked-screen`'s `DockedScreen` on 2026-12-14, and the snapshot's speed/hold
fields — whose only reader it was — were retired with it (027 plan, Complexity Tracking row 3). The
channel machinery, its headless tests and every rule this feature's FRs pin are unchanged; the
recorded evidence above stands as history of the machinery as it was, and the checks that name the
verification screen read against the code as it stood when they ran.
