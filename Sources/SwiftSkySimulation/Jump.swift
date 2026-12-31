// Jump.swift — jumping between star systems (029, SKY-55): the jump-radius rule, the
// alignment and transition phases, and the arrival placement.
//
// The rules live here beside the state they extend, the Docking.swift precedent (026):
// `SimulationState.setJumpOrder` validates and records the order, and
// `Simulation.advance`'s loop runs one jump tick per simulation tick while a jump is
// active — never in the shared `tick`, so the path prediction never jumps. This file
// imports the C library only, for `atan2` (ShipMotion.swift's precedent).

#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Where a jump is in its life (029 FR-003, FR-004).
public enum JumpPhase: Sendable, Equatable {
    /// Turning to face the destination's map direction, no thrust.
    case aligning
    /// The transition itself: the ship does not move, the destination system replaces
    /// the current one when the countdown reaches zero.
    case transitioning(ticksRemaining: Int, totalTicks: Int)
}

/// A jump in progress: plain scalars, copied with the state, allocating nothing.
public struct JumpOrder: Sendable, Equatable {
    public let originIndex: Int
    public let destinationIndex: Int
    /// The destination's map direction from the origin, radians in (−π, π].
    public let heading: Double
    /// Whether Reduce Motion shortened this jump's transition to a fade (029).
    public let reduceMotion: Bool
    /// Whether this jump travels an unlicensed lane or enters a
    /// known-unlicensed system (SKY-117): allowed, but flagged illegal
    /// before the jump commits, for whatever reads it later.
    public let isIllegal: Bool
    /// Whether this is the emergency jump home (SKY-116), paid in credits.
    public let isEmergency: Bool
    /// The fuel this jump uses when it commits (SKY-116).
    public let fuelCost: Int
    public internal(set) var phase: JumpPhase

    /// Transition progress in `0...1` while transitioning, `nil` while aligning.
    /// The renderer's fade and effect read this; it decides nothing.
    public var transitionProgress: Double? {
        guard case .transitioning(let remaining, let total) = phase, total > 0 else { return nil }
        return Double(total - remaining) / Double(total)
    }
}

/// Why a jump order was refused (029 FR-002). A refusal changes nothing.
public enum JumpRejection: Sendable, Equatable {
    /// The destination is not one lane from the current system (itself included).
    case notNeighbour
    /// A docked ship cannot jump; undock and fly out first.
    case docked
    /// The ship is not outside the current system's jump radius.
    case insideJumpRadius
    /// A jump is already aligning or transitioning.
    case alreadyJumping
    /// There is no route from here to fly (SKY-56).
    case noRoutePlotted
    /// The lane is not on the chart (SKY-117).
    case laneUnknown
    /// The lane is kept off the chart by the story (SKY-117).
    case laneStoryHidden
    /// The destination system is not on the chart (SKY-117).
    case destinationUnknown
    /// The destination system is kept off the chart by the story (SKY-117).
    case destinationStoryHidden
    /// The tank holds less than the jump costs (SKY-116).
    case insufficientFuel
    /// An emergency jump leads home, and the ship is already there (SKY-116).
    case alreadyHome
    /// The ship can reach home on its own fuel, so it gets no emergency jump (SKY-116).
    case enoughFuelToReachHome
}

/// The jump rules' constants and pure helpers (029).
public enum Jump {
    /// How far from the system centre the ship must be to jump, world units. One
    /// constant for every system: clear of every shipped body (Haven's outermost
    /// orbit is 4,800).
    public static let jumpRadius: Double = 6_000

    /// The transition's length, ticks (60 per second): one second.
    public static let transitionTicks = 60

    /// The Reduce Motion transition: a quarter-second fade.
    public static let reduceMotionTransitionTicks = 15

    /// Heading tolerance that completes alignment, radians.
    static let alignmentTolerance: Double = 0.01

    /// Whether `position` is outside the jump radius. Strict: exactly on the radius
    /// is inside (029 clarifications). Compared squared, so no square root and the
    /// boundary is exact for axis-aligned positions.
    public static func isOutsideJumpRadius(_ position: Vector2) -> Bool {
        position.x * position.x + position.y * position.y > jumpRadius * jumpRadius
    }

    /// The map travel direction from `origin` to `destination`, radians in (−π, π].
    /// Coincident map positions give heading zero; the loader's lanes make that a
    /// data oddity, not a crash.
    public static func travelHeading(from origin: Vector2, to destination: Vector2) -> Double {
        let dx = destination.x - origin.x
        let dy = destination.y - origin.y
        guard dx != 0 || dy != 0 else { return 0 }
        return Ship.wrapped(atan2(dy, dx))
    }

