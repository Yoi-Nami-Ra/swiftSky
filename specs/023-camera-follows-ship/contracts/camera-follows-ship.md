# Contract: The Camera Follows the Ship

Internal contracts between the layers for 023. Clause numbers are referenced by tasks and tests. Shapes
are in [../data-model.md](../data-model.md), reasons in [../research.md](../research.md).

## C1 — `Camera` (rendering layer)

`public init?(surface: RenderSurface, centre: Vector2)`; `public let centre: Vector2`.

| # | Given | Then |
|---|-------|------|
| C1.1 | a surface with no area, an unusable backing scale, or a half-extent that is not normal | `nil`, as in 005 C1–C2a |
| C1.2 | a centre with a non-finite `x` or `y` (NaN, ±∞), on a good surface | `nil` (FR-005) |
| C1.3 | any finite centre `c` on a good surface | `view(fromWorld: c) == (halfWidth, halfHeight)` and `clip(fromWorld: c) == (0, 0)`, exactly |
| C1.4 | `centre == .zero` | every mapping equals what 005 C6–C9 state; every 005 test passes unchanged except for the added `centre: .zero` argument |
| C1.5 | any `world`, any finite centre | `view(fromWorld: world) == (halfWidth + (world.x − cx), halfHeight − (world.y − cy))`; likewise `world(fromView:)` and `clip(fromWorld:)` per the data model (FR-002) |
| C1.6 | a view position and a centre, each coordinate within ±10⁶, at backing scales 1, 2, 3 and odd surface sizes (such as 1,001 × 667 points) | `view(fromWorld: world(fromView: v))` is within 1e-9 of `v` per axis (FR-004) |
| C1.7 | two cameras on the same surface that differ only in `centre` | not equal |
| C1.7a | the same point size and the same centre at backing scales 1, 2 and 3 (exact pixel counts), or surfaces differing only in safe-area insets | equal cameras (005 C4, C5) |
| C1.8 | a world point one unit to the right of the centre | the view position is one point to the right of the surface centre, at every centre and scale (FR-006: no scaling, no turning) |
| C1.9 | any finite input below 10¹² in magnitude | a finite result (005 C10) |

Pure, allocation-free, deterministic.

## C2 — `ShipSpritePlacement.init(position:heading:camera:surface:)`

- Never fails. The camera must be built from `surface`.
- `centrePixels` is `camera.view(fromWorld: position)` times the backing scale, rounded to whole pixels
  (007 FR-006a), unchanged.
- For `position == camera.centre`, `centrePixels` equals the whole-pixel centre of a ship at the origin
  on the same surface under the old camera (SC-001), for every centre within ±10⁶ and for the surface
  sizes of 007's tests.
- The corners, the rotation and the clip conversion are unchanged (007 FR-007, FR-008).

## C3 — `OrderOverlay.init?(state:shipPose:poseTick:camera:surface:)`

- `nil` when there is no order, the phase is `.arrived`, or the planned path is empty (014 C2, without the
  camera case).
- Every world point (the drawn ship, the remaining path points, the destination) goes through `camera`,
  then × the backing scale; the highlight's centre is the sprite placement's, built with the same camera.
- With `camera.centre == shipPose.position`: `linePoints[0]` is the surface's centre in pixels;
  `highlightCentre` equals `ShipSpritePlacement(position:heading:camera:surface:).centrePixels`; the last
  line point equals `markerCentre`, which is the destination's view position × scale, unrounded
  (SC-002, 014 C2).
- Moving the camera centre by `d` moves every line point and the marker by `−d` in pixels (y flipped)
  and does not move `highlightCentre`'s offset from the line's first point (SC-002).

## C4 — `Renderer.render(state:shipPose:poseTick:cameraCentre:surface:drawable:timestamp:)`

- `cameraCentre` (new, required, no default): builds the frame's one `Camera`. When there is none the
  background is drawn and nothing of the world.
- Draw order in the one pass: background quad; world grid (only when `drawsWorldGrid` and a camera);
  order overlay; ship; text (FR-008, FR-012).
- Returns `true` only for a frame that was presented, as before; a skipped frame returns `false`.
- Allocation-free per frame; the grid's data goes through `setFragmentBytes` (48 bytes, under the 4 KB
  limit) and the pipeline is built in `init` (FR-014).

## C5 — `cameraCentre` and `lastDrawnCentre` in `FrameLoop`

- `cameraCentre = shipPose.position`, the pose from step 4b: the blended one, or the tick's under
  `--no-interpolation`; never `state.ship.position` (FR-007).
