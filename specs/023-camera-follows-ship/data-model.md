# Data Model: Camera Follows the Ship

**Feature**: `023-camera-follows-ship` | **Date**: 2026-12-13 | **Spec**: [spec.md](./spec.md)

All values are `Sendable` structs or caseless enums. No state changes over time except the one the
feature exists to make: the camera the frame loop builds each frame, and the last drawn frame's
camera it keeps. Shapes and guarantees are in [contracts/camera.md](./contracts/camera.md) and
[contracts/frame-camera.md](./contracts/frame-camera.md); reasons in [research.md](./research.md).

## Spaces

Unchanged from 005: world (+x right, +y up, 1 unit = 1 point), view (points from the surface's
top-left, +y down), clip (normalised device coordinates, edges at ±1, +y up) — all carried as
`Vector2`. The centre moves *which world point* sits at the surface centre; it does not move, scale
or rotate the spaces themselves (FR-006: the heading never rotates the view).

## Camera (extended)

The mapping between the world and one drawable surface, now centred on a world point
(spec FR-001…FR-005).

| Field | Type | Meaning | Invariant |
|-------|------|---------|-----------|
| `halfWidth` | `Double` (let) | w/2, half the surface width in points | normal, > 0 (unchanged) |
| `halfHeight` | `Double` (let) | h/2, half the surface height in points | normal, > 0 (unchanged) |
| `centre` | `Vector2` (let) | the world point that sits at the centre of the whole surface | finite in both coordinates |
| `widthPoints` / `heightPoints` | `Double` (computed) | `2 × halfWidth` / `2 × halfHeight` | — |

**Construction**: `init?(surface: RenderSurface, centre: Vector2)` — the only initialiser (the 005
signature is gone; the centre has no default, FR-001).

- `nil` for every reason 005 FR-008 had (zero area, a backing scale that is not finite and positive,
  a half-extent that is not a normal number) **plus** a centre that is NaN or ±∞ in either
  coordinate (FR-005).
- Otherwise the half-extents as in 005, and `centre` stored as given. `safeAreaInsets` is still not
  read; the view centre is still the centre of the **whole** surface (FR-002).

**Mappings** (non-mutating, allocation-free), with c = (cx, cy):

| Mapping | Formula | Spec |
|---------|---------|------|
| world → view | (halfWidth + x − cx, halfHeight − (y − cy)) | FR-002 |
| view → world | (cx + vx − halfWidth, cy + halfHeight − vy) | FR-002, FR-003 |
| world → clip | ((x − cx) ÷ halfWidth, (y − cy) ÷ halfHeight) | FR-002 |

With c = (0, 0) every formula reduces to the 005 one bit for bit (research R2), so FR-004's
equivalence is structural.

**Lifecycle**: none, as in 005. A surface change means a new camera; so now does a centre change —
which is every frame (FR-010: rebuilt, never updated in place).

## The frame's camera (new, platform layer)

The camera the last frame was **drawn** with — the one input conversion must use (spec Key Entities).

| Field | Type | Meaning | Invariant |
|-------|------|---------|-----------|
| `FrameLoop.lastDrawnCamera` | `Camera?` (private var) | the camera of the most recent **presented** frame; `nil` until then | touched only on the loop thread (write in step 5, read in step 1) — no lock, queue or atomic |

**Per-frame state transitions** (all on the loop thread, inside the FR-031 frame boundary):

```text
step 1  applyPendingEvents:      a move order converts through lastDrawnCamera
step 2  guard surface.isRenderable
step 4  advance the simulation (unchanged)
step 4b shipPose = blended(previousPose, tickPose, tickFraction)   (unchanged, 013)
step 4c camera = Camera(surface: surface, centre: shipPose.position)   (NEW — hard-locked,
        position only; nil only for a non-finite blended position, which cannot happen in practice)
step 5  presented = renderer.render(…, camera: camera, …)
        if presented { lastDrawnCamera = camera }                      (NEW)
```

