# Feature Specification: Camera Follows the Ship

**Feature Branch**: `sky-42/camera-follows-ship`

**Created**: 2026-12-13

**Status**: Draft

**Input**: User description: "SKY-42 — Make the camera follow the ship" (`.tickets/42.yaml`, refined
2026-10-02). Today the camera is fixed with the world origin at the centre of the surface (SKY-23,
specs/005), so the ship can never leave the screen. Make the camera follow the ship so the world is
bigger than one screen. The camera stays centred on the ship, hard-locked: no dead zone, no
smoothing, no lead, so Reduce Motion has nothing extra to turn off. The planet stays fixed at world
(0, 0) (SKY-40). One world unit stays one point; zoom is SKY-45. The background (SKY-35) stays fixed
to the screen. Scope: the camera gets a required world-space centre with no default, the view
centre stays the centre of the whole surface, the frame loop sets the centre every frame to the
ship's blended pose from SKY-12 (position only), a tap or click converts through the centre the
last frame was drawn with, and an instrumented-builds-only `--debug-world-grid` launch argument
draws a faint world-fixed grid so movement is visible before the planet exists. Done when: with
centre c the world point c maps to the surface centre and view→world→view round-trips within 1e-9
points at 1×, 2× and 3× including odd sizes; centre (0, 0) reproduces every 005 result; a non-finite
centre gives no camera; a tap at the surface centre orders the camera centre and a tap at offset d
orders centre + d (x right, y flipped); the ship stays centred while it flies on iOS and macOS with
the grid scrolling past; and 011's check 25 still reports zero allocations per frame on both
platforms with frame times within budget.

## Overview

005 built the camera as a fixed mapping: the world origin sits at the centre of the whole surface,
one world unit is one point, and that is where the world ends — there is only ever one screenful of
it. The ship (SKY-24) can fly anywhere in an unbounded world (005 FR-002), but on screen it can
never leave the surface, because every world point the camera shows lies within half a surface of the
origin. SKY-23 listed following the ship as "not planned; needs its own ticket". This is that
ticket: the world becomes bigger than one screen by letting the camera move with the ship.

The camera keeps everything 005 fixed — the scale (one unit, one point), the whole-surface view
centre (never the safe area), the three mappings and their exact arithmetic — and gains one thing: a
**centre**, a world point that sits at the centre of the surface. The centre is the ship's blended
position from SKY-12 (013), set every frame, hard-locked: no dead zone, no smoothing, no lead, so
the view never moves independently of the ship and Reduce Motion has nothing extra to turn off
(Principle IV). A centre of (0, 0) is exactly the camera 005 specified, so every existing result
holds unchanged.

Input changes with it. A tap (SKY-10) or click (SKY-11) arrives as a position on the surface, and
the world under it depends on where the camera was when the frame was drawn. The order must land on
the world point that was under the finger, so the tap is converted through the camera centre the
last frame was drawn with.

Until the planet exists (SKY-40), a moving camera on a plain black background looks like nothing at
all: the ship stays centred and nothing else is visible. So this feature adds a debug aid: an
instrumented-builds-only `--debug-world-grid` launch argument draws a faint grid fixed to the
world, so the world can be seen to scroll past the ship.

Out of scope: zoom (SKY-45), the planet and its off-screen arrow (SKY-40, SKY-43), a radar layer
(SKY-44), the order overlay (SKY-30, which only needs to draw through the same camera and is not
blocked by this feature), smoothing, lead or a dead zone (decided against), and a scrolling
background (SKY-35 keeps it fixed to the screen).

### Relationship to earlier specs

- **Unchanged and still absolute**: every layer-boundary rule (001 FR-010, FR-013), no global
  mutable state (001 FR-015), no per-frame allocation (001 FR-020, FR-021f), 001 FR-027a (a
  zero-area surface is routine and must be skipped, never an error), and what the app draws in every
  configuration.
- **Extends**: 005's camera. Every 005 mapping, unit and rule (FR-001 through FR-008 there) holds
  exactly, with the origin replaced by a centre that defaults to nothing: a camera of centre (0, 0)
  reproduces every 005 result (FR-004 here).
- **Consumes**: the ship's blended pose from SKY-12 (013), position only — the heading MUST NOT
  rotate the view (FR-006). The ship sprite (SKY-27) and the order overlay (SKY-30) draw through the
  camera they are handed and need no change of their own beyond receiving the moving camera.
