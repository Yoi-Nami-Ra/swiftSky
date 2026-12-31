import SwiftSkySimulation

/// The combat target overlay's look, in one place (SKY-61), beside `OrderOverlayStyle`: a red
/// ring around the target — shape and colour both apart from the order overlay's cyan-green —
/// and three bars under it, shields over armour over hull, each a dim track with the remaining
/// fraction filled brighter. Sizes are in world units — points at the standard zoom — and become
/// pixels by the backing scale times the camera's zoom, like the order overlay's (SKY-45), so
/// the ring stays clear of the drawn ship at every zoom.
enum TargetOverlayStyle {
    /// The ring, clear of the 40-unit sprite: radius to the middle of the stroke.
    static let ringRadius = 28.0
    static let ringStroke = 2.0

    /// One bar: width across, height, and the gap between bars and from the ring.
    static let barWidth = 56.0
    static let barHeight = 5.0
    static let barGap = 3.0

    /// Target red, sRGB (1.0, 0.25, 0.2) at 90 % strength, for the ring and the off-screen arrow.
    static let colour = OrderOverlayStyle.srgbColour(red: 1.0, green: 0.25, blue: 0.2, strength: 0.9)

    /// The bars' fills, top to bottom: shields, armour, hull.
    static let shieldColour = OrderOverlayStyle.srgbColour(red: 0.3, green: 0.6, blue: 1.0, strength: 0.95)
    static let armourColour = OrderOverlayStyle.srgbColour(red: 1.0, green: 0.75, blue: 0.25, strength: 0.95)
    static let hullColour = OrderOverlayStyle.srgbColour(red: 0.35, green: 0.95, blue: 0.45, strength: 0.95)

    /// The unfilled track behind each bar, dim enough that the fill reads over it, and still
    /// visible in front of the star under the target pipelines' "over" blending.
    static let trackColour = OrderOverlayStyle.srgbColour(red: 0.35, green: 0.35, blue: 0.35, strength: 0.55)
}

/// Where a ship is drawn between ticks (SKY-63): backed along its velocity by the
/// unticked fraction, the same moment for the ship's sprite and for anything drawn
/// on it — the target ring, bars and arrow included — so they never drift apart.
/// `tickFraction` 1 is the latest tick itself.
enum BetweenTicks {
    static func position(_ position: Vector2, velocity: Vector2, tickFraction: Double) -> Vector2 {
        position - velocity * ((1 - tickFraction) * FixedTimestep.tickDuration)
    }

    static func heading(_ heading: Double, angularVelocity: Double, tickFraction: Double) -> Double {
        heading - angularVelocity * (1 - tickFraction) * FixedTimestep.tickDuration
    }
}

/// What one frame draws of the selected combat target (SKY-61), in surface pixels from the
/// top-left corner, +y down — the `OrderOverlay` shape: built every frame from the state,
/// kept by nothing, allocating nothing.
///
/// On screen it is the ring centre and the three bars' geometry; off screen the ring and bars
/// fall outside the surface and `arrow` — the SKY-40 placement aimed at the target instead of
/// the star — points back to it. `nil` with no target or no camera.
struct TargetOverlay: Sendable, Equatable {
    /// The target's centre, in surface pixels.
    let centrePixels: Vector2

    /// World units → pixels for every size (the backing scale times the camera's zoom).
    let scale: Double

    /// Remaining fractions, each 0...1: shields, armour, hull.
    let shieldFraction: Double
    let armourFraction: Double
    let hullFraction: Double

    /// The off-screen arrow to the target, or `nil` while any part of its disc is on screen.
    let arrow: OffScreenArrowPlacement?

    let surfaceWidthPixels: Double
    let surfaceHeightPixels: Double

    init?(state: SimulationState, camera: Camera?, surface: RenderSurface, tickFraction: Double) {
        guard let target = state.combatTarget, let camera else { return nil }
        let scale = surface.backingScale
        guard scale.isFinite, scale > 0 else { return nil }
        // The ring sits on the ship as drawn, between ticks, not on the latest tick.
        let drawnPosition = BetweenTicks.position(
            target.position, velocity: target.velocity, tickFraction: tickFraction
        )
        let view = camera.view(fromWorld: drawnPosition)
        guard view.x.isFinite, view.y.isFinite else { return nil }

        centrePixels = view * scale
        // Every size in the overlay is in world units, so it zooms with the world (SKY-45).
        self.scale = scale * camera.zoom
        shieldFraction = Self.fraction(target.health.shields, of: target.health.maxShields)
        armourFraction = Self.fraction(target.armour.current, of: target.armour.full)
        hullFraction = Self.fraction(target.health.hull, of: target.health.maxHull)
        arrow = OffScreenArrowPlacement(
            targetPosition: drawnPosition, size: GameSpace.shipLength,
            camera: camera, surface: surface
        )
        surfaceWidthPixels = Double(surface.widthPixels)
        surfaceHeightPixels = Double(surface.heightPixels)
    }

    /// Bar `index` (0 shields, 1 armour, 2 hull) as a segment in surface pixels: the track's
    /// start and end, and the fill's end for the bar's fraction. The bars sit centred under
    /// the ring, in that order.
    func bar(_ index: Int) -> (start: Vector2, trackEnd: Vector2, fillEnd: Vector2) {
        let fraction = index == 0 ? shieldFraction : index == 1 ? armourFraction : hullFraction
        let width = TargetOverlayStyle.barWidth * scale
        let top = centrePixels.y
            + (TargetOverlayStyle.ringRadius + TargetOverlayStyle.ringStroke / 2
                + TargetOverlayStyle.barGap) * scale
        let y = top + (Double(index) * (TargetOverlayStyle.barHeight + TargetOverlayStyle.barGap)
            + TargetOverlayStyle.barHeight / 2) * scale
        let start = Vector2(x: centrePixels.x - width / 2, y: y)
        return (
            start: start,
            trackEnd: Vector2(x: start.x + width, y: y),
            fillEnd: Vector2(x: start.x + width * fraction, y: y)
        )
    }

    /// `value` as a part of `maximum`, clamped to 0...1; a zero or unusable maximum is an
    /// empty bar, never a NaN the shader would have to survive.
    private static func fraction(_ value: Double, of maximum: Double) -> Double {
        guard maximum.isFinite, maximum > 0, value.isFinite else { return 0 }
        return min(max(value / maximum, 0), 1)
    }
}
