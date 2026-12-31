// SavedGame.swift — the version-1 save file: its shape, its rules and the mapping to and from the
// state (032, SKY-57). Keys, defaults and rules: specs/032-save-load-game/data-model.md.
//
// A Foundation file (`Data`, `JSONEncoder`, `JSONDecoder`). Nothing here runs per frame.

import Foundation

/// Why a save was rejected (032 FR-005). A rejected save is never partly loaded or adjusted.
public enum SaveRejection: Error, Equatable, Sendable {
    case malformed(reason: String)
    case newerVersion(Int)
    case unknownID(String)
    case invalidValue(key: String)
}

/// A saved game. Systems, bodies and commodities are named by id (032 FR-002).
public struct SavedGame: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    struct Point: Codable, Equatable, Sendable {
        var x: Double
        var y: Double

        init(_ vector: Vector2) {
            x = vector.x
            y = vector.y
        }

        var vector: Vector2 { Vector2(x: x, y: y) }
        var isFinite: Bool { x.isFinite && y.isFinite }
    }

    struct SavedShip: Codable, Equatable, Sendable {
        var position: Point
        var velocity: Point
        var heading: Double
        var turnRate: Double
        var cargoCapacity: Int
        var hold: [String: Int]
        var hull: Double
        var shields: Double
        var shieldDelayTicks: Int
        var shieldClass: String
        var shieldOfflineTicks: Int
        var shieldResetTicks: Int
        var shieldCooldownTicks: Int
        var batteryCharge: Double
        var jumpFuel: Int
        var armour: Double
        /// Points by component id; undamaged components are left out.
        var internalDamage: [String: Double]
    }

    /// Exactly one of the two keys.
    struct Order: Codable, Equatable, Sendable {
        var destination: Point?
        var dockBody: String?
    }

    struct Jump: Codable, Equatable, Sendable {
        var destination: String
        var phase: String
        var reduceMotion: Bool
        var emergency: Bool
    }

    var version: Int
    var system: String
    var tickCount: UInt64
    var credits: Int
    var playerShipID: UInt64
    var nextShipID: UInt64
    /// `nil` in a save from before SKY-121.
    var randomSeed: UInt64?
    var randomDraws: UInt64
    var ship: SavedShip
    var docked: String?
    var order: Order?
    var jump: Jump?
    /// Chart states that differ from the new game's (SKY-117), by system id and
    /// by lane key. Absent in older saves: the new game's all-licensed chart.
    var chartSystems: [String: String]
    var chartLanes: [String: String]
    /// The plotted route's destinations still to jump to, in order from the current system (SKY-56).
    var route: [String]?
    var routeUnderway: Bool

    private static let aligning = "aligning"
    private static let transitioning = "transitioning"

    /// What `state` saves. Throws when an index in the state names nothing in the bundled data.
    public init(
        _ state: SimulationState,
        galaxy: GalaxyMap,
        commodities: CommodityList
    ) throws(SaveRejection) {
        func systemID(_ index: Int) throws(SaveRejection) -> String {
            guard galaxy.systems.indices.contains(index) else { throw .unknownID("system \(index)") }
            return galaxy.systems[index].system.id
        }
        system = try systemID(state.currentSystemIndex)
        let bodies = galaxy.systems[state.currentSystemIndex].system.bodies
        func bodyID(_ index: Int) throws(SaveRejection) -> String {
            guard bodies.indices.contains(index) else { throw .unknownID("body \(index)") }
            return bodies[index].id
        }

        let player = state.playerShip
        var hold: [String: Int] = [:]
        for index in 0..<CargoHold.maxCommodities where player.hold.amount(of: index) != 0 {
            guard index < commodities.count else { throw .invalidValue(key: "ship.hold") }
            hold[commodities[index].id] = player.hold.amount(of: index)
        }

        version = Self.currentVersion
        tickCount = state.tickCount
        credits = state.credits
        playerShipID = state.playerShipID.rawValue
        nextShipID = state.nextShipID.rawValue
        randomSeed = state.random.seed
        randomDraws = state.random.drawCount
        var internalDamage: [String: Double] = [:]
        for component in ShipComponent.allCases where player.internalDamage[component] > 0 {
            internalDamage[component.id] = player.internalDamage[component]
        }
        ship = SavedShip(
            position: Point(player.position),
            velocity: Point(player.velocity),
            heading: player.heading,
            turnRate: player.angularVelocity,
            cargoCapacity: player.hold.capacity,
            hold: hold,
            hull: player.health.hull,
            shields: player.health.shields,
            shieldDelayTicks: player.health.rechargeDelayRemaining,
            shieldClass: player.health.shieldClass.rawValue,
            shieldOfflineTicks: player.health.shieldsOfflineRemaining,
            shieldResetTicks: player.health.resetWaitRemaining,
            shieldCooldownTicks: player.health.cooldownRemaining,
            batteryCharge: player.energy.charge,
            jumpFuel: player.fuel.amount,
            armour: player.armour.current,
            internalDamage: internalDamage
        )
        if let target = state.docked {
            docked = try bodyID(target.bodyIndex)
        }
        if let flown = state.autopilot.order {
            if let target = flown.dockTarget {
                order = Order(destination: nil, dockBody: try bodyID(target.bodyIndex))
            } else {
                order = Order(destination: Point(flown.destination), dockBody: nil)
            }
        }
        chartSystems = state.chart.systems.mapValues(\.rawValue)
        chartLanes = state.chart.lanes.mapValues(\.rawValue)
        route = try state.route?.remaining.map { jump throws(SaveRejection) in try systemID(jump.leg.to) }
        routeUnderway = state.route?.isUnderway ?? false
        if let current = state.jump {
            jump = Jump(
                destination: try systemID(current.destinationIndex),
                phase: state.isJumpTransitioning ? Self.transitioning : Self.aligning,
                reduceMotion: current.reduceMotion,
                emergency: current.isEmergency
            )
        }
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(self)
    }

    /// Reads a save: the version first, so a newer file with another shape is `newerVersion`, then
    /// the shape and every rule that needs no bundled data.
    public static func decode(_ data: Data) throws(SaveRejection) -> SavedGame {
        struct Header: Decodable {
            let version: Int
        }
        func read<T: Decodable>(_ type: T.Type) throws(SaveRejection) -> T {
            do {
                return try JSONDecoder().decode(type, from: data)
            } catch {
                throw .malformed(reason: String(describing: error))
            }
        }
        try check(version: read(Header.self).version)
        let saved = try read(SavedGame.self)
        try saved.validate()
        return saved
    }

    /// The state this save loads as (032 FR-006, FR-007): the stored values, then the route, then the
    /// dock, the order issued again, or the jump. `freshSeed` is for a save that has no seed (SKY-121).
    public func state(
        galaxy: GalaxyMap,
        commodities: CommodityList,
        freshSeed: UInt64 = .random(in: .min ... .max)
    ) throws(SaveRejection) -> SimulationState {
        try validate()
        func systemIndex(_ id: String) throws(SaveRejection) -> Int {
            guard let index = galaxy.index(ofSystemID: id) else { throw .unknownID(id) }
            return index
        }
        let current = try systemIndex(system)
        let currentSystem = galaxy.systems[current].system
        func dockTarget(_ id: String) throws(SaveRejection) -> DockTarget {
            guard let index = currentSystem.bodies.firstIndex(where: { $0.id == id }),
                  let target = Docking.dockTarget(at: index, in: currentSystem)
            else { throw .unknownID(id) }
            return target
        }

        var amounts = InlineArray<16, Int>(repeating: 0)
        var sizes = InlineArray<16, Int>(repeating: 0)
        for (id, amount) in self.ship.hold {
            guard let index = commodities.index(ofID: id) else { throw .unknownID(id) }
            amounts[index] = amount
            sizes[index] = commodities[index].size
        }
        guard let hold = CargoHold(capacity: ship.cargoCapacity, restoring: amounts, sizes: sizes)
        else { throw .invalidValue(key: "ship.hold") }
        var player = Ship(
            position: ship.position.vector,
            velocity: ship.velocity.vector,
            heading: ship.heading,
            angularVelocity: ship.turnRate,
            hold: hold
        )
        guard let shieldClass = ShieldClass(rawValue: ship.shieldClass)
        else { throw .invalidValue(key: "ship.shieldClass") }
        player.health = ShipHealth(
            hull: ship.hull,
            shields: ship.shields,
            shieldClass: shieldClass,
            rechargeDelayRemaining: ship.shieldDelayTicks,
            shieldsOfflineRemaining: ship.shieldOfflineTicks,
            resetWaitRemaining: ship.shieldResetTicks,
            cooldownRemaining: ship.shieldCooldownTicks
        )
        player.energy = ShipEnergy(charge: ship.batteryCharge)
        player.fuel = JumpFuel(amount: ship.jumpFuel)
        player.armour = ShipArmour(current: ship.armour)
        for (id, points) in ship.internalDamage {
            guard let component = ShipComponent.allCases.first(where: { $0.id == id })
            else { throw .unknownID(id) }
            player.internalDamage.add(points, to: component)
        }

        var state = SimulationState()
        // Before any order: the planned path records the tick.
        state.tickCount = tickCount
        state.currentSystemIndex = current
        state.credits = credits
        state.random = randomSeed.map { SimulationRandom(seed: $0, drawCount: randomDraws) }
            ?? SimulationRandom(seed: freshSeed)
        state.playerShipID = ShipID(rawValue: playerShipID)
        state.nextShipID = ShipID(rawValue: nextShipID)
        state.ships = ShipTable(playerID: state.playerShipID, ship: player)
        for id in chartSystems.keys { _ = try systemIndex(id) }
        for key in chartLanes.keys {
            let ids = key.split(separator: "|", omittingEmptySubsequences: false)
            guard ids.count == 2 else { throw .invalidValue(key: "chartLanes") }
            _ = try systemIndex(String(ids[0]))
            _ = try systemIndex(String(ids[1]))
        }
        state.chart = GalaxyChart(
            systems: chartSystems.compactMapValues(ChartState.init(rawValue:)),
            lanes: chartLanes.compactMapValues(ChartState.init(rawValue:))
        )

        // Before the jump, so that an arrival moves the route on (SKY-56).
        if let route {
            let destinations = try route.map { id throws(SaveRejection) in try systemIndex(id) }
            let legs = zip([current] + destinations, destinations).compactMap { from, to in
                galaxy.chartedLeg(from: from, to: to, chart: state.chart)
            }
            // A leg the chart or the map no longer has drops the whole route.
            if legs.count == destinations.count {
                state.route = JumpRoute(legs: legs, galaxy: galaxy, fuel: player.fuel)
                state.route?.isUnderway = routeUnderway
            }
        }

        if let docked {
            state.docked = try dockTarget(docked)
        } else if let order {
            let target = try order.dockBody.map { id throws(SaveRejection) in try dockTarget(id) }
            // Never hit-tested: a plain order inside a dock zone stays plain.
            guard let destination = target?.centre ?? order.destination?.vector,
                  let restored = MoveOrder(destination: destination, dockTarget: target)
            else { throw .invalidValue(key: "order") }
            state.fly(restored)
        } else if let jump {
            let destination = try systemIndex(jump.destination)
            if jump.phase == Self.aligning {
                // A refusal (lane gone, inside the radius) loads without a jump.
                if jump.emergency {
                    // Accepting it drops the route; a saved one was plotted since, so it stays.
                    let plotted = state.route
                    state.setEmergencyJumpOrder(galaxy: galaxy, reduceMotion: jump.reduceMotion)
                    state.route = plotted
                } else {
                    state.setJumpOrder(to: destination, galaxy: galaxy, reduceMotion: jump.reduceMotion)
                }
            } else {
                // Already charged: a jump is saved past alignment only after it committed (SKY-116).
                state.arrive(
                    in: destination,
                    heading: SwiftSkySimulation.Jump.travelHeading(
                        from: galaxy.systems[current].mapPosition,
                        to: galaxy.systems[destination].mapPosition
                    )
                )
            }
        }
        return state
    }

    private static func check(version: Int) throws(SaveRejection) {
        if version > currentVersion { throw .newerVersion(version) }
        if version < 1 { throw .invalidValue(key: "version") }
    }

    /// The value rules of data-model.md. Ids are checked in `state(galaxy:commodities:)`.
    private func validate() throws(SaveRejection) {
        func require(_ ok: Bool, _ key: String) throws(SaveRejection) {
            if !ok { throw .invalidValue(key: key) }
        }
        try Self.check(version: version)
        try require(tickCount <= UInt64(Int64.max), "tickCount")
        try require(credits >= 0, "credits")
        try require(playerShipID != 0, "playerShipID")
        try require(nextShipID > playerShipID, "nextShipID")
        try require(ship.position.isFinite, "ship.position")
        try require(ship.velocity.isFinite, "ship.velocity")
        try require(ship.heading > -.pi && ship.heading <= .pi, "ship.heading")
        try require(ship.turnRate.isFinite, "ship.turnRate")
        try require(ship.cargoCapacity >= 0, "ship.cargoCapacity")
        // The capacity is no rule here: a commodity may have grown since the save (SKY-130).
        try require(ship.hold.values.allSatisfy { $0 >= 0 }, "ship.hold")
        try require((0...ShipHealth.defaultHull).contains(ship.hull), "ship.hull")
        try require((0...ShipHealth.defaultShields).contains(ship.shields), "ship.shields")
        try require(ship.shieldDelayTicks >= 0, "ship.shieldDelayTicks")
        try require(ShieldClass(rawValue: ship.shieldClass) != nil, "ship.shieldClass")
        try require(ship.shieldOfflineTicks >= 0, "ship.shieldOfflineTicks")
        try require(ship.shieldResetTicks >= 0, "ship.shieldResetTicks")
        try require(ship.shieldCooldownTicks >= 0, "ship.shieldCooldownTicks")
        // No upper rule: the battery may have shrunk since the save (SKY-119).
        try require(ship.batteryCharge.isFinite && ship.batteryCharge >= 0, "ship.batteryCharge")
        // No upper rule, for the same reason (SKY-116).
        try require(ship.jumpFuel >= 0, "ship.jumpFuel")
        // No upper rule for either: the maximums may have changed since the save (SKY-121).
        try require(ship.armour.isFinite && ship.armour >= 0, "ship.armour")
        try require(ship.internalDamage.values.allSatisfy { $0.isFinite && $0 >= 0 }, "ship.internalDamage")
        if let order {
            try require((order.destination == nil) != (order.dockBody == nil), "order")
            try require(order.destination?.isFinite ?? true, "order.destination")
        }
        if let jump {
            try require(jump.phase == Self.aligning || jump.phase == Self.transitioning, "jump.phase")
        }
        try require(chartSystems.values.allSatisfy { ChartState(rawValue: $0) != nil }, "chartSystems")
        try require(chartLanes.values.allSatisfy { ChartState(rawValue: $0) != nil }, "chartLanes")
        try require(order == nil || docked == nil, "order")
        try require(jump == nil || (docked == nil && order == nil), "jump")
    }
}

