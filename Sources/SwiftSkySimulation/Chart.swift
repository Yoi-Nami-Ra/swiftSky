// Chart.swift — charted and licensed lanes and systems (SKY-117): what the player
// knows about the galaxy, on top of GalaxyMap's systems and lanes (SKY-54).

/// How a system or a lane stands on the player's chart (SKY-117).
public enum ChartState: String, Sendable, Equatable, CaseIterable {
    /// Not on the chart: drawn on the map only as a nameless mark, never routed through, never jumped.
    case unknown
    /// On the chart without a licence: shown and routable, but a leg over it is
    /// illegal and is reported as such.
    case knownUnlicensed = "known-unlicensed"
    /// On the chart with a licence: shown, routable and legal.
    case licensed
    /// Kept off the chart by the story: drawn on the map only as a nameless mark, never routed through, never
    /// jumped, however it is reached.
    case storyHidden = "story-hidden"

    /// Whether the chart shows it and routing may use it.
    public var isKnown: Bool { self == .knownUnlicensed || self == .licensed }

    /// Whether travelling it is legal.
    public var isLegal: Bool { self == .licensed }
}

/// The player's chart: a state per system and per lane, named by system id so it
/// survives the galaxy data being reordered. Only departures from the new game's
/// chart are stored; everything unlisted stands as the new game has it.
///
/// The new game's chart is all-licensed: every bundled system and lane is known
/// and legal, which is also the older-save default (032 FR-003), so routes in
/// older saves keep working exactly as they did.
public struct GalaxyChart: Sendable, Equatable {
    /// The new game's chart: all-licensed, nothing stored.
    public static let newGame = GalaxyChart()

    /// System states that differ from the new game's, by system id.
    public internal(set) var systems: [String: ChartState]
    /// Lane states that differ from the new game's, by `laneKey(_:_:)`.
    public internal(set) var lanes: [String: ChartState]

    public init(systems: [String: ChartState] = [:], lanes: [String: ChartState] = [:]) {
        self.systems = systems.filter { $0.value != .licensed }
        self.lanes = lanes.filter { $0.value != .licensed }
    }

    /// A lane's key: its two system ids, sorted, joined — a lane runs both ways.
    public static func laneKey(_ a: String, _ b: String) -> String {
        a < b ? "\(a)|\(b)" : "\(b)|\(a)"
    }

    public func state(ofSystem id: String) -> ChartState {
        systems[id] ?? .licensed
    }

    public func state(ofLaneBetween a: String, and b: String) -> ChartState {
        lanes[Self.laneKey(a, b)] ?? .licensed
    }

    public mutating func setState(_ state: ChartState, ofSystem id: String) {
        systems[id] = state == .licensed ? nil : state
    }

    public mutating func setState(_ state: ChartState, ofLaneBetween a: String, and b: String) {
        lanes[Self.laneKey(a, b)] = state == .licensed ? nil : state
    }
}

/// One leg of a charted route, with the legality the chart gives it (SKY-117).
public struct RouteLeg: Sendable, Equatable {
    public let from: Int
    public let to: Int
    /// The lane's chart state.
    public let state: ChartState
    /// The destination system's chart state: entering a known-unlicensed
    /// system is illegal even over a licensed lane.
    public let destinationState: ChartState

    /// False for an unlicensed lane or destination, which is reported,
    /// never silently dropped or silently allowed.
    public var isLegal: Bool { state.isLegal && destinationState.isLegal }
}

/// Why no charted route exists (SKY-117).
public enum RouteRejection: Sendable, Equatable {
    /// An index outside the map.
    case invalidIndex
    /// The destination is not on the chart (unknown or story-hidden).
    case destinationNotCharted
    /// The destination is on the chart but no known lane reaches it — the
    /// visible-but-unreachable case.
    case noKnownRoute
}

/// A charted route, or the named reason there is none (SKY-117).
public enum ChartedRoute: Sendable, Equatable {
    /// A route from `from`, leg by leg; no legs when start is destination.
    case route(from: Int, legs: [RouteLeg])
    case unreachable(RouteRejection)

    /// The systems visited, both ends included; empty when unreachable.
    /// A route from a system to itself is just that system.
    public var systems: [Int] {
        guard case .route(let from, let legs) = self else { return [] }
        return [from] + legs.map(\.to)
    }

    /// Whether every leg is legal; false when unreachable or any leg unlicensed.
    public var isLegal: Bool {
        guard case .route(_, let legs) = self else { return false }
        return legs.allSatisfy(\.isLegal)
    }
}

extension GalaxyMap {
    /// The leg from `start` to its neighbour `destination`, or `nil` unless the chart knows the lane and
    /// the system.
    public func chartedLeg(from start: Int, to destination: Int, chart: GalaxyChart) -> RouteLeg? {
        guard neighbours(of: start).contains(destination) else { return nil }
        let lane = chart.state(
            ofLaneBetween: systems[start].system.id, and: systems[destination].system.id
        )
        let destinationState = chart.state(ofSystem: systems[destination].system.id)
        guard lane.isKnown, destinationState.isKnown else { return nil }
        return RouteLeg(from: start, to: destination, state: lane, destinationState: destinationState)
    }

    /// A route over known lanes only, fewest jumps, with each leg's legality
    /// (SKY-117). Unknown and story-hidden lanes and systems are never routed
    /// through; an unlicensed leg is kept and flagged. Equally short routes are
    /// settled by the lower system index, as `route(from:to:)` settles them.
    public func chartedRoute(from start: Int, to destination: Int, chart: GalaxyChart) -> ChartedRoute {
        guard systems.indices.contains(start), systems.indices.contains(destination) else {
            return .unreachable(.invalidIndex)
        }
        guard chart.state(ofSystem: systems[destination].system.id).isKnown else {
            return .unreachable(.destinationNotCharted)
        }
        if start == destination { return .route(from: start, legs: []) }
        // The leg that first reached each system.
        var previous: [Int: RouteLeg] = [:]
        var queue = [start]
        var head = 0
        while head < queue.count {
            let current = queue[head]
            head += 1
            for next in neighbours(of: current) where next != start && previous[next] == nil {
                guard let leg = chartedLeg(from: current, to: next, chart: chart) else { continue }
                previous[next] = leg
                if next == destination {
                    var legs: [RouteLeg] = []
                    var step = destination
                    while let leg = previous[step] {
                        legs.append(leg)
                        step = leg.from
                    }
                    return .route(from: start, legs: legs.reversed())
                }
                queue.append(next)
            }
        }
        return .unreachable(.noKnownRoute)
    }
}
