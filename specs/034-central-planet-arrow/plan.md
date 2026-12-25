# Implementation Plan: Central Planet and Off-Screen Arrow (034, SKY-40)

**Constitution**: v1.1.0 — the landmark constants are simulation-layer
values with a headless test (Principle II); placement maths is pure
rendering-layer value code, also tested; the pipeline/shader are visual and
verified manually. One pipeline built once, one triangle, stack values
through `setVertexBytes` — no hot-path allocation (Principle III). No
general landmark/indicator abstraction (Principle V).

## Design

- `CentralPlanet` (simulation): `position` (`.zero`) and `size` (200) as
  constants. Not part of `SimulationState`, so the tick, autopilot,
  prediction and save format are untouched.
- Planet drawing (rendering): `BodySprites.encodePlanet` draws the planet
  texture 024 already decodes once, through `BodySpritePlacement`, in
  `Renderer` after the bodies and before the order overlay and ship.
  `--no-bodies` hides it with the bodies.
- `OffScreenArrowPlacement` (rendering): pure placement. The disc
  (centre from the camera, radius half the size in points) is tested
  against the surface rectangle; touching counts as on screen. Otherwise
  the arrow's centre is where the surface-centre→planet ray crosses the
  rectangle inset by the safe area plus the arrow's reach and a margin, so
  every vertex is inside the safe area. Vertices in surface pixels, centre
  unsnapped so the arrow glides.
- `OffScreenArrow` (rendering) + `swiftsky_arrow_vertex` /
  `swiftsky_arrow_fragment` (Shaders.metal): one pipeline, premultiplied
  amber blended "over", one 3-vertex draw, drawn after the ship and under
  the jump fade and text. No distance label.
- `CLAUDE.md`: 034 joins built-so-far and key locations; `.specify/feature.json`
  points at 034. No `verify.sh` change: the planet copy check is 024's.

## Verification

Headless: simulation suite for the landmark values; rendering suite for the
placement (disc visibility incl. tangent, eight directions, wide/tall/square
at 1×/2×/3×, safe area). CI runs `verify.sh`. Manual: fly away and back on
iOS and macOS, arrow on the right edge both ways; `allocs=0` (011 check 25)
and frame budget on both platforms.
