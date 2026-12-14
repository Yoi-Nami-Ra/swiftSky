# Feature Specification: A Star System with Planets and Stations

**Feature Branch**: `sky-49/star-system-model` (spec number 024)

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "SKY-49 — Model a star system with planets and stations" (`.tickets/49.yaml`,
parent SKY-48 "Second playable: dock, trade and jump"). A star system in the logic layer: a star,
planets and stations, each with a world position (fixed, or on a simple circular orbit driven by the
simulation tick) and a size. The current single landmark planet (SKY-40) becomes one body in this
model. Scope: value types for system, body (star, planet, station) and their data, loaded from a
bundled data file so new systems need no code; draw every body with its sprite (default art from
SKY-87), above the background and below the ship, reusing SKY-27's sprite pipeline; no gravity or
collision, the ship flies over bodies. Done when: headless tests cover loading and orbit positions
per tick; one system with a star, two planets and a station is drawn on iOS and macOS; 011's check 25
still reports zero allocations per frame.

## Overview

SKY-48's second playable (dock, trade and jump) needs a world worth flying over. Today that world is
empty: the camera (023) follows the ship across an unbounded black surface whose only landmarks are
the instrumented-builds-only debug grid and SKY-40's still-unbuilt landmark planet. This feature puts
something in it. The logic layer gains a **star system**: a star, planets and stations — bodies —
each with a **size** in world units and a **position** that is either fixed or on a simple circular
orbit driven by the simulation tick. The system is data, not code: it is read from a checked-in data
file bundled with the logic layer, following the commodity list's pattern (022), so adding or
retuning a system needs no code change.

The rendering layer draws every body with its own sprite — SKY-87's default art, one image per body
kind — reusing the ship sprite's pipeline and rules (007): shipped byte-identical with the design
file, loaded once, drawn as a square of the body's size through the same camera everything else uses
(023), above the background and below the ship. There is no interaction: no gravity pulls the ship,
nothing collides with it, and the 004/005 motion model is untouched — the ship simply flies over the
bodies, and a tap or click keeps ordering the world point under the input exactly as before.

SKY-40's fixed landmark planet at world (0, 0) is superseded before it is ever built: nothing draws a
standalone landmark planet, and the launch system's star, fixed at (0, 0), becomes the world's
landmark — the point the debug grid's crossing marks and SKY-40's off-screen arrow will point at.
SKY-40 keeps only its off-screen arrow, which stays out of scope here.

Out of scope: gravity and collision (the ship flies over bodies), docking and the docked screen
(SKY-50, SKY-51), trading (SKY-53), jumping between systems and anything that switches the drawn
system (the rest of SKY-48 — the file holds systems plural, but the game draws the launch system
only), zoom (SKY-45), the radar layer (SKY-44), SKY-40's off-screen arrow, interpolation of body
positions between ticks (013 remains the ship's alone), a body orbiting a moving body (orbit centres
are fixed world points, so a moon of a moving planet is not expressible yet), on-screen body names
or labels, extra debug-overlay lines for bodies, culling of off-screen bodies, and any per-body
sprite choice beyond the body's kind.

### Relationship to earlier specs

- **Unchanged and still absolute**: every layer-boundary rule (001 FR-010, FR-013), no global
  mutable state (001 FR-015), no per-frame allocation (001 FR-020, FR-021f), 001 FR-027a (a
  zero-area surface is routine and must be skipped, never an error), and what the app draws in every
  configuration.
- **Supersedes**: SKY-40's landmark planet at world (0, 0) — never built, still described as future
  by 023. No separate landmark planet will exist; the bundled launch system's star at (0, 0) takes
  its place, and SKY-40 keeps only the off-screen arrow.
- **Extends**: 023's camera. Its FR-007 said everything drawn in the world is placed through the same
  camera with the same centre, naming "the planet (SKY-40)" as future; this feature delivers the
  bodies that fill that slot. 022's bundled-data pattern gains its second user: a checked-in data
  file in the logic layer's resources, loaded once and validated whole.
