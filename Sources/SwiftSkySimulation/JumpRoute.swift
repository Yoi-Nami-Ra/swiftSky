// JumpRoute.swift — the plotted route, the map's selection and the flight along the route (SKY-56).
//
// A tick has no galaxy, so every leg's heading and fuel are worked out when the route is plotted. This file
// imports the C library only, for `cos` and `sin`.

#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// One jump of a route, with all a tick needs to fly it.
public struct RouteJump: Sendable, Equatable {
    public let leg: RouteLeg
    /// The destination's map direction, radians in (−π, π].
    public let heading: Double
    public let fuelCost: Int
}

/// A plotted route and how far along it the ship is.
public struct JumpRoute: Sendable, Equatable {
    /// Every jump, flown ones included; never empty.
    public let jumps: [RouteJump]
    /// The jump to fly next. Arrival moves it on, so the array is never changed (no allocation).
    public internal(set) var nextIndex = 0
    /// Whether the jumps still to come use the Reduce Motion transition.
    public internal(set) var reduceMotion = false
    /// Whether the ship is flying the route.
    public internal(set) var isUnderway = false
    /// Why the flight stopped by itself.
    public internal(set) var stopReason: JumpRejection?

    /// `nil` for no legs.
    public init?(legs: [RouteLeg], galaxy: GalaxyMap, fuel: JumpFuel) {
        guard !legs.isEmpty else { return nil }
        jumps = legs.map { leg in
            let origin = galaxy.systems[leg.from].mapPosition
            let destination = galaxy.systems[leg.to].mapPosition
            return RouteJump(
                leg: leg,
                heading: Jump.travelHeading(from: origin, to: destination),
                fuelCost: fuel.cost(from: origin, to: destination)
            )
        }
    }

    public var next: RouteJump? { jumps.indices.contains(nextIndex) ? jumps[nextIndex] : nil }

    /// The jumps still to fly.
    public var remaining: ArraySlice<RouteJump> { jumps[nextIndex...] }

    /// The system the route ends in.
    public var destination: Int { jumps[jumps.count - 1].leg.to }

    /// Whether the ship is flying this route and `other` has the same jumps left.
    public func isFlying(_ other: JumpRoute) -> Bool { isUnderway && remaining == other.remaining }

    /// What the remaining jumps cost.
    public var fuelCost: Int {
        remaining.reduce(0) { total, jump in
            let (sum, overflow) = total.addingReportingOverflow(jump.fuelCost)
            return overflow ? .max : sum
        }
    }
}

/// What selecting a system on the map found.
public enum MapPlotResult: Sendable, Equatable {
    case route(JumpRoute)
    case alreadyHere
    case unreachable(RouteRejection)
}

/// The system selected on the map and what was found there.
public struct MapPlot: Sendable, Equatable {
    public let destination: Int
    public let result: MapPlotResult
}

extension SimulationState {
    /// How far past the jump radius a ship leaving it on a route is sent, world units.
    static let routeExitMargin: Double = 200

    /// Whether no tick runs: paused, or the map open in flight. Docked, the world runs on under the map.
    public var isHeld: Bool { paused || (mapOpen && docked == nil) }

    /// Opens the map with the plotted route's destination selected. Does nothing over the market or in a
    /// jump's transition.
    public mutating func openMap() {
        guard !mapOpen, !marketOpen, !isJumpTransitioning else { return }
        mapOpen = true
        // The route as it stands: opening the map never plots it again.
        mapPlot = route.map { MapPlot(destination: $0.destination, result: .route($0)) }
    }

    /// Closes the map and drops its selection.
    public mutating func closeMap() {
        mapOpen = false
        mapPlot = nil
    }

    /// Selects a system on the open map and plots the way there from the current one. The route follows the
    /// selection unless one is being flown.
    public mutating func plotRoute(to destination: Int, galaxy: GalaxyMap) {
        guard mapOpen else { return }
        let result: MapPlotResult
        switch galaxy.chartedRoute(from: currentSystemIndex, to: destination, chart: chart) {
        case .unreachable(let rejection):
            result = .unreachable(rejection)
        case .route(_, let legs):
            result = JumpRoute(legs: legs, galaxy: galaxy, fuel: playerShip.fuel).map { .route($0) }
                ?? .alreadyHere
        }
        mapPlot = MapPlot(destination: destination, result: result)
        guard route?.isUnderway != true else { return }
        if case .route(let plotted) = result {
            route = plotted
        } else {
            route = nil
        }
    }

    /// Flies the map's selected route, or else the plotted one: the map closes, a docked ship undocks and
    /// any order or aligning jump ends. Confirming the route already being flown only closes the map.
    ///
    /// - Returns: the rejection, which changes nothing, or `nil`.
    @discardableResult
    public mutating func flyRoute(reduceMotion: Bool) -> JumpRejection? {
        var candidate = route
        if case .route(let selected) = mapPlot?.result { candidate = selected }
        if let route, let candidate, route.isFlying(candidate) {
            closeMap()
            return nil
        }
        if isJumpTransitioning { return .alreadyJumping }
        guard var flown = candidate, let next = flown.next, next.leg.from == currentSystemIndex else {
            return .noRoutePlotted
        }
        guard next.fuelCost <= playerShip.fuel.amount else { return .insufficientFuel }
        closeMap()
        undock()
        clearFlight()
        jump = nil
        flown.isUnderway = true
        flown.reduceMotion = reduceMotion
        flown.stopReason = nil
        route = flown
        return nil
    }

    /// Passes a changed Reduce Motion setting on to the jumps still to come.
    public mutating func setRouteReduceMotion(_ value: Bool) {
        route?.reduceMotion = value
    }

    /// The route's part of a tick: between jumps, leaves the jump radius and then starts the next one. A
    /// leg the tank does not cover stops the flight first.
    mutating func continueRoute() {
        guard docked == nil, jump == nil, let route, route.isUnderway, let next = route.next else { return }
        guard next.fuelCost <= playerShip.fuel.amount else {
            self.route?.isUnderway = false
            self.route?.stopReason = .insufficientFuel
            return
        }
        let position = playerShip.position
        if Jump.isOutsideJumpRadius(position) {
            beginJump(JumpOrder(
                originIndex: currentSystemIndex,
                destinationIndex: next.leg.to,
                heading: next.heading,
                reduceMotion: route.reduceMotion,
                isIllegal: !next.leg.isLegal,
                isEmergency: false,
                fuelCost: next.fuelCost,
                phase: .aligning
            ))
        } else if autopilot.order == nil {
            // Straight out, the shortest way; from the exact centre, toward the next system.
            let length = (position.x * position.x + position.y * position.y).squareRoot()
            let outward = length > 0
                ? Vector2(x: position.x / length, y: position.y / length)
                : Vector2(x: cos(next.heading), y: sin(next.heading))
            if let order = MoveOrder(destination: outward * (Jump.jumpRadius + Self.routeExitMargin)) {
                fly(order)
            }
        }
    }

    /// Stops flying the route, which stays plotted.
    mutating func endRouteFlight() {
        route?.isUnderway = false
    }
}