A frame the renderer skipped was not drawn; `lastDrawnCamera` keeps the previous frame's camera,
which is the world the player is still looking at (research R4). 001's
`contracts/frame-loop.md` gains the blended-pose step (4b, 013 — never yet recorded there), step 4c
and this rule.

## MoveOrderRequest (changed)

`apply` converts through the frame's camera instead of building one from the surface:

```swift
func apply(to state: inout SimulationState, camera: Camera?) -> MoveOrderOutcome
```

The `on surface:` parameter is gone — the camera value *is* the drawn frame's surface and centre
(research R6). `MoveOrderOutcome` is unchanged: `.ordered(destination:)`, `.noCamera` (now: no
frame has been drawn with a camera, or the drawn frame had none), `.invalidDestination`.

## ShipSpritePlacement and OrderOverlay (changed)

Both take the camera they are handed instead of building their own:

- `ShipSpritePlacement(position:heading:camera:surface:)` — `nil` when the camera is `nil`; uses
  `camera.view(fromWorld:)` for the centre, the surface for the backing scale and the clip
  conversion, exactly as before otherwise.
- `OrderOverlay(state:shipPose:poseTick:camera:surface:)` — `nil` when anything it already guarded
  on is missing, now including the camera.

With centre = ship position, the sprite's centre lands on the surface centre for any ship position
(FR-007) — the feature's visible promise, tested rather than hoped for.

## DebugWorldGrid (new, rendering layer, instrumented builds only)

The world-fixed grid's style, pipeline and encode call (FR-009). Exists only under
`SWIFTSKY_INSTRUMENTATION`; in every other build the type, the pipeline, the draw call and the
argument do not exist — the fragment function stays in the shared metallib for every build,
unreachable without them (plan, Complexity Tracking).

| Member | Value / shape | Meaning |
|--------|---------------|---------|
| `spacingWorldUnits` | `100` | lines at world multiples of 100; (0, 0) on a crossing |
| `colour` | sRGB (0.55, 0.55, 0.60) at 25 % strength, converted once to linear premultiplied | faint grey, like `OrderOverlayStyle.colour` converts (014) |
| pipeline | one render pipeline: `swiftsky_quad_vertex` + `swiftsky_debug_grid_fragment`, built once in `Renderer.init`; a failure is a `RendererError` | no geometry, no buffers, no capacity |
| uniforms per frame | world point at surface pixel (0, 0); world units per pixel (`1 / backingScale`); spacing — 16 bytes via `setFragmentBytes` | the fragment shader draws 1-px `fwidth`-antialiased lines where the pixel's world point is within half a pixel of a multiple of the spacing |
| `Renderer.drawsWorldGrid` | `Bool`, `false` by default, set once before the loop starts | `true` only with `--debug-world-grid` |

Draw order per frame: background, **grid**, order overlay, ship, text — the aid under the gameplay
elements (research R7).

## DebugWorldGridOption (new, platform layer, instrumented builds only)

One flag, parsed where the other debug launch arguments are (research R9):

| Member | Value | Meaning |
|--------|-------|---------|
| `argument` | `"--debug-world-grid"` | double-dash, like every debug argument |
| `draws` | `Bool` | `arguments.contains(argument)` |

Parsed in `GameSurfaceView.buildSetup()`; `renderer.drawsWorldGrid = option.draws`. In plain
Release the type and the string do not exist.

## Unchanged

- `RenderSurface`, `SurfaceInsets`, `FullscreenQuad`, `ShipSprite` (rendering): read, not changed.
- `Vector2`, `ShipPose`, `Simulation`, `TimeAccumulator`, `SimulationState` (logic layer):
  completely unchanged — the feature adds no logic-layer file or field.
- `SurfaceEvent`, `ClickPosition`, the tap/click posting paths: unchanged; a request still carries
  a view position and is converted in the loop.
- `Scripts/verify.sh`, `Scripts/build-instrumented.sh`, `Package.swift`: unchanged.