- **Reuses**: 007's sprite pipeline and its rules — the image shipped with the app as a byte-identical
  copy of the design file, loaded into graphics memory exactly once, drawn with its colours as
  designed and sampled smoothly, a missing image a renderer-initialisation failure with its own
  cause — now per body kind. 004's tick and world conventions (the 60 Hz fixed tick,
  counter-clockwise positive) drive the orbits.
- **Consumes**: the simulation's tick count — a body's position is a pure function of it — and 023's
  camera with the ship-locked centre. The renderer receives body positions through the frame
  hand-off and never computes orbits itself.

## Clarifications

### Session 2026-12-14

- Q: Which system does the game draw, now that the file holds several? → A: The launch system, the
  first system in the bundled file, until jumping exists. _(assumed — the ticket's done-when names
  "one system"; the file is shaped for many so new systems need no code, but nothing yet switches
  between them)_
- Q: Where do the bodies sit relative to the order overlay (014)? → A: Above the background and the
  debug grid, below the order overlay and the ship: background → grid (023) → bodies → order overlay
  → ship. _(assumed — the ticket fixes only "above the background and below the ship"; the order
  overlay's marker, ring and path are gameplay-critical and stay visible on top of bodies, and its
  max blend stays exact over black — where its lines cross a body they are approximate, which is
  accepted)_
- Q: Are body positions interpolated between ticks, like the ship's pose (013)? → A: No — a body is
  drawn at its position for the frame's tick. _(assumed — orbits are slow, 013 exists so the ship
  stays smooth on 120 Hz displays, and interpolating bodies would add per-frame pose data for no
  visible gain; YAGNI)_
- Q: Which art does a body draw with? → A: SKY-87's default art, one image per kind, from
  `design/sprites/`: `star.png`, `planet.png`, `station.png` — the design files are the source of
  truth, and the app ships byte-identical copies in the rendering layer's resources exactly as
  `ship.png` does, with the same identity check. _(assumed — SKY-87's sprites exist under
  `design/sprites/`; on this checkout only `ship.png` has its rendering-layer copy, so this feature
  adds the copies and the check if they are not already there)_
- Q: What happens when the bundled system file fails to load at launch? → A: The failure is logged
  once and the game runs with no bodies drawn — no crash, no partial draw. _(assumed — the commodity
  list set the precedent (022 research R5): a bundled file is app content, so a load failure is a
  content bug surfaced, not a user state; the logic layer only reports the error)_
- Q: Do the earlier specs' black-surface checks survive bodies drawn in every build? → A: Yes, the
  same way they survived the ship: a `--no-bodies` launch argument stops bodies being drawn, so with
  `--no-ship --no-debug-overlay --no-bodies` the surface is uniformly black again. _(assumed — 007
  FR-014's `--no-ship` is the exact precedent for 001's and 002's visible-output checks, and bodies
  are drawn unconditionally at launch in every build, so the checks need the same escape)_
