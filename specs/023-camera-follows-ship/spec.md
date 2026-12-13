# Feature Specification: The Camera Follows the Ship

**Feature Branch**: `023-camera-follows-ship`

**Created**: 2026-12-13

**Status**: Draft

**Input**: User description: "SKY-42 — Make the camera follow the ship" (`.tickets/42.yaml`). Today the
camera is fixed with the world origin at the centre of the surface (SKY-23, 005), so the world is no
bigger than one screen. Decided 2026-10-02: the camera stays centred on the ship, hard-locked, with no
dead zone, smoothing or lead. Scope: the camera gets a world-space centre, required and with no default;
every frame the centre is the ship's drawn position (013), and everything in the world is drawn through
that one camera; a tap or click converts through the centre the last frame was drawn with; a debug-only
switch draws a faint grid fixed to the world, so movement can be seen. Done when the camera, order and
placement rules are tested, the ship stays centred while the grid scrolls past on both platforms, an
order given while moving lands under the finger, and 011's check 25 still reports zero allocations per
frame.

## Overview

The ship flies through a world without edges (005), but the player sees only the part of it around the
world's origin: one screen. Order the ship towards an edge and there is nowhere further to send it. Every
Phase 1 ticket that puts something in the world beyond the first screen (the planet, SKY-40; a star
system, SKY-49) needs the view to move.

This feature locks the view to the ship. The ship is always drawn at the centre of the surface, and the
world moves past it:

- **The camera has a centre**, a world point that is shown at the centre of the whole surface. Until now
  that point was always the origin.
- **Every frame the centre is the ship's position as drawn** (013). The view does not turn with the
  ship: +y stays up, and the ship sprite still rotates to its heading.
- **Everything that belongs to the world is drawn through that one camera**: the ship and the order
  overlay (014) today, the planet later. The debug overlay and the background belong to the screen and
  stay where they are.
- **An order lands under the finger**: a tap or click is read against the view the player was looking at.

With a plain black background, nothing would show that the ship moves. A debug-only switch therefore draws
a faint grid fixed to the world, so developers can see and check the movement until the planet (SKY-40)
and the background (SKY-35) exist.

Out of scope: zoom (SKY-45); the planet and its off-screen arrow (SKY-40, SKY-43); a radar layer
(SKY-44); a scrolling background (SKY-35 keeps it fixed to the screen); smoothing, lead, a dead zone or
turning the view with the ship (decided against); any change to the order overlay's design (014), to how
orders are flown (006) or predicted (010), or to the ship's motion (004).

### Relationship to earlier specs

- **Superseded**:
  - 005 FR-003's fixed camera ("no panning, zooming or following"). The surface centre now shows the
    camera's centre, not the origin. The rest of FR-003 holds: one point per unit, the whole surface and
    not the safe area, no panning or zooming.
  - 005 FR-004's formulas and "built from the render surface alone". They are now the case where the
    centre is the origin; FR-002 gives the general ones.
  - 005's assumption that the ship can fly off screen and not return.
  - 008 FR-006's conversion, and with it 009's, which converted against the surface only. It now also uses
    the camera centre of the last drawn frame (FR-009).
- **Unchanged and still absolute**: no allocation on the per-frame path (001 FR-020, FR-021f, 011 check
  25); the layer boundaries (Principle I); no global mutable state (001 FR-015); everything visible in the
  game world is drawn by the rendering pipeline (001 FR-001); a surface with no area has no camera and is
  skipped, never an error (005 FR-008, 001 FR-027a).
- **Reused**: 013's drawn ship pose; 014's overlay rules, with its sizes, colour, visibility and drawing
  order unchanged; the debug launch switches and their absence from Release (002 FR-015, 003 FR-009).

## Clarifications

### Session 2026-12-13

- Q: Does a frame the renderer skipped change the centre that orders convert through? → A: No. Only a
  frame that was drawn and presented does; until the first one, it is the ship's starting position.
  _(assumed — SKY-42 scope 3, "the camera centre the last frame was drawn with"; the skip result in
  `FrameLoop.swift`, step 5)_
