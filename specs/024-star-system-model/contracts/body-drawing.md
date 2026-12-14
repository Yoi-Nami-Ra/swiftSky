# Contract: Drawing the Bodies

**Feature**: `024-star-system-model` | **Modules**: `SwiftSkySimulation`, `SwiftSkyRendering`, `SwiftSkyPlatform`

How the bodies reach the renderer, how they are placed and drawn, and the `--no-bodies` switch. The
model and its data are in [star-system.md](./star-system.md); shapes in
[data-model.md](../data-model.md), reasons in [research.md](../research.md). This extends 001's
`contracts/frame-loop.md` (step 4d below joins its normative sequence, 023's precedent for step 4c).

## The frame hand-off (`DrawnBodies`, logic layer; `FrameLoop`, platform)

```swift
// SwiftSkySimulation
public struct DrawnBody: Sendable { let kind: BodyKind; let size: Double; let position: Vector2 }
public struct DrawnBodies: Sendable { /* count + InlineArray<16, DrawnBody>, hand-written Equatable */ }

// SwiftSkyPlatform — inside the counted frame, after step 4c
let bodies = launchSystem?.drawnBodies(atTick: state.tickCount) ?? .empty   // step 4d (NEW)
renderer.render(…, camera: camera, bodies: bodies, …)                        // step 5 (CHANGED)
```

| # | Guarantee |
|---|-----------|
| C17 | `DrawnBodies` carries one `DrawnBody` per body of the drawn system — kind, size and world position at the frame's **last completed tick** (`state.tickCount`, the tick the `--no-interpolation` ship pose uses, 013) — in the system's data order, at most 16. The renderer receives it as a value and never computes orbits, ids or names (FR-009). |
| C18 | Bodies are drawn at their tick positions, not interpolated — 013 stays the ship's alone; orbit motion is per-tick and slow, so nothing interpolates between ticks (spec Clarifications). |
| C19 | Building `DrawnBodies` per frame allocates nothing: fixed-capacity inline storage (the `CargoHold`/`PlannedPath` storage precedent), ~600 bytes of stack, six `cos`/`sin` calls for the launch system's three orbits. An absent or failed-to-load system is the empty value — nothing drawn (FR-008, FR-017). |
| C20 | `launchSystem` (the file's first system) is loaded once by the platform layer's setup, handed through `FrameLoop.Setup`, stored immutable on the loop thread, and never reloaded (FR-008, R4). |
| C21 | `Renderer.render` gains `bodies: DrawnBodies` after `camera`; a `nil` camera draws no bodies, like every other world content (023 contract C15) — the frame still presents. |

## Placement (`BodySpritePlacement`, rendering layer)

```swift
struct BodySpritePlacement: Sendable, Equatable {
    init?(position: Vector2, size: Double, camera: Camera?, surface: RenderSurface)
    // centrePixels, four corners in surface pixels, clip conversion — ShipSpritePlacement's shape
}
```

| # | Given | Then |
|---|-------|------|
| C22 | a body at world position p with size s, a camera with centre c, a usable surface | an axis-aligned square of s world units on screen (one unit, one point, 005 FR-001), centred on the camera's view position for p (005 FR-004 with 023's centre), its centre snapped to a whole surface pixel (007 FR-006a's precedent — slow orbits do not shimmer), never rotated: the sprite's up is screen up (FR-010) |
| C23 | `camera == nil` | `nil` placement — no body drawn, the frame still presents (FR-013, 023 C15) |
| C24 | any position, any size (60…600 units), backing scales 1, 2, 3, odd surface sizes | a square of exactly the size in points at 1×, at every position; building it allocates nothing (FR-017) |

## Drawing (`BodySprites` + the ship's pipeline, rendering layer)

| # | Given | Then |
|---|-------|------|
| C25 | every frame, every build (Release included) | each drawn body is drawn with its kind's sprite — `star.png`, `planet.png`, `station.png`, SKY-87's art, byte-identical copies of `design/sprites/` shipped in the rendering layer's resources and checked by `verify.sh` (FR-011) — through the **ship's** sprite pipeline and vertex shader, a 32-byte `setVertexBytes` of the corners, one texture bind, one 4-vertex draw per body; data order decides overdraw: a later body over an earlier one (FR-010) |
| C26 | the frame's draw order | background (001) → debug grid (023, instrumented) → **bodies** → order overlay (014) → ship (007) → text (002/003) — bodies above the background and below the ship, the overlay's marker, ring and path on top of bodies (FR-010, spec Clarifications) |
| C27 | renderer setup | the three textures (1,024 × 1,024, `rgba8Unorm_srgb`, full mip chains) are built once through the texture-creation helper shared with the ship, sampled smoothly by the fragment function's trilinear sampler (FR-011, 007 FR-010); **no new pipeline state, no new shader function exists** |
| C28 | a body image missing, undecodable, or not 1,024 × 1,024 | renderer initialisation fails with `RendererError.bodyImageUnavailable(reason:)` — the failure notice (001 FR-024) names the image, the diagnostic (001 FR-026) carries `body_image_unavailable` (FR-012) |
| C29 | bodies on screen, any surface, any distance flown, 011's check 25 running | zero app allocations per frame: everything per body is created at setup, the per-frame cost is placement arithmetic and encoder calls (FR-017, SC-004) |

## `--no-bodies` (instrumented builds only)

```swift
// SwiftSkyRendering, under SWIFTSKY_INSTRUMENTATION
renderer.drawsBodies: Bool            // true by default; set once before the loop starts

// SwiftSkyPlatform, under SWIFTSKY_INSTRUMENTATION
DebugBodiesOption(arguments:).hidesBodies   // true only for "--no-bodies"
```

| # | Given | Then |
|---|-------|------|
| C30 | an instrumented build launched with `--no-bodies` | no body is drawn; the surface is otherwise unchanged. With `--no-ship --no-debug-overlay --no-bodies` the surface is the uniformly black one 001's and 002's visible-output checks expect (FR-016) |
| C31 | the same build launched without the argument | bodies are drawn (the default) |
| C32 | a non-instrumented build (plain Release), with or without the argument | neither the flag, the parsing, nor the string `--no-bodies` exists; bodies are always drawn (FR-016; 007 FR-015's rules, covered by `verify.sh`'s existing Release-instrumentation check) |

## No interaction (unchanged paths)

| # | Given | Then |
|---|-------|------|
| C33 | any body under the ship, under a tap or a click, under an order's destination | nothing changes: no gravity, no collision, no input interception — the ship flies over bodies, orders land on world points through the last drawn camera exactly as in 023, the autopilot and planned path are untouched (FR-014; 004, 005 FR-002, 006, 008, 009 all unchanged) |
