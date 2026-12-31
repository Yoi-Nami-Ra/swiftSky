import SwiftSkySimulation

/// Where the off-screen arrow to the central target sits on one surface, or
/// `nil` while any part of the target's disc is on screen (034 FR-003, SKY-40).
///
/// Pure maths in the `ShipSpritePlacement` shape: the camera maps the target's
/// world position to view points (005 FR-004, 023 FR-002), and everything after
/// that is geometry on the surface. A plain value of doubles; building one
/// allocates nothing, so the draw path stays at zero allocations (011 check 25).
///
/// The steps, in order:
///
/// 1. The target's disc — centre at its view position, radius half its size in
///    points (one world unit is one point, 005 FR-001) — is tested against the
///    surface rectangle. If the disc touches or crosses the rectangle, there is
///    no arrow: the player can see the target itself.
/// 2. Otherwise the arrow's centre is where the ray from the surface centre to
///    the target crosses the inset rectangle: the surface shrunk by the safe
///    area, then by the arrow's reach plus a margin. The whole arrow therefore
///    sits inside the safe area, on the line from the centre to the target.
/// 3. The arrow is a triangle: its tip half a length from the centre along
///    that line, pointing at the target, and its base corners half a width
///    either side of the tail. Vertices are in surface pixels, +y down, like
///    every other placement; the centre is not snapped to a whole pixel, so
///    the arrow glides along the edge as the ship moves instead of stepping.
struct OffScreenArrowPlacement: Sendable, Equatable {
    /// The arrow's length along its direction, points.
    static let lengthPoints: Double = 30

    /// The arrow's width across its base, points.
    static let widthPoints: Double = 22

    /// Clear space kept between the arrow and the safe area's edge, points.
    static let edgeInsetPoints: Double = 10

    /// The arrow's centre, in surface pixels from the top-left corner, +y down.
    let centrePixels: Vector2

    /// The unit direction from the surface centre toward the target, in view
    /// coordinates (+y down): the way the arrow points.
    let direction: Vector2

    /// The triangle's vertices in surface pixels, +y down: the tip, then the
    /// two base corners. The tip is the vertex nearest the target.
    let tipPixels: Vector2
    let baseLeftPixels: Vector2
    let baseRightPixels: Vector2

    /// The surface's size in pixels, for the conversion to clip space.
    let surfaceWidthPixels: Double
    let surfaceHeightPixels: Double

    /// The placement for a target of `size` world units at `position` on
    /// `surface`, through the frame's `camera`, or `nil` when there is no
    /// camera, the inputs are unusable, or any part of the target's disc is
    /// on screen (034 FR-003).
    init?(targetPosition position: Vector2, size: Double, camera: Camera?, surface: RenderSurface) {
        guard let camera, surface.isRenderable else { return nil }
        let scale = surface.backingScale
        guard scale.isFinite, scale > 0, size.isFinite, size > 0,
            position.x.isFinite, position.y.isFinite
        else { return nil }

        let width = camera.widthPoints
        let height = camera.heightPoints
        let view = camera.view(fromWorld: position)
        guard view.x.isFinite, view.y.isFinite else { return nil }

        // The disc against the surface rectangle: the closest point of the
        // rectangle to the disc's centre, compared with the radius. Touching
        // counts as on screen, so the arrow appears only once the disc has
        // fully left.
        let radius = size / 2 * camera.zoom
        let closestX = min(max(view.x, 0), width)
        let closestY = min(max(view.y, 0), height)
        let discDX = view.x - closestX
        let discDY = view.y - closestY
        guard discDX * discDX + discDY * discDY > radius * radius else { return nil }

        // The direction from the surface centre to the target. It cannot be
        // zero here — a target centred on the surface has its disc on screen —
        // but the guard keeps the maths total.
        let centre = Vector2(x: width / 2, y: height / 2)
        let delta = Vector2(x: view.x - centre.x, y: view.y - centre.y)
        let deltaLength = (delta.x * delta.x + delta.y * delta.y).squareRoot()
        guard deltaLength > 0, deltaLength.isFinite else { return nil }
        let direction = Vector2(x: delta.x / deltaLength, y: delta.y / deltaLength)

        // The inset rectangle the arrow's centre travels on: safe area first,
        // then the arrow's reach (half its length, its farthest vertex) plus
        // the margin, so no vertex crosses into the safe area's inset. A
        // surface too small for the insets collapses an axis to its midpoint
        // rather than inverting the rectangle.
        let insets = surface.safeAreaInsets
        // The farthest vertex from the centre is a base corner, half a length
        // back and half a width across; the reach is that distance plus the
        // margin, so the margin is real clear space on every side.
        let halfLength = Self.lengthPoints / 2
        let halfWidth = Self.widthPoints / 2
        let vertexReach = (halfLength * halfLength + halfWidth * halfWidth).squareRoot()
        let reach = vertexReach + Self.edgeInsetPoints
        var lowX = Self.usable(insets.left) + reach
        var highX = width - Self.usable(insets.right) - reach
        var lowY = Self.usable(insets.top) + reach
        var highY = height - Self.usable(insets.bottom) - reach
        if lowX > highX { let mid = (lowX + highX) / 2; lowX = mid; highX = mid }
        if lowY > highY { let mid = (lowY + highY) / 2; lowY = mid; highY = mid }

        // Where the centre→target ray leaves the inset rectangle: the smaller
        // of the two axis crossings, never behind the centre.
        var travel = Double.infinity
        if direction.x > 0 {
            travel = min(travel, (highX - centre.x) / direction.x)
        } else if direction.x < 0 {
            travel = min(travel, (lowX - centre.x) / direction.x)
        }
        if direction.y > 0 {
            travel = min(travel, (highY - centre.y) / direction.y)
        } else if direction.y < 0 {
            travel = min(travel, (lowY - centre.y) / direction.y)
        }
        guard travel.isFinite else { return nil }
        travel = max(travel, 0)

        let arrowCentre = Vector2(
            x: centre.x + direction.x * travel,
            y: centre.y + direction.y * travel
        )
        let across = Vector2(x: -direction.y, y: direction.x)
        let tail = Vector2(
            x: arrowCentre.x - direction.x * halfLength,
            y: arrowCentre.y - direction.y * halfLength
        )

        centrePixels = arrowCentre * scale
        self.direction = direction
        tipPixels = Vector2(
            x: arrowCentre.x + direction.x * halfLength,
            y: arrowCentre.y + direction.y * halfLength
        ) * scale
        baseLeftPixels = Vector2(
            x: tail.x + across.x * halfWidth,
            y: tail.y + across.y * halfWidth
        ) * scale
        baseRightPixels = Vector2(
            x: tail.x - across.x * halfWidth,
            y: tail.y - across.y * halfWidth
        ) * scale
        surfaceWidthPixels = Double(surface.widthPixels)
        surfaceHeightPixels = Double(surface.heightPixels)
    }

    /// A safe-area inset as a usable margin: negative or non-finite values
    /// count as no inset, so a platform quirk cannot push the arrow off screen.
    private static func usable(_ inset: Double) -> Double {
        inset.isFinite ? max(inset, 0) : 0
    }
}
