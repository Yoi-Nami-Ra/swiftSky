// Docking.swift — the dock target, the docking constants and the pure docking rules (026, SKY-50).
//
// The whole logic-layer rule set of the feature in one file, beside `AutopilotLaw.swift`'s
// tuning-constant precedent: the `DockTarget` value an order carries and the docked state records,
// the three named constants, the order-time hit-test, the per-tick docked condition and the undock
// placement. Every rule is a pure function of its inputs — no clock, no randomness, no I/O, no
// global state (001 FR-015, FR-033) — and none allocates: three value fields, stored `Double`s and
// arithmetic only (FR-014, contracts/docking.md C1–C3, C12).
//
// The C library is imported for `cos`/`sin` alone — the degenerate undock ray's direction — exactly
// as `ShipMotion.swift` and `AutopilotLaw.swift` import it (004 research R3): no framework type, no
// target dependency, pure functions of their arguments.
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// The body a dock order is flying to, or the body a docked ship is moored at (026 FR-001,
/// contracts/docking.md C1).
///
/// One value serves both uses. It identifies the body by its **index in the system's body list, in
/// data order** — not by copying 024's id string, which is a heap value of a type this layer does
/// not own and would allocate on every order that hits a zone (FR-014, research R4); consumers that
/// need the body's id or name resolve them through the loaded system. The body's position is
/// **snapshotted at order time**: a body may carry a docking radius only if it is fixed (the
/// loader's rule, `StarSystemList`'s docking-radius validation), so the snapshot can never go
/// stale.
///
/// `Sendable`, `Equatable`, three value fields, no heap storage — copying it never allocates
/// (FR-014). Created only by the hit-test, `Docking.dockTarget(under:in:)`.
public struct DockTarget: Sendable, Equatable {
    /// The body's index in the system's body list, in data order (C1's identity, FR-001's
    /// tie-break).
    public let bodyIndex: Int
    /// The body's fixed world position, snapshotted at order time, in world units.
    public let centre: Vector2
    /// The body's docking zone radius, in world units — from the body's data, validated at load
    /// (contracts/docking.md C11).
    public let dockingRadius: Double

    public init(bodyIndex: Int, centre: Vector2, dockingRadius: Double) {
        self.bodyIndex = bodyIndex
        self.centre = centre
        self.dockingRadius = dockingRadius
    }
}

/// The docking rules and their constants (026 FR-001, FR-005–FR-009, contracts/docking.md C2, C3).
///
/// A caseless namespace, like `Simulation`. Each constant is the only place its value is written
/// (004 FR-003's constants precedent); every rule is pure, deterministic and allocation-free
/// (FR-014, C12).
public enum Docking {
    /// The docking speed threshold, in world units per second: a ship at most this slow is docking
    /// (026 FR-005, C2). Inclusive — exactly `dockSpeed` docks. Between `settleSpeed` (0.001,
    /// `AutopilotLaw.swift`) and the arrival speed tolerance (1, `ArrivalTolerances.default`).
    public static let dockSpeed: Double = 0.1

    /// How far beyond the docking radius undocking places the ship, in world units (026 FR-009,
    /// C2) — equal to the arrival position tolerance, so the ship comes to rest just outside the
    /// zone it flew out of.
    public static let undockMargin: Double = 1

    /// The data floor for a body's docking radius, in world units (026 FR-008, C11): twice the
    /// arrival position tolerance, so a station-keeping ship is always inside its zone. The
    /// loader's validation takes `max` of this and the body's circumscribed radius.
    public static let minimumRadius: Double = 2

    /// The hit-test (026 FR-001, contracts/docking.md C3): the dockable body whose closed zone
    /// contains `point` — distance from the body's centre at most its docking radius, inclusive —
    /// for the order-time dock decision in `SimulationState.setOrder(to:system:)`.
    ///
    /// Among several containing zones the **nearest centre** wins; at exactly equal distance the
    /// **earlier body in the data order** wins — the result is a pure function of its inputs,
    /// never random (FR-001). A body without a docking radius, a star, an orbiting body and a
    /// non-finite point never match (FR-002, 006 FR-001).
    ///
    /// Pure and allocation-free: a walk of the system's bodies (at most 16, 024 FR-005) with two
    /// subtractions, a square root and a comparison each (FR-014).
    public static func dockTarget(under point: Vector2, in system: StarSystem) -> DockTarget? {
        guard point.x.isFinite, point.y.isFinite else { return nil }
        var target: DockTarget?
        var bestDistance = Double.infinity
        for (index, body) in system.bodies.enumerated() {
            // The dockability flag is the radius's presence (FR-002); the star and orbiting
            // bodies are excluded twice over — the loader already rejects a radius on either
            // (C11), and the defence here keeps a hand-built system honest (FR-014: no match, no
            // crash). A dockable body is fixed, so its centre is its stored position.
            guard let radius = body.dockingRadius else { continue }
            guard body.kind != .star else { continue }
            guard case .fixed(let centre) = body.placement else { continue }
            let dx = point.x - centre.x
            let dy = point.y - centre.y
            let distance = (dx * dx + dy * dy).squareRoot()
            // Inclusive on the zone's edge; strict on the best, so a tie keeps the earlier body.
            if distance <= radius && distance < bestDistance {
                target = DockTarget(bodyIndex: index, centre: centre, dockingRadius: radius)
                bestDistance = distance
            }
        }
        return target
    }