// The defaults for absent keys (032 FR-003): the new game's values. In extensions, so the memberwise
// initialisers stay.
extension SavedGame {
    public init(from decoder: any Decoder) throws {
        let keys = try decoder.container(keyedBy: CodingKeys.self)
        let new = SimulationState()
        version = try keys.decode(Int.self, forKey: .version)
        system = try keys.decode(String.self, forKey: .system)
        tickCount = try keys.decodeIfPresent(UInt64.self, forKey: .tickCount) ?? new.tickCount
        credits = try keys.decodeIfPresent(Int.self, forKey: .credits) ?? new.credits
        playerShipID = try keys.decodeIfPresent(UInt64.self, forKey: .playerShipID)
            ?? new.playerShipID.rawValue
        nextShipID = try keys.decodeIfPresent(UInt64.self, forKey: .nextShipID) ?? new.nextShipID.rawValue
        randomSeed = try keys.decodeIfPresent(UInt64.self, forKey: .randomSeed)
        randomDraws = try keys.decodeIfPresent(UInt64.self, forKey: .randomDraws) ?? 0
        ship = try keys.decode(SavedShip.self, forKey: .ship)
        docked = try keys.decodeIfPresent(String.self, forKey: .docked)
        order = try keys.decodeIfPresent(Order.self, forKey: .order)
        jump = try keys.decodeIfPresent(Jump.self, forKey: .jump)
        chartSystems = try keys.decodeIfPresent([String: String].self, forKey: .chartSystems) ?? [:]
        chartLanes = try keys.decodeIfPresent([String: String].self, forKey: .chartLanes) ?? [:]
        route = try keys.decodeIfPresent([String].self, forKey: .route)
        routeUnderway = try keys.decodeIfPresent(Bool.self, forKey: .routeUnderway) ?? false
    }
}

