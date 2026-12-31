# Implementation Plan: Off-Screen Arrow to the Central Star (034, SKY-40)

**Constitution**: v1.1.0 — placement maths is pure rendering-layer value
code with headless tests (Principle II); the pipeline/shader are visual and
verified manually. One pipeline built once, one triangle, stack values
through `setVertexBytes` — no hot-path allocation (Principle III). No
general landmark/indicator abstraction (Principle V). 024 FR-015 is
honoured: no standalone landmark planet; the arrow aims at the current
system's star.

## Design

- `OffScreenArrowPlacement` (rendering): pure placement. The disc (centre
  from the camera, radius half the star's size in points) is tested against
  the surface rectangle; touching counts as on screen. Otherwise the
  arrow's centre is where the surface-centre→star ray crosses the rectangle
  inset by the safe area plus the arrow's vertex reach and a margin, so
  every vertex is inside the safe area. Vertices in surface pixels, centre
  unsnapped so the arrow glides.
- `Renderer.encodeOffScreenArrow`: finds the frame's one `.star` body in
  `DrawnBodies` (024) and places the arrow from its position and size, so
  jumps to other systems re-aim it with no extra state. `--no-bodies`
  hides it with the bodies.
- `OffScreenArrow` (rendering) + `swiftsky_arrow_vertex` /
  `swiftsky_arrow_fragment` (Shaders.metal): one pipeline, warm amber
  (linear, premultiplied, the `OrderOverlayStyle` precedent) blended
  "over", one 3-vertex draw, after the ship and under the jump fade and
  text. No distance label.
- `.tickets/40.yaml` is updated to the post-024 scope (arrow to the star);
  status stays `ready`, `done` at merge. `CLAUDE.md`: 034 joins
  built-so-far and key locations, and `--no-bodies` now names the arrow;
  `.specify/feature.json` points at 034. No `verify.sh` change.

## Verification

Headless: rendering suite for the placement (disc visibility incl.
tangent, eight directions × wide/tall/square × 1×/2×/3× with
collinearity, safe area). CI runs `verify.sh`. Manual: fly away and back
on iOS and macOS, arrow on the right edge both ways; `allocs=0` (011
check 25) and frame budget on both platforms.
