import SwiftSkyRendering
import SwiftSkySimulation

/// "Order the ship to the world point under this view position" (008 FR-004, FR-006, FR-007).
///
/// Posted by the iOS tap, and by SKY-11's click, carried into the frame loop inside
/// `SurfaceEvent.moveOrderRequested`, and applied there at a frame boundary. The position is in the
/// surface's **view** space: points from its top-left corner, +y down (005 FR-004). It converts
/// through the camera the last frame was **drawn** with (023 FR-008): the loop keeps that camera and
/// hands it in, so a tap lands on the world point that was under the finger in the frame the player
/// saw — never the geometry of a later frame or a same-drain resize (023 research R6).
///
/// It lives in the platform layer because that is the only layer allowed to name both the rendering
/// layer's `Camera` and the logic layer's `SimulationState` (001 FR-010). The logic layer sees only
/// a world point and the loaded system, through `setOrder(to:system:)` (008 FR-009, research R3;
/// 026 research R1) — the dock decision is the logic layer's, on its own data.
///
/// Nothing here is iOS-specific, so the macOS click reuses it as it is (008 FR-010). What SKY-11 has
/// left to do is post `.moveOrderRequested` from the click's location in the view's points, flipped
/// from AppKit's bottom-left origin unless the view is flipped.
public struct MoveOrderRequest: Sendable, Equatable {
    /// Where on the surface the order was given, in points from its top-left corner, +y down.
    ///
    /// Any value is accepted, even a non-finite one; `apply` decides what it becomes.
    public let viewPoint: Vector2

    public init(viewPoint: Vector2) {
        self.viewPoint = viewPoint
    }

    /// Turns the request into the ship's next order — dock or move — replacing any current order
    /// whole (006 FR-002).
    ///
    /// The camera is the one the last frame was drawn with (023 FR-008, contract C17–C19): its
    /// half-extents are the drawn frame's surface and its centre the drawn frame's centre, so the
    /// view position converts against the world the player saw. `system` is the loaded star system
    /// the frame loop holds (024's shared immutable context, handed in by value exactly as the
    /// camera is — contract C13, research R1): the conversion is unchanged, and the converted world
    /// point goes to the dock-aware order entry `setOrder(to:system:)`, which hit-tests it in the
    /// logic layer — a point inside a dockable body's zone becomes a dock order, any other point a
    /// plain move order (026 FR-001, C14). `nil` camera — no frame drawn with a camera yet, or the
    /// drawn frame had none — or a world point that cannot be an order (006 FR-002) drops the
    /// request and leaves `state` exactly as it was (008 FR-006, FR-007). The outcome is returned
    /// rather than logged, so this stays a pure function the tests can check; the frame loop decides
    /// what to log (research R6).
    ///
    /// Pure and allocation-free: one optional bind, one mapping through the camera value and one
    /// `setOrder` — no camera is built here, and the hit-test walks stored values only (023
    /// research R6, 026 FR-014, contract C19, C21).
    func apply(to state: inout SimulationState, camera: Camera?, system: StarSystem?) -> MoveOrderOutcome {
        guard let camera else { return .noCamera }
        // Ignored, not merely refused as a bad point, so the log line names the reason (029).
        guard !state.isJumpTransitioning else { return .jumping }
        let destination = camera.world(fromView: viewPoint)
        // A ship under the tap is a combat tap, not an order (SKY-61): selection, the fire
        // order and clearing all win over a move or dock order to the same point, and the
        // current order flies on untouched. No ship hit, and the order below is given exactly
        // as before, target and firing surviving the manoeuvre.
        // The hit circle zooms with the drawn ship; the finger tolerance around it is a screen
        // distance, so it converts through the zoom (SKY-45): zoomed out, the same 10 points
        // cover more world units and the smaller ship stays as easy to tap.
        let tapRadius = Ship.hitRadius + SimulationState.combatTapTolerance / camera.zoom
        if let combat = state.tapCombatTarget(at: destination, radius: tapRadius) {
            return .combatTarget(combat)
        }
        guard let order = state.setOrder(to: destination, system: system) else { return .invalidDestination }
        return .ordered(destination: order.destination, dockTarget: order.dockTarget)
    }
}

/// What applying a `MoveOrderRequest` did (008 data-model).
enum MoveOrderOutcome: Equatable {
    /// The ship's order is now to `destination`, in world units — the target body's position when
    /// `dockTarget` is non-`nil` (a dock order), the tapped point otherwise (026 FR-003, C5). The
    /// dock target (or its absence) rides along for the order log line (FR-013, C14, C15).
    case ordered(destination: Vector2, dockTarget: DockTarget?)
    /// A ship was under the tap (SKY-61): the combat selection answered it — selected, firing
    /// started or stopped, or cleared — and no order was given.
    case combatTarget(CombatTapOutcome)
    /// No frame has been drawn with a camera yet, or the drawn frame had none; the state is unchanged.
    case noCamera
    /// The world point was not finite; the state is unchanged.
    case invalidDestination
    /// A jump is transitioning (029); the state is unchanged.
    case jumping
}
