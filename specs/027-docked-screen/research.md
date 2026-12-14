# Research: The Docked Screen

**Feature**: `027-docked-screen` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

The spec answered its clarifications in its Clarifications section (keeps running per SKY-95; no
dismiss-without-leave; snapshot-only data; the debug argument; the opaque cover and Trade's interim
behaviour decided by the user 2026-12-14; focus on open, element order and Dynamic Type cost resolved
by the clarify-auto pass). The items below are the unknowns the Technical Context and the sibling
specs surfaced, resolved from the repo's own code, tickets and specs — no network access was needed
or used. Every decision follows the Decision / Rationale / Alternatives format.

The bundle context matters for reading this file: specs 024 (star system, SKY-49), 025 (loop-to-main
channel, SKY-92), 026 (dock order, SKY-50) and 028 (station market, SKY-53) are **final specs whose
implementation lands on the same branch before this feature's tasks run**. Where this research cites
a sibling, it cites the spec text as the settled contract; sibling code paths are named by the
entities their specs define, not by invented file names.

## R1 — Presentation: a conditional opaque layer in the surface host, not a modal presentation

- **Decision**: `DockedScreen` is shown by `GameSurfaceView` as a plain conditional layer over the
  surface — in the hosting hierarchy, `if screenModel.isDocked { DockedScreen(…) }` above the Metal
  view inside the existing container — with an opaque background, covering the whole scene. No
  `fullScreenCover`, no `sheet`, no presentation API.
- **Rationale**: FR-001 (decided by the user, 2026-12-14) asks for an opaque full-scene screen;
  FR-002 asks that visibility be "a pure function of the published docked flag … with no local
  presentation state, no dismissal gesture"; FR-010 asks that "no entrance or exit animation
  exists at all". A conditional layer gives all three structurally: the view exists exactly when
  the model says docked (SwiftUI cannot show it otherwise), there is no dismissal affordance to
  disable (a modal cover has interactive-dismissal plumbing and default transition animations that
  would each need suppressing, and `.sheet` is not full-scene at all), and inserting a view into a
  hierarchy without an explicit animation has none. The host is where the platform already keeps
  such state: `GameSurfaceView` is "The app's entire visible content" (`Sources/SwiftSkyPlatform/GameSurfaceView.swift:15`),
  and its background comment already anticipates exactly this — "management screens allowed by
  FR-007a, from `Screens/` only; the surface itself never is" (`GameSurfaceView.swift:46-48`).
  025's screen model is likewise "owned by the platform layer's surface host" (specs/025 FR-007),
  so the model and the layer that consumes it live in one place.
- **Alternatives considered**: `fullScreenCover(isPresented:)` (rejected: it owns presentation state
  of its own — the binding and the transition — so FR-002's "no local presentation state" and
  FR-010's "no animation at all" both need active suppression; its default slide is precisely the
  entrance animation the spec forbids); `.sheet` (rejected: not full-scene; draggable on iPad);
  a separate window (rejected: 001 FR-006c mandates exactly one window/scene).

## R2 — The screen's data: what the snapshot carries, and what retires with 025's verification screen

- **Decision**: The docked screen's snapshot fields are: the docked flag (025's "open state", which
  026 settled as the docked state — the body the ship is docked at, or none), the docked body's
  display name, and the docked body's kind (planet or station; a star is not dockable,
  specs/026 FR-002). The screen model gains one stored property per field
  (`isDocked`, `dockedBodyName`, `dockedBodyKind`), applied per 025 FR-007. 025's verification-screen
  fields — the ship's speed and the hold's rows and capacity — are **retired together with that
  screen** (R6); the channel machinery (build, compare, publish, cadence, per-field model) is
  untouched.
