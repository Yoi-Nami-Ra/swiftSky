import SwiftSkySimulation

/// What the player reads about jumping (SKY-116): the fuel, the next jump's cost, the emergency jump when
/// it is on offer, and why the last jump order was refused.
struct JumpStatus: Sendable, Equatable {
    var fuel: Int
    var capacity: Int
    /// The system the plotted route's next jump leads to, and its cost in fuel; `nil` without a route (SKY-56).
    var destinationIndex: Int?
    var cost: Int?
    /// The route the ship is flying, which the map compares its selection with.
    var underwayRoute: JumpRoute?
    var isUnderway: Bool { underwayRoute != nil }
    /// Credits the emergency jump costs; `nil` when it is not on offer.
    var emergencyFee: Int?
    var rejection: JumpRejection?
    /// Counts the refusals, so the same one twice is a change and is announced twice.
    var rejectionCount = 0

    /// The lines of the on-screen plate, top to bottom. `systemName` names a system by index. The keys
    /// are named where there is one; the jump key only when pressing it would start the flight.
    func lines(jumpKey: String?, emergencyKey: String?, mapKey: String?, systemName: (Int) -> String) -> [String] {
        func withKey(_ text: String, _ key: String?) -> String {
            key.map { UserFacingText.jumpKeyHint(text, key: $0) } ?? text
        }
        var lines = [UserFacingText.jumpFuel(fuel, capacity: capacity)]
        if let destinationIndex, let cost {
            let name = systemName(destinationIndex)
            lines.append(cost <= fuel
                ? withKey(UserFacingText.jumpNext(name, cost: cost), isUnderway ? nil : jumpKey)
                : UserFacingText.jumpNextNotEnoughFuel(name, cost: cost))
        } else if let mapKey {
            lines.append(withKey(UserFacingText.mapTitle, mapKey))
        }
        if let emergencyFee {
            lines.append(withKey(
                UserFacingText.jumpEmergency(systemName(GalaxyMap.homeIndex), fee: emergencyFee), emergencyKey
            ))
        }
        if let rejection {
            lines.append(UserFacingText.jumpRejection(rejection))
        }
        return lines
    }
}

/// When the frame loop publishes the jump status: on its first frame and on every change, like
/// `PausePublisher`. The status is rebuilt only when something it reads has changed.
struct JumpStatusPublisher {
    /// How long a refusal stays on screen, in seconds.
    static let rejectionSeconds = 5.0

    private struct Inputs: Equatable {
        var fuel: JumpFuel
        var credits: Int
        var system: Int
        var chart: GalaxyChart
        /// Its jumps share storage with the state's, so comparing them costs nothing.
        var route: JumpRoute?
        var rejection: JumpRejection?
        var rejectionCount: Int
    }

    private var published: Inputs?
    private var lastStatus: JumpStatus?
    private var rejection: JumpRejection?
    private var rejectionCount = 0
    private var rejectionEnd: Double?
    /// The route's stop reason last seen, so each stop is noted once.
    private var stopReason: JumpRejection?

    /// Notes a jump order's outcome: a refusal is shown, an accepted order clears the one before it.
    mutating func noteOrder(_ outcome: JumpRejection?) {
        rejection = outcome
        rejectionEnd = nil
        if outcome != nil { rejectionCount += 1 }
    }

    /// The status to publish now, or `nil` when nothing changed. `timestamp` is `nil` on a frame that
    /// read no clock.
    mutating func next(state: SimulationState, galaxy: GalaxyMap?, timestamp: Double?) -> JumpStatus? {
        guard let galaxy else { return nil }
        // A flight that stopped by itself is shown and announced like a refused order (SKY-56).
        if state.route?.stopReason != stopReason {
            stopReason = state.route?.stopReason
            if let stopReason { noteOrder(stopReason) }
        }
        if rejection != nil, let timestamp {
            let end = rejectionEnd ?? timestamp + Self.rejectionSeconds
            rejectionEnd = end
            if timestamp >= end { rejection = nil }
        }
        // Fuel is taken when a transition starts but the jump counts until arrival, so only a refusal is
        // published before it (SKY-56).
        if state.isJumpTransitioning, var status = lastStatus {
            guard status.rejection != rejection || status.rejectionCount != rejectionCount else { return nil }
            status.rejection = rejection
            status.rejectionCount = rejectionCount
            lastStatus = status
            return status
        }
        let fuel = state.playerShip.fuel
        let inputs = Inputs(
            fuel: fuel, credits: state.credits, system: state.currentSystemIndex, chart: state.chart,
            route: state.route, rejection: rejection, rejectionCount: rejectionCount
        )
        guard inputs != published else { return nil }
        published = inputs
        let next = state.route?.next
        let status = JumpStatus(
            fuel: fuel.amount,
            capacity: fuel.capacity,
            destinationIndex: next?.leg.to,
            cost: next?.fuelCost,
            underwayRoute: state.route?.isUnderway == true ? state.route : nil,
            emergencyFee: state.emergencyJumpUnavailable(galaxy: galaxy) == nil
                ? EmergencyJump.fee(credits: state.credits) : nil,
            rejection: rejection,
            rejectionCount: rejectionCount
        )
        lastStatus = status
        return status
    }
}
