# Data Model: The Camera Follows the Ship

All values are plain, fixed-size and allocation-free. The only state kept between frames is
`lastDrawnCentre`, a private property of `FrameLoop`, written and read on the loop thread.

## Rendering layer (`SwiftSkyRendering`)

### `Camera` (changed, 005)

| Field | Type | Meaning |
|-------|------|---------|
| `halfWidth`, `halfHeight` | `Double` | Half the surface's size in points. Unchanged. |
| `centre` | `Vector2` (new) | The world point shown at the centre of the whole surface; finite on both axes. |

`init?(surface: RenderSurface, centre: Vector2)` returns `nil` when the surface has no area, the backing
scale is unusable, a half-extent is not normal (005 FR-008), or `centre` is not finite on either axis
(FR-005). `widthPoints` and `heightPoints` are unchanged. Equality compares all three fields.

Mappings (research R1), `w = 2·halfWidth`, `h = 2·halfHeight`, `(cx, cy) = centre`:

| Method | Result |
|--------|--------|
| `view(fromWorld: (x, y))` | `(halfWidth + (x − cx), halfHeight − (y − cy))` |
| `world(fromView: (vx, vy))` | `(cx + (vx − halfWidth), cy + (halfHeight − vy))` |
| `clip(fromWorld: (x, y))` | `((x − cx) ÷ halfWidth, (y − cy) ÷ halfHeight)` |

Rules: the centre maps to `(halfWidth, halfHeight)` in the view and to `(0, 0)` in clip space, exactly,
for every finite centre; with `centre == .zero` every result equals 005's; view → world → view is within
1e-9 points for coordinates and centres within ±10⁶.

### `ShipSpritePlacement` (changed, 007)

`init(position: Vector2, heading: Double, camera: Camera, surface: RenderSurface)`: no longer failable.
The `camera` must have been built from `surface`. The steps and the fields are unchanged; step 1 maps
`position` through the given camera. A ship drawn at the camera's centre has `centrePixels` equal to the
placement the same surface gave a ship at the origin before this feature.

### `OrderOverlay` (changed, 014)

`init?(state: SimulationState, shipPose: ShipPose, poseTick: UInt64, camera: Camera, surface:
RenderSurface)`: `nil` when there is no order, the phase is `.arrived`, or the path is empty (the
no-camera case is the caller's: it has no camera to pass). Every world point is mapped through `camera`;
the ship's placement is built with the same camera. Fields unchanged: `linePoints` (258 slots),
`lineCount`, `markerCentre`, `highlightCentre`, `scale`, the surface's pixel size.

With the camera centred on `shipPose.position`, `linePoints[0]` is the surface's centre in pixels.

### `WorldGrid` (new, `#if SWIFTSKY_INSTRUMENTATION`, `Debug/WorldGrid.swift`)

What one frame draws of the debug grid, from the camera, in the units the shader uses.

| Field | Type | Meaning |
|-------|------|---------|
| `phase` | `Vector2` | `centre.x.remainder(dividingBy: spacing)` and the same for y, each in [−50, 50], in `Double`. |
| `centrePixels` | `Vector2` | The surface's centre in pixels, unrounded: `(halfWidth × scale, halfHeight × scale)`. |
| `scale` | `Double` | The backing scale: pixels per point. |

`init(camera: Camera, surface: RenderSurface)`; non-failable. A vertical line at world x = `k × spacing`
is at view x = `halfWidth + (k × spacing − cx)`, and equally at `halfWidth − phase.x + m × spacing` for the
integer `m` that makes the two agree: that equality is what the tests check, for centres including 10⁶,
negative and fractional ones. Likewise for y with the sign of the view's y axis flipped.

### `WorldGridStyle` (new, same file)

Constants, like `OrderOverlayStyle`.

| Constant | Value |
|----------|-------|
| `spacing` | 100 world units |
| `lineWidth` | 1 pt |
| `colour` | sRGB grey 0.12, as linear premultiplied RGBA (≈ 0.0134 per component, alpha 1), converted once |

### `WorldGridUniforms` (new, `Debug/WorldGridPipeline.swift`)

Mirrors `swiftsky::GridUniforms` in `Shaders.metal`: 48 bytes.

| Offset | Field | Type | Meaning |
|--------|-------|------|---------|
| 0 | `centrePixels` | `SIMD2<Float>` | Surface centre, pixels |
| 8 | `phase` | `SIMD2<Float>` | From `WorldGrid.phase`, points |
| 16 | `pixelsPerPoint` | `Float` | `scale` |
| 20 | `spacing` | `Float` | points |
| 24 | `halfWidth` | `Float` | `lineWidth / 2 × scale`, pixels |
| 28 | `unused` | `Float` | padding, 0 |
| 32 | `colour` | `SIMD4<Float>` | `WorldGridStyle.colour` |

### `WorldGridPipeline` (new, same file)

One `any MTLRenderPipelineState`, built once in `Renderer.init` (instrumented builds): vertex function
`swiftsky_quad_vertex`, fragment function `swiftsky_grid_fragment`, `max` blending as the overlay's
(`OrderOverlayPipelines.pipeline`). Failure to build is a `RendererError` like the overlay's.

### `Renderer` (changed)

| Addition | Meaning |
|----------|---------|
| `render(…, cameraCentre: Vector2, …)` | Required, no default; the world point shown at the surface centre this frame. |
| `drawsWorldGrid: Bool` (instrumented builds only) | `false` by default; set once before the loop starts. |

Draw order in the one pass: background quad; **world grid** (switch on, camera present); order overlay;
ship; text.

## Platform layer (`SwiftSkyPlatform`)

### `FrameLoop.lastDrawnCentre` (new private property)

A `Vector2`: the camera centre of the last frame that was presented; before the first one, the ship's
starting position, `ShipPose(SimulationState().ship).position`. Set only in step 5, when `render` returned
`true`. Never reset: a hidden window, a resize and a skipped frame leave it alone (research R4).

### `MoveOrderRequest` (changed, 008)

`apply(to: inout SimulationState, on: RenderSurface, centre: Vector2) -> MoveOrderOutcome`. Builds
`Camera(surface:centre:)`; the outcomes are unchanged (`.ordered`, `.noCamera`, `.invalidDestination`).
The request's field, `viewPoint`, is unchanged.

### `OrderLogLine` (changed, 008, 010)

| Addition | Type | Meaning |
|----------|------|---------|
| `centre` | `Vector2` | The camera centre the order was converted with; on every outcome. |

`init(_ outcome:, viewPoint:, centre:, path:)`. Written by `Instrumentation.recordOrder` as
` centre=(x, y)` at the end of the line, applied and dropped alike (research R11).

### `DebugWorldGridOption` (new, `#if SWIFTSKY_INSTRUMENTATION`, `GameSurfaceView.swift`)

| Field | Type | Meaning |
|-------|------|---------|
| `argument` (static) | `String` | `"--debug-world-grid"` |
| `showsGrid` | `Bool` | `true` when the argument is present; independent of every other argument. |

### Per-frame data flow (`FrameLoop.drawFrame`)

```text
1  applyPendingEvents(): each order converts with  lastDrawnCentre  and the surface so far
…  3  clock, 3a overlay snapshot, 4 advance
4b shipPose = blended pose;   cameraCentre = shipPose.position
5  presented = renderer.render(state, shipPose, poseTick, cameraCentre, surface, drawable, now)
   if presented { lastDrawnCentre = cameraCentre }
6  recording and log lines
```

A frame that returns at step 2 (`.notRenderable`) leaves `lastDrawnCentre` alone.
