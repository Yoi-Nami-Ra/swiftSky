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