- Q: How dim must the grid be for the order overlay to look the same over it? → A: At most 0.15 in every
  sRGB component, and grey. The overlay is blended by taking the brighter value per component, and its
  darkest one is about 0.32 after its 85 % strength, so the grid never wins inside the overlay's strokes.
  _(assumed — `OrderOverlayPipelines.swift`, `max` blending; `OrderOverlayStyle.colour`)_
- Q: Are the grid's lines snapped to whole pixels? → A: No. Like the marker and the path, they are drawn
  at their exact positions with smooth edges, so they scroll without stepping. _(assumed — 014 FR-005)_
- Q: Which camera centre does the debug order log show? → A: The one the order was converted with, on
  every order line, dropped ones too. _(assumed — 008 FR-015 and SC-004 here)_
- Q: Should a Release build show the movement in some way before SKY-35 and SKY-40? → A: No. The grid is
  for instrumented builds only. _(assumed — SKY-42 scope 4)_
- Q: May anything of the grid remain in a plain Release build? → A: Only its compiled shader function,
  unused. The shader library is built the same way for every configuration. _(assumed — research R9;
  `Package.swift` sets the instrumentation define for Swift and C only)_

## User Scenarios & Testing *(mandatory)*

The users are the player, who flies the ship beyond the first screen, and the developers who place things
in the world and check that they move correctly.

### User Story 1 - The view stays with the ship (Priority: P1)

A player orders the ship towards the edge of the screen. The ship turns and flies, and stays at the
centre while the destination marker and the path come towards it. When it arrives, the player can order it
on again in the same direction, as many times as they like: the world no longer ends at the window.

**Why this priority**: This is the feature. Without it the game is one screen large.

**Independent Test**: Launch the app on each platform, order the ship towards an edge several times in a
row, and watch it stay centred while the marker and path approach.

**Acceptance Scenarios**:

1. **Given** the app has just launched, **When** the first frame is drawn, **Then** the ship is at the
   centre of the surface, exactly where it was before this feature (SC-001).
2. **Given** an order being flown, **When** the ship moves, **Then** it stays at the centre of the surface
   in every frame, without jitter, and turns to its heading as before (SC-001).
3. **Given** an order being flown, **When** the ship moves, **Then** the marker and the path stay on their
   world points: they move across the screen against the ship's motion, the path still starts at the ship
   and ends at the marker, and the ring stays around the ship (SC-002).
4. **Given** the ship far from the origin, **When** the window is resized or the device rotated, **Then**
   the ship is at the new centre and nothing scales (SC-001).

---

### User Story 2 - An order lands under the finger (Priority: P1)

While the ship is flying, the player taps or clicks somewhere on the screen. The marker appears at that
spot, and the ship goes there: not to the place that would have been there had the ship never moved.

**Why this priority**: With a moving view, the old conversion sends every order after the first to the
wrong place. Story 1 cannot ship without this one.

**Independent Test**: On each platform, give an order, then give others at chosen points while the ship
moves and after it has stopped away from the origin; compare the marker and the logged world point with
the point tapped.

**Acceptance Scenarios**:

1. **Given** a ship at rest away from the origin, **When** the player taps the surface's centre, **Then**
   the order is to the ship's own position (SC-003).
2. **Given** a camera centred on any world point, **When** the player taps at an offset right and up of the
   surface's centre, **Then** the order is to the camera's centre plus that offset, +x right and +y up
   (SC-003).
3. **Given** a moving ship, **When** the player taps a point, **Then** the marker first appears at that
   point, apart from the ship's travel since the last drawn frame (SC-004).
4. **Given** no camera for the surface, **When** a tap is applied, **Then** it is dropped and the current
   order is kept, as before (008 FR-006).

---

### User Story 3 - The camera's rules are tested (Priority: P2)

A developer placing something in the world gives the camera a surface and a centre, and relies on the
mapping: the centre is at the middle of the screen, and the conversions are exact inverses. The rules are
pure and run headlessly with the project's single test command.