    /// Where the ship arrives in the destination system: on its edge, at the jump
    /// radius, on the side facing the origin system — so it flies inward from there
    /// and must fly back out past the radius to jump again.
    public static func arrivalPosition(originMap: Vector2, destinationMap: Vector2) -> Vector2 {
        let heading = travelHeading(from: originMap, to: destinationMap)
        // The edge point opposite the travel direction, at exactly the radius.
        return Vector2(x: -cos(heading), y: -sin(heading)) * jumpRadius
    }
}

extension SimulationState {
    /// Orders a jump to the system at `destinationIndex` in `galaxy` (029 FR-002).
    ///
    /// Checks, in order: a jump already in progress, the destination one lane from
    /// the current system, the lane and destination charted (SKY-117: unknown
    /// and story-hidden lanes and destinations refuse by name, an unlicensed
    /// lane or destination jumps flagged illegal), not
    /// docked, enough fuel (SKY-116), outside the jump radius. A refusal returns
    /// its reason and changes nothing. Acceptance clears any move order and planned
    /// path — the jump replaces them — and starts aligning.
    ///
    /// - Returns: the rejection, or `nil` when the jump was accepted.
    @discardableResult
    public mutating func setJumpOrder(
        to destinationIndex: Int,
        galaxy: GalaxyMap,
        reduceMotion: Bool
    ) -> JumpRejection? {
        if jump != nil { return .alreadyJumping }
        guard galaxy.neighbours(of: currentSystemIndex).contains(destinationIndex) else {
            return .notNeighbour
        }
        let laneState = chart.state(
            ofLaneBetween: galaxy.systems[currentSystemIndex].system.id,
            and: galaxy.systems[destinationIndex].system.id
        )
        switch laneState {
        case .unknown: return .laneUnknown
        case .storyHidden: return .laneStoryHidden
        case .knownUnlicensed, .licensed: break
        }
        let destinationState = chart.state(
            ofSystem: galaxy.systems[destinationIndex].system.id
        )
        switch destinationState {
        case .unknown: return .destinationUnknown
        case .storyHidden: return .destinationStoryHidden
        case .knownUnlicensed, .licensed: break
        }
        if docked != nil { return .docked }
        guard let fuelCost = jumpFuelCost(to: destinationIndex, galaxy: galaxy),
              fuelCost <= playerShip.fuel.amount
        else { return .insufficientFuel }
        guard Jump.isOutsideJumpRadius(playerShip.position) else { return .insideJumpRadius }
        beginJump(
            to: destinationIndex, galaxy: galaxy, reduceMotion: reduceMotion,
            isIllegal: laneState == .knownUnlicensed || destinationState == .knownUnlicensed,
            isEmergency: false, fuelCost: fuelCost
        )
        return nil
    }

    /// Starts an accepted jump: it replaces any move order and starts aligning.
    mutating func beginJump(
        to destinationIndex: Int,
        galaxy: GalaxyMap,
        reduceMotion: Bool,
        isIllegal: Bool,
        isEmergency: Bool,
        fuelCost: Int
    ) {
        let heading = Jump.travelHeading(
            from: galaxy.systems[currentSystemIndex].mapPosition,
            to: galaxy.systems[destinationIndex].mapPosition
        )
        beginJump(JumpOrder(
            originIndex: currentSystemIndex,
            destinationIndex: destinationIndex,
            heading: heading,
            reduceMotion: reduceMotion,
            isIllegal: isIllegal,
            isEmergency: isEmergency,
            fuelCost: fuelCost,
            phase: .aligning
        ))
    }

    /// Drops the move order, its path and the boost.
    mutating func clearFlight() {
        autopilot.clearOrder()
        plannedPath = .empty
        booster = .off
    }

    mutating func beginJump(_ order: JumpOrder) {
        clearFlight()
        jump = order
    }

