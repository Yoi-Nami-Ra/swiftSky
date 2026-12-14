# Feature Specification: Dock at a Planet or Station

**Feature Branch**: `sky-50/dock-order`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "SKY-50 — Dock at a planet or station" (`.tickets/50.yaml`, in progress, part of
SKY-48). Part of SKY-48. A dock order: tapping or clicking a dockable body (SKY-49, specs/024) orders the ship to
it; the autopilot (SKY-25, specs/006, rest phase 020) flies there and keeps station, and once inside the docking
radius and nearly at rest the ship is docked. Undocking puts the ship back just outside the radius at rest. Done
when: tests cover the docked condition (radius, speed threshold) and undocking; docking and undocking work on iOS
and macOS; the order overlay (SKY-30, spec 014) shows a dock target. Input: taps (008) and clicks (009) arrive as
`SurfaceEvent.moveOrderRequested` view positions, converted through the last drawn frame's camera (023). A dock
order needs the tap to hit a dockable body — hit-testing in the logic layer at order time. Docking condition:
inside the body's docking radius AND speed under a threshold, reached via the autopilot's rest phase; docking is
logic-layer state (feeds SKY-92's screen state: docked or not lives in the logic layer). Undocking: ship placed
just outside the radius at rest. The order overlay shows the dock target distinctly from a plain move order.
Measurable thresholds (radius, speed) are FRs with tolerances tests can verify; the radius is per-body data, the
speed threshold a named constant. No gravity/collision (SKY-49 scope 3). Docking supersedes the move order when
the target is dockable.

## Overview

The first playable slice (SKY-22) ends with the ship keeping station wherever the player sent it. SKY-49
(specs/024) is giving the world bodies — a star, planets and stations at world positions with radii — and SKY-48
turns flight into a game loop: fly to a station, dock, trade. This feature adds the middle step: the ship can
**dock**.

A dock order is a new kind of order born from the input that already exists. The player taps (iOS) or clicks
(macOS); the tap arrives as a view position, is converted to the world point under the finger through the camera
of the frame the player last saw (023), and is then **hit-tested in the logic layer** against the dockable bodies'
docking zones. A point inside a planet's or station's zone orders the ship to that body — a dock order,
superseding the plain move order the same tap would have produced. A point in no zone is a move order exactly as
today.

The flight needs nothing new: the autopilot of 006 flies the dock order like any order — turn, burn, flip, brake,
then keep station — to the body's position. What is new is the ending. While a dock order is active, every tick
checks the docking condition: inside the body's docking radius and at a speed under a small named threshold. When
both hold, the ship is **docked**: the order completes, the ship is made exactly at rest, and — the state SKY-92
needs — docked or not becomes a fact of the simulation state, in the logic layer, where the later snapshot channel
and the docked screen (SKY-51) can read it. Arrival alone does not complete a dock order: a ship that reaches the
arrival tolerances first keeps station, its leftover speed decays under station keeping, and docking follows.

**Undocking** is the reverse state transition, a logic-layer operation: the ship is placed just outside the
docking radius, at rest, on the side it docked from, with no order. Until the docked screen (SKY-51) exists to post
a depart intent, any new order undocks first: the player taps somewhere else, the ship steps outside the zone and
flies. Nothing re-docks it without a dock order.

Finally, the player must be able to tell a dock order from a move order. While a dock order is active, the order
overlay (014) draws as usual — marker, ring, planned path — but the marker takes a distinct shape at the dock
target, distinct by shape and not by colour alone, and the overlay clears only when the ship docks, not when it
arrives.

Out of scope: the docked screen and its depart control (SKY-51), the loop-to-main snapshot channel and screen
intents (SKY-92), trading and the market (SKY-53), fuel, fees, a docking animation or sequence, saving and
loading, gravity and collision (SKY-49 scope 3 — the ship flies over bodies), following a moving target beyond
what the clarification below settles, and more than one ship.

### Relationship to earlier specs

- **Unchanged and still absolute**: every layer-boundary rule (001 FR-010, FR-013) — the dock order, the
  hit-test, the docked condition and undocking are logic-layer facts, testable with no GPU and no running app; no
  global mutable state (001 FR-015); no per-frame allocation (001 FR-020, FR-021f); the 60 Hz fixed tick
  (001 FR-021a) and the simulation's determinism (001 FR-033, SC-013).
- **Extends**:
  - 024's star system model: a body's data gains a **docking radius** — a body of kind planet or station may carry
    one, and carrying one is what makes it dockable; the system's data load validates it.
  - 006's orders: a second kind of order — a dock order names a target body and is flown by the same autopilot to
    a fixed destination; replacement of the current order wholesale (006 FR-002) and the rejection of non-finite
    destinations (006 FR-001) carry over to it.
  - 014's order overlay: the marker gains a dock distinction, and the overlay's clear rule changes for dock orders
    — docking, not arrival, completes the order.
  - 015's debug overlay: the order line can name a dock order and the docked state.
- **Consumes**: the input of 008 and 009 exactly as it stands — `SurfaceEvent.moveOrderRequested` view positions
  converted through the last drawn frame's camera (023, whatever that camera was, including any zoom); the event,
  its queue and its conversion are untouched, and the dock decision happens after conversion, in the logic layer.
- **Unaffected**: 004's motion rule (the autopilot still only chooses inputs; docking and undocking are the only
  new ways the ship's state is set directly); 010's prediction (a dock order predicts like any order and its path
  ends at the destination, at arrival as before); 022's cargo; 003's and 011's instrumentation; 023's camera,
  which keeps centring the ship, docked or not.

## Clarifications

### Session 2026-12-14

- Q: What does the dock order fly to — the body's centre? → A: Yes: the destination is the body's world position
  at order time, a fixed point like any 006 destination. With no collision (SKY-49 scope 3) the centre is
  flyable, and the docking radius is what ends the order, not the destination. _(assumed — simplest destination
  that needs no change to the autopilot; the zone, not the point, is the contract)_
- Q: How slow is "nearly at rest"? → A: A named constant, the docking speed: 0.1 world units per second. That is a
  hundred times the settle speed (0.001 u/s, 020) and a tenth of the arrival speed tolerance (1 u/s, 006), so the
  ship moves at most a tenth of a point per second — invisible on screen — while still docking promptly as the
  autopilot brakes or keeps station. _(assumed — a tunable constant the ticket asks to be named; the value sits
  between the two speeds the codebase already pins)_
- Q: Where does undocking put the ship, and how far out is "just outside"? → A: On the ray from the body's centre
  through the ship's docked position — the side it arrived from — at a distance of the docking radius plus 1
  world unit (the undock margin, equal to 006's arrival position tolerance), with velocity exactly zero and the
  heading unchanged. _(assumed — the ticket fixes "just outside the radius at rest"; the ray keeps the ship on the
  side it came from and needs no new choice of direction)_
- Q: Does a plain move order that happens to end at rest inside a docking zone dock the ship? → A: No. Only a
  dock order docks: the docking condition is checked while a dock order is active and only against that order's
  target body. _(assumed — the ticket makes docking order-driven; the rule also keeps undocking from re-docking
  the ship it just placed inside reach)_
- Q: How does the player undock before the docked screen (SKY-51) exists? → A: Any new order received while
  docked undocks first and then flies — tap elsewhere and the ship steps outside the zone and goes. SKY-51's
  depart control will post the same undock operation as a screen intent through SKY-92's channel later.
  _(assumed — keeps the loop playable and undocking verifiable on device now, with no interim UI to build)_
- Q: Do explicit-input ticks move a docked ship (`--debug-ship-spin`)? → A: No. While docked the ship is not
  advanced at all; there is no order for the explicit-input path to leave alone. _(assumed — a moored ship does
  not drift; the docked state outranks the debug aid)_
- Q: May the ship dock at a body on a circular orbit (SKY-49 lets bodies orbit)? → A: No. The bundled system's
  dockable bodies stay fixed: an orbiting body carries no docking radius for now, so it is never dockable, and
  docking at an orbiting body is out of scope. A dock order's destination stays the fixed point 006's autopilot
  needs, and the autopilot is unchanged. _(decided by the user, 2026-12-14 — option A of the clarification this
  spec raised: 006 puts "following a moving target" out of scope, so rather than widen this feature into a
  moving-target autopilot, the data rule keeps dockable bodies fixed)_
- Q: Which ship state does the docked condition read at a tick boundary — before or after the tick? → A: The
  state at the boundary, the one the tick is evaluated from — the same state 020 reads to name a phase — so a
  ship already inside the zone and at rest docks on the first boundary of its order. _(assumed — 020 settles the
  same question for phase naming with "the speed of the ship state the tick is evaluated from"
  (Sources/SwiftSkySimulation/AutopilotLaw.swift:70); tick-boundary rules in the logic layer follow one
  convention)_
- Q: Undocking a ship docked exactly at the body's centre — which ray, when the docked position gives no
  direction? → A: The ship's heading at undock gives the direction. _(assumed — 001 FR-033's determinism and
  constitution II's boundary coverage require the degenerate case pinned, and the heading is a deterministic
  fact already in the state; no new choice of direction is introduced)_
- Q: What does undocking do when the ship is not docked? → A: Nothing: a no-op, the state unchanged. _(assumed —
  every caller reaches undock only while docked (a new order while docked; SKY-51's depart intent later), so the
  case exists only for robustness; Principle V keeps it a no-op, not an error path)_
- Q: What does the player see when the bundled system's data fails the docking-radius validation? → A:
  Whatever 024's load-error handling already does; this feature adds the validation, not a new failure surface.
  _(assumed — the loader and its failure mode are 024's contract (SKY-49 scope 1); FR-008 specifies the
  rejection itself)_

## User Scenarios & Testing *(mandatory)*

The users of this feature are the players, who can finally stop somewhere meaningful, and the developers building
the tickets that need a docked ship — SKY-51's docked screen and SKY-92's snapshot, which read the docked state
this feature puts in the logic layer.

### User Story 1 - Tap a planet or station and the ship docks there (Priority: P1)

A player taps (iOS) or clicks (macOS) a planet or station. Because the point under the finger lies inside that
body's docking zone, the order issued is a dock order, not a move order: the order overlay marks the body with a
marker that looks different from a plain move marker, and the ship flies there under the autopilot, exactly as it
flies any order. As the autopilot brakes, the ship slips inside the docking zone and slows; at the first tick
where it is inside the zone and at or under the docking speed, it docks — the order completes, the ship is exactly
at rest, the overlay clears, and the debug overlay reads docked. If the ship first reaches the arrival
tolerances, it keeps station inside the zone and docks as its leftover speed decays; the overlay stays until
docking, not arrival.

**Why this priority**: The whole point of the feature and the hinge of SKY-48's loop — no later ticket (docked
screen, trading, jumping) has anything to work from without it.

**Independent Test**: Run the project's single test command: headless logic-layer tests fly dock orders from rest
and from speed and check the docked condition at both of its exact bounds and just outside them; hit-test tests
pin the zone boundary, the nearest-zone rule, the star's non-dockability and the superseding of the move order.
On device: tap a planet or station on both platforms, watch the overlay's distinct marker, and read the debug
overlay's docked line.

**Acceptance Scenarios**:

1. **Given** a dockable body with docking radius r and a tap whose world point lies within r of the body's centre,
   **When** the order is created, **Then** it is a dock order to that body — not a move order — and it replaces
   any current order wholesale (FR-001, FR-003).
2. **Given** a dock order active and the ship approaching the body, **When** at a tick boundary the ship's distance
   from the body's centre is at most r and its speed is at most the docking speed, **Then** it docks at that
   position: the order completes, and the ship's velocity and rate of turn are exactly zero (FR-006, FR-007).
3. **Given** the ship at exactly the docking radius from the body's centre with speed exactly the docking speed,
   **When** the tick is evaluated, **Then** it docks (both bounds inclusive); at the radius plus a small
   epsilon, or with speed just above the docking speed, **Then** it does not dock at that tick (FR-006).
4. **Given** the ship arrives within the arrival tolerances (1 unit, 1 unit/s) before docking, **When** it keeps
   station inside the zone, **Then** the dock order stays active and the overlay stays drawn until the leftover
   speed decays under the docking speed and the ship docks (FR-007, FR-011).
5. **Given** a tap whose world point lies inside two docking zones, **When** the order is created, **Then** it
   targets the body whose centre is nearer; at equal distance, the body earlier in the system's data wins — never
   a random choice (FR-001).
6. **Given** a tap on a body that is not dockable — the star, or a body with no docking radius, **When** the order
   is created, **Then** it is a plain move order to that world point, exactly as today, and the ship flies over
   the body (FR-001, FR-002).

---

### User Story 2 - The ship undocks to just outside the zone at rest (Priority: P2)

The ship is docked. A new order arrives (or, later, the docked screen posts a depart intent): the ship undocks
first — it is placed on the ray from the body's centre through the spot it docked at, one undock margin beyond
the docking radius, with velocity exactly zero and its heading unchanged — and only then flies the new order. A
ship that undocks without a following order stays put: outside the zone, at rest, with no order, and it never
re-docks until the player orders it to.

**Why this priority**: The other half of the ticket's contract, and what makes the state machine a machine —
without an exit the docked state is a trap. It must land with docking, or the loop cannot be tested on device.

**Independent Test**: Run the single test command: undock tests check the position (radius plus margin, on the
docked ray), the exact zero velocity, the heading, the cleared docked state and the absence of re-docking; a new
order while docked undocks first. On device: dock, then tap elsewhere and watch the ship start from just outside
the zone.

**Acceptance Scenarios**:

1. **Given** the ship docked at a body of docking radius r, docked at position p, **When** it undocks, **Then**
   it is placed on the ray from the body's centre through p, at distance r plus 1 unit from the centre, with
   velocity exactly zero and heading unchanged, and it is no longer docked and holds no order (FR-009).
2. **Given** the ship docked, **When** any new order arrives — dock or move, **Then** the ship undocks first and
   then flies the new order (FR-004).
3. **Given** the ship just undocked, outside the zone at rest with no order, **When** the simulation advances
   without input, **Then** it stays where it was put and never re-docks (FR-009, FR-010).
4. **Given** the ship docked, **When** explicit-input ticks are advanced (`--debug-ship-spin`), **Then** the ship
   does not move (FR-007).

---

### User Story 3 - The overlay tells a dock order from a move order (Priority: P3)

While a dock order is active, the order overlay draws everything a move order draws — the marker on the
destination, the ring around the ship, the planned path — but the marker takes a shape distinct from the plain
move marker, so a player can see at a glance that this order ends at a dock. The distinction is by shape, not
colour alone. When the ship docks, the whole overlay clears; it does not clear at arrival.

**Why this priority**: The ticket's own "Done when" names the overlay, but it is feedback on a flow that already
works; it ships with the rendering pass, after the logic is pinned.

**Independent Test**: Placement tests check the dock marker's placement rules headlessly (same centre as a move
marker, same clear rule); the shape distinction is verified in the quickstart on both platforms, next to a plain
move order, for shape and not colour alone.