    /// The nearest dockable body (027 FR-011, contracts/intents-and-verification.md D1): the
    /// dockable body whose centre is nearest `position`, regardless of the docking condition — the
    /// placement `--debug-docked` docks the simulation at, so the argument's effect is independent
    /// of where 024's bundled system puts its bodies.
    ///
    /// The same eligibility and the same tie rule as the hit-test above: a body without a docking
    /// radius, a star, an orbiting body and a non-finite position never match (FR-002, 006
    /// FR-001), and at exactly equal distance the earlier body in the data order wins (FR-001). A
    /// non-finite position answers no body, matching `dockTarget(under:in:)`'s defence.
    ///
    /// Pure and allocation-free: a walk of the system's bodies (at most 16, 024 FR-005) with two
    /// subtractions, a square root and a comparison each (FR-014).
    public static func nearestDockTarget(to position: Vector2, in system: StarSystem) -> DockTarget? {
        guard position.x.isFinite, position.y.isFinite else { return nil }
        var target: DockTarget?
        var bestDistance = Double.infinity
        for (index, body) in system.bodies.enumerated() {
            // The dockability flag is the radius's presence (FR-002); the star and orbiting
            // bodies are excluded twice over — the loader already rejects a radius on either
            // (C11), and the defence here keeps a hand-built system honest (FR-014: no match, no
            // crash). A dockable body is fixed, so its centre is its stored position.
            guard let radius = body.dockingRadius else { continue }
            guard body.kind != .star else { continue }
            guard case .fixed(let centre) = body.placement else { continue }
            let dx = position.x - centre.x
            let dy = position.y - centre.y
            let distance = (dx * dx + dy * dy).squareRoot()
            // Strict on the best, so a tie keeps the earlier body (FR-001).
            if distance < bestDistance {
                target = DockTarget(bodyIndex: index, centre: centre, dockingRadius: radius)
                bestDistance = distance
            }
        }
        return target
    }

    /// The docked condition (026 FR-006, contracts/docking.md C6): the ship is docked at
    /// `target` when it is inside the closed zone — distance to the target's centre at most its
    /// docking radius — **and** at most `dockSpeed` fast, both bounds inclusive.
    ///
    /// Evaluated at each tick boundary from the state at that boundary while a dock order is
    /// active, in `Simulation.advance(_:ticks:previousPose:)`'s loop — never in the shared
    /// `tick`, so a predicted path never docks (research R3).
    ///
    /// Pure and allocation-free (FR-014, C12).
    public static func isDocked(ship: Ship, target: DockTarget) -> Bool {
        let dx = ship.position.x - target.centre.x
        let dy = ship.position.y - target.centre.y
        let distance = (dx * dx + dy * dy).squareRoot()
        let speed = (ship.velocity.x * ship.velocity.x + ship.velocity.y * ship.velocity.y).squareRoot()
        return distance <= target.dockingRadius && speed <= dockSpeed
    }

    /// The undock placement (026 FR-009, contracts/docking.md C8): on the ray from the target's
    /// centre through the ship's docked position, at `dockingRadius + undockMargin` from the
    /// centre.
    ///
    /// When the docked position coincides with the centre the ray is degenerate, and the ship's
    /// **heading** gives the direction — a finite fact already in the state, so no new choice of
    /// direction is introduced (research R5; docking at distance 0 is a state the condition can
    /// genuinely produce, and it must have an exit).
    ///
    /// Pure and allocation-free (FR-014, C12).
    public static func undockPlacement(ship: Ship, target: DockTarget) -> Vector2 {
        let distance = target.dockingRadius + undockMargin
        let dx = ship.position.x - target.centre.x
        let dy = ship.position.y - target.centre.y
        let length = (dx * dx + dy * dy).squareRoot()
        if length > 0 {
            return Vector2(
                x: target.centre.x + dx / length * distance,
                y: target.centre.y + dy / length * distance
            )
        }
        // The degenerate ray: the heading points along it (heading zero is +x, counter-clockwise,
        // 004 FR-004).
        return Vector2(
            x: target.centre.x + cos(ship.heading) * distance,
            y: target.centre.y + sin(ship.heading) * distance
        )
    }
}