extension SavedGame.SavedShip {
    init(from decoder: any Decoder) throws {
        let keys = try decoder.container(keyedBy: CodingKeys.self)
        let new = Ship()
        position = try keys.decode(SavedGame.Point.self, forKey: .position)
        velocity = try keys.decodeIfPresent(SavedGame.Point.self, forKey: .velocity)
            ?? SavedGame.Point(new.velocity)
        heading = try keys.decodeIfPresent(Double.self, forKey: .heading) ?? new.heading
        turnRate = try keys.decodeIfPresent(Double.self, forKey: .turnRate) ?? new.angularVelocity
        cargoCapacity = try keys.decodeIfPresent(Int.self, forKey: .cargoCapacity) ?? new.hold.capacity
        hold = try keys.decodeIfPresent([String: Int].self, forKey: .hold) ?? [:]
        hull = try keys.decodeIfPresent(Double.self, forKey: .hull) ?? new.health.hull
        shields = try keys.decodeIfPresent(Double.self, forKey: .shields) ?? new.health.shields
        shieldDelayTicks = try keys.decodeIfPresent(Int.self, forKey: .shieldDelayTicks)
            ?? new.health.rechargeDelayRemaining
        shieldClass = try keys.decodeIfPresent(String.self, forKey: .shieldClass)
            ?? new.health.shieldClass.rawValue
        shieldOfflineTicks = try keys.decodeIfPresent(Int.self, forKey: .shieldOfflineTicks)
            ?? new.health.shieldsOfflineRemaining
        shieldResetTicks = try keys.decodeIfPresent(Int.self, forKey: .shieldResetTicks)
            ?? new.health.resetWaitRemaining
        shieldCooldownTicks = try keys.decodeIfPresent(Int.self, forKey: .shieldCooldownTicks)
            ?? new.health.cooldownRemaining
        batteryCharge = try keys.decodeIfPresent(Double.self, forKey: .batteryCharge) ?? new.energy.charge
        jumpFuel = try keys.decodeIfPresent(Int.self, forKey: .jumpFuel) ?? new.fuel.amount
        armour = try keys.decodeIfPresent(Double.self, forKey: .armour) ?? new.armour.current
        internalDamage = try keys.decodeIfPresent([String: Double].self, forKey: .internalDamage) ?? [:]
    }
}

extension SavedGame.Jump {
    init(from decoder: any Decoder) throws {
        let keys = try decoder.container(keyedBy: CodingKeys.self)
        destination = try keys.decode(String.self, forKey: .destination)
        phase = try keys.decode(String.self, forKey: .phase)
        reduceMotion = try keys.decodeIfPresent(Bool.self, forKey: .reduceMotion) ?? false
        emergency = try keys.decodeIfPresent(Bool.self, forKey: .emergency) ?? false
    }
}