**Acceptance Scenarios**:

1. **Given** a dock order active, **When** the overlay draws, **Then** the marker sits exactly on the order's
   destination (the body's position) with the ring and planned path as for a move order, and the marker's shape
   is distinct from the plain move marker — the difference is visible without colour (FR-011).
2. **Given** the same dock order, **When** the ship arrives but is not yet docked, **Then** the overlay stays
   drawn; when the ship docks, the whole overlay clears (FR-011, FR-007).
3. **Given** a plain move order, **When** the overlay draws, **Then** the marker is the plain move marker exactly
   as in 014 — unchanged (FR-011).

---

### User Story 4 - The hot path does not pay for docking (Priority: P4)

A developer profiling the game after this feature sees the same frame discipline: the per-tick dock check, the
order-time hit-test and the dock and undock transitions allocate nothing, and 011's check 25 still reports zero
allocations per frame on both platforms, with frame times within budget.

**Why this priority**: A gate rather than a feature (Principle III). The dock check runs in the hottest path there
is — every tick of every frame while an order is active.

**Independent Test**: Run the instrumented build on both platforms and read 011's check-25 report and frame times
before and after the change, same build mode, same workload (SC-004).

**Acceptance Scenarios**:

1. **Given** a dock order active so the dock check runs every tick, **When** 011's check 25 runs on iOS and macOS,
   **Then** it reports zero allocations per frame and frame times stay within budget (FR-014, SC-004).
2. **Given** an order frame — a tap converted, hit-tested and turned into a dock order, **When** the event
   allocation counts are read, **Then** they are unchanged from a move-order frame (FR-014).

---

### Edge Cases

- **A tap exactly on the zone boundary**: the point's distance from the centre equals the docking radius — that is
  inside (the bound is inclusive, like 020's rest rule), and the order is a dock order. Just outside, it is a move
  order to that point.
- **Overlapping zones**: two dockable bodies whose zones both contain the tapped point — the nearer centre wins;
  at exactly equal distance, the body earlier in the system's data wins. The choice is deterministic and never
  random (FR-001).
- **The ship already inside the zone at rest**: a dock order given to a ship sitting inside the target zone below
  the docking speed docks it at the first tick boundary, without a flight. That follows from the condition; no
  special case exists.
- **A move order that ends inside a zone**: the ship keeps station like any move order and never docks — only a
  dock order docks (FR-006).
- **Docked exactly at the body's centre**: the docked position gives the undock ray no direction at distance
  zero; the ship's heading gives it, so undocking is deterministic even from the centre (FR-009).
- **A dock order to the body the ship is docked at**: the same rule as any other order — undock, fly, re-dock. No
  special case (FR-004).
- **A non-finite converted world point**: no zone contains it (distance is undefined), so it cannot hit; the
  resulting move order is rejected by the existing non-finite rule (006 FR-001) and nothing changes.
- **Bad zone data**: a docking radius that is non-finite, below the 2-unit minimum, or smaller than the body's own
  radius fails the data load loudly — the game never runs with a zone the contract disowns (FR-008). A star with a
  docking radius is likewise rejected.
- **Zoom**: hit-testing is world-space, through the camera of the frame the player last saw. A zoomed-in body is
  easier to hit in exact proportion to its drawn size; there is no extra slop and no zoom special case.
- **Docking over the body's art**: there is no collision (SKY-49 scope 3), so the ship may dock over the body's
  sprite; the ship keeps drawing above the bodies, in 024's existing draw order.
- **Docking before arrival**: braking can bring the speed under the docking speed while the ship is still outside
  the arrival tolerance but inside the zone — the ship docks mid-brake and the flight ends early. That is the
  condition working as specified, not an error.

## Requirements *(mandatory)*

### Functional Requirements

**The dock order**

- **FR-001**: A tap (008) or click (009) whose world point — converted through the last drawn frame's camera
  (023), unchanged — lies inside a dockable body's docking zone MUST create a dock order to that body, superseding
  the move order the same tap would otherwise produce. The hit-test MUST happen in the logic layer at order time,
  against the bodies' world positions: the point is inside body b's zone iff its distance from b's centre is at
  most b's docking radius (inclusive). When several zones contain the point, the body whose centre is nearest
  the point MUST win; a tie MUST be broken by the bodies' order in the system's data. A point in no zone is a
  plain move order, exactly as in 008 and 009.
- **FR-002**: A body MUST be dockable iff its data carries a docking radius; only bodies of kind planet or station
  may carry one, and a star MUST NOT be dockable.
- **FR-003**: A dock order MUST name its target body and fly under the existing autopilot (006) to a fixed
  destination: the target's world position at order time. The target MUST be a body that does not orbit — an
  orbiting body carries no docking radius and so is never dockable (FR-002, Clarifications 2026-12-14); the
  autopilot is unchanged and no dock order ever chases a moving target. It replaces any current order wholesale
  (006 FR-002) and rejects nothing a move order would not.
- **FR-004**: Any order received while the ship is docked — dock or move — MUST first undock the ship (FR-009) and
  then fly the new order. A docked ship MUST NOT be advanced by explicit control input; docking outranks the
  explicit-input path (FR-007).

**Docking**

- **FR-005**: The docking speed MUST be a single named constant, 0.1 world units per second, inclusive at the
  bound. The threshold MUST be data-independent — one constant for every body — chosen between the settle speed
  (0.001 u/s) and the arrival speed tolerance (1 u/s), so a ship at it moves at most 0.1 points per second on
  screen.
- **FR-006**: While a dock order is active, at every tick boundary the simulation MUST test the docked condition
  against that order's target body, reading the ship's state at that boundary — the state the tick is evaluated
  from, as 020 names its phases: distance from the body's centre at most the docking radius (inclusive) AND
  speed at most the docking speed (inclusive). Tests MUST pin both bounds exactly (docked at the bound, not
  docked just outside it).
- **FR-007**: When the docked condition holds, the ship MUST become docked at its current position: the order
  completes and is cleared, the docked state records the target body, and the ship's velocity and rate of turn are
  set to exactly zero. Arrival MUST NOT complete a dock order: a ship inside the zone that meets 006's arrival
  tolerances first keeps its order and keeps station, and station keeping's velocity cancellation brings the speed
  under the docking speed, so a dock order always completes by docking. While docked, the ship MUST NOT move under
  any input.
- **FR-008**: A docking radius in the body data MUST be finite, at least 2 world units (twice 006's arrival
  position tolerance, so a station-keeping ship is always inside its zone) and at least the body's own
  radius — read against 024's size as the circumscribed radius of the body's drawn square, size·√2⁄2,
  so the zone covers the body's art and a tap anywhere on it is inside the zone. The
  data load MUST reject a body that breaks this, and MUST reject a star carrying a docking radius; a rejected load
  is an error, never a silently-adjusted radius.

**Undocking**

- **FR-009**: Undocking MUST place the ship on the ray from the body's centre through the ship's docked position,
  at a distance of the docking radius plus 1 world unit (the undock margin, a named constant equal to 006's
  arrival position tolerance) from the centre, with velocity exactly zero, rate of turn exactly zero and heading
  unchanged. When the docked position coincides with the body's centre the ray has no direction; the ship's
  heading at undock MUST give it, so the result is deterministic even from the centre. The docked state MUST be
  cleared and no order created. Undocking a ship that is not docked MUST change nothing: the operation is a
  no-op.
- **FR-010**: Undocking MUST NOT re-dock: with no order active, the ship stays outside the zone indefinitely, and
  only a dock order (FR-001) can dock it again.

**The order overlay**

- **FR-011**: While a dock order is active, the order overlay (014) MUST draw the marker, the ring and the planned
  path exactly as for a move order — the marker centred on the order's destination — with two exceptions: the
  marker's shape MUST be distinct from the plain move marker, distinguishable without colour, and the overlay
  MUST NOT clear at arrival; it clears when the order completes by docking (FR-007). Plain move orders MUST draw
  exactly as in 014, unchanged.

**Observability**

- **FR-012**: In Debug and instrumented Release builds, the debug overlay's order line (015) MUST name the docked
  state while the ship is docked, and MUST identify an active dock order and its target body, in the existing line
  style and refresh rules.
- **FR-013**: The order log line (Debug and instrumented Release builds) MUST identify a dock order and its
  target body, and docking MUST write one `docked` line per dock order, outside the allocation-counted stretch,
  like the arrival line.

**Performance**

- **FR-014**: The per-tick dock check, the order-time hit-test, and the dock and undock transitions MUST NOT
  allocate memory; 011's check 25 MUST still report zero allocations per frame on both platforms, and frame
  times MUST stay within the frame budget, measured before and after under the same build, workload and method.

### Key Entities

- **Dock order**: An order whose target is a dockable body; its destination is the body's world position at order
  time, flown by 006's autopilot; it completes only by docking.
- **Docking zone**: The closed disc of a body's docking radius about its centre, in world units — per-body data,
  loaded with the system; the zone the tap is hit-tested against and the docked condition is measured against.
- **Docking speed**: The single named constant, 0.1 world units per second, inclusive at the bound.
- **Docked state**: Logic-layer state in the simulation: the body the ship is docked at, or none. It is the fact
  SKY-92's snapshot will publish and SKY-51's screen will show; docked or not lives in the logic layer, never in
  the frame loop or the UI.
- **Undock margin**: The named constant, 1 world unit, that undocking places the ship beyond the docking radius.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: On iOS and macOS, tapping or clicking a dockable body docks the ship: it flies the order, and at the
  first tick inside the zone at or under 0.1 units per second it stops dead, the order overlay clears and the
  debug overlay reads docked.
- **SC-002**: The project's single test command passes with no GPU and no running app, covering headlessly: the
  hit-test at the exact radius, just outside it, over overlapping zones and at the star; the docked condition at
  both exact bounds and just outside them; the arrival-then-dock path; the undock postcondition (position, exact
  zero velocity, heading) and the no-re-dock rule; and order-while-docked.
- **SC-003**: On both platforms, a ship that undocks — by a new order — starts from just outside the docking
  radius, at rest, on the side it docked from, and flies its next order exactly as a ship never docked would.
- **SC-004**: 011's check 25 reports zero allocations per frame on both platforms, measured before and after in
  the instrumented build under the same workload, with frame times within the frame budget.
- **SC-005**: In the quickstart on both platforms, the dock-order marker is distinguishable from the plain move
  marker by shape alone, and the overlay for a dock order clears on docking, visibly later than arrival when the
  ship keeps station first.

## Assumptions

- The dock order's destination is the target body's position at order time, a fixed point; the autopilot is
  unchanged, and the docking zone — not the destination — ends the order.
- Per the clarification above, decided by the user on 2026-12-14: the bundled system's dockable bodies do not
  orbit, orbiting bodies carry no docking radius, and docking at an orbiting body is out of scope.
- Only a dock order docks; a plain move order that ends at rest inside a zone leaves the ship un-docked.
- The undock trigger before SKY-51 is any new order; SKY-92's screen intents will post the same undock operation
  later, and nothing in this feature builds UI for it (Principle V).
- The docking speed (0.1 u/s), the undock margin (1 unit) and the 2-unit radius minimum are named constants or
  data rules the plan can tune without touching the contract's shape; their values are pinned by tests.
- The ship keeps drawing while docked, above the body it docked at, and the camera keeps centring it; there is no
  docking animation, cutscene, fee or cargo effect.
- The planned-path prediction (010) is unchanged: a dock order predicts like any order and its predicted path ends
  at the destination on arrival, not on docking; the drawn path therefore may end slightly before docking
  completes, which the overlay's clear-on-dock rule covers.
- The player-facing failure mode of a rejected system load belongs to 024's loader, which this feature extends
  only with the docking-radius validation rules; no new failure surface is specified here.
- The overlay's dock marker has no design yet, like the rest of `OrderOverlayStyle`; the shape distinction is a
  contract here, the art a later decision.