**Why this priority**: Stories 1 and 2, and later the planet, the radar and zoom, are only as right as
this mapping.

**Independent Test**: Run the project's single test command.

**Acceptance Scenarios**:

1. **Given** a camera centred on any world point c, **When** c is mapped to the screen, **Then** it lands
   exactly on the surface's centre, and at (0, 0) in normalised coordinates (SC-005).
2. **Given** a camera centred on the origin, **When** anything is mapped through it, **Then** every result
   equals 005's (SC-005).
3. **Given** a camera at scales 1, 2 and 3 and at odd surface sizes, **When** a view position is mapped to
   the world and back, **Then** it returns within 1e-9 points, for the range FR-004 states (SC-005).
4. **Given** a centre that is not a finite number on either axis, **When** a camera is asked for, **Then**
   there is none, as for a surface with no area (SC-005).

---

### User Story 4 - A developer can see the world move (Priority: P3)

A developer launches a debug build with the grid switch. A faint grid, fixed to the world, scrolls past
the centred ship, so its speed, direction and smoothness can be seen with nothing else in the world.

**Why this priority**: It makes story 1 checkable by eye before SKY-35 and SKY-40, but the player never
sees it.

**Independent Test**: Launch a debug build with the switch on each platform, fly an order and watch the
grid; launch a Release build with the same switch and see no grid.

**Acceptance Scenarios**:

1. **Given** a build with debug switches and the grid switched on, **When** the ship flies, **Then** the
   grid moves against the ship's motion at the ship's speed and does not turn with it (SC-006).
2. **Given** the same build without the switch, **When** it runs, **Then** no grid is drawn.
3. **Given** a Release build, **When** it is launched with the switch, **Then** no grid is drawn, and the
   app's executable contains no trace of the switch (SC-006).
4. **Given** the grid and an order, **When** the overlay is drawn over the grid, **Then** the overlay's
   colour is unchanged where they cross (SC-006).

---

### User Story 5 - Following costs nothing per frame (Priority: P3)

A developer repeats the allocation and frame-time checks with the ship flying: still zero heap allocations
per frame on both platforms, with and without the grid, and frame times within budget.

**Why this priority**: Principle III and 011's check 25 demand it. It is a property of how the other
stories are delivered.

**Independent Test**: Repeat 011's check 25 (the method in `specs/011-draw-allocation-counter/quickstart.md`)
on both platforms, before and after this feature, with orders being flown.

**Acceptance Scenarios**:

1. **Given** the optimised build that carries the allocation counter, **When** the ship flies orders for 60
   seconds on each platform, with the grid off and with it on, **Then** the frame summaries report zero
   allocations per frame and frame times within budget (SC-007).

### Edge Cases

- **Order before the first frame**: the camera's centre is the ship's starting position, the one the first
  frame will be drawn with.
- **Several orders in one frame**: all convert through the same last drawn centre; the last one wins, as
  before (008).
- **Order and resize in one frame**: the order converts with the surface in effect at its place in the
  event order (008 FR-006) and the last drawn centre.
- **Skipped frame** (no drawable, or a surface with no area): the last drawn centre stays what it was,
  because the player still sees that frame.
- **Window hidden, then shown**: the same; the first order after showing converts through the last frame
  that was drawn.
- **Tap on the ship**: the order is to the ship's drawn position. A moving ship overshoots and comes back,
  as for any order close to it (006).
- **Odd surface sizes**: the surface's centre can fall between pixels. The sprite is snapped to a whole
  pixel (007 FR-006a), always the same one for a given surface, so it never jitters.
- **Very far from the origin**: precision falls off gradually with distance (FR-004). Within a million
  points, over 500 screens away, it is far below anything visible.
- **A position that is not finite**: no camera; nothing in the world is drawn and orders are dropped, with
  no crash. The simulation never produces one from valid input.
