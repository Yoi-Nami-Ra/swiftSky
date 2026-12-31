import SwiftSkySimulation

/// The mapping between the world and one drawable surface, centred on one world point
/// (005 FR-003…FR-008, 023 FR-001…FR-005).
///
/// One world unit is `zoom` points; at the default zoom of 1 it is 005 FR-001's one point (SKY-45
/// gave the camera the scale, see `CameraZoom`). The centre (`centre`, 023 FR-001) is the world point
/// that sits at the centre of the *whole* surface — not the safe area — so the view follows the ship
/// across an unbounded world without anything scaling (023 FR-002, FR-006). A centre of `.zero` is
/// 005's camera bit for bit: the world origin at the surface centre, every mapping the 005 result
/// (023 FR-004). It maps between three spaces, all carried as `Vector2` (005 research R2):
///
/// | Space | Origin | Axes | Unit |
/// |-------|--------|------|------|
/// | World | the camera centre | +x right, +y up | world unit = `zoom` points |
/// | View | the surface's top-left corner | +x right, +y **down** | point |
/// | Clip (normalised device coordinates) | the camera centre | +x right, +y up | edges at ±1 |
///
/// A zero-area surface is routine (001 FR-027a) and has no camera, and so since 023 has one a centre
/// that is NaN or ±∞ in either coordinate: the initialiser returns `nil` for both (023 FR-005), so a
/// camera that exists always has finite, positive half-extents and a finite centre, and no mapping
/// can divide by zero or propagate a non-finite offset (005 FR-008, 023 contract C2).
///
/// A plain value of five `Double`s. When the surface or the centre changes — every frame, for a
/// following camera — build a new one rather than updating one in place; building and mapping never
/// allocate (005 FR-007, 023 FR-010, contract C13).
public struct Camera: Sendable, Equatable {
    /// Half the surface width, in points: w/2.
    public let halfWidth: Double

    /// Half the surface height, in points: h/2.
    public let halfHeight: Double

    /// The world point that sits at the centre of the whole surface (023 FR-001). Always finite in
    /// both coordinates: a non-finite centre gives no camera at all (023 FR-005).
    public let centre: Vector2

    /// View points per world unit (SKY-45): 1 by default, below 1 shows more of the world. Always
    /// finite and positive.
    public let zoom: Double

    /// The surface width in points.
    public var widthPoints: Double { 2 * halfWidth }

    /// The surface height in points.
    public var heightPoints: Double { 2 * halfHeight }

    /// The camera for `surface` centred on `centre`, or `nil` if it has zero width or height, a
    /// backing scale that is not finite and positive (005 FR-008), or a `centre` that is NaN or ±∞
    /// in either coordinate (023 FR-005, contract C1–C3).
    ///
    /// Points are pixels divided by the backing scale, exactly and unrounded (005 FR-004), so 1,001 px
    /// at 2× is 500.5 points. Division rather than a reciprocal keeps the same point size bit-identical
    /// at 1×, 2× and 3× (005 FR-006, research R4). The safe-area insets are deliberately not read
    /// (005 FR-003).
    ///
    /// The half-extents are checked as well as the scale: a finite but vanishingly small scale
    /// overflows `pixels / scale` to infinity, and an absurdly large one underflows it to a subnormal.
    /// Neither is a usable camera, so both give `nil` too. The centre is stored exactly as given, never
    /// rounded (023 data-model).
    public init?(surface: RenderSurface, centre: Vector2, zoom: Double = 1) {
        let scale = surface.backingScale
        guard surface.isRenderable, scale.isFinite, scale > 0 else { return nil }
        guard centre.x.isFinite, centre.y.isFinite else { return nil }
        guard zoom.isFinite, zoom > 0 else { return nil }
        let halfWidth = Double(surface.widthPixels) / scale / 2
        let halfHeight = Double(surface.heightPixels) / scale / 2
        guard halfWidth.isNormal, halfHeight.isNormal else { return nil }
        self.halfWidth = halfWidth
        self.halfHeight = halfHeight
        self.centre = centre
        self.zoom = zoom
    }

    /// A world point → its view position, in points from the surface's top-left corner, +y down:
    /// (w/2 + (x − cx)·zoom, h/2 − (y − cy)·zoom) — subtract the centre first, then place (023 FR-002).
    ///
    /// Not clamped: a world point beyond the visible edges gives a position off the surface
    /// (005 FR-002). The camera's own centre lands at (w/2, h/2), the centre of the whole surface
    /// (023 FR-002, contract C6).
    public func view(fromWorld world: Vector2) -> Vector2 {
        Vector2(x: halfWidth + (world.x - centre.x) * zoom, y: halfHeight - (world.y - centre.y) * zoom)
    }

    /// A view position, in points from the surface's top-left corner, → the world point under it:
    /// (cx + (vx − w/2) ÷ zoom, cy + (h/2 − vy) ÷ zoom) (023 FR-002).
    ///
    /// The inverse of `view(fromWorld:)` to within 1e-9 points, at any finite centre (023 FR-003,
    /// contract C9). A position off the surface — a pointer dragged past the window edge — is legal
    /// and gives the world point that would be there (005 FR-002). SKY-10 and SKY-11 turn taps and
    /// clicks into world points with this, through the camera of the frame the player saw (023 FR-008).
    public func world(fromView view: Vector2) -> Vector2 {
        Vector2(x: centre.x + (view.x - halfWidth) / zoom, y: centre.y + (halfHeight - view.y) / zoom)
    }

    /// A world point → normalised device coordinates (clip space): ((x − cx)·zoom ÷ (w/2),
    /// (y − cy)·zoom ÷ (h/2)), so the surface's edges are at ±1 with +y up (023 FR-002).
    ///
    /// Subtracts the centre first, then divides: division is correctly rounded, so an edge lands on
    /// exactly ±1, where `x * (1 / halfWidth)` can miss by an ulp (005 research R4). Not clamped: a
    /// point off the surface gives values beyond ±1 (005 FR-002).
    public func clip(fromWorld world: Vector2) -> Vector2 {
        Vector2(x: (world.x - centre.x) * zoom / halfWidth, y: (world.y - centre.y) * zoom / halfHeight)
    }
}
