# Contract: Camera (extended)

**Feature**: `023-camera-follows-ship` | **Module**: `SwiftSkyRendering`

The public surface this feature changes, for the renderer, the frame loop (SKY-42) and the input
path (SKY-10, SKY-11). The frame-loop hand-off and the debug grid are in
[frame-camera.md](./frame-camera.md); shapes in [data-model.md](../data-model.md), reasons in
[research.md](../research.md).

## `public struct Camera: Sendable, Equatable`

```swift
public init?(surface: RenderSurface, centre: Vector2)   // the only initialiser — no default

public let halfWidth: Double       // points
public let halfHeight: Double      // points
public let centre: Vector2         // world units
public var widthPoints: Double { get }
public var heightPoints: Double { get }

/// World point → view position (points from the top-left, +y down).
public func view(fromWorld world: Vector2) -> Vector2

/// View position → world point.
public func world(fromView view: Vector2) -> Vector2

/// World point → normalised device coordinates (edges at ±1, +y up).
public func clip(fromWorld world: Vector2) -> Vector2
```

### Guarantees

| # | Given | Then |
|---|-------|------|
| C1 | a surface with zero width or zero height, or a backing scale that is `0`, negative, `.nan` or `±.infinity`, or one whose half-extent overflows or underflows | `init?` returns `nil` — as in 005 |
| C2 | a centre that is `.nan` or `±.infinity` in **either** coordinate | `init?` returns `nil` (FR-005); nothing ever propagates a non-finite offset |
| C3 | any other surface and a finite centre | a camera with the 005 half-extents and `centre` stored as given |
| C4 | two surfaces differing only in `safeAreaInsets` | equal cameras — the view centre is the whole surface, never the safe area (FR-002) |
| C5 | the same point size at backing scales 1, 2, 3 (exact pixel counts) | equal cameras — as in 005 |
| C6 | the world point `centre` | `view(fromWorld:)` returns `(halfWidth, halfHeight)`, the centre of the whole surface, and `clip(fromWorld:)` returns `(0, 0)` (FR-002) |
| C7 | the world points `centre + (halfWidth, −halfHeight)` and `centre + (−halfWidth, halfHeight)` | `view(fromWorld:)` returns `(widthPoints, heightPoints)` and `(0, 0)` — world +y is up while view +y is down, so the world corner above and left of the centre lands at the view origin, and the one below and right at the view's far corner |
| C8 | the world points `centre ± (halfWidth, halfHeight)` | `clip(fromWorld:)` returns exactly `(±1, ±1)` per axis — division, not a reciprocal, as in 005 |
| C9 | any view position `v` with both coordinates within ±10⁶ points, any finite centre | `view(fromWorld: world(fromView: v))` is within 1e-9 of `v` per axis, at backing scales 1, 2 and 3, including odd point sizes such as 1,001 × 667 (FR-003) |
| C10 | `centre == .zero` | every mapping returns the 005 result **bit for bit**: the same camera maps every input identically to 005's (FR-004) — and `Camera(surface:centre: .zero)` equals the camera 005's tests expected |
| C11 | any finite input and finite centre, on or off the surface, below 10¹² in magnitude | a finite result; no clamping — as in 005 C10 |
| C12 | a non-finite input | a non-finite result, passed through — as in 005 C11 |
| C13 | any two calls with the same arguments | equal results; building, mapping and copying never allocate (FR-010) — a struct of four `Double`s, rebuilt rather than mutated (005 FR-007) |

### Callers after this feature

- `FrameLoop` builds the frame's camera once per frame (frame-camera.md, C14–C16).
- `ShipSpritePlacement(position:heading:camera:surface:)` and
  `OrderOverlay(state:shipPose:poseTick:camera:surface:)` take the camera they are handed; `nil`
  camera → `nil` placement → nothing drawn, the frame still presents (007 FR-012's precedent).
- `MoveOrderRequest.apply(to:camera:)` converts through it (frame-camera.md, C17).