- **No interpolation switch**: the centre is the latest tick's position, the one the sprite then uses.
- **Hidden-ship switch**: the camera still follows the ship; only the sprite is missing.
- **Spin switch**: the ship turns in place, so the view does not move and does not turn.
- **Black-surface checks of 001 and 002**: unaffected; the grid is off unless asked for.
- **Very large surface with the grid**: the grid covers the whole surface at every size the app supports,
  including a full-screen window on the largest supported display.

## Requirements *(mandatory)*

### Functional Requirements

**The camera**

- **FR-001**: The camera MUST be built from a render surface and a centre: the world point shown at the
  centre of the whole surface, not of the safe area. The centre MUST always be given explicitly, with no
  default, so no caller can fall back to the origin by accident.
- **FR-002**: With w × h the surface's size in points and (cx, cy) the centre:
  - world → view: (x, y) MUST map to (w/2 + (x − cx), h/2 − (y − cy));
  - view → world: (vx, vy) MUST map to (cx + (vx − w/2), cy + (h/2 − vy));
  - world → normalised coordinates: (x, y) MUST map to ((x − cx) ÷ (w/2), (y − cy) ÷ (h/2)).

  The centre itself MUST map exactly to (w/2, h/2) and to (0, 0), for every finite centre.
- **FR-003**: With the centre at the origin, every mapping MUST give the results 005 gave.
- **FR-004**: View → world → view MUST return within 1e-9 points for view positions and centres whose
  coordinates are all within ±10⁶ points, at backing scales 1, 2 and 3 and at odd surface sizes. Beyond
  that range the error MAY grow with ordinary floating-point precision.
- **FR-005**: For a centre that is not finite on either axis the camera MUST NOT exist, exactly as for an
  unusable surface (005 FR-008).
- **FR-006**: One world unit MUST stay one point, and the view MUST NOT turn, at every centre.

**Following the ship**

- **FR-007**: Every frame, the camera's centre MUST be the position the ship is drawn at in that frame
  (013), never the latest tick's. There MUST be no smoothing, lead, delay or dead zone.
- **FR-008**: Everything that belongs to the world MUST be drawn through that one camera in the same frame:
  the ship, the order overlay (014) and the debug grid (FR-011). The ship MUST be drawn at the surface's
  centre, snapped to a whole pixel (007 FR-006a), at any position. Whatever belongs to the screen (the
  background, the debug overlay, debug text) MUST NOT move with it.

**Orders**

- **FR-009**: A tap or click MUST become the world point that was under it in the last frame drawn: it MUST
  be converted with that frame's camera centre and with the surface in effect at its place in the event
  order (008 FR-006). A skipped frame MUST NOT change that centre. Before any frame has been drawn, the
  centre MUST be the ship's starting position. Both platforms MUST use the same conversion.
- **FR-010**: Without a camera, or with a world point that is not finite, the order MUST be dropped and the
  current one kept, as today (008 FR-006, FR-007).

**The debug grid**

- **FR-011**: A launch switch, `--debug-world-grid`, MUST draw a grid of horizontal and vertical lines
  fixed to the world, one line every 100 units with lines through the origin, covering the whole surface.
  It MUST be off by default, and independent of every other debug switch.
- **FR-012**: The grid MUST be drawn over the background and under everything else. It MUST be a grey no
  brighter than 0.15 in any sRGB component, so the order overlay's strokes look the same where they cross
  it (014 FR-008), yet visible on black. Its lines MUST be drawn at their exact positions with smooth
  edges, not snapped to whole pixels, so they scroll without stepping.
- **FR-013**: The switch and the grid MUST exist only in builds that carry the debug instrumentation (Debug
  and the instrumented Release build). Plain Release MUST have no way to select, set up or draw the grid,
  and its executable MUST NOT contain the switch, which the project's verification command MUST check. The
  grid's compiled shader function MAY remain, unused, in Release's shader library, which is compiled the
  same way for every build.

**Diagnostics**

- **FR-018**: In builds that carry the debug instrumentation, every order log line (008 FR-015), applied or
  dropped, MUST include the camera centre the order was converted with. It MUST be written outside the
  counted part of the frame, like the rest of the line (011).

**Cost, layers and testing**

