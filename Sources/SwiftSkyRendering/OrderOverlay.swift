import Foundation
import SwiftSkySimulation

/// The order overlay's look, in one place (014 research R7). No design exists yet (014 Assumptions), so
/// these are the spec's choices; a later design changes them here.
///
/// Sizes are in points — world units at 005's fixed scale — and become pixels by the backing scale, so
/// the overlay is the same size on every display (014 FR-010). Ring radii are to the middle of the
/// stroke.
enum OrderOverlayStyle {
    /// The destination marker: outer edge 8 pt (014 FR-004).
    static let markerRadius = 7.0
    static let markerStroke = 2.0

    /// The dock marker's corner brackets (026 FR-011, research R7, contract C18): the same stroke
    /// and the same colour as the move marker — the shape alone carries the distinction, so the two
    /// read the same at any colour vision. The brackets' half-extent is the circle's outer edge
    /// (markerRadius + markerStroke / 2 = 8 pt), so both markers hold the destination at the same
    /// glance-distance; each arm runs `bracketArmLength` inward from its corner along the box's edge.
    static let bracketHalfExtent = markerRadius + markerStroke / 2
    static let bracketArmLength = 5.0

    /// The ship highlight, clear of the 40 pt sprite (014 FR-005).
    static let highlightRadius = 28.0
    static let highlightStroke = 1.5

    /// The planned path's line (014 FR-006).
    static let lineWidth = 1.5

    /// Cyan-green, sRGB (0.35, 0.95, 0.80), at 85 % strength (014 FR-008).
    static let colour = srgbColour(red: 0.35, green: 0.95, blue: 0.80, strength: 0.85)

    /// An sRGB colour at `strength`, converted to linear and premultiplied, as
    /// the shaders write into the sRGB surface. Converted once, at the call
    /// site's static initialisation.
    static func srgbColour(
        red: Double, green: Double, blue: Double, strength: Double
    ) -> SIMD4<Float> {
        func linear(_ encoded: Double) -> Float {
            Float((encoded <= 0.04045 ? encoded / 12.92 : pow((encoded + 0.055) / 1.055, 2.4)) * strength)
        }
        return SIMD4(linear(red), linear(green), linear(blue), Float(strength))
    }
}

/// What one frame draws of the current order, in surface pixels from the top-left corner, +y down
/// (014 research R1, contract C2).
///
/// Built every frame from the state and the drawn pose, and kept by nothing, so a new order or an
/// arrival shows on the next frame with no bookkeeping (014 FR-002). The encoder copies it to the GPU as
/// it is, so what the tests check is what is drawn. A plain value of about 4 KB; building one allocates
/// nothing (014 FR-013).
struct OrderOverlay: Sendable {
    /// Room for the drawn ship, all of `PlannedPath.capacity` and the destination: 1 + 256 + 1. A test
    /// keeps the two in step.
    typealias LinePoints = InlineArray<258, Vector2>
    static let lineCapacity = LinePoints.count

    /// The line: the drawn ship position, the planned-path points the ship has not reached, and the
    /// destination (014 FR-006, FR-007). Slots from `lineCount` on are unused.
    let linePoints: LinePoints

    /// 2…258.
    let lineCount: Int

    /// The order's destination, unrounded (014 FR-004, FR-011). The line's last point.
    var markerCentre: Vector2 { linePoints[lineCount - 1] }

    /// The sprite's whole-pixel centre, so ring and sprite never misalign (014 FR-005, research R8).
    let highlightCentre: Vector2

    /// World units → pixels for every size (the backing scale times the camera's zoom).
    let scale: Double

    /// The order carries a dock target (026 FR-011, contract C18): the destination marker draws as
    /// corner brackets instead of the circle, and the overlay survives `arrived` — the order
    /// completes by docking, which clears the order and with it the overlay.
    let isDockOrder: Bool

    /// For pixels → clip space in the shader.
    let surfaceWidthPixels: Double
    let surfaceHeightPixels: Double

    /// The overlay for this frame, through the frame's `camera`, or `nil` when nothing of it is drawn:
    /// no order, the order complete (`arrived` — unless it is a dock order, whose overlay survives
    /// arrival until docking clears the order), no planned path, or no camera (014 FR-001, FR-015;
    /// 023 FR-005, contract C15; 026 FR-011, C18).
    ///
    /// - Parameter shipPose: the drawn pose, the one the sprite is drawn at (013), never `state.playerShip`
    ///   (014 FR-012).
    /// - Parameter poseTick: the latest tick at or behind `shipPose`; planned-path points at or before it
    ///   are reached and not drawn (014 FR-007, contract C4).
    /// - Parameter camera: the frame's camera, handed in rather than built — the overlay draws through
    ///   the one camera value the frame was drawn with (023 FR-007, R5).
    init?(state: SimulationState, shipPose: ShipPose, poseTick: UInt64, camera: Camera?, surface: RenderSurface) {
        let autopilot = state.autopilot
        let path = state.plannedPath
        guard
            let order = autopilot.order,
            autopilot.phase != .arrived || order.dockTarget != nil,
            !path.isEmpty,
            let camera,
            let sprite = ShipSpritePlacement(
                position: shipPose.position,
                heading: shipPose.heading,
                camera: camera,
                surface: surface
            )
        else { return nil }

        let scale = surface.backingScale
        func pixels(_ world: Vector2) -> Vector2 {
            let view = camera.view(fromWorld: world)
            return Vector2(x: view.x * scale, y: view.y * scale)
        }

        var points = LinePoints(repeating: .zero)
        points[0] = pixels(shipPose.position)
        var count = 1
        // `while`, not `for … in`: an unspecialised range iterator allocates in Debug (011 R12).
        var index = 0
        while index < path.count {
            if path.tick(ofPoint: index) > poseTick {
                points[count] = pixels(path[index])
                count += 1
            }
            index += 1
        }
        // Always end on the destination, arrived or capped, so the line ends at the marker (research R3).
        points[count] = pixels(order.destination)
        count += 1

        linePoints = points
        lineCount = count
        highlightCentre = sprite.centrePixels
        isDockOrder = order.dockTarget != nil
        // Every size in the overlay is in world units, so it zooms with the world (SKY-45).
        self.scale = scale * camera.zoom
        surfaceWidthPixels = Double(surface.widthPixels)
        surfaceHeightPixels = Double(surface.heightPixels)
    }
}