- Q: Does the launch system's station orbit like the planets? → A: No — the station is fixed
  (user-decided 2026-12-14, answering specs/026-dock-order's clarification): the bundled system's
  dockable bodies stay fixed, orbiting bodies carry no docking radius for now, and docking at an
  orbiting body is out of scope; only the launch system's two planets orbit. _(decided by the user,
  2026-12-14 — not an assumption: the question was raised by specs/026-dock-order's clarification,
  and the answer binds this feature's shipped data)_
- Q: Where does the fixed station sit? → A: Near the star, just outside its drawn edge — so the
  ship spawns beside the system's first landmark and the quickstart can fly the short hop to it.
  _(assumed — the position is data tuning like every other demo value; a 60-unit station fixed at
  world (400, 0) clears a 600-unit star's 300-unit edge by 70 units)_
- Q: Who loads the system file, and where does the loaded system live? → A: It is loaded once on
  the launch path that loads the commodity list, and the immutable loaded system is handed to the
  frame's context from there — nothing reloads or mutates it. _(assumed — 022's precedent: the
  commodity list is loaded once during surface setup (Sources/SwiftSkyPlatform/GameSurfaceView.swift:176);
  constitution I's one shared immutable context per consumer)_
- Q: Are body display names shown anywhere in this feature? → A: No — names are data for the
  tickets that will need them (the docked screen, the market), exactly as commodity names were data
  before the market existed. _(assumed — 022's commodity-names precedent; on-screen body names are
  out of scope)_
- Q: Can the 1e-9 orbit tolerance really hold at tick 10⁹, where the angle's argument is huge? →
  A: Yes, because the tick is reduced modulo the period first — an exact integer step, since the
  tick counter is a whole number — before any trigonometry (FR-003). _(assumed — naive evaluation at
  ~10⁹ radians would lose ~10⁻⁷ radians of argument precision; constitution II requires a
  defensible numeric contract, and exact reduction makes the closed form defensible at any tick)_

## User Scenarios & Testing *(mandatory)*

The users of this feature are the players, who finally see the world they fly over, and the
developers building the tickets that need bodies in the world (SKY-40's arrow, SKY-44's radar,
SKY-50's docking, SKY-48's jump).

### User Story 1 - The player flies over a living star system (Priority: P1)

A player launches the game on iOS or macOS and, with the camera locked on the ship (023), sees the
launch system for the first time: a star at the world origin, two planets and a station, each drawn
with its own sprite at its own size, above the background and below the ship. The two planets move
slowly on their orbits as the simulation ticks; the station stays fixed near the star. The player
orders the ship around and
it flies over every body it passes: no gravity tugs it, nothing stops it, and a tap or click keeps
landing on the exact world point under the finger.

**Why this priority**: The whole point of the feature — the world gains its contents. Everything else
is scaffolding for this.

**Independent Test**: Run the project's single test command (`./Scripts/verify.sh`) for the loading,
validation and placement rules; on device, launch the instrumented build on both platforms, order
the ship away from the star and watch the star, two planets and a station slide past under the ship
(SC-001).

**Acceptance Scenarios**:

1. **Given** the app launched on iOS or macOS, **When** the first frames are drawn, **Then** the
   launch system's four bodies are visible — a star fixed at the world origin, two planets and a
   station — each with its own sprite, its square the body's size in world units on screen
   (FR-006, FR-010, FR-011).
2. **Given** the camera locked on the ship (023), **When** the ship flies, **Then** every body is
   placed through the same camera with the same centre, so the world-fixed star stays at world
   (0, 0) while the view slides past it, and the ship draws over any body it crosses (FR-010,
   FR-014).
3. **Given** the ship ordered to a point on or behind a body, **When** it flies there, **Then** it
   arrives exactly as it would over empty space: the motion, autopilot and planned path are
   unchanged, and nothing collides (FR-014).
4. **Given** an order while bodies are on screen, **When** the player taps or clicks, **Then** the
   order lands on the world point under the input through the last drawn frame's camera, exactly as
   in 023, bodies notwithstanding (FR-014).
5. **Given** a zero-area surface or any other surface with no camera (005 FR-008), **When** the
   frame is skipped, **Then** no body is drawn and nothing errors (FR-013).

---

### User Story 2 - A star system is data, not code (Priority: P2)

A developer wants a second system, or a retuned orbit, or one more station. They edit the bundled
data file — no Swift file changes, no new code. The file loads once at launch into validated value
types: every id unique, every name non-empty, every size, radius and period positive, all numbers
finite, at most 8 systems of at most 16 bodies, exactly one star per system. A file that breaks any
rule fails to load whole, with an error naming the problem — never a half-loaded system.

**Why this priority**: The feature's architectural core, and the requirement that keeps later tickets
(SKY-48's jump, SKY-50's docking) cheap: systems are content.

**Independent Test**: Run the single test command: the bundled file loads; a well-formed system
yields its bodies with their data; every validation rule rejects a crafted bad input with the right
error; ten identical loads give identical results — all headless, no GPU, no running app (SC-002).

**Acceptance Scenarios**:

1. **Given** the shipped data file, **When** it is loaded, **Then** the launch system is available
   with a star, two planets and a station, the star fixed at world (0, 0), and the file's structure
   is the only thing needed to add another system (FR-006).
2. **Given** a file that is missing, malformed, empty, or names a duplicate id, an empty id or name,
   a non-positive size, radius or period, a non-finite number, too many systems or bodies, or a
   system whose star count is not exactly one, **When** it is loaded, **Then** loading fails with an
   error naming the broken rule, and no partial system is returned (FR-007).
3. **Given** a launch whose system file fails to load, **When** the app runs, **Then** the failure is
   logged once and the game runs with no bodies drawn (FR-008).

---

### User Story 3 - Bodies move with the simulation tick (Priority: P3)

A body's position is a pure function of the simulation's tick count: a fixed body never moves, and
an orbiting body sits at its orbit's centre plus the radius turned through the angle its phase and
period give at that tick. The position can be computed headlessly for any tick, is bit-identical
across runs, and never drifts, because it is evaluated in closed form rather than accumulated.

**Why this priority**: The done-when's headless test target, and the property docking (SKY-50) and
the radar (SKY-44) will lean on: where a body is at tick t is settled by arithmetic, not by
integration.

**Independent Test**: Run the single test command: fixed bodies bit-identical at every tick; orbit
positions matching the closed form at documented ticks including a full period and tick 10⁹; ten
runs byte-identical (SC-003).

**Acceptance Scenarios**:

1. **Given** a body with a fixed position, **When** any number of ticks advance, **Then** its
   position is bit-identical at every tick (FR-004).
2. **Given** a body on a circular orbit with centre c, radius r, phase θ₀ and period T, **When**
   its position is asked at tick t, **Then** it equals
   c + r·(cos(θ₀ + 2π·t/T), sin(θ₀ + 2π·t/T)) within 1e-9 world units, for t = 0, t = 1, t = T/4
   and t = T (back at the phase position, within 1e-9); and at t = 10⁹ its position is bit-identical
   to the one at t mod T (FR-003).
3. **Given** the same system asked for the same tick in ten separate runs, **When** the positions are
   compared, **Then** they are byte-identical (FR-003, SC-003).
4. **Given** the instrumented build running with the debug overlay, **When** the game idles long
   enough, **Then** the orbiting planets are seen to move on their circles while the star and the
   fixed station stay put (FR-003, FR-010).

---

### User Story 4 - The hot path does not pay for the bodies (Priority: P4)

A developer profiling the game after this feature sees the same frame discipline as before: body
positions are computed for the frame without allocating, sprites and pipelines are built once, and
011's check 25 still reports zero allocations per frame on both platforms, with frame times within
budget.

**Why this priority**: A gate rather than a feature (Principle III). Bodies are drawn every frame in
every build — as hot as the ship, times sixteen.

**Independent Test**: Run the instrumented build on both platforms and read 011's check-25 report and
frame times before and after the change, under the same build, workload and measurement method
(SC-004).

**Acceptance Scenarios**:

1. **Given** the launch system's bodies drawn every frame, **When** 011's check 25 runs on iOS and
   macOS, **Then** it reports zero allocations per frame and frame times stay within budget
   (FR-017, SC-004).
2. **Given** the renderer set up, **When** frames draw bodies, **Then** no body texture, pipeline or
   buffer is created after setup, and computing all body positions for a frame allocates nothing
   (FR-017).

### Edge Cases

- **The ship spawns on the star**: the ship starts at the world origin (004), where the launch star
  sits. The ship draws over the star (FR-010) and flies off it when ordered — no interaction, by
  design. The first thing a player or a quickstart does is order the ship away from the origin.
- **Bodies off screen**: the world is unbounded (005 FR-002) and the camera follows the ship, so
  most bodies are usually off screen. They are still placed every frame and clipped by the
  pipeline; nothing is culled and nothing is allocated for them (at most 16 quads, FR-005,
  FR-017).
- **Overlapping bodies**: two orbits can cross, and a planet can pass in front of or behind the
  fixed station. Both are drawn, in their data order — a body later in the file draws over an
  earlier one — so the result is deterministic (FR-010).
- **An orbit with a one-tick period**: legal data; the position is well defined at every tick (a
  full turn per tick) and no error is raised (FR-003).
- **Very large tick counts**: the position is a closed form evaluated with the tick reduced modulo
  the period, so there is no accumulated drift and no precision loss from a huge angle; it is
  verified bit-identical to the reduced evaluation up to 10⁹ ticks (about six months at the 60 Hz
  tick) — a documented limit, not an unbounded promise (FR-003).
- **Very large worlds**: any finite position is legal in the unbounded world; validation rejects only
  non-finite numbers (FR-007). Ordinary floating-point precision applies beyond the documented
  limits, as it does for the ship.
- **Zero-area surface and resizes**: no camera, no bodies drawn, frame skipped as ever (001 FR-027a,
  FR-013); on resize each body's square keeps its world size — one unit stays one point (005 FR-001).
- **A tap on a body**: the order goes to the world point under the input as ever; bodies do not
  intercept, capture or reinterpret input (FR-014).
- **The system file fails at launch**: logged once, no bodies drawn, the rest of the game unchanged
  (FR-008) — the commodity-list precedent.
- **A body image missing or unreadable**: renderer initialisation fails with its own cause and a
  stable code, as the ship image does (007 FR-005); a bundled image is app content, so this is a
  packaging bug surfaced, not a user state (FR-012).

## Requirements *(mandatory)*

### Functional Requirements

**The model**

- **FR-001**: The logic layer MUST model a star system with plain value types: a system (a stable
  id, a display name, an ordered list of bodies) and a body (a stable id, a display name, a kind, a
  size in world units, a placement). They MUST have no rendering, platform or Metal dependency, be
  testable headlessly, and never allocate per tick (004's determinism rules, FR-015 there).
- **FR-002**: A body's kind MUST be one of star, planet, station. A system MUST contain exactly one
  star; the other bodies are planets or stations.
- **FR-003**: A body's placement MUST be either a fixed world position or a circular orbit: a fixed
  world point as centre, a positive radius, a phase in radians within one turn [0, 2π) and a positive
  period in whole ticks. The position at tick t MUST equal, in closed form, centre + radius·(cos(θ₀ +
  2π·t/T), sin(θ₀ + 2π·t/T)) with θ₀ the phase and T the period, counter-clockwise positive (004
  FR-004) — evaluated with the tick reduced modulo the period first, an exact integer step that
  keeps the 2π·t/T term within one turn and loses no precision at large ticks — a pure function of
  the tick count
  with no accumulated state, so the same tick always yields the same position, and
  position(atTick: t) is bit-identical to position(atTick: t mod T). The position MUST lie within
  1e-9 world units of the exact real-number closed form while the position is within 10⁶ world units
  of the origin, and MUST be bit-identical to the closed form evaluated in double precision with
  the same reduction for tick counts up to 10⁹ and orbit coordinates (centre plus radius, each
  coordinate) up to 10⁹ world units — the documented limits: beyond 10⁶ units from the origin the
  double result's own rounding, not the formula, bounds the agreement.
- **FR-004**: A body with a fixed position MUST be at that position at every tick, bit-identical.
- **FR-005**: The model MUST be bounded: at most 8 systems in the file, at most 16 bodies in a
  system. Data beyond the bounds MUST fail validation (FR-007), so the hot path has a worst case.

**The data file**

- **FR-006**: The systems MUST be read from a checked-in data file bundled in the logic layer's
  resources, following the commodity list's pattern (022 FR-008): ids unique, names non-empty,
  sizes, radii and periods positive, all numbers finite. Adding a system, a body, or retuning any
  value MUST require no code change. The shipped file MUST contain the launch system — a star, two
  planets and a station — with the star fixed at world (0, 0) (the superseded SKY-40 landmark) and
  the station fixed (dockable bodies stay put; user decision 2026-12-14, specs/026-dock-order),
  while the two planets sit on circular orbits.
- **FR-007**: A file that breaks any rule MUST fail to load whole, with an error naming the broken
  rule, and MUST never return a partial system. The rules: the file present and well formed; at
  least one system; per system, at least the star and at most 16 bodies, exactly one star, unique
  non-empty ids across the file, non-empty names, positive size, and for an orbit a positive radius
  and period, a finite centre and a phase within one turn [0, 2π); all numbers finite; at most 8
  systems.
- **FR-008**: The file MUST be loaded once at launch and the result MUST be immutable thereafter.
  A launch that cannot load it MUST log the failure once and run with no bodies drawn — no crash,
  no partial draw (the commodity-list precedent, 022 research R5).

**The frame hand-off and drawing**

- **FR-009**: The state handed to the renderer each frame MUST carry the drawn system's bodies —
  the launch system's, the first in the file — each with its kind, its size and its world position
  at the frame's last completed tick (the tick the `--no-interpolation` ship pose uses, 013). The
  renderer MUST NOT compute orbits and MUST NOT write back (001 FR-012, FR-012b). Bodies are drawn
  at their tick positions, not interpolated (013 stays the ship's alone).
- **FR-010**: Every body MUST be drawn every frame — except where FR-016 stops them — as an
  axis-aligned square of its size in world units (one unit, one point, 005 FR-001), centred on the
  camera's view position for its world position (005 FR-004 with 023's centre), drawn in the frame
  in this order: after the background (001) and the debug grid (023), before the order overlay
  (014) and the ship (007); bodies draw in their data order, a later body over an earlier one.
  Bodies are never rotated: the sprite's up is screen up.
- **FR-011**: Each body MUST be drawn with its kind's sprite from SKY-87's default art, the design
  files the source of truth (`design/sprites/star.png`, `planet.png`, `station.png`, each square,
  1,024 × 1,024 pixels with alpha) and the app shipping byte-identical copies in the rendering
  layer's resources, checked the same way `ship.png` is. Each image MUST be loaded into graphics
  memory exactly once, at renderer setup (007 FR-003), drawn with its colours as designed
  (007 FR-004) and sampled smoothly (007 FR-010).
- **FR-012**: A body image that is missing, cannot be decoded or cannot be placed in graphics
  memory MUST fail renderer initialisation with its own cause: the failure notice (001 FR-024)
  MUST name the body image, and the diagnostic (001 FR-026) MUST carry a stable code for it.
- **FR-013**: When there is no camera for the surface (005 FR-008), no body MUST be drawn; a
  zero-area surface is skipped as ever (001 FR-027a), never an error.

**No interaction**

- **FR-014**: Bodies MUST NOT interact with the ship: no gravity, no collision, nothing that
  changes the ship's motion, orders, autopilot or planned path (004, 005 FR-002, 006 all unchanged)
  — the ship flies over bodies. Input MUST convert to world points exactly as before (008, 009,
  023 FR-008), regardless of any body under the input.
- **FR-015**: Supersession of SKY-40's landmark planet: nothing but the bundled system's bodies
  MUST draw world bodies, and no standalone landmark planet MUST exist. SKY-40's remaining scope,
  the off-screen arrow, is unaffected and out of scope here.

**Test support**

- **FR-016**: A launch argument `--no-bodies` MUST stop bodies being drawn, so that together with
  `--no-ship` and `--no-debug-overlay` the surface is the uniformly black one 001's and 002's
  visible-output checks expect. It MUST follow `--no-ship`'s rules exactly (007 FR-014, FR-015):
  Debug and instrumented Release builds only; neither the argument, nor its parsing, nor any text
  naming it exists in plain Release builds.

**Performance**

- **FR-017**: Computing all body positions for a frame, placing their sprites and drawing them
  MUST NOT allocate memory: everything per body — textures, pipelines, buffers — is created once at
  setup, and the frame loop's per-frame allocation count and frame times MUST NOT regress (011's
  check 25, SC-004), with before/after evidence measured under the same platform, build, workload
  and method.

### Key Entities

- **Star system**: a stable id, a display name and an ordered list of bodies — exactly one star.
  The launch system is the first system in the bundled file; the only one the game draws until
  jumping exists.
- **Body**: a stable id, a display name, a kind (star, planet, station), a size in world units (the
  edge of its drawn square) and a placement — a fixed world position or a circular orbit.
- **Orbit**: a fixed world point as centre, a positive radius in world units, a phase in radians
  within one turn [0, 2π) and a positive period in whole ticks; the body's position is derived from
  the simulation's tick count in closed form, never accumulated.
- **Body position at tick t**: a derived value, computable headlessly for any tick within the
  documented limits, identical across runs.
- **The system data file**: the checked-in data file bundled in the logic layer's resources that
  holds the systems — content, not code.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: On iOS and macOS, the launch system is drawn and visible in the quickstart: a star at
  the world origin, two planets and a station, above the background and below the ship, their
  sprites keeping their world sizes across resizes, and the orbiting planets seen to move while the
  star and the fixed station stay put.
- **SC-002**: The project's single test command passes with no GPU and no running app, covering the
  bundled file's load, every validation rejection, and the frame's body placement maths.
- **SC-003**: Body positions per tick match the closed form within 1e-9 world units of real
  arithmetic while within 10⁶ world units of the origin, and are bit-identical to the reduced
  double evaluation at the documented limits (ticks up to 10⁹, coordinates up to 10⁹ units); fixed
  bodies are bit-identical at every tick; ten separate runs give byte-identical positions.
- **SC-004**: 011's check 25 still reports zero allocations per frame on both platforms with the
  bodies drawn, and frame times stay within the frame budget, measured before and after the change
  under comparable conditions.

## Assumptions

- The launch system's star is fixed at world (0, 0), superseding SKY-40's landmark planet at the
  same point, and the station is fixed near it — user-decided 2026-12-14, answering
  specs/026-dock-order's clarification: dockable bodies stay fixed, orbiting bodies carry no docking
  radius for now, and docking at an orbiting body is out of scope. The two planets sit on circular
  orbits around the origin. The exact sizes, radii, periods and positions are data tuning,
  retunable without code; a reasonable starting point is a 600-unit star, 200- and 150-unit planets
  at orbit radii 1,800 and 4,800 with periods of 21,600 and 216,000 ticks (six minutes and one hour
  per revolution at 60 Hz), and a 60-unit station fixed at world (400, 0), just outside the star's
  drawn edge.
- The data file follows the commodity list's pattern exactly (022): a checked-in file in the logic
  layer's resources, loaded once at launch, validated whole, errors naming the broken rule; a
  launch-time failure is logged once and the game runs without bodies.
- The bounds (8 systems, 16 bodies) follow the commodity list's bounded-list precedent and give the
  hot path a worst case; exactly one star per system is what makes the model a *star* system.
- SKY-87's sprites exist under `design/sprites/` as the source of truth; the byte-identical
  rendering-layer copies (and the identity check `verify.sh` runs for `ship.png`) are this feature's
  to add if they are not already present on main when it lands.
- The draw order relative to the order overlay is the one Clarifications records: bodies below the
  overlay, so the marker, ring and path stay visible; the overlay's max blend is exact over black
  and approximate where its lines cross a body, which is accepted.
- Bodies are not interpolated between ticks; they are drawn at the frame's last completed tick
  position (013 remains the ship's alone).
- All orbits run counter-clockwise, the world's positive direction (004 FR-004); a retrograde option
  is a data-schema extension for a future ticket if ever needed (YAGNI). Orbit centres are fixed
  world points: a body cannot orbit a moving body yet.
- `--no-bodies` follows `--no-ship`'s rules so 001's and 002's visible-output checks keep working;
  it also isolates bodies for the before/after allocation measurement.
- Bodies add nothing to the surface's accessibility description (007's precedent: the description
  does not name the surface's drawn contents) and add no UI chrome; nothing here touches
  Principle IV beyond keeping the existing surface behaviour.
- The game draws the launch system only; switching systems (jump) is the rest of SKY-48 and will
  consume the same model unchanged.
- The off-screen arrow (SKY-40's remaining scope), the radar (SKY-44) and zoom (SKY-45) are not
  started here and are not blocked by this feature.
