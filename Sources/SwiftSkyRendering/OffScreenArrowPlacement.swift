import SwiftSkySimulation

/// Where one off-screen indicator sits on one surface, or `nil` while any drawn
/// part of its body is on screen (034 FR-003, SKY-40; generalised to every body
/// by SKY-44's radar layer, `RadarPlacement`).
///
/// Pure maths in the `ShipSpritePlacement` shape: the camera maps the target's
/// world position to view points (005 FR-004, 023 FR-002), and everything after
/// that is geometry on the surface. A plain value of doubles; building one
/// allocates nothing, so the draw path stays at zero allocations (011 check 25).
///
/// The steps, in order:
///
/// 1. The disc the body's picture fills — centre at its view position, radius
///    half its size times the camera's zoom times `solidFraction` — is tested
///    against the surface rectangle. If it touches or crosses the rectangle,
///    there is no indicator: the player can see the body itself.
/// 2. Otherwise the indicator's centre is where the ray from the surface centre
///    to the target crosses the inset rectangle (`lane`): the surface shrunk by
///    the safe area, then by the indicator's reach plus a margin. The whole
///    indicator therefore sits inside the safe area, on the line from the
///    centre to the target. `RadarPlacement` may then slide it along the lane.
/// 3. The star and planets are triangles, the star's larger: the tip half a
///    length from the centre along that line, pointing at the target, and the
///    base corners half a width either side of the tail. A station is a diamond:
///    the same tip, corners either side of the centre, and a back point. Vertices
///    are in surface pixels, +y down, like every other placement; the centre is
///    not snapped to a whole pixel, so it glides instead of stepping.
struct OffScreenArrowPlacement: Sendable, Equatable {
    /// The rectangle an indicator's centre travels on, view points.
    struct Lane: Sendable, Equatable {
        let lowX, highX, lowY, highY: Double
    }

    /// The arrow's length along its direction, points.
    static let lengthPoints: Double = 30

    /// The arrow's width across its base, points.
    static let widthPoints: Double = 22

    /// A planet's or station's indicator, smaller than the star's.
    static let smallLengthPoints: Double = 22
    static let smallWidthPoints: Double = 16

    /// How much of a body's size circle its picture fills, measured on the
    /// sprites in `design/sprites/` as the smallest reach over all directions of
    /// a pixel at least a quarter opaque: the star's glow fades out well inside
    /// its circle. Never above the measure, so there is no stretch where
    /// neither the body nor its indicator shows.
    static func solidFraction(of kind: BodyKind) -> Double {
        switch kind {
        case .star: 0.76
        case .planet: 0.99
        case .station: 0.82
        }
    }

    /// Clear space kept between the arrow and the safe area's edge, points.
    static let edgeInsetPoints: Double = 10

    /// What the indicator points to, which gives it its shape and size.
    let kind: BodyKind

    /// The indicator's centre, view points from the top-left corner, +y down.
    var centre: Vector2

    /// The unit direction from the surface centre toward the target, in view
    /// coordinates (+y down): the way the indicator points.
    let direction: Vector2

    /// The distance from the centre to the farthest vertex, points.
    let radius: Double

    let lane: Lane
    let scale: Double

    /// The surface's size in pixels, for the conversion to clip space.
    let surfaceWidthPixels: Double
    let surfaceHeightPixels: Double

    private var halfLength: Double { (kind == .star ? Self.lengthPoints : Self.smallLengthPoints) / 2 }
    private var halfWidth: Double { (kind == .star ? Self.widthPoints : Self.smallWidthPoints) / 2 }

    /// The indicator's centre, in surface pixels.
    var centrePixels: Vector2 { centre * scale }

    /// The vertex nearest the target, surface pixels.
    var tipPixels: Vector2 { pixels(along: halfLength, across: 0) }

    /// The two side corners: at the tail of a triangle, at the middle of a diamond.
    var baseLeftPixels: Vector2 { pixels(along: kind == .station ? 0 : -halfLength, across: halfWidth) }
    var baseRightPixels: Vector2 { pixels(along: kind == .station ? 0 : -halfLength, across: -halfWidth) }

    /// A station's fourth corner, opposite the tip; `nil` for a triangle.
    var backPixels: Vector2? { kind == .station ? pixels(along: -halfLength, across: 0) : nil }

    private func pixels(along: Double, across: Double) -> Vector2 {
        Vector2(
            x: centre.x + direction.x * along - direction.y * across,
            y: centre.y + direction.y * along + direction.x * across
        ) * scale
    }

    /// The placement for a body of `size` world units at `position` on
    /// `surface`, through the frame's `camera`, or `nil` when there is no
    /// camera, the inputs are unusable, or any drawn part of the body is on
    /// screen (034 FR-003).
    init?(
        targetPosition position: Vector2, size: Double, kind: BodyKind = .star,
        camera: Camera?, surface: RenderSurface
    ) {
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
        let radius = size / 2 * camera.zoom * Self.solidFraction(of: kind)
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
        let halfLength = (kind == .star ? Self.lengthPoints : Self.smallLengthPoints) / 2
        let halfWidth = (kind == .star ? Self.widthPoints : Self.smallWidthPoints) / 2
        // A diamond's farthest vertex is its tip or back point.
        let vertexReach = kind == .station
            ? max(halfLength, halfWidth)
            : (halfLength * halfLength + halfWidth * halfWidth).squareRoot()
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

        self.kind = kind
        self.centre = Vector2(
            x: centre.x + direction.x * travel,
            y: centre.y + direction.y * travel
        )
        self.direction = direction
        self.radius = vertexReach
        lane = Lane(lowX: lowX, highX: highX, lowY: lowY, highY: highY)
        self.scale = scale
        surfaceWidthPixels = Double(surface.widthPixels)
        surfaceHeightPixels = Double(surface.heightPixels)
    }

    /// A safe-area inset as a usable margin: negative or non-finite values
    /// count as no inset, so a platform quirk cannot push the arrow off screen.
    private static func usable(_ inset: Double) -> Double {
        inset.isFinite ? max(inset, 0) : 0
    }
}
