# Feature Specification: Loop-to-Main Screen Channel

**Feature Branch**: `sky-92/loop-main-screen-channel`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "SKY-92 — Add a loop-to-main snapshot channel and screen intents" (`.tickets/92.yaml`, Phase 1, macOS). SKY-89's SwiftUI approach needs data to flow from the frame loop to the main thread, which nothing does today: `SimulationState` is private to `FrameLoop`, and `SurfaceEvent` only carries input from main to the loop. Build the general mechanism once, before SKY-51: a small Sendable snapshot of what an open screen shows, published from the loop at a low rate to a main-thread `@Observable` model; screen intents (leave, trade and so on) posted as `SurfaceEvent` cases through the loop's existing event queue, so data still flows one way (Principle I); screen state (docked or not) in the logic layer, not in `FrameLoop`; the surface hidden from VoiceOver while a screen is open. The POC (`poc/ui-approach-swiftui`, 18e52a9) shows one way to do it. Publishing allocates, so keep it outside the counted stretch, or make it allocation-free, and say which. Take the publish rate from SKY-91's findings. Done when: a screen can be opened from the logic layer and shows live data from a snapshot, its intents reach the simulation, it has tests, and the allocation counter still reads allocs=0 on frames without input.

## Overview

001 FR-007a (amended by SKY-90) sanctions SwiftUI management screens — docked, market, galaxy map, outfitter — shown over the rendering surface, with their source in `Sources/SwiftSkyPlatform/Screens/`. SKY-51 will build the first real one, the docked screen. But nothing can carry data between the frame loop and such a screen: the simulation state that a screen shows is private to `FrameLoop`, and the one channel that exists (`SurfaceEvent`) only carries input from the main thread to the loop. This feature builds that missing mechanism, once, so SKY-51 and every later screen uses it instead of inventing one.

The mechanism has two directions, and data still flows one way in each (Principle I):

- **loop → main**: a small Sendable **snapshot** — what an open screen shows, plus whether the screen is open — published from the frame loop into a main-thread `@Observable` **screen model** that SwiftUI reads. Publishing is change-driven and slow: a snapshot equal to the last published one is never published, data-field publishes are at least 1.0 s apart (SKY-91's simulator findings: a 1 Hz publish of an unchanged snapshot reproduced SKY-89's 273 ms-class idle stall — avg 27.5 ms, one 233 ms stretch — while an open screen with publishing suppressed cost 0.0 ms), and the model has one stored property per field so unchanged fields re-render nothing. Screens show no live tick counter, which relayouts on every publish for no visual benefit (SKY-91).
- **main → loop**: **screen intents** — leave first, trade and the rest are later tickets' gameplay — posted as new `SurfaceEvent` cases through the loop's existing event queue, applied at a frame boundary (001 FR-031) in queue order, exactly as move orders are today (008, 009).

**Screen state** — docked or not — lives in the logic layer, in the simulation state: the simulation opens it and an applied leave intent closes it. Neither `FrameLoop` nor SwiftUI keeps a second copy or decides it; SwiftUI shows and hides the screen only because the published snapshot says so, and never optimistically.

While a screen is open the surface is hidden from VoiceOver (`UIAccessibility.isAccessibilityElementHidden` on iOS, `NSView.accessibilityElementsHidden` on macOS, or the platform equivalent, set at the platform representable level), so the screen's elements are what assistive technology reaches; when the screen closes, the surface's 001 FR-009 accessibility description returns.

Publishing allocates (the POC's `Task { @MainActor }` hop, 18e52a9 — cited as research, never merged). This feature picks, and states, which side of the ticket's alternative it takes: the publish hop is kept **outside the frame's counted stretch** (011 FR-001's steps 1–5), while the per-frame change check that decides whether to publish allocates nothing at all. A publish happens at most once per second on a change, so the draw path — and every frame without one — stays exactly as clean as before: 011's check 25 still reads allocs=0 on frames without input.

