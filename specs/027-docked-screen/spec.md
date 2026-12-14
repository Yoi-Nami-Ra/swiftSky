# Feature Specification: The Docked Screen

**Feature Branch**: `sky-51/docked-screen`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "SKY-51 — Show a docked screen with leave and trade" (`.tickets/51.yaml`, in-progress,
Phase1, part of SKY-48). While docked (SKY-50), a screen names the planet or station and offers Leave and Trade
(Trade opens the market, SKY-53, specs/028; later entries such as outfitter and mission board plug in here). "The
simulation keeps running or pauses as the plan decides" is decided: SKY-95's spike resolved it to **keeps
running** — no pause, no special clock; the screen is a live view of a running world. The UI approach (SKY-89,
done) is a SwiftUI view over the Metal surface, building on SKY-92's snapshot channel and screen intents
(specs/025), with spec 001 amended for it (SKY-90, done, FR-007a); the POC on `poc/ui-approach-swiftui` (372fd4c)
is a starting point. SKY-91's simulator findings apply: the screen must be cheap — no live tick counter text,
change-driven data, per-field granularity; a static open screen measured 0.0 ms of main-thread work. The screen:
names the docked body (from snapshot data), Leave (posts the undock intent; the screen closes when the logic
layer says undocked), Trade (the market's entry point; the market itself is specs/028's scope, this spec only
names the entry). A SwiftUI management screen per 001 FR-007a: source in `Sources/SwiftSkyPlatform/Screens/`,
shown over the surface, the surface hidden from VoiceOver while a screen is open (SKY-92). Accessibility is
mandatory (constitution Principle IV): VoiceOver labels, Dynamic Type, sufficient contrast, iPad Split View sizes
(001 FR-006b/c), reduced motion respected (no entrance animation requirement). Done when: the screen opens on
docking and closes on Leave on iOS and macOS, works with VoiceOver and Dynamic Type, and fits iPad Split View.
Measurable checks: opens exactly when the logic layer says docked, closes exactly on Leave; no per-frame
main-thread work while open and unchanged (SKY-91's 0.0 ms static-screen figure as the budget).

## Overview

SKY-48's trade loop needs a moment of management between the flying: the player docks (SKY-50) and must see
where they are and choose what to do next. This is that screen. SKY-89 decided how such screens are built —
SwiftUI views shown over the Metal surface, because the platform hands them VoiceOver, Dynamic Type, keyboard
and Split View that a Metal-drawn screen would have to reinvent — and SKY-90 wrote that into spec 001 as
FR-007a. SKY-92 then built the plumbing a SwiftUI screen needs to stay honest with the architecture: a small
snapshot published from the frame loop to the main thread, change-driven and slow, and screen intents posted
back through the loop's one event queue, so data still flows one way (Principle I). No screen has used it yet.
This feature builds the first one.

The screen is deliberately small. While the ship is docked it shows the name of the body the ship is docked at
and two actions: **Leave**, which posts the undock intent and — once the logic layer performs SKY-50's undock
and the snapshot says so — hands the player back to the sky, and **Trade**, the entry point the market
(SKY-53, specs/028) plugs into later. Outfitter and mission board entries arrive the same way in later
features; this spec builds the seam they plug into, not the entries.

Two properties carry the design. First, the screen owns no state: it is visible exactly when the logic layer
says the ship is docked and not visible when it does not, the name and everything shown come only from the
snapshot, and every player action leaves as an intent through the queue. Nothing about it is decided on the
main thread that the simulation has not already decided. Second, it is cheap while it sits there: SKY-91 found
that an open-but-static screen costs 0.0 ms of main-thread work and that the cost lives entirely in needless
publishing — so the screen shows no live tick counter, no clock, nothing that changes for the sake of
changing; when nothing in the snapshot has changed, nothing re-renders.

And while the screen is open, the world does not stop for it (SKY-95): the same tick, the same clock, no
paused flag, no frame-loop special case. The screen is a live view of a running world; when the player leaves,
the sky is exactly where it kept running to.

Out of scope: the docking condition and undock placement themselves (SKY-50: radius, speed threshold, where
the ship reappears), the market — prices, credits, buying, selling, rows (SKY-53, specs/028), the galaxy map
(SKY-56), the outfitter and mission board (named as future entries only), any pause behaviour (SKY-94 stays
the in-flight pause, orthogonal), and any custom visual design (SKY-51 has none; the screen is
platform-standard chrome).

### Relationship to earlier specs

- **Unchanged and still absolute**: every layer-boundary rule (001 FR-010, FR-013), unidirectional data flow
  and no global mutable state outside the logic layer (001 FR-015), continuous rendering while visible (001
  FR-021), no per-frame allocation in the frame loop's counted stretch (001 FR-020, FR-021f), a zero-area
  surface as a routine skip (001 FR-027a), the string-catalog rule for every user-facing string (SKY-15), and
  001's audit (quickstart check 41), which since SKY-90 reads each view in `Screens/` to confirm it is shown
  over — never into or under — the game world.
- **Extends**: 001 FR-007a (amended by SKY-90) — this is the first management screen the amendment allows, so
  its rules bind directly: source only in `Sources/SwiftSkyPlatform/Screens/`, nothing drawn into or under the
  game world, and Principle IV met (Dynamic Type, VoiceOver, platform conventions). SKY-92's channel
  (specs/025) gets its first real consumer.
- **Consumes**: SKY-92 (specs/025) — the loop-to-main snapshot channel (change-driven, at most 1 Hz,
  per-field), the screen intents as `SurfaceEvent` cases through the loop's existing event queue, the docked
  state in the logic layer, and the rule that the surface is hidden from VoiceOver while a screen is open.
  SKY-50 — the docked state itself and the undock the Leave intent triggers (the ship placed just outside
  the docking radius, at rest). SKY-49 — the star-system model the docked body and its name come from.
- **Follows**: SKY-91's cost findings (no timeline-driven text, change-driven publishing, per-field
  granularity, identity-stable rows when the market lands, the 0.0 ms static-screen figure as the budget) and
  SKY-95's no-pause decision. The POC on `poc/ui-approach-swiftui` (372fd4c; recreated at 18e52a9 for SKY-91)
  is the starting point, not the contract.

