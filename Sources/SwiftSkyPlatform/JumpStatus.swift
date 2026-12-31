import SwiftSkySimulation

/// What the player reads about jumping (SKY-116): the fuel, the next jump's cost, the emergency jump when
/// it is on offer, and why the last jump order was refused.
struct JumpStatus: Sendable, Equatable {
    var fuel: Int
    var capacity: Int
    /// The system a jump order leads to now, and its cost in fuel; `nil` without a lane.
    var destinationIndex: Int?
    var cost: Int?
    /// Credits the emergency jump costs; `nil` when it is not on offer.
    var emergencyFee: Int?
    var rejection: JumpRejection?
    /// Counts the refusals, so the same one twice is a change and is announced twice.
    var rejectionCount = 0

    /// The destination of a jump order until the galaxy map screen (SKY-56) selects one: the first
    /// neighbour whose lane and system are on the chart, unlicensed ones included.
    static func destination(for state: SimulationState, galaxy: GalaxyMap) -> Int? {
        let current = state.currentSystemIndex
        return galaxy.neighbours(of: current).first { neighbour in
            let origin = galaxy.systems[current].system.id
            let id = galaxy.systems[neighbour].system.id
            return state.chart.state(ofLaneBetween: origin, and: id).isKnown
                && state.chart.state(ofSystem: id).isKnown
        }
    }

    /// The lines of the on-screen plate, top to bottom. `systemName` names a system by index. The keys
    /// are named where there is one.
    func lines(jumpKey: String?, emergencyKey: String?, systemName: (Int) -> String) -> [String] {
        func withKey(_ text: String, _ key: String?) -> String {
            key.map { UserFacingText.jumpKeyHint(text, key: $0) } ?? text
        }
        var lines = [UserFacingText.jumpFuel(fuel, capacity: capacity)]
        if let destinationIndex, let cost {
            let name = systemName(destinationIndex)
            lines.append(cost <= fuel
                ? withKey(UserFacingText.jumpNext(name, cost: cost), jumpKey)
                : UserFacingText.jumpNextNotEnoughFuel(name, cost: cost))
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
        var rejection: JumpRejection?
        var rejectionCount: Int
    }

    private var published: Inputs?
    private var rejection: JumpRejection?
    private var rejectionCount = 0
    private var rejectionEnd: Double?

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
        if rejection != nil, let timestamp {
            let end = rejectionEnd ?? timestamp + Self.rejectionSeconds
            rejectionEnd = end
            if timestamp >= end { rejection = nil }
        }
        let fuel = state.playerShip.fuel
        let inputs = Inputs(
            fuel: fuel, credits: state.credits, system: state.currentSystemIndex, chart: state.chart,
            rejection: rejection, rejectionCount: rejectionCount
        )
        guard inputs != published else { return nil }
        published = inputs
        let destination = JumpStatus.destination(for: state, galaxy: galaxy)
        return JumpStatus(
            fuel: fuel.amount,
            capacity: fuel.capacity,
            destinationIndex: destination,
            cost: destination.flatMap { state.jumpFuelCost(to: $0, galaxy: galaxy) },
            emergencyFee: state.emergencyJumpUnavailable(galaxy: galaxy) == nil
                ? EmergencyJump.fee(credits: state.credits) : nil,
            rejection: rejection,
            rejectionCount: rejectionCount
        )
    }
}
