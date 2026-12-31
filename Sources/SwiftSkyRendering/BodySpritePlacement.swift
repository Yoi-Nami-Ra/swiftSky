import SwiftSkySimulation

/// Where a body's sprite is drawn for one body on one surface (024 FR-010, contracts C22–C24,
/// research R7).
///
/// A second pure placement, mirroring `ShipSpritePlacement`'s shape with two deliberate differences:
/// no heading — the quad is axis-aligned, the sprite's up is screen up (024 FR-010) — and a `size`
/// parameter where the ship's is pinned to `GameSpace.shipLength`. Generalizing the shipped,
/// tested `ShipSpritePlacement` would touch 007's guarantees for no ship-side gain (research R7, the
/// plan's Complexity Tracking).
///
/// Built per body per frame from the body's world position, through the frame's camera (023 FR-007,
/// contract C22). A plain value of doubles; building one allocates nothing (024 FR-017, contract
/// C24). The steps, in order:
///
/// 1. The camera maps the body's world position to view points (005 FR-004, 023 FR-002). No camera,
///    no placement (024 FR-013, contract C23) — the frame still presents.
/// 2. Those points, times the backing scale, are rounded to a whole surface pixel — 007 FR-006a's
///    precedent, which also keeps slow orbits from shimmering (contract C22).
/// 3. The corners are the centre ± half the body's size on both axes: an axis-aligned square of
///    `size` world units — one unit, one point (005 FR-001) — at every position, on every surface
///    and at every backing scale (contract C24).
struct BodySpritePlacement: Sendable, Equatable {
    /// The drawn centre, in whole surface pixels from the top-left corner, +y down.
    let centrePixels: Vector2

    /// The sprite's corners in surface pixels, +y down. Axis-aligned always: the image's top edge
    /// is the screen's top edge wherever the body lands.
    let topLeft: Vector2
    let topRight: Vector2
    let bottomLeft: Vector2
    let bottomRight: Vector2

    /// The surface's size in pixels, for the conversion to clip space.
    let surfaceWidthPixels: Double
    let surfaceHeightPixels: Double

    /// The placement for a body of `size` world units at `position` on `surface`, through the
    /// frame's `camera`, or `nil` when there is no camera (024 FR-013, contract C23). The camera
    /// carries the mapping (023 R5); the surface still carries the backing scale for the
    /// whole-pixel rounding and the pixel extents for the clip conversion, as for the ship.
    init?(position: Vector2, size: Double, camera: Camera?, surface: RenderSurface) {
        guard let camera else { return nil }
        let scale = surface.backingScale

        let view = camera.view(fromWorld: position)
        let centre = Vector2(x: (view.x * scale).rounded(), y: (view.y * scale).rounded())

        let half = size / 2 * camera.zoom * scale
        centrePixels = centre
        topLeft = Vector2(x: centre.x - half, y: centre.y - half)
        topRight = Vector2(x: centre.x + half, y: centre.y - half)
        bottomLeft = Vector2(x: centre.x - half, y: centre.y + half)
        bottomRight = Vector2(x: centre.x + half, y: centre.y + half)
        surfaceWidthPixels = Double(surface.widthPixels)
        surfaceHeightPixels = Double(surface.heightPixels)
    }

    /// A point in surface pixels (+y down) → clip space (edges at ±1, +y up).
    func clip(_ pixel: Vector2) -> Vector2 {
        Vector2(x: pixel.x / surfaceWidthPixels * 2 - 1, y: 1 - pixel.y / surfaceHeightPixels * 2)
    }

    /// The corners in clip space, in triangle-strip order: bottom-left, bottom-right, top-left,
    /// top-right. `swiftsky_sprite_vertex` gives them texture coordinates in the same order.
    var clipCorners: (Vector2, Vector2, Vector2, Vector2) {
        (clip(bottomLeft), clip(bottomRight), clip(topLeft), clip(topRight))
    }
}