- **Rationale**: 025's own contract says the snapshot is "what an open screen shows" and names the
  mechanism "one concrete snapshot and model per open screen, not a generic framework"
  (specs/025 FR-001, Assumptions); 028 states the principle from the other side — "the snapshot
  exists only while the market screen is open; closed means nothing is published for it"
  (specs/028, Clarifications). The docked screen shows the body's name (FR-004) and derives Trade's
  visibility from the kind (R3), so name and kind are exactly "what this screen shows". The name is
  024's validated data — "every name non-empty" (specs/024 FR on load validation, entities at
  lines 387-390: a body is "a stable id, a display name, a kind") — and is carried as a shared
  Swift string value: copying and comparing it allocates nothing (copy-on-write retain, not a
  malloc), so 025 FR-002's no-allocation build and compare still hold. The kind is carried as the
  same enum value 024 defines, which the platform layer may already name (dependencies point
  inward, 001 FR-010). While the ship is docked it is exactly at rest (specs/026 FR-007) and the
  name and kind cannot change without an undock, so the screen's data is structurally static: in
  steady state the channel publishes nothing at all, which is FR-008's 0.0 ms figure by
  construction. Keeping 025's speed/hold fields with no reader would be dead model state —
  YAGNI, and confusing to the audit that reads `Screens/`.
- **Alternatives considered**: keeping speed/hold in the model unused (rejected: dead state, and
  the hold returns properly with 028's market snapshot — wallet, used/free tons, rows — which is
  that screen's data, not this one's); deriving Trade's visibility in the logic layer and
  publishing a boolean (rejected: the kind is the fact; deriving the boolean twice — logic and
  tests — adds a field to explain what a `kind` already says).

## R3 — Trade at a planet: offered only at stations (the decision specs/028 delegates to this plan)

- **Decision**: The Trade entry is offered **only while docked at a station**. Docked at a planet,
  the screen names the body and offers Leave alone. The visibility is derived on the main thread
  from the published kind — a pure, headless-testable rule (`tradeOffered ⇔ kind == station`) —
  and the entry appears and disappears only because the snapshot says so, never optimistically.
- **Rationale**: specs/028 settles that "the market is a station's: prices exist only for
  stations … whether the docked screen even offers Trade at a planet is 027's plan decision"
  (specs/028, Clarifications) — this is that decision. Every alternative is worse: an entry that
  opens nothing at a planet is a control that lies (and 028's apply-time validation would reject
  the trade as "not docked at a station", so the press is a guaranteed no-op forever, not an
  interim one); disabling it at planets needs a reason string and still advertises something that
  does not exist. Hiding it is honest, costs one comparison, and follows the same pattern the
  spec already uses for Leave — FR-005's action "MUST NOT be reachable while the flag is not
  docked": visibility from published state, no local decision. The user's 2026-12-14 decision
  (Trade present and enabled) is untouched: wherever a market exists, the entry is present and
  enabled, and its press is wired end-to-end (R4).
- **Alternatives considered**: offer Trade at planets and let 028's rejection handle it (rejected:
  a permanently dead button, and 028 explicitly left the UX to this plan rather than accepting
  it); show Trade disabled at planets with an explanation (rejected: more strings and chrome to
  explain an absence; Principle V).

## R4 — The intents: Leave reuses 025's `leave`; one new bare case for the market, a logged no-op until 028

