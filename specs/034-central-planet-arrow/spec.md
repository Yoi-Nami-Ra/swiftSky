# Feature Specification: Off-Screen Arrow to the Central Star

**Feature Branch**: `034-central-planet-arrow` (spec number 034)
**Created**: 2026-12-25
**Status**: Draft
**Input**: SKY-40. When the camera has followed the ship far enough that
the current system's star is off screen, an arrow at the screen edge points
back to it, so the player never loses their bearings.

## Clarifications (settled by the ticket, 024 and review)

- SKY-40 originally put a landmark planet at the world origin. 024 FR-015
  superseded that before it was built: no standalone landmark planet MUST
  exist, and the bundled system's star, fixed at the origin in the launch
  system, is the landmark. This feature is the remaining scope: the arrow,
  aimed at the current system's star using its own size, so it follows
  jumps to other systems and appears/disappears by the star's disc.
- The star is already drawn above the background and below the ship
  through 024's body-sprite pipeline (byte-identical copy of
  `design/sprites/star.png` checked by `verify.sh`, decoded once, missing
  image a renderer-init failure). Nothing new is drawn but the arrow.
- The star has no collision and no gravity, and the autopilot and path
  prediction ignore it (024 FR-014); the ship flies over it.
- `--no-bodies` (instrumented builds) hides the arrow with the bodies,
  keeping the uniformly black surface the 001–003 checks expect.
- No distance label.

## User Scenarios

1. Given the ship near the origin, when the frame is drawn, then the star
   shows at the origin under the ship and no arrow shows.
2. Given the ship flown far from the origin, when the star's disc has
   fully left the screen, then an arrow on the screen edge points back to
   it, fully visible and clear of the safe area.
3. Given the ship flying back, when any part of the disc re-enters the
   screen, then the arrow disappears.
4. Given a jump to another system, then the arrow aims at that system's
   star, at that star's size.

## Functional Requirements

- FR-001: A Metal-drawn arrow is shown only while the current system's
  star's disc is entirely off screen. It sits on the screen edge, inset so
  it is fully visible and clear of the safe area, on the line from the
  screen centre to the star, pointing along that line. Placement is pure
  maths (camera, star position and size, surface), like
  `ShipSpritePlacement`. The star is read from the frame's drawn bodies
  (the one `.star` body, 024), so no logic-layer state is added.
- FR-002: The arrow is one triangle from a pipeline built once, drawn with
  stack values through `setVertexBytes`; no per-frame heap allocation.
- FR-003: Tests cover the arrow placement: no arrow while any part of the
  disc is on screen (including tangent); the eight directions on wide,
  tall and square surfaces at 1×, 2× and 3×, asserting the centre is
  collinear with the surface centre and the star; safe-area insets.

## Success Criteria

- SC-001: On iOS and macOS, flying away from the origin makes the star
  leave the screen and the arrow appear on the right edge, and flying back
  makes the arrow disappear as the star returns.
- SC-002: 011's check 25 still reports `allocs=0` on both platforms.
- SC-003: Frame times stay within budget.
