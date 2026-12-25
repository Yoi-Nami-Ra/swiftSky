# Feature Specification: Central Planet and Off-Screen Arrow

**Feature Branch**: `034-central-planet-arrow` (spec number 034)
**Created**: 2026-12-25
**Status**: Draft
**Input**: SKY-40. Put a planet at the world origin as a fixed landmark the
ship flies around. When the camera has followed the ship far enough that the
planet is off screen, an arrow at the screen edge points back to it, so the
player never loses their bearings.

## Clarifications (settled by the ticket and the current code)

- The planet is a landmark only: no collision, no gravity, and the autopilot
  and path prediction ignore it; the ship flies over it.
- The art pipeline already exists: 024 (SKY-87's art) ships a byte-identical
  copy of `design/sprites/planet.png` in the rendering layer, `verify.sh`
  checks it, and `BodySprites` decodes it once at startup into a mipmapped
  texture, a missing image failing renderer initialisation. This feature
  reuses that texture rather than decoding a second copy.
- The launch system (024) already draws its bodies, star included, at and
  around the origin. The central planet is drawn after the bodies — above
  the background, below the order overlay and the ship — so the landmark the
  arrow points to is the one the player sees at the origin.
- `--no-bodies` (instrumented builds) hides the planet and its arrow with
  the bodies, keeping the uniformly black surface the 001–003 checks expect.
- No distance label.

## User Scenarios

1. Given the ship near the origin, when the frame is drawn, then the planet
   shows at the origin, 200 world units across, under the ship.
2. Given the ship flown far from the origin, when the planet's disc has
   fully left the screen, then an arrow on the screen edge points back to
   it, fully visible and clear of the safe area.
3. Given the ship flying back, when any part of the disc re-enters the
   screen, then the arrow disappears.

## Functional Requirements

- FR-001: The logic layer names the landmark: a world position (the origin)
  and a size (200 world units), as constants with no simulation state, so
  the autopilot, prediction, collision and gravity have nothing to consult.
- FR-002: The planet is drawn from `design/sprites/planet.png` through the
  existing body-sprite pipeline (byte-identical copy checked by
  `verify.sh`, decoded once, missing image a renderer-init failure), 200
  world units across, above the background and below the ship.
- FR-003: A Metal-drawn arrow is shown only while the planet's disc is
  entirely off screen. It sits on the screen edge, inset so it is fully
  visible and clear of the safe area, on the line from the screen centre to
  the planet, pointing along that line. Placement is pure maths (camera,
  planet position and size, surface), like `ShipSpritePlacement`.
- FR-004: The arrow is one triangle from a pipeline built once, drawn with
  stack values through `setVertexBytes`; no per-frame heap allocation.
- FR-005: Tests cover the arrow placement: no arrow while any part of the
  disc is on screen (including tangent); the eight directions; wide, tall
  and square surfaces at 1×, 2× and 3×; safe-area insets.

## Success Criteria

- SC-001: On iOS and macOS, flying away from the origin makes the planet
  leave the screen and the arrow appear on the right edge, and flying back
  makes the arrow disappear as the planet returns.
- SC-002: 011's check 25 still reports `allocs=0` on both platforms.
- SC-003: Frame times stay within budget.