- **Decision**: The Leave action posts 025's existing `leave` `SurfaceEvent` case
  (specs/025 FR-010 — `leave` is the first case) through the loop's one event queue, from the main
  thread through the same path `MoveOrderRequest` uses today (the host's event closure;
  `GameSurfaceView.swift:109` documents that path: "drain is posted from it — through the same
  event path as every other surface event"). This feature adds exactly **one** new case,
  `openMarketRequested` — a bare case, no payload — posted by Trade. Until specs/028's tasks land,
  applying it is a **logged no-op**: the drain handles the case, writes 025 FR-010's applied-intent
  log line, and changes no state. Repeated Leave presses post repeated intents; 026 FR-009 already
  makes undocking a not-docked ship a no-op, so the second press is inert by contract (FR-005).
- **Rationale**: 025 built `leave` and its state effect (FR-009); 026 defined the undock the leave
  intent triggers (FR-009 — "SKY-51's depart control will post the same undock operation as a
  screen intent", specs/026 Clarifications); 028 expects the market to be "opened only by the
  docked screen's Trade entry (027)" (specs/028 FR-012). So the seam 027 owns is: wire Leave to
  the existing case, add the market's case with an apply that 028 fills in. The user decided on
  2026-12-14 that Trade is wired end-to-end from day one, so the case must exist now even though
  no screen answers it yet — the drain's switch must handle every case, and a case whose apply
  logs and does nothing is the honest interim. No payload: the market opens at the docked station,
  which the docked state already names — carrying a station id would duplicate a fact the logic
  layer owns (025's own precedent: "`leave` carries none — a bare case; an intent case carries a
  `Sendable` payload only when the intent has data to deliver").
- **Alternatives considered**: deferring the case to specs/028 (rejected: the user's decision wires
  the press now, and 028's FR-012 names 027's entry as the market's only opener — the handshake
  should exist before the screen that answers it); a payload naming the station (rejected: the
  docked state is the single source of truth; Principle V).

## R5 — Applying `leave`: the composed transition is 026's undock, and 025's "changes nothing else" reads through it

- **Decision**: Applying the `leave` intent calls the logic layer's undock operation exactly as a
  new order does while docked (specs/026 FR-004/FR-009): the ship is placed on the docked ray
  outside the radius at exact rest, the docked state is cleared, no order is created. The screen
  closes only when the publish carrying the cleared state arrives (025 FR-005, FR-011). This
  feature adds the composed test — docked at a body, apply `leave`, the postconditions are 026
  FR-009's and the screen state is closed — beside 025's and 026's own tests.
- **Rationale**: The two sibling FRs meet here: 025 FR-009 says applying leave "MUST change
  nothing else — not the ship, its order, its autopilot, its hold", written when no docking
  existed and leave closed a bare flag; 026 FR-009 says undocking places the ship, and 026's
  Clarifications already name SKY-51's depart control as the poster of "the same undock
  operation". The reconciliation is that 025's "nothing else" means no order is created and no
  input applied — the placement is 026's undock contract, not an extra effect. Nothing in 027
  re-implements undocking; the plan wires the intent to the operation and records the reading so
  the analyze pass finds no contradiction.
- **Alternatives considered**: 027 defining its own "depart" transition separate from undock
  (rejected: two ways to leave a station; 026's clarification already forbids it); leave closing
  the screen state without undocking (rejected: the screen state *is* the docked state —
  specs/026 Key Entities: "docked or not lives in the logic layer … SKY-92's snapshot will publish
  and SKY-51's screen will show").

## R6 — The verification screen retires; `--debug-docked` is re-pointed, `--debug-docked-quiet` stays

- **Decision**: 025's minimal verification screen (specs/025 FR-013) is **removed** when this
  feature's screen lands: the real docked screen is what `--debug-docked` opens. The argument keeps
  its name, its parse site (where the existing debug launch arguments are parsed — the
  `DebugShipOptions` / `DebugCargoOption` precedent at `GameSurfaceView.swift:287`, `:314`, parsed
  in the setup the debug arguments already use) and its instrumented-builds-only exclusion
  (specs/025 FR-012; 019's build is the only one that carries it). Its semantics become this
  feature's FR-011: the simulation **starts** docked — the docked-state transition 026 defines,
  applied at the nearest dockable body to the ship's launch position, bypassing only the docking
  condition, never the channel. `--debug-docked-quiet` (specs/025 FR-012) is kept unchanged in
  meaning: the screen shown with publishing suppressed, for the A/B main-thread measurement
  (SKY-91's method).
- **Rationale**: 025's screen existed to prove the channel before a real screen existed
  ("It proves the whole loop … before SKY-51 builds the real docked screen on top of it",
  specs/025 Overview); this feature is that screen, so keeping both would be two screens for one
  argument — and this spec's FR-011 says explicitly: "keep it working and point it at the real
  screen rather than adding a second one". The nearest-dockable rule makes the argument's effect
  independent of where 024's bundled system puts its bodies (the SKY-40 planet sits at the origin
  where the ship launches, so in practice the ship starts docked at the planet — which exercises
  the Trade-hidden case; station-specific checks dock for real, one tap, per 026). 025's evidence
  (its SC-001 "data change visible within 1.5 s" was recorded with the verification screen showing
  the flying speed) remains its recorded history; the channel machinery that evidence proved stays
  tested headlessly, and 028's market screen re-exercises live on-screen data (wallet, hold)
  when it lands.
- **Alternatives considered**: keeping the verification screen under a second argument (rejected:
  FR-011 forbids the second one; two debug screens to maintain for no evidence either needs);
  re-pointing `--debug-docked` at a station instead of the nearest dockable body (rejected: the
  spec's FR-011 names the nearest dockable body, and a real dock order is one tap away —
  inventing a teleport for the argument is more machinery than the check needs).

## R7 — Accessibility mechanics: catalog strings, focus on open, Escape on Leave, no animation to suppress

- **Decision**: Every string goes through the string catalog exactly as `UserFacingText` defines —
  "A new string gets a key in the catalog and a member here, with no `defaultValue`"
  (`Sources/SwiftSkyPlatform/UserFacingText.swift:7-11`): a `docked.title` format member for
  "Docked at %@", a `docked.titleFallback` for the nameless case (FR-004's fallback — defensive;
  024 validates names non-empty at load), `docked.leave`, `docked.trade`, and the accessibility
  labels. When the model's `isDocked` flips true, the screen moves assistive focus to its title
  (a focus state set in `onAppear`-equivalent of the layer, landing on the title element), so the
  open is announced rather than silent (spec FR-010, clarify-auto 2026-12-14). On macOS the Leave
  button carries the Escape keyboard shortcut, making Leave the platform's expected dismissal
  (FR-005). Dynamic Type is platform-default text styles — no fixed sizes to fight; the AX5
  wrapping proof is a quickstart check. Contrast and shapes are platform-standard controls; no
  state is conveyed by colour alone (there is no colour state to convey). No entrance or exit
  animation exists (R1), so Reduce Motion needs nothing extra.
- **Rationale**: SKY-89's whole case for approach A was that SwiftUI hands these over
  (`.tickets/89.yaml` Findings: "A gets VoiceOver, Dynamic Type (wrapping at AX5), keyboard
  (Escape) and Split View from the platform"); the constitution makes them Principle IV, and the
  string catalog is a project-wide rule (CLAUDE.md, SKY-15). Focus movement on a full-screen
  appearance is the platform's own convention for covers, and without it the opaque screen is
  invisible to a VoiceOver user — the clarify-auto pass resolved exactly this. The surface's
  hiding from VoiceOver is **025's built mechanism** (FR-014: the representable-level hidden flag
  driven by the model's open state), consumed here, not rebuilt.
- **Alternatives considered**: announcing via an accessibility notification instead of moving
  focus (rejected: focus movement is the stronger, conventional choice and lands the user on the
  title they need); custom fonts or fixed sizes (rejected: Dynamic Type is the point); an
  `.onExitCommand` handler on the layer (rejected: the button shortcut is one mechanism, it is
  discoverable in Full Keyboard Access, and it is the action FR-005 names).

## R8 — Input isolation: the opaque layer is the isolation

- **Decision**: No new input-filtering code. The full-scene opaque layer over the Metal view is the
  isolation: SwiftUI hit-testing gives the layer every tap and click, and the surface's recognizers
  (the tap recogniser and the VoiceOver direct-interaction trait live on `MetalSurfaceView`,
  CLAUDE.md) receive nothing while the layer exists. Taps on the screen are button presses or
  nothing. The quickstart proves it on both platforms (tap the screen's background while docked:
  no order line appears).
- **Rationale**: FR-003 asks that input on the screen never become game input. A full-scene view
  already absorbs hit-testing; adding a gesture-blocking layer or event filters would be code
  duplicating what the presentation structurally guarantees. While docked no order can be flying
  anyway (docking completes and clears the order, specs/026 FR-007), which is why the check is a
  negative one — no `order` log line, no `eventallocs` movement.
- **Alternatives considered**: an explicit content-shape gesture barrier (rejected: more code for
  the same guarantee); disabling the surface's recognizers while docked (rejected: touches
  platform code 025 already governs through the hidden flag, and the layer already starves it).

## R9 — The performance evidence plan: SKY-91's figures are the budget, both platforms, before and after

- **Decision**: The measurement is 011's check 25 plus 012's probe, run with the instrumented
  build (`Scripts/build-instrumented.sh both`), on the same machine, build mode and workload,
  before this feature's change and after: (a) screen closed, idle 30–40 s; (b) `--debug-docked`,
  idle 30–40 s; (c) `--debug-docked-quiet`, idle 30–40 s; (d) docked and pressing Leave/Trade;
  (e) a macOS live-resize drag with the screen open. Read `allocs=`, `eventallocs=`,
  `mainworst=`, `mainover=` and frame times from the frame summaries (`log stream` /
  `xcrun simctl spawn … log stream`, CLAUDE.md). Expected: steady-state `mainworst` in (b) and (c)
  at the 0.0 ms static-screen figure and no worse than (a); `allocs=0` on frames without input in
  every configuration; the intent frames report under `eventallocs=`; frame times within budget;
  the drag under 001 SC-016's 5% bound. The one-time first-layout burst (135–346 ms, first
  summary interval only, `.tickets/91.yaml`) is excluded from steady state and must not recur on
  later opens. Conditions and uncertainty are recorded with the figures (constitution III).
- **Rationale**: FR-008 cites SKY-91's 0.0 ms figure as the budget and the spec's SC-003 requires
  before/after under comparable conditions; 025 FR-015 already fixes the method for a screen, and
  this feature inherits it. Because the docked screen's data is structurally static (R2), (b) and
  (c) should be indistinguishable — which is itself the proof that the screen costs nothing while
  it sits there; the A/B exists to catch a regression, not to expect a difference. The device
  runs SKY-91 left open gate Phase 1 shipping, not this feature (`.tickets/91.yaml`,
  specs/025 Assumptions).
- **Alternatives considered**: measuring only after (rejected: Principle III requires the
  comparison); Debug-build measurements (rejected: Debug allocates on unspecialised iterators —
  the instrumented Release build is the vehicle, CLAUDE.md / 011 R12).

## R10 — Where the code goes (structure)

- **Decision**: One new source file, `Sources/SwiftSkyPlatform/Screens/DockedScreen.swift`, per
  001 FR-007a's mandated location (and 001 check 41's audit reads exactly that directory,
  CLAUDE.md). The model, the snapshot type, the intents' queue path and the VoiceOver-hidden flag
  are 025's artifacts, extended in place where their plans put them; the undock operation and the
  docked state are 026's logic-layer artifacts, consumed. Tests join the existing headless
  targets: the Trade-derivation, title-fallback and model-application tests in
  `Tests/SwiftSkyPlatformTests/`; the composed leave→undock transition in
  `Tests/SwiftSkySimulationTests/` beside 026's undock tests.
- **Rationale**: The audit (001 check 41, quickstart) distinguishes screens from the surface by
  the `Screens/` path — a screen file anywhere else would fail it. Platform tests already cover
  "pure structs" headlessly (CLAUDE.md), and the derivations here are pure values; the screen
  view itself is visual chrome, exempt from unit tests but carried by the quickstart
  (constitution II).
- **Alternatives considered**: splitting the screen into view + view-model files (rejected:
  Principle V — the model already is the view model, per-field, and the view is small); putting
  the derivations in the logic layer (rejected: they are presentation facts of published data —
  the logic layer does not know screens exist).