- **Follows**: 011's check-25 allocation rules for the debug grid (built once, no per-frame
  allocation, instrumented builds only, 019) and 008/009's input conventions — taps and clicks arrive as view
  positions and are converted against the surface at that event.

## Clarifications

### Session 2026-12-13

- Q: Which builds get the `--debug-world-grid` argument and the grid? → A: The instrumented builds
  only — the argument is parsed where the existing debug launch arguments are parsed, and in every
  other build neither the argument nor the grid exists. _(assumed — ticket scope 4 says
  "instrumented-builds-only"; the existing debug arguments set the precedent
  (Sources/SwiftSkyPlatform/GameSurfaceView.swift:237), and only the instrumented build runs 011's
  check 25, which must see the grid to prove it allocates nothing)_
- Q: What does a tap convert against before any frame has been drawn? → A: Nothing needs deciding:
  the frame loop draws from launch, so by the time input can arrive a frame has been drawn and the
  last drawn frame's centre exists. _(assumed — FrameLoop draws every frame from launch; a zero-area
  surface is skipped (001 FR-027a) and no input converts against it anyway (005 FR-008))_
- Q: Does the camera become a shared, updatable object now that it moves? → A: No: it stays a plain
  value, rebuilt from the surface and the centre wherever a camera is needed, including once per
  frame in the frame loop. _(assumed — ticket scope 1; 005 FR-007's "rebuilt rather than updated in
  place" carries over unchanged)_

## User Scenarios & Testing *(mandatory)*

The users of this feature are the players, who gain a world bigger than one screen, and the
developers building the tickets that need a moving camera (SKY-40's planet, SKY-43's arrow, SKY-44's
radar, SKY-45's zoom, SKY-30's overlay).

### User Story 1 - The ship stays in the middle of the screen while it flies (Priority: P1)

A player orders the ship somewhere (SKY-10, SKY-11) and watches it fly. The camera follows
hard-locked: the ship stays at the centre of the surface for the whole flight, whatever the heading
and speed, and the world slides past underneath. The player can fly as far as they like in any
direction; the world never ends and the ship never leaves the screen.

**Why this priority**: The whole point of the feature. Without it the ship can only ever be within
half a screen of the world origin, and SKY-40's off-screen arrow has nothing to point at.

**Independent Test**: Run the project's single test command: with centre c, the world point c maps
to the surface centre and the mappings round-trip for any centre, including (0, 0) and odd sizes;
ship placement with centre = ship position puts the sprite at the surface centre for any ship
position. On device: fly the ship on iOS and macOS and watch it stay centred.

**Acceptance Scenarios**:

1. **Given** a surface w × h points and a camera with centre c, **When** the world point c is mapped
   to view points, **Then** it lands at (w/2, h/2), the centre of the whole surface (FR-002).
2. **Given** the same camera, **When** any view position is mapped to the world and back, **Then**
   the result is within 1e-9 points of where it started, at backing scales 1, 2 and 3, including
   odd point sizes (FR-003).
3. **Given** a camera whose centre is (0, 0), **When** any 005 scenario is run against it, **Then**
   it gives exactly the 005 result (FR-004).
4. **Given** the ship at world position p with the camera centre set to p, **When** the sprite is
   placed through the camera, **Then** it lands at the surface centre, for any p (FR-007).
5. **Given** the ship flying with any heading, **When** the camera centre is set to its blended
   position, **Then** the view does not rotate: +x on screen is still world +x (FR-006).

---

### User Story 2 - An order lands on the point under the finger while the camera moves (Priority: P2)

A player taps (iOS) or clicks (macOS) while the camera is moving. The world under a given point of
the surface is different every frame now, so the order must be placed against the world as the
player saw it: converted through the camera centre the last frame was drawn with, not against the
fixed origin.

**Why this priority**: The existing tap and click flows (SKY-10, SKY-11) become wrong the moment the
camera moves, so this must land with story 1, not after it.

**Independent Test**: Run the single test command: a tap at the surface centre orders the camera
centre, and a tap at offset d from the centre orders centre + d (x to the right, y flipped). On
device: tap or click while moving and check the log's `world=` against the point under the finger.

**Acceptance Scenarios**:

1. **Given** a camera with centre c drawn last frame, **When** a tap arrives at the surface centre,
   **Then** the order's world point is c (FR-008).
2. **Given** the same camera, **When** a tap arrives at view offset d from the surface centre, x to
   the right and y down, **Then** the order's world point is c + (dx, −dy) (FR-008).
3. **Given** the ship flying and the player tapping the exact spot the ship's nose is drawn at,
   **When** the order is logged, **Then** the logged world point is the ship's blended position at
   the time of the frame the player saw (FR-008, SC-002).

---

### User Story 3 - The world is visible to scroll past the ship (Priority: P3)

A developer running an instrumented build wants to see the camera move before the planet (SKY-40)
exists. With `--debug-world-grid` the surface shows a faint grid fixed to the world: as the ship
flies the grid scrolls past it, so movement is visible, and the grid lines' world positions stay
put. Without the argument nothing is drawn; in non-instrumented builds the argument does not exist
at all.

**Why this priority**: A debug aid for the feature's own verification, and the only way to see
movement until SKY-40 lands. It must not reach Release players.

**Independent Test**: Run the single test command for the argument's parsing and rules; launch an
instrumented build with and without `--debug-world-grid` on both platforms and watch the grid
scroll while the ship stays centred.

**Acceptance Scenarios**:

1. **Given** an instrumented build launched with `--debug-world-grid`, **When** the ship flies,
   **Then** a faint grid fixed to the world scrolls past the centred ship (FR-009).
2. **Given** the same build launched without the argument, **When** the app runs, **Then** no grid
   is drawn and the surface is as before (FR-009).
3. **Given** a non-instrumented build, **When** the launch argument is passed, **Then** it has no
   effect: the grid is instrumented builds only (FR-009).

---

### User Story 4 - The hot path does not pay for the camera (Priority: P4)

A developer profiling the game after this feature sees the same frame discipline as before: the
camera is a plain value rebuilt each frame without allocating, and 011's check 25 still reports zero
allocations per frame on both platforms, with frame times within budget.

**Why this priority**: A gate rather than a feature (Principle III). A camera that follows the ship
runs in the hottest path there is — every frame.

**Independent Test**: Run the instrumented build on both platforms and read 011's check-25 report
and frame times before and after the change (SC-003).

**Acceptance Scenarios**:

1. **Given** the frame loop setting the camera centre every frame, **When** 011's check 25 runs on
   iOS and macOS, **Then** it reports zero allocations per frame, and frame times stay within
   budget (FR-010, SC-003).
2. **Given** any surface change while following the ship, **When** the camera is rebuilt from the
   new surface and the ship's position, **Then** it is a new value, never an in-place update, and
   building and mapping never allocate (FR-010).

### Edge Cases

- **Zero-area surface**: no camera exists for it, exactly as in 005 FR-008. The frame loop already
  skips drawing such a surface (001 FR-027a); a usable camera returns the moment the surface has
  area again.
- **Non-finite centre**: a centre that is not a finite point (NaN or infinity, from a corrupted
  blended pose) MUST give no camera at all, like an unusable surface (FR-005) — never a transform
  that maps everything to nowhere.
- **A tap between frames**: the player's finger lands after the frame was drawn but before the
  next; the order converts through the centre the last frame was drawn with, which is the world the
  player saw (FR-008). The world point may differ from the one the *next* frame would give; that is
  the intended behaviour.
- **Odd and fractional point sizes and resizes**: the camera keeps 005's exact arithmetic — the view
  centre is the centre of the whole surface, at 500.5 for a 1,001-point width — now offset by the
  centre. Resize while following and the ship stays centred; only the amount of world around it
  changes (FR-003).
- **Very large centres**: the ship can drift indefinitely (004, 005 FR-002). How far the centre is
  from the origin makes no difference beyond ordinary floating-point precision; the mappings hold
  for any finite centre.
- **Heading at any angle**: only the position centres the view; the view never rotates (FR-006),
  so a ship flying at 45 degrees keeps the grid at 0 degrees.
- **The debug grid and the frame budget**: the grid is built once and never grows with the surface
  or the distance flown (011's check-25 rules); the plan's design draws it with no geometry and no
  buffers at all, so nothing is built per frame in the first place (FR-009).

## Requirements *(mandatory)*

### Functional Requirements

**The centre**

- **FR-001**: The camera MUST take a world-space centre: a required parameter with no default, so
  every caller states which world point sits at the centre of the surface.
- **FR-002**: The view centre MUST remain the centre of the whole drawable surface — not the safe
  area (005 FR-003) — at one point per world unit (005 FR-001). With c = (cx, cy) the centre and
  w × h the surface's size in points (exactly, unrounded, per 005 FR-004):
  - world → view points: a world point (x, y) MUST map to (w/2 + x − cx, h/2 − (y − cy)), in points
    from the surface's top-left corner with +y down;
  - view points → world: a view position (vx, vy) MUST map to (cx + vx − w/2, cy + h/2 − vy);
  - world → normalised device coordinates (clip space): a world point (x, y) MUST map to
    ((x − cx) ÷ (w/2), (y − cy) ÷ (h/2)), so the surface's edges are at ±1.
- **FR-003**: The view → world mapping MUST be the inverse of the world → view mapping for any
  centre: any view position whose coordinates are both within ±10⁶ points, mapped to the world and
  back, MUST return within 1e-9 points, at backing scales 1, 2 and 3, including odd point sizes such
  as 1,001 × 667 (005 FR-005, FR-006).
- **FR-004**: With centre (0, 0) every mapping MUST reproduce the corresponding 005 result exactly:
  the feature extends the camera without changing it.
- **FR-005**: For a surface that is unusable (005 FR-008) or a centre that is not finite in either
  coordinate, the camera MUST NOT exist: asking for one MUST give "no camera", and nothing MUST ever
  divide by zero or propagate a non-finite offset into the hot path.

**Following the ship**

- **FR-006**: The camera MUST be hard-locked to its centre: no dead zone, no smoothing, no lead. The
  frame loop MUST set the centre every frame to the ship's blended position from SKY-12 (013),
  position only. The heading MUST NOT rotate the view; +x on screen stays world +x.
- **FR-007**: Everything drawn in the world — the ship sprite (SKY-27), and later the order overlay
  (SKY-30) and the planet (SKY-40) — MUST be placed through the same camera with the same centre,
  so with centre = ship position the sprite sits at the surface centre for any ship position.

**Input**

- **FR-008**: A tap (SKY-10) or click (SKY-11) MUST convert through the camera centre the last frame
  was drawn with: a tap at the surface centre orders the centre c, and a tap at view offset d from
  the centre orders (cx + dx, cy − dy).

**The debug world grid**

- **FR-009**: An instrumented-builds-only `--debug-world-grid` launch argument MUST draw a faint
  grid fixed to the world, so world movement is visible on screen. It MUST follow 011's check-25
  allocation rules: built once, no per-frame allocation, nothing that can grow with the surface or
  the distance flown. The argument, its parsing, the grid's render pipeline and its draw call MUST
  NOT exist in non-instrumented builds; the grid's fragment function stays in the shared shader
  library every build already compiles, unreachable without them. Without the argument nothing
  is drawn.

**Performance**

- **FR-010**: Setting the centre and mapping MUST NOT allocate memory: the camera stays a plain
  value rebuilt from the surface and the centre each frame rather than updated in place (005
  FR-007), and the frame loop's per-frame allocation count and frame times MUST NOT regress
  (011's check 25, SC-003).

### Key Entities

- **Camera**: 005's plain value of the surface's half-extents, plus the world-space centre the
  surface is centred on. Carried as the same coordinate types 005 chose; rebuilt, never mutated.
- **The frame's camera**: the camera the last frame was drawn with — the one input conversion must
  use, kept by the frame loop alongside the drawn frame.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: On iOS and macOS, the ship stays centred on the surface for a full flight in every
  direction, while the world (the debug grid) scrolls past it.
- **SC-002**: A tap or click made while the camera is moving puts the order at the world point under
  the finger: the log's `world=` matches the point under the input at the time of the frame the
  player saw.
- **SC-003**: 011's check 25 reports zero allocations per frame on both platforms, and frame times
  stay within the frame budget, measured before and after the change.
- **SC-004**: The project's single test command passes with no GPU and no running app: the centre
  mappings, the (0, 0) equivalence to 005, the non-finite-centre rule, the tap conversion and the
  grid argument's parsing are all covered.

## Assumptions

- The camera centre is the ship's blended position only (SKY-12, 013); heading never rotates the
  view, and no zoom exists yet (one unit stays one point; zoom is SKY-45).
- The planet stays fixed at world (0, 0) (SKY-40) and will draw through the same camera later; the
  background stays fixed to the screen (SKY-35); neither moves with the camera.
- The order overlay (SKY-30) only needs to draw through the same camera once it exists; this
  feature does not change it and does not block it.
- The debug grid is a temporary aid for verifying camera movement (and later tickets) in
  instrumented builds; it is not a gameplay element and will not reach Release players.
- A frame is always drawn before input is converted; the last drawn frame's centre is available to
  the input path without new locking or queueing.