The mechanism ships with a minimal verification screen (a debug aid, instrumented builds only, `--debug-docked`): opened by the logic layer at launch, showing live data from the snapshot, with a Leave button whose intent reaches the simulation. It proves the whole loop — open from the logic layer, snapshot to main, intent back, screen closed by the state — before SKY-51 builds the real docked screen on top of it.

Out of scope: the docked screen's real content and gameplay (SKY-51 — trade, credits, station names, market rows), anything that opens a screen from gameplay (docking does not exist yet; only the logic layer's initial condition opens it here), zoom (SKY-45), the HUD (which stays in Metal), multi-screen generality beyond one open screen at a time, and any framework or abstraction beyond what this screen and SKY-51's need (Principle V).

### Relationship to earlier specs

- **Unchanged and still absolute**: 001 FR-007a (SwiftUI management screens over the surface, source in `Screens/` only, Principle IV), every layer rule (001 FR-010, FR-011, FR-012, FR-013), no global mutable state outside the logic layer's owned state (001 FR-015), compiler-checked `Sendable` for everything that crosses threads (001 FR-030), event application at a frame boundary in queue order (001 FR-031), teardown before graphics release (001 FR-032), 011's counter contract, 012's main-thread probe and figures, and 019's instrumented build as the one measurement vehicle.
- **Extends**: 001's `SurfaceEvent` with the screen-intent cases — the queue, its drain, its ordering and its event-allocation accounting (011 FR-004) apply to them unchanged — and the simulation state with the screen state (open or closed).
- **Consumes**: SKY-91's simulator findings (`.tickets/91.yaml`, 2026-12-14) as the publish contract — change-driven, cadence 1 Hz or lower, per-field granularity, no live tick counter, verify on hardware before Phase 1 ships; the POC at 18e52a9 (`--debug-docked`, `--debug-docked-quiet`, the `Task { @MainActor }` hop) as research for the hop and the A/B evidence, never as code to merge; and the simulation state's public facts (the ship's velocity, the cargo hold, 022) as the snapshot's data sources.
- **Follows**: 008/009's precedent for main-thread posts (pure request values in the platform layer, queued, applied at a frame boundary) and 015's precedent for reading the simulation's latest tick state for on-screen information rather than the drawn, interpolated pose.

## Clarifications

### Session 2026-12-14

- Q: Publishing allocates — outside the counted stretch, or made allocation-free? → A: Outside the counted stretch. The per-frame change check (build the candidate snapshot, compare with the last published one) allocates nothing; only an actual publish — the hop to the main thread, at most once per second on a change — allocates, and that hop runs after the frame's counted steps 1–5, so the counter never sees it. _(assumed — the ticket offers either; the POC's hop allocates and SKY-91 measured its cost on the main thread, not the loop; 011's counter brackets the draw path (steps 1–5), and the publish is a presentation handoff, not draw work — so the honest contract is "the draw path is unchanged", with the hop's own allocations named rather than hidden)_
- Q: Does SKY-92 ship a screen, or only the channel? → A: A minimal verification screen, instrumented builds only, opened by the logic layer at launch (`--debug-docked`); SKY-51 builds the real docked screen on the mechanism. _(assumed — the ticket's Done requires "a screen … opened from the logic layer and shows live data from a snapshot", so the mechanism must be exercised end to end here; 001 FR-007a already sanctions SwiftUI screens in `Screens/`)_
- Q: What data does the snapshot carry, when no station, credits or market exist in the logic layer yet? → A: What exists: the screen's open state, the ship's current speed (a value that changes while the ship flies — live data), and the cargo hold's contents (rows of commodity and tons, plus capacity in tons — static while nothing trades, 022). SKY-51 adds its fields additively. _(assumed — YAGNI: the snapshot is built from what the simulation state actually holds; the POC fabricated credits and a station name, which would put made-up data in a real channel)_
- Q: Must a change in the screen's open state wait for the ≥ 1.0 s data cadence? → A: No — data fields obey the cadence (FR-004); an open-state change publishes on the frame that applies it (FR-005), so an opening or closing screen appears and disappears without perceptible delay, and the publish that carries it is user- or simulation-caused — never idle — so it cannot be the idle stall SKY-91 measured at 1 Hz. _(decided by the user, 2026-12-14 — SKY-91's findings bound the data cadence but say nothing about the open/close transition, and the strict reading delays every screen open and close, Leave's visible effect included, by up to 1.0 s)_
- Q: A singleton screen model on the main thread, as the POC's `static let shared` did? → A: No: the model is an instance owned by the platform layer's surface host, created per surface and handed to the screens that need it. _(assumed — 001 FR-015 forbids global mutable state outside the logic layer, and the POC is throwaway research; ownership by the view hierarchy is the existing pattern for platform state)_
- Q: Which platforms carry the acceptance evidence? → A: The mechanism is built once, shared by both platforms (001's layer rules; the surface host and representable exist on both). Allocation evidence comes from the instrumented build on both platforms (011's check 25 is a both-platforms PASS); the interactive and stall evidence is recorded on macOS first (this ticket's platform), with the iOS run recorded beside it; SKY-91's hardware runs stay open and gate Phase 1 shipping, not this feature. _(assumed — the ticket is platform macos and 019's script builds both cheaply; SKY-91's device findings are explicitly "revisit after the device runs")_
- Q: Which layer owns the leave intent's state effect — FR-009 first said "platform-or-logic boundary" — given the screen state lives in the logic layer? → A: The logic layer: applying leave is a transition of the simulation state itself, beside `setOrder`, not a platform mapping; the intent value posted through the queue is platform-owned, as `MoveOrderRequest` is. _(assumed — the ticket puts screen state "in the logic layer"; `SimulationState.setOrder(to:)` (Sources/SwiftSkySimulation/SimulationState.swift:54) is the precedent for an intent's state effect; `MoveOrderRequest` (Sources/SwiftSkyPlatform/MoveOrderRequest.swift) is the precedent for the posted value)_
- Q: Does `leave` carry a payload? → A: None — a bare case; an intent case carries a `Sendable` payload only when the intent has data to deliver. _(assumed — the ticket lists leave without parameters; 008's move order request carries data only because the world point needs it; YAGNI, Principle V)_
- Q: How is "its intents reach the simulation" read on device, when `eventallocs=` shows only that some event applied? → A: One log line per applied screen intent in Debug and instrumented Release builds — the same subsystem and category as the order lines, written outside the counted stretch — so the log names the leave that applied. _(assumed — 008/009's order and arrival lines are the precedent (CLAUDE.md; `OrderLogLine` written after `sky_alloc_frame_end`, 011 check 10); a nameless `eventallocs` figure cannot prove which intent applied)_
- Q: The verification screen's user-facing wording — plain string literals? → A: Through the project's user-facing text catalog, like every user-facing string in the app. _(assumed — SKY-15's rule is project-wide (CLAUDE.md; Sources/SwiftSkyPlatform/UserFacingText.swift): a catalog key and a member per string, English only)_

## User Scenarios & Testing *(mandatory)*

The users of this feature are the players, who will see SKY-51's screens show live data, and the developers building those tickets (SKY-51 first), who need the channel, the intent path and the screen state to already exist and be proven.

### User Story 1 - A screen opened by the simulation shows live data from the loop (Priority: P1)

A player's game reaches a state where the simulation opens a management screen (here: the debug verification screen at launch; later: docking in SKY-51). The screen appears over the surface without perceptible delay and shows what the simulation state holds: the ship's current speed updates while it flies, at the published cadence, and the cargo hold's rows and capacity are shown. Nothing else about the running game changes — the surface keeps drawing, orders keep landing, the camera keeps following — because the snapshot is a copy that leaves the loop's data alone.

**Why this priority**: The whole feature: the channel the ticket says to "build once, before SKY-51". Without it no SwiftUI screen can show anything, because nothing carries data from the loop to the main thread.

**Independent Test**: Run the project's single test command: the snapshot's equality and bounded-rows rules, the change-and-cadence decision (equal snapshot → no publish; a changed data field → publish only at the cadence; an open-state change → publish on the applying frame), and the model's per-field application are all pure, headless tests. On device: build the instrumented app, launch with `--debug-docked`, order the ship to fly and watch the speed update on the screen while the frame summaries still show `allocs=0` on frames without input.

**Acceptance Scenarios**:

1. **Given** the simulation state with the screen open and its data unchanged since the last publish, **When** the frame loop runs its publish check each frame, **Then** no publish happens at all — the channel is silent (FR-003).
2. **Given** the ship flying so its speed changes, **When** a frame runs at least 1.0 s after the last data publish, **Then** the changed snapshot is published, and no sooner than that (FR-004).
3. **Given** a publish carrying a snapshot whose speed changed but whose hold rows did not, **When** the model applies it, **Then** only the speed property is written — the hold rows' views re-render nothing (FR-007).
4. **Given** the simulation opening the screen, **When** the frame that applies the change runs, **Then** the snapshot with the open state is published on that frame and the screen appears without waiting for the cadence (FR-005).
5. **Given** the surface visible behind the open screen, **When** the player orders the ship to fly and taps, **Then** the surface behaves exactly as before: the sprite draws, the order lands, the camera follows — the channel changed nothing in the loop's data (FR-001, FR-015).

---

### User Story 2 - Leave reaches the simulation; the screen closes because the state says so (Priority: P2)

A player taps the screen's Leave button. The intent is posted as a `SurfaceEvent` through the loop's existing queue, applied at the next frame boundary in queue order with any other events, and it closes the screen in the simulation state. Only then — when the next snapshot carries the closed state — does the screen disappear. The screen never closes itself optimistically; SwiftUI never decides the state. Nothing else the intent touches changes: a leave while the ship is flying leaves the ship flying.

**Why this priority**: The return half of the one-way flow. Without intents, screens can show data but do nothing; without the state living in the logic layer, SwiftUI would become a second owner of truth.

**Independent Test**: Run the project's single test command: the leave intent's pure state mapping (open → closed; closed → no change), the queue-order contract, and the snapshot round trip are headless tests. On device: launch with `--debug-docked`, tap Leave, and watch the screen close and the applied-intent log line arrive (FR-010); the log's frame summaries show the intent's frame among the event frames (`eventallocs=`, 011 FR-004), never among the input-free ones.

**Acceptance Scenarios**:

1. **Given** the screen open, **When** the player taps Leave, **Then** the intent is posted as a `SurfaceEvent` case through the loop's existing queue and applied at the next frame boundary, in queue order with any other queued events (FR-009, FR-010).
2. **Given** the leave intent applied, **When** the frame that applied it runs its publish check, **Then** the closed state is published on that frame and the screen disappears only then — never before the state changed (FR-005, FR-010).
3. **Given** the screen already closed, **When** another leave intent is posted and applied, **Then** the state is unchanged and nothing publishes (FR-009, FR-003).
4. **Given** the ship flying an order, **When** the player opens and leaves the screen, **Then** the ship, its order and its autopilot are exactly as they were — leave closes the screen and does nothing else (FR-009).

---

### User Story 3 - VoiceOver reaches the screen, not the surface beneath it (Priority: P3)

A VoiceOver user has the screen open. The surface underneath is a live game view that says nothing useful to assistive technology, so while the screen is open the surface is hidden from VoiceOver (`UIAccessibility.isAccessibilityElementHidden` on iOS, `NSView.accessibilityElementsHidden` on macOS, at the platform representable level) and the screen's own labelled elements are what the user reaches. The screen meets Principle IV: Dynamic Type, VoiceOver labels, contrast not by colour alone. When the screen closes, the surface's 001 FR-009 accessibility description returns.

**Why this priority**: The ticket names it as part of the mechanism, and Principle IV makes it correctness, not polish — but it is the platform layer's share; the channel must carry the open state so the platform layer can act on it.

**Independent Test**: The open-state-to-hidden mapping is a pure, headless test. On device: launch with `--debug-docked`, run VoiceOver (or the Accessibility Inspector) and confirm the surface is not reachable while the screen is open and returns after Leave.

**Acceptance Scenarios**:

1. **Given** the screen open, **When** VoiceOver runs, **Then** the surface is hidden from assistive technology and the screen's elements are what is reached (FR-014).
2. **Given** the screen closed by a leave intent, **When** VoiceOver runs, **Then** the surface's accessibility label is reachable again, exactly as 001 FR-009 specified it (FR-014).
3. **Given** the system Dynamic Type size changed while the screen is open, **When** the screen relayouts, **Then** it does so once for the size change — not once per publish — and its text scales (FR-014, FR-004).

---

### User Story 4 - The hot path does not pay for the screen (Priority: P4)

A developer profiling the game after this feature sees the same frame discipline as before: the per-frame change check allocates nothing, the publish hop — at most once per second, only on a change — allocates outside the frame's counted stretch, and 011's check 25 still reports zero allocations per frame on both platforms with frame times within budget. The main thread, measured by 012's probe, shows what SKY-91 measured with publishing suppressed (an open, static screen costs nothing), not what its 1 Hz publish-every-second cost (27.5 ms average, a 233 ms stretch): with the screen open and its data unchanged there are no publishes at all.

**Why this priority**: A gate rather than a feature (Principle III). The channel touches the hottest path there is — the frame loop — and the ticket's Done depends on it.

**Independent Test**: Run the instrumented build on both platforms (`Scripts/build-instrumented.sh both`) before and after the change, same conditions: read 011's check-25 report (`allocs=` on frames without input) and 012's `mainworst=`/`mainover=` figures with the screen closed, open with `--debug-docked-quiet` (publishing suppressed), and open with `--debug-docked` while flying and while idle (SC-003, SC-004).

**Acceptance Scenarios**:

1. **Given** frames without input — no tap, no click, no intent, and either no screen or an unchanged snapshot — **When** 011's check 25 runs on both platforms, **Then** the counter reads `allocs=0`, and frame times stay within budget (FR-006, FR-015, SC-003).
2. **Given** the screen open with its data unchanged, **When** the app idles for 30 s, **Then** no publish happens and the main-thread figures match the screen-closed baseline, with no busy stretch attributable to the channel (FR-003, SC-004).
3. **Given** a publish happening (a changed snapshot at the cadence), **When** 012's figures are read, **Then** its main-thread cost stays under one frame interval outside user interaction, and no 200 ms-class idle stretch occurs in any configuration, launch burst excluded as always (FR-015, SC-004).

### Edge Cases

- **The loop paused with the screen open** (window hidden, 001 FR-008): no frames run, so no cadence ticks and no publishes; the queue is still drained on the 0.1 s run-loop turns (012 R13), so a leave posted while hidden still applies, and the first frame after resume publishes the current snapshot if it differs. The screen is not visible anyway.
- **Two publishes close together** (an open-state change on one frame, a data change at the next cadence tick): snapshots MUST be applied in publish order — a later snapshot MUST never be overwritten by an earlier one; the channel preserves order and the plan proves it.
- **A publish on a frame that also applied events** (the leave frame publishing the closed state): that frame is an event frame and its allocations report under `eventallocs=` (011 FR-004); the hop itself still runs outside the counted stretch.
- **An intent posted while a frame is drawing**: it waits for the next frame boundary, exactly as resizes and move orders do (001 FR-031) — never applied mid-draw.
- **A leave and a move order in the same drain**: both apply in queue order; neither skips the other, and leave does not touch the order (008 FR-005's ordering carries over).
- **More rows than the snapshot's cap**: the hold fits today's six commodities (022) and the cap is 16 rows; rows beyond the cap are omitted by a stated rule, never truncated mid-row, and the omission is tested at the cap.
- **The screen open at launch** (`--debug-docked`): the first snapshot differs from the model's initial closed state, so the open state publishes on the first frame — the screen appears at launch, not a second later.
- **A Dynamic Type change while the screen is open**: the screen relayouts once, for the size change (SKY-91 measured 28–39 ms for one on the simulator); it does not relayout per publish, and unchanged fields re-render nothing.
- **A macOS live resize with the screen open**: the screen's share of the main thread stays under 001 SC-016's bound (the app's own code under 5% of busy samples during the drag); the publish path is loop-thread work and must not add main-thread work to the drag.
- **A zero-area surface with the screen open** (001 FR-027a): the frame is skipped as routine; the screen is SwiftUI over the surface and shows the last snapshot it has; the channel has no camera and no drawable to care about.
- **Teardown with the screen open**: 001 FR-032's stop-and-drain is unchanged; a pending screen intent drains like any event or is dropped at termination — screens do not extend lifetime.

## Requirements *(mandatory)*

### Functional Requirements

**The snapshot (loop → main)**

- **FR-001**: The frame loop MUST publish a **screen snapshot**: a small, `Equatable`, `Sendable` value (compiler-checked, 001 FR-030) carrying the screen's open state and the open screen's data — here the ship's current speed and the cargo hold's contents (rows of commodity and tons, capacity in tons; 022). It MUST be built from the simulation state's latest tick (the state the debug overlay reads, 015), never from the drawn, interpolated pose. The snapshot is a copy: publishing MUST NOT expose, alias or mutate the loop's state, and the loop MUST NOT keep any UI-facing state beyond the last published snapshot for comparison.
- **FR-002**: Building and comparing the snapshot MUST NOT allocate heap memory, so the per-frame change check costs nothing wherever it runs. Any list the snapshot carries MUST be bounded: at most 16 rows, held without heap storage, with rows beyond the cap omitted by a stated, tested rule (the hold's six commodities fit; 022).
- **FR-003**: Publishing MUST be change-driven: a snapshot equal to the last published one MUST NOT be published. With the screen closed and nothing changing, and with the screen open and its data unchanged, the channel MUST be silent — zero publishes in steady state (SKY-91: a static screen costs nothing; publishing an unchanged snapshot is what stalled the main thread).
- **FR-004**: Data-field publishes MUST be cadenced at 1 Hz or lower: a publish carrying changed data fields MUST NOT happen within 1.0 s of the previous publish — a named constant, taken from SKY-91's findings. Open-state changes are governed by FR-005 instead. Screens MUST NOT show a live tick counter or any value whose only effect is a relayout on every publish (SKY-91); numeric text on screens MUST use fixed-width digits so unchanged values do not relayout.
- **FR-005**: A change in the screen's open state MUST be published on the frame that applies it, ahead of the FR-004 cadence, so an opening or closing screen appears and disappears without perceptible delay *(decided 2026-12-14 — see Clarifications)*. The publish that carries it is user- or simulation-caused, never idle, so it cannot be the idle stall SKY-91 measured at 1 Hz. Publishes MUST be applied in publish order: a published snapshot MUST never be overwritten by an older one.
- **FR-006**: The publish hop — the transfer of a changed snapshot to the main thread — MAY allocate once per publish, and MUST run outside the frame's counted stretch (011 FR-001's steps 1–5), so no publish's allocations are counted against the draw path. The per-frame change check MUST allocate nothing. This is the stated pick from the ticket's alternative: publishing is kept outside the counted stretch, not made allocation-free (the POC's `Task { @MainActor }` hop, 18e52a9, is research for the hop, not required to merge).
- **FR-007**: The snapshot MUST land in a main-thread **screen model** — an `@MainActor`, `@Observable` instance owned by the platform layer's surface host (created per surface; no shared singleton, 001 FR-015) — with one stored property per snapshot field, so applying a snapshot writes only the fields that changed and unchanged fields re-render nothing. SwiftUI MUST show and hide the screen only from the model's open-state property, which only a published snapshot sets.

**Screen state (logic layer)**

- **FR-008**: The simulation state MUST hold the screen state — open or closed ("docked or not") — as logic-layer state, changed only by the logic layer: opened as an initial condition or a logic-layer decision, closed by an applied leave intent. The screen state MUST live in the simulation state itself (the logic-layer value the frame loop advances, beside `tickCount` and the ship), never in a frame-loop variable, a SwiftUI property or any second copy; the loop's only roles are advancing the state and applying intents at the drain, the renderer never sees it, and SwiftUI's only source is the snapshot. The screen state MUST be headless-testable: built and advanced with no GPU and no running app (Principle I, 001 FR-011).
- **FR-009**: Applying the leave intent MUST be a logic-layer state transition of the simulation state — the same place `setOrder` lives (Sources/SwiftSkySimulation/SimulationState.swift:54): open → closed; closed → no change — pure and headless-testable with no GPU and no running app. Leave MUST change nothing else — not the ship, its order, its autopilot, its hold; the flying game is untouched. Intents MUST apply in queue order at a frame boundary (001 FR-031).

**Screen intents (main → loop)**

- **FR-010**: Screen intents MUST be new `SurfaceEvent` cases, carrying `Sendable` payloads only when the intent has data to deliver (`leave` carries none), posted from the main thread through the loop's existing event queue — the same queue, drain and ordering as move orders (001 FR-031, 008 FR-005) — and drained at a frame boundary. `leave` MUST be the first case; later tickets add their own (`trade` and the rest are SKY-51's gameplay, out of scope here). Posting MUST allocate on the posting thread, never on the frame loop's. In Debug and instrumented Release builds, every applied screen intent MUST write one log line in the same subsystem and category as the order lines (`com.swiftsky.app`, category `frame`), outside the frame's counted stretch like 011's order lines (check 10), so "intents reach the simulation" is read directly from the log.
- **FR-011**: An applied intent MUST change the simulation state (FR-008), and the change MUST reach the screen only through the next published snapshot: the screen MUST NOT close or otherwise reflect an intent optimistically, before the snapshot confirms the state. The full round trip is one-way in each direction: intent → queue → frame-boundary drain → simulation state → snapshot → model → SwiftUI (Principle I).

**The verification screen (debug)**

- **FR-012**: An instrumented-builds-only `--debug-docked` launch argument MUST make the simulation start with the screen open, and an instrumented-builds-only `--debug-docked-quiet` MUST show the screen with publishing suppressed, so the screen's presence can be measured apart from the channel's cost (SKY-91's A/B method). Both MUST be parsed where the existing debug launch arguments are parsed, and neither the arguments nor the screen MUST exist in other builds (023 FR-009's pattern; 019's build is the one that runs them).
- **FR-013**: The verification screen MUST live in `Sources/SwiftSkyPlatform/Screens/` (001 FR-007a) and MUST show: at least one field that changes during play (the ship's speed, live data), at least one field that does not (the hold's rows and capacity, proving per-field granularity), and a Leave control posting the FR-010 intent. All its data MUST come from the screen model only. All its user-facing strings MUST go through the project's user-facing text catalog (SKY-15), like every user-facing string in the app. It MUST meet Principle IV (Dynamic Type, VoiceOver labels, contrast), like every FR-007a screen, and MUST show no live tick counter (FR-004).

**Accessibility**

- **FR-014**: While a screen is open, the surface MUST be hidden from assistive technology — `UIAccessibility.isAccessibilityElementHidden` on iOS, `NSView.accessibilityElementsHidden` on macOS or the platform equivalent — set at the platform representable level and driven by the model's open-state property. When the screen closes, the surface's 001 FR-009 accessible description MUST return unchanged. The open-state-to-hidden mapping MUST be a pure, headless-testable value.

**Performance**

- **FR-015**: The feature MUST report before/after evidence from the instrumented build (019), same platform, build mode, workload and measurement method (Principle III): 011's check 25 still PASSes with `allocs=0` on frames without input on both platforms, frame times stay within budget, and 012's figures with the screen open and unchanged (`--debug-docked`, idle) match the screen-closed baseline with no publish-caused busy stretch over one frame interval outside user interaction and no 200 ms-class idle stretch in any configuration (launch burst excluded as always). With the screen open, a macOS live resize MUST keep 001 SC-016 (the app's own code under 5% of the main thread's busy samples during the drag).

### Key Entities

- **Screen snapshot**: a small `Sendable`, `Equatable` value — the screen's open state plus the open screen's data (ship speed, hold rows, capacity) — built and compared without allocation, published loop → main only when it differs, at most 1 Hz for data fields. The last published snapshot is the loop's only UI-facing state.
- **Screen model**: the main-thread `@Observable`, `@MainActor` instance the snapshots land in, one stored property per field, owned by the platform layer's surface host; SwiftUI's only source for screens.
- **Screen state**: open or closed, held in the simulation state, changed only by the logic layer (initial condition or decision to open; applied leave intent to close). The single owner of whether a screen is up.
- **Screen intent**: a `SurfaceEvent` case, posted main → loop through the existing queue — payload only when the intent has data (`leave` carries none, and is the first). The intent value is platform-owned, as `MoveOrderRequest` is to the move order; its state effect is a logic-layer transition of the simulation state, applied at the drain.
- **The publish decision**: the change-and-cadence rule — equal snapshot → nothing; changed data field → publish at the next cadence tick; changed open state → publish on the applying frame — a pure value, headless-testable, its constants named.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A screen opened by the simulation appears within 0.25 s of the opening frame, and a data change becomes visible on the open screen within 1.5 s of the change (one 1.0 s cadence period plus a frame and the hop); an unchanged screen shows nothing new at all.
- **SC-002**: Tapping Leave closes the screen only after the intent has been applied at a frame boundary and the closed state has been published — the log names the applied leave among that frame's events (FR-010), and no screen state exists anywhere but the simulation.
- **SC-003**: 011's check 25 still reports `allocs=0` on frames without input on both platforms, and frame times stay within budget, measured before and after the change with the instrumented build.
- **SC-004**: With the screen open and its data unchanged, 012's main-thread figures match the screen-closed baseline; each publish's main-thread cost stays under one frame interval outside user interaction, and no 200 ms-class idle stretch occurs in any configuration.
- **SC-005**: The project's single test command passes with no GPU and no running app: the snapshot's equality, bounded rows and overflow rule, the change-and-cadence decision, the per-field model application, the screen-state transitions (open, leave, leave-while-closed), the intent queue order and the open-state-to-hidden mapping are all covered.
- **SC-006**: With the screen open, assistive technology reaches the screen's labelled elements and not the surface; after Leave, the surface's accessibility description is reachable again — recorded in the quickstart on macOS, with the iOS run beside it.

## Assumptions

- The publish hop stays outside the frame's counted stretch (the stated pick; FR-006) — publishing is not made allocation-free, because the hop itself is the part that allocates and SKY-91 measured its cost on the main thread, not the loop.
- The cadence constant is 1.0 s (1 Hz, the top of SKY-91's "1 Hz or lower"); the POC's 60-frame counting at 60 fps is its implementation shape, not the contract — the frame budget is learned, not assumed (016).
- The verification screen is a debug aid for this feature's evidence and SKY-51's starting point, instrumented builds only; it is not gameplay and will not reach Release players, like every debug launch argument.
- The snapshot's fields are what the simulation state holds today (speed, hold); station names, credits and market rows arrive with SKY-51's gameplay and are added to the snapshot additively — the mechanism is one concrete snapshot and model per open screen, not a generic framework (Principle V).
- Leave is the only intent built here; `trade` and the rest are later tickets' gameplay, arriving as further `SurfaceEvent` cases through the same queue.
- The screen state is one screen (the docked-style screen); there is no multi-screen or screen-stack generality in this feature.
- The logic layer opens the screen only as an initial condition here (no docking gameplay exists); the opening decision being the logic layer's is the contract, the debug argument only chooses the initial condition in instrumented builds.
- SKY-91's device runs remain open; hardware verification of these numbers gates Phase 1 shipping, not this feature's completion — the simulator and macOS figures recorded here are the acceptance evidence, with their conditions named (Principle III).
- The POC branch `poc/ui-approach-swiftui` (18e52a9) is throwaway research: its `Task { @MainActor }` hop informed FR-006, its `static let shared` model is explicitly rejected by FR-007 (001 FR-015), and none of its code is required to merge.
