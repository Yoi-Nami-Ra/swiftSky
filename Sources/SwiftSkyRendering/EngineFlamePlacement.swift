import Foundation
import SwiftSkySimulation

/// Where the engine flames are drawn for one pose (031 FR-002–FR-004, SKY-41).
///
/// Pure placement, the `ShipSpritePlacement` pattern: built every frame from the
/// same blended pose as the sprite, through the frame's camera, with the centre
/// snapped to a whole surface pixel exactly as the sprite's is — so flames and
/// hull can never drift apart. Nozzle positions are fractions of
/// `GameSpace.shipLength` in ship axes (forward, left), matched to `ship.png` by
/// eye: the main engine at the tail, rotation thrusters nose-left/right and
/// tail-left/right. A counter-clockwise angular acceleration fires nose-right and
/// tail-left, clockwise the mirrored pair, jets pointing outward (research R3).
/// Activity at or below the deadbands below draws nothing, so rounding noise,
/// tiny corrections, a steady turn and station-keeping stay quiet.
///
/// At most three flames — main plus one pair — in fixed inline storage. Building
/// one allocates nothing.
struct EngineFlamePlacement: Sendable, Equatable {
    /// Which nozzle a flame comes from.
    enum Kind: Sendable, Equatable {
        case main
        case noseLeft
        case noseRight
        case tailLeft
        case tailRight
    }

    /// One flame: origin and unit direction in surface pixels (+y down), length
    /// and half-width in pixels, intensity 0...1 for the shader's brightness.
    struct Flame: Sendable, Equatable {
        let kind: Kind
        let origin: Vector2
        let direction: Vector2
        let lengthPixels: Double
        let halfWidthPixels: Double
        let intensity: Double
    }

    /// Nozzle positions as (forward, left) fractions of the ship length.
    static let mainNozzle = (forward: -0.40, left: 0.0)
    static let noseForward = 0.28
    static let noseLeft = 0.14
    static let tailForward = -0.30
    static let tailLeft = 0.36

    /// Deadbands (031 FR-004): thrust at or below 2% of full, and angular
    /// acceleration at or below 2% of the ship's limit, draw no flame. Above
    /// the deadband intensity is rescaled from it, so flames grow from zero
    /// instead of popping in at the threshold.
    static let thrustDeadband = 0.02
    static let angularDeadbandFraction = 0.02

    /// The flames to draw, main first; `count` of the three slots are live.
    let flames: InlineArray<3, Flame?>
    let count: Int

    /// The placement for a ship at `position` facing `heading`, firing
    /// `activity`, or `nil` when there is no camera — the sprite's rule. A
    /// placement with `count == 0` means nothing fired this tick.
    init?(
        position: Vector2,
        heading: Double,
        camera: Camera?,
        surface: RenderSurface,
        activity: EngineActivity,
        maxAngularAcceleration: Double
    ) {
        guard let camera else { return nil }
        let scale = surface.backingScale
        let view = camera.view(fromWorld: position)
        let centre = Vector2(x: (view.x * scale).rounded(), y: (view.y * scale).rounded())
        let length = GameSpace.shipLength * camera.zoom * scale

        // Ship axes in surface pixels (+y down): forward is the image's up,
        // left is a quarter turn counter-clockwise from it in world space,
        // flipped once to pixels like the sprite placement's corners.
        let cosine = cos(heading)
        let sine = sin(heading)
        let forward = Vector2(x: cosine, y: -sine)
        let left = Vector2(x: -sine, y: -cosine)


        var flames = InlineArray<3, Flame?>(repeating: nil)
        var count = 0

        if activity.thrust > Self.thrustDeadband {
            let thrust = min(
                (activity.thrust - Self.thrustDeadband) / (1 - Self.thrustDeadband), 1
            )
            flames[count] = Flame(
                kind: .main,
                origin: Self.nozzle(centre: centre, forwardAxis: forward, leftAxis: left, length: length, forward: Self.mainNozzle.forward, left: Self.mainNozzle.left),
                direction: Vector2(x: -forward.x, y: -forward.y),
                lengthPixels: length * (0.30 + 0.70 * thrust),
                halfWidthPixels: length * 0.09,
                intensity: thrust
            )
            count += 1
        }

        let acceleration = activity.angularAcceleration
        let angularDeadband = abs(maxAngularAcceleration) * Self.angularDeadbandFraction
        if abs(acceleration) > angularDeadband {
            let rawIntensity = maxAngularAcceleration > 0
                ? abs(acceleration) / maxAngularAcceleration
                : 1
            let intensity = min(
                (rawIntensity - Self.angularDeadbandFraction)
                    / (1 - Self.angularDeadbandFraction),
                1
            )
            // Counter-clockwise: nose-right and tail-left. Clockwise: mirrored.
            // The exhaust points outward, so the reaction pushes the nose
            // toward the opposite side: a nose-right jet shoves the nose left
            // and a tail-left jet shoves the tail right, a counter-clockwise
            // couple (research R3).
            let noseSide = acceleration > 0 ? -Self.noseLeft : Self.noseLeft
            let tailSide = acceleration > 0 ? Self.tailLeft : -Self.tailLeft
            let jetLength = length * 0.28 * (0.4 + 0.6 * intensity)
            flames[count] = Flame(
                kind: acceleration > 0 ? .noseRight : .noseLeft,
                origin: Self.nozzle(centre: centre, forwardAxis: forward, leftAxis: left, length: length, forward: Self.noseForward, left: noseSide),
                direction: Vector2(
                    x: left.x * (noseSide > 0 ? 1 : -1),
                    y: left.y * (noseSide > 0 ? 1 : -1)
                ),
                lengthPixels: jetLength,
                halfWidthPixels: length * 0.045,
                intensity: intensity
            )
            count += 1
            flames[count] = Flame(
                kind: acceleration > 0 ? .tailLeft : .tailRight,
                origin: Self.nozzle(centre: centre, forwardAxis: forward, leftAxis: left, length: length, forward: Self.tailForward, left: tailSide),
                direction: Vector2(
                    x: left.x * (tailSide > 0 ? 1 : -1),
                    y: left.y * (tailSide > 0 ? 1 : -1)
                ),
                lengthPixels: jetLength,
                halfWidthPixels: length * 0.045,
                intensity: intensity
            )
            count += 1
        }

        self.flames = flames
        self.count = count
    }

    /// A nozzle's surface-pixel position from its ship-axis fractions. A static
    /// function, not a capturing closure, so the per-frame path allocates nothing.
    private static func nozzle(
        centre: Vector2, forwardAxis: Vector2, leftAxis: Vector2, length: Double,
        forward f: Double, left l: Double
    ) -> Vector2 {
        Vector2(
            x: centre.x + (forwardAxis.x * f + leftAxis.x * l) * length,
            y: centre.y + (forwardAxis.y * f + leftAxis.y * l) * length
        )
    }
}

extension EngineFlamePlacement {
    /// Equal when count and every slot are (`InlineArray` is not `Equatable`).
    static func == (lhs: EngineFlamePlacement, rhs: EngineFlamePlacement) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var index = 0
        while index < 3 {
            if lhs.flames[index] != rhs.flames[index] { return false }
            index += 1
        }
        return true
    }
}