- **FR-014**: Following, converting orders and drawing the grid MUST NOT allocate on the heap per frame.
  The grid's drawing state MUST be built once with a fixed capacity, as for 014 FR-013.
- **FR-015**: The camera MUST only read the drawn pose. It MUST NOT change the simulation, and the logic
  layer MUST NOT learn of it (Principle I). The last drawn centre MUST be owned by the frame loop, not
  shared globally (001 FR-015).
- **FR-016**: The camera's mappings, the order conversion, the ship's and the order overlay's placement
  MUST be covered by headless tests in the project's single test command. If the grid's line positions are
  worked out outside the drawing code, they MUST be covered too. The drawing itself is exempt (Principle
  II).
- **FR-017**: 005, and the earlier specs' statements this feature supersedes, MUST point to this one, and
  the project's guidance (`CLAUDE.md`) and code notes MUST stop describing the camera as fixed.

### Key Entities

- **Camera**: the mapping between the world and one drawable surface, now from the surface and a centre.
  Exists only for a surface with area and a finite centre.
- **Camera centre**: the world point shown at the centre of the surface; each frame, the ship's drawn
  position.
- **Last drawn centre**: the centre of the most recent frame that was drawn; what orders are read against.
- **World grid**: a debug-only set of lines at fixed world positions.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: In tests, for any ship position within ±10⁶ units and at every tested surface size and scale,
  the ship is placed at the surface's centre pixel. On both platforms it does not visibly leave the centre
  or jitter during 10 flights, including after a resize or rotation.
- **SC-002**: In tests and by eye on both platforms, during every flight the path starts at the ship and
  ends at the marker, the ring stays around the ship, and the marker stays on its world point.
- **SC-003**: In tests, for several centres and surfaces, a tap at the surface's centre orders the camera's
  centre, and a tap at an offset orders the centre plus that offset (x right, y flipped), within 1e-9
  points.
- **SC-004**: On both platforms, in 10 out of 10 orders given while the ship is moving, the marker appears
  under the finger or pointer, and the logged world point equals the one calculated from the tap and the
  logged camera centre within 0.1 points.
- **SC-005**: The project's single test command covers story 3's four scenarios and passes; every 005 test
  passes with the centre at the origin and its expected values unchanged.
- **SC-006**: With the switch, the grid scrolls past the centred ship on both platforms and the overlay's
  colour is unchanged over it. Release shows no grid, and its executable contains no trace of the switch.
- **SC-007**: Zero heap allocations per frame on both platforms while orders are flown for 60 seconds, with
  and without the grid (011 check 25), and frame times within the existing budget, reported before and
  after this feature.

## Assumptions

- **Reduce Motion needs nothing extra.** The view moves only as the ship the player ordered moves, with no
  added effect to switch off. Decided in the ticket.
- **Release shows little movement for now.** In a Release build with no order being flown, nothing on
  screen shows that the ship moves. During an order the marker and path do. This is accepted until SKY-35
  or SKY-40 lands.
- **The last drawn frame is close enough to what the player saw.** The display shows a frame shortly after
  it is drawn, and a finger takes time to land, so an order given at speed can be off by the ship's travel
  in that time. Correcting for it is not worth its complexity.
- **The grid's spacing** (100 units, two and a half ship lengths) is this spec's choice: a few lines are
  visible on the narrowest surface, and it stays sparse on a large window. Its exact shade is a plan
  decision within FR-012.
- **Platform.** The ticket is filed under macOS, but its done-when covers both platforms and the renderer
  is shared, so this spec covers iOS and macOS.

## Dependencies

- SKY-23 (005): the camera. SKY-27 (007): the ship sprite. SKY-12 (013): the drawn ship pose. SKY-30
  (014): the order overlay. SKY-10 (008) and SKY-11 (009): orders by tap and click. SKY-3 (011): the
  allocation counter. All are done.
- **Unblocks**: SKY-40 (the central planet) and SKY-49 (the star system). SKY-44 (radar) and SKY-45 (zoom)
  build on it.