## Clarifications

### Session 2026-12-14

- Q: Does the simulation pause while the screen is open? → A: No. The simulation keeps running — same clock,
  same tick rule, no paused flag, no frame-loop special case for the screen. _(assumed — decided, not guessed:
  SKY-95's spike compared full pause, partial pause and no pause and recommends no pause; in Phase 1 the
  difference is unobservable in gameplay and no pause is the cheapest in simulation code, so the decision is
  folded into this spec's scope as its findings instruct)_
- Q: May the screen be dismissed without leaving — a swipe-down or Escape that closes it while still docked?
  → A: No. The screen is visible exactly while the ship is docked; Leave is the only way out in this feature,
  and any future cause of undocking closes the screen just the same. _(assumed — the ticket's done-when and
  measurable check say "opens exactly when the logic layer says docked, closes exactly on Leave"; a
  dismiss-without-leave would need a way back in, which is scope the ticket does not name)_
- Q: Can the screen read the simulation directly, since it runs in the same process? → A: No. Everything
  shown comes from the snapshot channel; every action leaves as an intent through the event queue. The
  simulation state stays private to the frame loop (SKY-92's reason for building the channel at all).
  _(assumed — constitution Principle I's unidirectional flow, and SKY-92's done-when: "its intents reach the
  simulation" through the queue)_
- Q: How is the screen verified without flying to a station and docking by hand every time? → A: An
  instrumented-builds-only debug launch argument places the simulation in the docked state, and the screen
  then behaves exactly as a real docking would. _(assumed — the POC's `--debug-docked` precedent, and 023's
  `--debug-world-grid` precedent for a verification aid that never reaches Release players; see FR-011)_
- Q: Is the screen an opaque full-scene cover, or a panel over the still-visible world? → A: An opaque
  full-scene screen that covers the surface. The world is not visible behind it; the screen is the game
  while it is open, and the running world is live again the instant Leave lands. _(decided by the user,
  2026-12-14 — no design ticket exists (SKY-51 designs: []) and no evidence decides; the opaque cover is
  the POC's shape, the cheapest to lay out, and consistent with the surface being hidden from VoiceOver
  while the screen is open)_
- Q: What does Trade do until specs/028's market lands? → A: Trade is present and enabled from the start:
  the press posts the open-market intent, which no screen answers yet, and becomes the market's opening
  handshake the moment specs/028 lands — no change to this screen when it does. The transitory no-op
  window is acceptable because both tickets are in the same phase. _(decided by the user, 2026-12-14 — the
  ticket names the entry point but not the interim behaviour; keeping the entry wired end-to-end makes
  specs/028 a plug-in rather than a rework, and hides nothing from the player that Phase 1 will not
  shortly deliver)_
- Q: Is Trade offered when docked at a planet, where specs/028's market does not exist? → A: No.
  The Trade entry appears only while docked at a station; docked at a planet, the screen names the
  body and offers Leave alone. Wherever a market exists, the entry is present and enabled, exactly
  as decided above. _(decided in this feature's plan, 2026-12-14 — specs/028 settles that markets
  exist only for stations and delegates this choice to 027's plan; an entry at a planet could never
  open anything, and a control that opens nothing is a lie; the visibility is derived from the
  published body kind, the same state-driven pattern Leave's reachability already uses)_
- Q: How does a VoiceOver user learn that the screen appeared, when it is an opaque cover they cannot see?
  → A: When the screen appears, assistive focus MUST move to it, landing on the title, so the docked state
  is announced rather than silent; on close, the surface becomes reachable again as FR-003 already says.
  _(assumed — constitution Principle IV requires gameplay-critical information to be perceivable through
  more than one channel, and a cover that steals no focus is invisible to VoiceOver; focus movement on a
  full-screen appearance is the platform's own convention, which SKY-89 chose SwiftUI to inherit)_
- Q: Is the element order "title, Trade, Leave" a mandated sequence? → A: No. The spec requires every
  element labelled and reachable in the visual order the layout gives; the parenthetical names which
  elements exist, not their sequence. No design has fixed a layout (SKY-51 designs: []), and the POC's own
  order was title, Leave, Trade — a starting point, not the contract.
  _(assumed — the plan's layout decides the sequence; FR-010 binds labels and a sensible reading order,
  not ordering itself)_
- Q: What may a Dynamic Type change cost while the screen is open? → A: A user-driven size change may
  relayout the screen once, transiently over the frame budget; relayouts MUST NOT recur without another
  user change — the screen's change-driven publishing (FR-007) means nothing relayouts on a schedule.
  _(assumed — SKY-91 measured 28–39 ms per Dynamic Type relayout on the simulator, over the 16.7 ms
  budget but with no 200 ms-class stall while interacting; the cost is the user's own action, and what the
  spec must forbid is the schedule-driven relayouts that made the POC's tick line costly)_

## User Scenarios & Testing *(mandatory)*

The users of this feature are the players, who get the "docked" half of SKY-48's trade loop, and the
developers of the screens that follow (the market, specs/028; later the galaxy map and outfitter), who get
the first working screen, its entry-point seam, and the accessibility pattern to copy.

### User Story 1 - Docking opens a screen that says where you are (Priority: P1)

A player flies to a planet or station and docks (SKY-50). The moment the logic layer says the ship is docked,
a screen appears over the surface. It names the body the ship is docked at — the planet or station, from the
star system's data — and offers the actions of a person standing on a dock: Leave always, and Trade where a
market exists, at a station (FR-006). Nothing else appears; the screen is the game while it is open, and the
world behind it keeps running.

**Why this priority**: The ticket's whole deliverable. Without the screen, docking is an invisible state
change with no acknowledgement and nowhere to go next; every later management screen hangs off the pattern
this story establishes.

**Independent Test**: Run the project's single test command: the screen's visibility is a pure function of
the published docked flag — true shows the screen, false does not, any sequence of changes tracks the latest
one — and the name shown is the snapshot's body-name field and nothing else. On device: dock on iOS and
macOS (or launch an instrumented build with the debug argument) and watch the screen appear naming the body.

**Acceptance Scenarios**:

1. **Given** a ship not docked and the screen not visible, **When** the logic layer's state says the ship
   docks, **Then** the screen appears when the snapshot carrying the change is published — the docked flag's
   change is itself a change the channel publishes under its change-driven rules, not one it waits out
   (FR-002).
2. **Given** the screen open over the surface, **When** it renders, **Then** it names the docked body from
   the snapshot's per-field data, in the string catalog's wording, and draws nothing into or under the game
   world (FR-001, FR-004).
3. **Given** the screen open, **When** the player taps or clicks on it, **Then** no move order is created and
   no game input reaches the surface; the surface is also hidden from VoiceOver for as long as the screen is
   open (FR-003).

---

### User Story 2 - Leave closes the screen and hands back the sky (Priority: P2)

A player finishes being docked and presses Leave. The button posts the undock intent through the event
queue; the logic layer performs SKY-50's undock — the ship reappears just outside the docking radius, at rest
— and when the snapshot says the ship is no longer docked, the screen closes. Input returns to the game. The
player never leaves the station by a button-side shortcut: the button only asks, the state closes the
screen.

**Why this priority**: The other half of the loop's smallest useful form: dock, see, leave. And it fixes the
rule every later screen inherits — screens close because the logic layer says so, not because a button
pressed itself.

**Independent Test**: Run the single test command: the Leave action posts the undock intent through the
event queue, the intent is the only player path to undocking in this feature, and the visibility rule closes
the screen when the published flag flips to undocked — pressing Leave with the flag still docked changes
nothing on screen. On device: dock, Leave, fly.

**Acceptance Scenarios**:

1. **Given** the screen open, **When** the player activates Leave, **Then** an undock intent is posted
   through the loop's one event queue and Leave does nothing else — the screen does not close by itself
   (FR-005).
2. **Given** the undock intent applied and the ship placed just outside the radius at rest (SKY-50), **When**
   the next snapshot says the ship is not docked, **Then** the screen closes and input returns to the game
   (FR-002, FR-003).
3. **Given** Leave activated twice, or activated while the undock is already in flight, **Then** the second
   press is a no-op: one Leave, one undock (FR-005).
4. **Given** the ship undocked by any cause other than Leave, **When** the snapshot arrives, **Then** the
   screen closes just the same — the rule is the state, not the button (FR-002).

---

### User Story 3 - Trade names the way into the market (Priority: P3)

A player wants to buy and sell. Docked at a station, the docked screen offers Trade as its one further
entry: pressing it opens the market (SKY-53, specs/028) through the same open-a-screen path this screen
itself arrived by. (Docked at a planet there is no Trade — the market is a station's, FR-006.) This spec
builds the entry point and the hand-off; the market's prices, credits, rows and maths are specs/028's scope
and change nothing here. Later entries — outfitter, mission board — plug in beside Trade in later features.

**Why this priority**: The loop's purpose (buy low, sell high) starts here, but it is an entry point only in
this feature: the market screen does not exist yet, and the story delivers value only when specs/028 lands.
The seam must exist from day one so that landing is a plug-in, not a rework.

**Independent Test**: Run the single test command: the Trade action posts the open-market intent through the
event queue, and nothing in this feature renders prices, credits or rows. On device (once specs/028 lands):
dock, Trade, market; Leave from the docked screen still behaves exactly as story 2 says.

**Acceptance Scenarios**:

1. **Given** the screen open and the ship docked at a station, **When** the player activates Trade, **Then**
   the open-market intent is posted through the event queue — the same one-direction path Leave uses
   (FR-006).
2. **Given** specs/028's market screen present and the ship docked at a station, **When** Trade is
   activated, **Then** the market opens over
   the game without this screen changing beyond handing over (FR-006).

---

### User Story 4 - The screen works for every player, on both platforms (Priority: P3)

A player using VoiceOver docks: the surface is not reachable, and the screen's elements — the title
and its actions, Trade at a station, Leave — are reachable in reading order, labelled, and usable. A
player at the largest Dynamic Type size sees
the screen wrap, not truncate. On iPad the screen fits a Split View third as well as the full screen; on
macOS it works with the keyboard and a standard window. Reduced Motion changes nothing, because the screen
requires no entrance animation at all.

**Why this priority**: The ticket's done-when names VoiceOver, Dynamic Type and iPad Split View, and the
constitution makes it Principle IV, not a nicety. It is third only because stories 1 and 2 must exist for
there to be anything to reach.

**Independent Test**: Accessibility Inspector and VoiceOver passes on the iOS simulator recorded in the
quickstart with observed outcomes; on macOS, keyboard-only and VoiceOver walkthroughs; iPad Split View at
one-third width on the simulator; Dynamic Type through the largest accessibility size. The POC already passed
these for its version of the screen (SKY-89's findings); this feature re-runs them for the real one.

**Acceptance Scenarios**:

1. **Given** the screen open and VoiceOver running, **When** the player navigates, **Then** every element is
   labelled and reachable in reading order and the game surface is not reachable (FR-003, FR-010).
2. **Given** the largest accessibility text size, **When** the screen lays out, **Then** text wraps and the
   actions remain visible and usable — nothing is truncated, clipped out of reach, or conveyed by colour
   alone (FR-010).
3. **Given** iPad Split View at one-third width (and any window shape the system gives, 001 FR-006b), **When**
   the screen is laid out and resized, **Then** it fits and stays usable (FR-010).
4. **Given** macOS with a keyboard, **When** the player presses Escape, **Then** Leave is activated — the
   platform's expected dismissal key, and the screen has no other shortcut (FR-005, FR-010).
5. **Given** Reduce Motion enabled, **When** the screen opens or closes, **Then** nothing differs from the
   default, because no entrance or exit animation exists to reduce (FR-010).
6. **Given** VoiceOver running and the screen closed, **When** the screen appears on docking, **Then**
   assistive focus moves to it, landing on the title, so the open is announced rather than silent (FR-010).

---

### User Story 5 - An open, idle screen costs nothing (Priority: P4)

A developer profiling the app with the screen open and its data unchanged sees the same discipline as with
the screen closed: no per-frame main-thread work — the spike's open-but-static figure is 0.0 ms of
main-thread work — zero app allocations on frames without input, frame times within budget, and a
simulation that never stopped ticking.

**Why this priority**: A gate rather than a feature (constitution Principle III). The screen is the first
SwiftUI content over the surface, SKY-91 measured 27.5 ms average main-thread stalls when it was done
naively, and the whole Phase-1 UI approach stands or falls on doing it the cheap way.

**Independent Test**: Run the instrumented build on both platforms and read the frame summaries'
`mainworst=`/`mainover=` and `allocs=` with the screen closed and open, idle and interacting, before and
after the change (SC-003); the debug launch argument opens the screen without a manual docking.

**Acceptance Scenarios**:

1. **Given** the screen open and its snapshot unchanged, **When** frames pass, **Then** no per-frame
   main-thread work is attributable to the screen: steady-state `mainworst` matches the screen-closed
   baseline and the spike's 0.0 ms static-screen figure, and `allocs=0` on frames without input (FR-008,
   SC-003).
2. **Given** the screen open, **When** the simulation ticks, **Then** it keeps running at its fixed timestep
   with the same clock and no paused flag — the screen changes nothing about the tick (FR-009).
3. **Given** a snapshot whose fields equal the last published one, **When** the channel considers publishing,
   **Then** it publishes nothing and no screen field re-renders; the screen shows no clock, tick counter or
   other time-driven text that would force a publish (FR-007).

---

### Edge Cases

- **Dock and undock within one publish interval**: publishing is change-driven, so a dock followed quickly by
  an undock may coalesce to a brief open-and-close or, if the channel's rules see no net change, to no screen
  at all. Either is correct; the invariant is that the screen matches the latest published docked flag and a
  stale docked flag MUST NOT keep the screen open past the next publish (FR-002).
- **Leave pressed while the ship is not docked** (a racing press as an undock from another cause lands): the
  intent posts, the logic layer finds nothing to undock, and the screen's visibility follows the flag as
  always — no error, no stuck state (FR-002, FR-005).
- **A docked body with no name**: the title falls back to the localized "Docked" wording alone; a blank or
  empty name must never blank the screen or crash it (FR-004). *(Assumes SKY-49 gives every body a name; the
  fallback exists so the contract does not depend on it.)*
- **The largest text size in the smallest layout** (Dynamic Type AX5 inside an iPad Split View third): the
  smallest useful layout the screen must survive. Content wraps and scrolls; controls stay reachable
  (FR-010).
- **Window resize and Split View changes while open**: the layout re-fits; the resize itself follows 012's
  existing rules, and the screen adds no main-thread work of its own to the drag (FR-008, FR-010).
- **The app hidden while docked**: frames stop as 001 FR-008 already requires; on return the screen is
  exactly what the current docked flag says — no state to restore because the screen keeps none (FR-002).
- **The one-time first-layout burst**: SKY-91 measured 135–346 ms once, in the first summary interval, in
  every configuration. The first open of the screen may show one such burst, once per launch; steady-state
  measurement starts after it, and it MUST NOT recur on later opens of the same screen (FR-008).
- **A Dynamic Type change while the screen is open**: a user-driven size change relayouts the screen once
  and may transiently exceed the frame budget (SKY-91 measured 28–39 ms per change on the simulator, with
  no 200 ms-class stall while interacting). What the perf contract forbids is any other relayout trigger:
  FR-007's change-driven rule means no publish — and so no relayout — happens without the player changing
  something (FR-007, FR-008).
- **The debug overlay underneath**: in Debug and instrumented builds the debug overlay (003) keeps drawing
  under the screen exactly as before; the screen covers it visually, and neither knows about the other
  (FR-001).

## Requirements *(mandatory)*

### Functional Requirements

**The screen**

- **FR-001**: The docked screen MUST be a management screen under 001 FR-007a: a SwiftUI view whose source
  lives only in `Sources/SwiftSkyPlatform/Screens/`, shown over the Metal surface, drawing nothing into or
  under the game world — the HUD and everything at world positions stay in the rendering pipeline. It
  MUST be presented as an opaque full-scene screen covering the surface: the world is not visible behind
  it and nothing shows through, the screen is the game while it is open, and the running world is live
  again the instant the screen closes (FR-002).
- **FR-002**: The screen's visibility MUST be a pure function of the published docked flag: visible exactly
  when the logic layer's state says the ship is docked, gone exactly when it does not, with no local
  presentation state, no dismissal gesture, and no button able to close it directly. A change to the docked
  flag is itself a change: the channel MUST publish it under SKY-92's change-driven rules (at most 1 Hz), so
  opening and closing track the state within one publish interval and never wait on a display-rate or slower
  path.
- **FR-003**: While the screen is open, the game surface MUST be hidden from VoiceOver (SKY-92's rule) and
  unreachable as a target; input on the screen MUST NOT become game input —
  no tap, click or key on the screen may create a move order or anything the surface would otherwise
  handle. When the screen closes,
  input MUST return to the game.

**Naming the body**

- **FR-004**: The screen MUST show, as its title, the name of the body the ship is docked at, taken from the
  snapshot's per-field data (the name the star-system model, SKY-49, gives the body), in the string catalog's
  localized wording (SKY-15). An empty or missing name MUST fall back to the localized "Docked" wording
  alone. The title MUST be the only body data this screen shows — no prices, credits or cargo here.

**Leave**

- **FR-005**: The screen MUST offer a Leave action that posts the undock intent — `leave`, the
  `SurfaceEvent` case specs/025 FR-010 defines — through the loop's existing event queue (SKY-92's
  channel) and does nothing else: the logic layer performs SKY-50's undock (the ship placed just
  outside the docking radius, at rest), and the screen closes when the
  published flag says undocked (FR-002). Repeated activation MUST be a no-op beyond the one intent, and the
  action MUST NOT be reachable while the flag is not docked. On macOS, Escape MUST activate Leave.

**Trade and later entries**

- **FR-006**: The screen MUST offer a Trade entry that opens the market (SKY-53, specs/028) through the
  screen-open path this screen itself uses — an intent posted through the event queue, never a direct
  presentation — and MUST offer it **only while docked at a station**, the market's only home (see
  Clarifications, decided in the plan); docked at a planet, the screen names the body and offers Leave
  alone. This spec defines only the entry point and the hand-off contract; the market screen, its
  data and its maths are specs/028's scope. Until specs/028 lands, the entry MUST be present and enabled:
  the press posts the open-market intent, which no screen answers yet, and becomes the market's opening
  handshake the moment specs/028 lands — with no change to this screen when it does. Later entries
  (outfitter, mission board) MUST be able to plug in beside Trade in later features without changing
  this screen's contracts.

**Live data**

- **FR-007**: Everything the screen shows MUST come from the snapshot channel (SKY-92): published
  change-driven at most 1 Hz, with per-field granularity so an unchanged field re-renders nothing, and the
  screen MUST NOT read the simulation, the frame loop or the rendering state directly. The screen MUST show
  no clock, tick counter, or other time-driven text, and MUST NOT schedule its own timers or publishing —
  anything that changes on a schedule would force the publishing SKY-91 showed to be the one real cost.

**Performance**

- **FR-008**: With the screen open and its data unchanged there MUST be no per-frame main-thread work
  attributable to it: the frame summaries' steady-state `mainworst` MUST stay at the 0.0 ms static-screen
  figure SKY-91 measured (and no worse than the screen-closed baseline), and `allocs` MUST read 0 on frames
  without input (SKY-92's rule). Publishing MUST sit outside the frame loop's counted stretch or be
  allocation-free, whichever SKY-92's channel already chose. Frame times MUST stay within budget, with a
  before/after measurement on both platforms under comparable conditions (constitution Principle III). A
  user-driven Dynamic Type change while the screen is open MAY relayout it once, transiently over the frame
  budget (SKY-91 measured 28–39 ms per change on the simulator); relayouts MUST NOT recur without another
  user change.
- **FR-009**: While the screen is open the simulation MUST keep running (SKY-95): the same fixed timestep,
  the same clock, no paused flag, and no special case anywhere in the frame loop for an open screen. Docked
  is a state of the logic layer while the world ticks, not a mode the engine enters.

**Accessibility and platforms**

- **FR-010**: The screen MUST meet constitution Principle IV on both platforms: VoiceOver labels for every
  element — the title and each action — in the visual order the layout gives (this spec fixes no element
  sequence), with assistive focus moving to the screen's title when it appears so the docked state is
  announced rather than silent, Dynamic Type support through the largest accessibility size with wrapping
  and no truncation or clipped controls, sufficient contrast with no state conveyed by colour alone,
  usability at iPad Split View sizes down to one-third width and in any window shape the system gives
  (001 FR-006b/c), keyboard focus and standard controls on macOS, and no entrance or exit animation at all
  so reduced motion has nothing to reduce.

**Verification aid**

- **FR-011**: An instrumented-builds-only `--debug-docked` launch argument MUST open the docked screen by
  placing the simulation in the docked state — docked at the dockable body nearest the ship, bypassing only
  SKY-50's docking condition, not the channel — after which the screen, its data and its intents behave
  exactly as a real docking's. In non-instrumented builds neither the argument nor the behaviour exists. If
  SKY-92 already ships such an argument for its placeholder screen, this feature MUST keep it working and
  point it at the real screen rather than adding a second one. The argument exists so the accessibility,
  Split View and main-thread checks can be run without a manual docking each time; it is a verification
  aid, not a gameplay element, and never reaches Release players.

### Key Entities

- **The docked screen**: the first management screen under 001 FR-007a — a SwiftUI view over the Metal
  surface, source in `Sources/SwiftSkyPlatform/Screens/`, whose visibility is a pure function of the
  published docked flag and whose content is only snapshot fields. It owns no state and dismisses nothing
  itself.
- **The docked flag**: the logic-layer state (SKY-92, specs/025) that says whether the ship is docked — the
  single source of truth for the screen's visibility, set by SKY-50's docking condition and cleared by its
  undock.
- **The screen snapshot**: the small, sendable, per-field value SKY-92's channel publishes from the frame
  loop to the main thread, at most 1 Hz, only on change. This feature's fields: the docked flag, the
  docked body's name, and the docked body's kind (station or planet — the fact Trade's visibility
  derives from).
- **The undock intent**: the `SurfaceEvent` case the Leave action posts through the loop's one event queue —
  `leave`, the case specs/025 FR-010 defines, whose apply is composed with SKY-50's undock
  operation (specs/026 FR-009). The player's only path out of the docked screen.
- **The open-market intent**: the `SurfaceEvent` case the Trade entry posts — the hand-off specs/028's market
  screen answers, and the seam later entries (outfitter, mission board) reuse.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: On iOS and macOS, the screen opens exactly on docking and closes exactly on undocking —
  including an undock no Leave caused — and is verified across window and scene sizes including iPad Split
  View at one-third width.
- **SC-002**: A docked player can read the body's name, Trade at a station (once specs/028 lands) and Leave
  using VoiceOver alone, and Leave alone on a macOS keyboard; every element is labelled, Dynamic Type
  through the largest accessibility size wraps without loss, and the game surface is unreachable while the
  screen is open. Recorded with observed outcomes in the quickstart (constitution Principle II's
  visual-exemption path).
- **SC-003**: With the screen open and unchanged, the instrumented build on both platforms shows steady-state
  main-thread work at the 0.0 ms static-screen figure (no worse than the screen-closed baseline), `allocs=0`
  on frames without input, and frame times within budget — measured before and after the change under
  comparable conditions.
- **SC-004**: The project's single test command passes with no GPU and no running app: the visibility rule
  (pure function of the docked flag, last-change-wins), the undock and open-market intents and their
  idempotence, the snapshot fields' change-driven skipping, and the `--debug-docked` argument's parsing and
  placement rule are all covered headlessly.

## Assumptions

- SKY-95's decision is binding, not tentative: no pause, no paused flag, no special clock while docked. The
  screen is a live view of a running world; SKY-94's in-flight pause stays a separate, orthogonal feature.
- SKY-91's figures are simulator figures — the device runs are still open in that spike. The 0.0 ms
  static-screen budget is the simulator steady-state this spec is held to now, with hardware verification
  before Phase 1 ships, as the spike's recommendation already says; the screen's design (change-driven,
  per-field, no time-driven text) is what keeps it true on either.
- SKY-92's channel, intents, logic-layer docked state and surface-hidden rule are this feature's
  dependencies, described here by their behaviour; where specs/025's eventual wording differs, its wording
  wins and this spec's references are read through it.
- The docked body and its name come from SKY-49's star-system model through the snapshot; this spec adds no
  body data of its own.
- The market (SKY-53, specs/028) plugs into the Trade entry; nothing here renders prices, credits, rows or
  trade maths, and nothing in specs/028 may change this screen beyond receiving the hand-off.
- No visual design exists for the screen (SKY-51 designs: []); it uses platform-standard controls and
  styling only. A design that arrives later amends FR-001's presentation and FR-010's visual aspects, not
  the state, data or intent contracts.
- Escape activates Leave on macOS (the POC's keyboard finding and the platform's dismissal convention); no
  other keyboard shortcuts are added.
- Every user-facing string goes through the string catalog (SKY-15), English only at this point;
  debug-argument names and log lines are never user-facing.
- The visibility rule, the intents and the snapshot fields are logic testable headlessly; the visual,
  VoiceOver, Dynamic Type and Split View checks are exercised on device and simulator and recorded in the
  quickstart with observed outcomes, per the constitution's split between logic tests and visual
  validation.
- The surface keeps rendering while the screen is open (001 FR-021's continuous render is unchanged);
  whether the player sees it depends only on FR-001's presentation decision.