- `lastDrawnCentre`, a private property, starts at `ShipPose(SimulationState().ship).position`.
- Step 5 sets it to the frame's `cameraCentre` when `render` returned `true`, and only then: a skipped or
  not-renderable frame leaves it alone (FR-009).
- Step 1 (and the paused loop's drain) convert every order with it. Nothing outside `FrameLoop` sees it
  (FR-015, 001 FR-015).

## C6 — `MoveOrderRequest.apply(to:on:centre:)`

| # | Given | Then |
|---|-------|------|
| C6.1 | a tap at the surface's centre, any finite centre `c` | `.ordered(destination: c)` (SC-003) |
| C6.2 | a tap at an offset `(dx, dy)` right and below the surface's centre | destination `(cx + dx, cy − dy)`, within 1e-9 points (SC-003) |
| C6.3 | `centre == .zero` | the results 008's tests expect, unchanged |
| C6.4 | a surface with no camera, or a centre that is not finite | `.noCamera`; the state is unchanged (FR-010, 008 FR-006) |
| C6.5 | a view point that is not finite, or a world point `setOrder` rejects | `.invalidDestination`; the state is unchanged (008 FR-007) |
| C6.6 | the tap's position outside the surface | the world point that would be there, as before (005 FR-002) |

Pure, allocation-free. The iOS tap and the macOS click both reach it through `SurfaceEvent.moveOrderRequested`
and one `FrameLoop` code path (FR-009).

## C7 — The order log line

- Every `order …` line carries ` centre=(x, y)` last: `order view=(…) world=(…) predicted=(…) ticks=…
  points=… arrives=… centre=(…)` and `order dropped view=(…) reason=… centre=(…)` (FR-018).
- The centre is the one passed to `apply` for that order. `OrderLogLine` holds it as a `Vector2`.
- Written after the counted stretch, by the code that writes the line today (011).
- Existing field names, order and formatting up to `arrives=` are unchanged.

## C8 — The world grid

- Present only when `SWIFTSKY_INSTRUMENTATION` is set, and only when `--debug-world-grid` was given
  (FR-011, FR-013).
- Lines at every world x and y that is an integer multiple of 100, through the origin, over the whole
  surface at every size; 1 pt wide; exact positions, anti-aliased, not snapped (FR-011, FR-012).
- Colour: grey, at most sRGB 0.15 in every component; the plan's value is 0.12. Blended with `max`.
- `WorldGrid.phase` is the centre reduced modulo the spacing in `Double`; for every tested centre the
  line the shader would put at view x = `halfWidth − phase.x + m × spacing` is within 1e-4 points of the
  one `Camera.view(fromWorld:)` gives for world x = `k × spacing` (FR-016).
- Does not affect the simulation, the order overlay's colour in the strokes' interiors, or any frame
  statistic.

## C9 — Shaders

- `swiftsky_grid_fragment(RasterizerData, constant GridUniforms&)`, drawn with the existing
  `swiftsky_quad_vertex` and the quad's vertex buffer (a 4-vertex strip over the whole surface). With
  `q` the pixel position's offset from `centrePixels` in points (`(p − centrePixels) ÷ pixelsPerPoint`),
  `u = (q.x + phase.x, −q.y + phase.y)`: the distance to the nearest line on an axis is
  `|u − spacing × rint(u ÷ spacing)|` points; coverage is `clamp(halfWidth + 0.5 − d × pixelsPerPoint,
  0, 1)`; the result is `colour × max(coverageX, coverageY)`.
- `Shaders.metal` is compiled in every configuration (research R9); nothing in a build without
  `SWIFTSKY_INSTRUMENTATION` refers to this function by name.

## C10 — `--debug-world-grid`

- `DebugWorldGridOption(arguments:).showsGrid` is `true` exactly when the arguments contain
  `--debug-world-grid`; no other argument changes it, and it changes no other switch (FR-011).
- The string and the type exist only in instrumented builds (FR-013).

## C11 — `Scripts/verify.sh`

- The Release strings check also greps `debug-world-grid`; any hit fails it (FR-013).
- The instrumented-build check also requires `debug-world-grid` in the instrumented macOS executable,
  so the Release check cannot pass for the wrong reason.
- Neither inspects the shader library (research R9).

## C12 — Unchanged

The simulation, the autopilot, the planned path and the logic layer; the debug overlay, the background
and text (they belong to the screen); the order overlay's sizes, colour, visibility and drawing order
relative to the ship (014); the event queue and the frame loop's thread model; the platform's recognisers.