    /// One jump tick (029 FR-003, FR-004), called by `Simulation.advance`'s loop
    /// instead of the autopilot tick while a jump is active.
    ///
    /// Aligning: drifting back inside the radius cancels the jump; otherwise the
    /// ship turns toward the jump heading with no thrust, and alignment within
    /// tolerance starts the transition: the jump commits and is charged (SKY-116). Transitioning: the ship holds still and
    /// the countdown runs; at zero the destination becomes the current system and
    /// the ship is placed at its arrival edge, at rest, heading inward, with the
    /// arrival fade armed for the renderer.
    /// - Returns: the tick's engine activity (031 FR-001): the alignment turn's, or
    ///   `.zero` while transitioning, cancelling or arriving (031 contract C3).
    @discardableResult
    mutating func advanceJump() -> EngineActivity {
        guard var order = jump else { return .zero }
        switch order.phase {
        case .aligning:
            guard Jump.isOutsideJumpRadius(playerShip.position) else {
                jump = nil
                return .zero
            }
            let difference = Ship.wrapped(order.heading - playerShip.heading)
            if abs(difference) <= Jump.alignmentTolerance {
                let total = order.reduceMotion
                    ? Jump.reduceMotionTransitionTicks
                    : Jump.transitionTicks
                order.phase = .transitioning(ticksRemaining: total, totalTicks: total)
                jump = order
                ships[playerShipSlot].fuel.amount -= order.fuelCost
                if order.isEmergency { credits -= EmergencyJump.fee(credits: credits) }
                ships[playerShipSlot].velocity = .zero
                ships[playerShipSlot].angularVelocity = 0
                setFiring(false)
                return .zero
            }
            // Turn-only input: the target turn rate that would close the gap in
            // about a quarter second, clamped by ControlInput itself.
            let turn = difference / (playerShip.limits.maxAngularSpeed * 0.25)
            let activity = ships[playerShipSlot].step(ControlInput(thrust: 0, turn: turn))
            jump = order
            return activity
        case .transitioning(let remaining, let total):
            if remaining > 1 {
                order.phase = .transitioning(ticksRemaining: remaining - 1, totalTicks: total)
                jump = order
                return .zero
            }
            // Arrival: the destination replaces the current system (029 FR-004).
            // The edge point comes from the stored heading alone — opposite the
            // travel direction at the jump radius, `Jump.arrivalPosition`'s value.
            arrive(in: order.destinationIndex, heading: order.heading)
            jumpFadeTicksRemaining = total
            jumpFadeTotalTicks = total
            return .zero
        }
    }

    /// The arrival placement: the destination system, its edge, at rest, facing inward, the jump over,
    /// the old system's shots, canisters and explosions gone (SKY-60, SKY-64), the combat target
    /// left behind cleared (SKY-61) and the old system's other ships left behind with it (SKY-63):
    /// the active table holds the current
    /// system's ships, so a hostile does not follow the player through a jump.
    /// Arms no fade, so a loaded jump (032) has none. A route moves on when its next leg was the one
    /// flown and is dropped by any other arrival (SKY-56).
    mutating func arrive(in destinationIndex: Int, heading: Double) {
        if let leg = route?.next?.leg, leg.from == currentSystemIndex, leg.to == destinationIndex {
            route?.nextIndex += 1
            if route?.next == nil { route = nil }
        } else {
            route = nil
        }
        currentSystemIndex = destinationIndex
        ships[playerShipSlot].position = Vector2(x: -cos(heading), y: -sin(heading)) * Jump.jumpRadius
        ships[playerShipSlot].velocity = .zero
        ships[playerShipSlot].heading = heading
        ships[playerShipSlot].angularVelocity = 0
        projectiles.clear()
        loot.clear()
        explosions.clear()
        clearCombatTarget()
        var slot = 0
        while slot < ShipTable.capacity {
            defer { slot += 1 }
            guard let id = ships.id(inSlot: slot), slot != playerShipSlot else { continue }
            removeShip(id)
        }
        jump = nil
    }
}

extension SimulationState {
    /// Whether a jump is past alignment: it cannot be cancelled, and move orders are
    /// ignored until the ship arrives (029 clarifications).
    public var isJumpTransitioning: Bool {
        if case .transitioning = jump?.phase { return true }
        return false
    }

    /// A new move order replaces an aligning jump (029 clarifications); a
    /// transitioning jump cannot be cancelled and is left alone.
    mutating func cancelAligningJump() {
        if case .aligning = jump?.phase { jump = nil }
    }

    /// Fade alpha for the renderer in `0...1`: rising through the transition,
    /// falling through the arrival fade, zero otherwise (029 FR-006).
    public var jumpFadeAlpha: Double {
        if let progress = jump?.transitionProgress { return progress }
        guard jumpFadeTotalTicks > 0, jumpFadeTicksRemaining > 0 else { return 0 }
        return Double(jumpFadeTicksRemaining) / Double(jumpFadeTotalTicks)
    }
}
