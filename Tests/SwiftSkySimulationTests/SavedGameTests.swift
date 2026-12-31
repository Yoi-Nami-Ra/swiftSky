import Foundation
import Testing

@testable import SwiftSkySimulation

/// The save file (032, SKY-57): round trips of every state shape, defaults and rejections.
@Suite("Saved game")
struct SavedGameTests {
    private let galaxy: GalaxyMap
    private let commodities: CommodityList
    private let haven: StarSystem

    init() throws {
        galaxy = try GalaxyMap.load()
        commodities = try CommodityList.load()
        haven = galaxy.systems[0].system
    }

    /// Saves, reads the bytes back and rebuilds the state.
    private func reload(_ state: SimulationState) throws -> SimulationState {
        let data = try SavedGame(state, galaxy: galaxy, commodities: commodities).encoded()
        return try SavedGame.decode(data).state(galaxy: galaxy, commodities: commodities)
    }

    /// A ship mid-flight with every saved value away from its default.
    private func flying(at position: Vector2 = Vector2(x: 120.5, y: -0.0)) -> SimulationState {
        var ship = Ship(
            position: position,
            velocity: Vector2(x: -0.0, y: 3.25),
            heading: 1.5,
            angularVelocity: 0.125
        )
        _ = ship.hold.add(3, of: "ore", in: commodities)
        var state = SimulationState(tickCount: 5_400, ship: ship)
        state.credits = 940
        state.insertShip(Ship())
        state.random = SimulationRandom(seed: .max)
        state.damage(230)
        state.playerShip.armour = ShipArmour(current: 12.5)
        state.playerShip.internalDamage.add(7.25, to: .engine)
        state.playerShip.internalDamage.add(10, to: .shieldGenerator)
        _ = state.playerShip.energy.draw(62.7)
        return state
    }

    /// Exact equality of everything a save keeps.
    private func expectSaved(_ loaded: SimulationState, equals state: SimulationState) {
        #expect(loaded.tickCount == state.tickCount)
        #expect(loaded.currentSystemIndex == state.currentSystemIndex)
        #expect(loaded.credits == state.credits)
        #expect(loaded.playerShipID == state.playerShipID)
        #expect(loaded.nextShipID == state.nextShipID)
        #expect(bits(loaded.playerShip) == bits(state.playerShip))
        #expect(bits(loaded.playerShip.health) == bits(state.playerShip.health))
        #expect(bits(loaded.playerShip.energy) == bits(state.playerShip.energy))
        #expect(armourBits(loaded.playerShip) == armourBits(state.playerShip))
        #expect(loaded.random == state.random)
        #expect(loaded.playerShip.hold == state.playerShip.hold)
        #expect(bits(loaded.docked) == bits(state.docked))
        #expect(loaded.autopilot.order == state.autopilot.order)
        #expect(loaded.jump == state.jump)
        #expect(!loaded.marketOpen)
        #expect(loaded.tradeReceipt == SimulationState().tradeReceipt)
        #expect(loaded.jumpFadeAlpha == (state.jump?.transitionProgress ?? 0))
    }

    @Test func freeShip() throws {
        let state = flying()
        let loaded = try reload(state)
        expectSaved(loaded, equals: state)
        #expect(loaded.plannedPath == .empty)
    }

    @Test func moveOrderIsIssuedAgainAndStaysPlain() throws {
        var state = flying()
        // Inside Cradle's dock zone, given without a system: a plain order.
        state.setOrder(to: Vector2(x: 400, y: -0.0))
        let loaded = try reload(state)
        expectSaved(loaded, equals: state)
        #expect(loaded.autopilot.order?.dockTarget == nil)
        #expect(bits(loaded.plannedPath) == bits(state.plannedPath))
    }

    @Test func dockOrder() throws {
        var state = flying()
        state.setOrder(to: Vector2(x: 410, y: 0), system: haven)
        let loaded = try reload(state)
        #expect(loaded.autopilot.order?.dockTarget?.bodyIndex == 3)
        expectSaved(loaded, equals: state)
        #expect(bits(loaded.plannedPath) == bits(state.plannedPath))
    }

    @Test func aligningJumpIsOrderedAgain() throws {
        var state = flying(at: Vector2(x: Jump.jumpRadius + 100, y: 0))
        #expect(state.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: true) == nil)
        let loaded = try reload(state)
        expectSaved(loaded, equals: state)
        #expect(loaded.jump?.phase == .aligning)
        #expect(loaded.jump?.reduceMotion == true)
    }

    @Test func transitioningJumpLoadsArrivedWithoutFade() throws {
        var state = flying(at: Vector2(x: Jump.jumpRadius + 100, y: 0))
        state.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false)
        while !state.isJumpTransitioning { state = Simulation.advance(state, ticks: 1) }
        let loaded = try reload(state)
        let arrived = Simulation.advance(state, ticks: Jump.transitionTicks)
        #expect(arrived.currentSystemIndex == 1)
        #expect(loaded.currentSystemIndex == 1)
        #expect(loaded.jump == nil)
        #expect(loaded.jumpFadeAlpha == 0)
        #expect(bits(loaded.playerShip) == bits(arrived.playerShip))
    }

    @Test func dockedLoadsDockedWithTheMarketClosed() throws {
        var state = flying(at: Vector2(x: 400, y: 0))
        state.dock(at: try #require(Docking.dockTarget(under: Vector2(x: 400, y: 0), in: haven)))
        state.marketOpen = true
        let loaded = try reload(state)
        #expect(loaded.docked != nil)
        expectSaved(loaded, equals: state)
    }

    @Test func arrivedOrderLoadsArrived() throws {
        var state = SimulationState()
        state.setOrder(to: Vector2(x: 0, y: 50))
        state = Simulation.advance(state, ticks: 600)
        #expect(state.autopilot.phase == .arrived)
        #expect(try reload(state).autopilot.phase == .arrived)
    }

    @Test func jumpOverAMissingLaneIsDropped() throws {
        var state = flying(at: Vector2(x: Jump.jumpRadius + 100, y: 0))
        state.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false)
        var saved = try SavedGame(state, galaxy: galaxy, commodities: commodities)
        // Anvil has no lane from Haven.
        saved.jump?.destination = "anvil"
        let loaded = try saved.state(galaxy: galaxy, commodities: commodities)
        #expect(loaded.jump == nil)
        #expect(loaded.currentSystemIndex == 0)
    }

    @Test func essentialKeysAloneLoadWithDefaults() throws {
        let url = try #require(Bundle.module.url(
            forResource: "save-v1-essential", withExtension: "json", subdirectory: "Fixtures"
        ))
        let loaded = try SavedGame.decode(Data(contentsOf: url))
            .state(galaxy: galaxy, commodities: commodities, freshSeed: 0)
        let expected = SimulationState(
            tickCount: 0,
            ship: Ship(position: Vector2(x: 120.5, y: -40), velocity: .zero, heading: 0, angularVelocity: 0)
        )
        #expect(loaded == expected)
    }

    /// The reason a file is refused, from either step of a load; `nil` when it loads.
    private func rejection(_ json: String) -> SaveRejection? {
        do {
            _ = try SavedGame.decode(Data(json.utf8)).state(galaxy: galaxy, commodities: commodities)
            return nil
        } catch {
            return error
        }
    }

    /// A version-1 file with `top` added beside the essential keys and `ship` inside the ship.
    private func file(_ top: String = "", ship: String = "", system: String = "haven") -> String {
        """
        {"version": 1, "system": "\(system)", "ship": {"position": {"x": 0, "y": 0}\(ship)}\(top)}
        """
    }

    @Test func brokenFilesAreMalformed() {
        let files = [
            "",
            "not json",
            "{}",
            #"{"version": 1, "ship": {"position": {"x": 0, "y": 0}}}"#,
            #"{"version": 1, "system": "haven"}"#,
            #"{"version": 1, "system": "haven", "ship": {}}"#,
            file(#", "credits": "many""#),
            file(#", "tickCount": -1"#),
            file(#", "credits": 1e999"#),
            file(#", "jump": {"phase": "aligning"}"#),
        ]
        for json in files {
            guard case .malformed = rejection(json) else {
                Issue.record("not malformed: \(json)")
                continue
            }
        }
    }

    @Test func newerVersionWithAnotherShape() {
        #expect(rejection(#"{"version": 2, "world": []}"#) == .newerVersion(2))
        #expect(rejection(#"{"version": 0}"#) == .invalidValue(key: "version"))
    }

    @Test func unknownIDs() {
        #expect(rejection(file(system: "nowhere")) == .unknownID("nowhere"))
        #expect(rejection(file(ship: #", "hold": {"gold": 1}"#)) == .unknownID("gold"))
        #expect(rejection(file(ship: #", "internalDamage": {"cloak": 1}"#)) == .unknownID("cloak"))
        #expect(rejection(file(#", "docked": "nope""#)) == .unknownID("nope"))
        // A star and a planet are not dockable.
        #expect(rejection(file(#", "docked": "star""#)) == .unknownID("star"))
        #expect(rejection(file(#", "order": {"dockBody": "planet-a"}"#)) == .unknownID("planet-a"))
        let jump = #", "jump": {"destination": "nowhere", "phase": "aligning"}"#
        #expect(rejection(file(jump)) == .unknownID("nowhere"))
    }

    @Test func valuesOutsideTheirRules() {
        let ships: [(String, String)] = [
            (#", "heading": 4"#, "ship.heading"),
            (#", "cargoCapacity": -1"#, "ship.cargoCapacity"),
            (#", "hold": {"ore": -1}"#, "ship.hold"),
            (#", "hold": {"ore": 9223372036854775807, "food": 1}"#, "ship.hold"),
            (#", "hull": 101"#, "ship.hull"),
            (#", "shields": -1"#, "ship.shields"),
            (#", "shieldDelayTicks": -1"#, "ship.shieldDelayTicks"),
            (#", "shieldClass": "other""#, "ship.shieldClass"),
            (#", "shieldOfflineTicks": -1"#, "ship.shieldOfflineTicks"),
            (#", "shieldResetTicks": -1"#, "ship.shieldResetTicks"),
            (#", "shieldCooldownTicks": -1"#, "ship.shieldCooldownTicks"),
            (#", "batteryCharge": -1"#, "ship.batteryCharge"),
            (#", "armour": -1"#, "ship.armour"),
            (#", "internalDamage": {"gun": -1}"#, "ship.internalDamage"),
        ]
        for (ship, key) in ships {
            #expect(rejection(file(ship: ship)) == .invalidValue(key: key), "\(ship)")
        }
        let order = #""order": {"destination": {"x": 0, "y": 0}}"#
        let jump = #""jump": {"destination": "vesper", "phase": "aligning"}"#
        let tops: [(String, String)] = [
            (#""tickCount": 9223372036854775808"#, "tickCount"),
            (#""credits": -1"#, "credits"),
            (#""playerShipID": 0"#, "playerShipID"),
            (#""playerShipID": 2"#, "nextShipID"),
            (#""order": {}"#, "order"),
            (#""order": {"destination": {"x": 0, "y": 0}, "dockBody": "station"}"#, "order"),
            (#""docked": "station", "# + order, "order"),
            (#""docked": "station", "# + jump, "jump"),
            (order + ", " + jump, "jump"),
            (#""jump": {"destination": "vesper", "phase": "arrived"}"#, "jump.phase"),
        ]
        for (top, key) in tops {
            #expect(rejection(file(", " + top)) == .invalidValue(key: key), "\(top)")
        }
    }

    /// The shipped list with every size replaced (SKY-130).
    private func resized(to size: Int) throws -> CommodityList {
        let entries = commodities.commodities.map {
            #"{"id": "\#($0.id)", "name": "\#($0.name)", "basePrice": \#($0.basePrice), "size": \#(size)}"#
        }
        return try CommodityList(decoding: Data("{\"commodities\": [\(entries.joined(separator: ","))]}".utf8))
    }

    @Test func holdIsRebuiltWithTheCurrentSizesEvenOverCapacity() throws {
        // A save from before the sizes: 20 ore in the old 20-unit hold, which keeps its saved capacity.
        let old = try SavedGame.decode(Data(file(ship: #", "cargoCapacity": 20, "hold": {"ore": 20}"#).utf8))
        let bulky = try resized(to: 3)
        let ore = try #require(bulky.index(ofID: "ore"))
        let state = try old.state(galaxy: galaxy, commodities: bulky)
        #expect(state.playerShip.hold.amount(of: ore) == 20)
        #expect(state.playerShip.hold.used == 60)
        #expect(state.playerShip.hold.free == -40)
        // The overfilled hold saves and loads again.
        let data = try SavedGame(state, galaxy: galaxy, commodities: bulky).encoded()
        let again = try SavedGame.decode(data).state(galaxy: galaxy, commodities: bulky)
        #expect(again.playerShip.hold == state.playerShip.hold)
        // With the shipped sizes the same file is over capacity too, and at size 1 the full hold it was.
        #expect(try old.state(galaxy: galaxy, commodities: commodities).playerShip.hold.free == -40)
        #expect(try old.state(galaxy: galaxy, commodities: resized(to: 1)).playerShip.hold.free == 0)
    }

    @Test func batteryChargeIsSavedAndDefaultsToFull() throws {
        func charge(_ ship: String) throws -> Double {
            try SavedGame.decode(Data(file(ship: ship).utf8))
                .state(galaxy: galaxy, commodities: commodities).playerShip.energy.charge
        }
        #expect(try charge(#", "batteryCharge": 12.5"#) == 12.5)
        #expect(try charge(#", "batteryCharge": 0"#) == 0)
        // A save from before SKY-119.
        #expect(try charge("") == ShipEnergy.defaultCapacity)
        // A save from when the battery was larger: full, not rejected.
        #expect(try charge(#", "batteryCharge": 250"#) == ShipEnergy.defaultCapacity)
    }

    @Test(arguments: ShieldClass.allCases)
    func shieldClassAndItsTimersAreSaved(shieldClass: ShieldClass) throws {
        // Depleted; on-demand also cooling down.
        var state = SimulationState(tickCount: 60, ship: Ship(shieldClass: shieldClass))
        state.damage(100)
        if shieldClass == .onDemand { #expect(state.regenerateShields() == nil) }
        state = Simulation.advance(state, ticks: 20)
        expectSaved(try reload(state), equals: state)
        // The same, docked, and then just undocked, with the shields offline.
        state.dock(at: try #require(Docking.nearestDockTarget(to: .zero, in: haven)))
        expectSaved(try reload(state), equals: state)
        state.undock()
        state = Simulation.advance(state, ticks: 20)
        #expect(state.playerShip.health.shieldsOfflineRemaining > 0)
        expectSaved(try reload(state), equals: state)
    }

    @Test func olderSavesLoadWithFullArmourNoInternalDamageAndAFreshSeed() throws {
        let old = try SavedGame.decode(Data(file(ship: #", "hull": 40"#).utf8))
        let state = try old.state(galaxy: galaxy, commodities: commodities, freshSeed: 77)
        #expect(state.playerShip.health.hull == 40)
        #expect(state.playerShip.armour == ShipArmour())
        #expect(state.playerShip.internalDamage == InternalDamage())
        #expect(state.random == SimulationRandom(seed: 77))
        // Without one given, every load of such a save gets its own.
        #expect(try old.state(galaxy: galaxy, commodities: commodities).random
            != old.state(galaxy: galaxy, commodities: commodities).random)
    }

    /// Maximums that shrank since the save limit what it holds.
    @Test func armourAndInternalDamageAboveTheirMaximumsAreLimited() throws {
        let ship = try SavedGame
            .decode(Data(file(ship: #", "armour": 500, "internalDamage": {"gun": 500}"#).utf8))
            .state(galaxy: galaxy, commodities: commodities).playerShip
        #expect(ship.armour == ShipArmour() && ship.internalDamage[.gun] == ShipComponent.gun.maxDamage)
    }

    @Test func hitsAfterALoadAreTheOnesThatWereComing() throws {
        var state = flying()
        state.playerShip.health = .launch
        var loaded = try reload(state)
        for _ in 0..<15 { #expect(loaded.damage(10) == state.damage(10)) }
        #expect(state.random.drawCount > 1)
        expectSaved(loaded, equals: state)
    }

    /// A save from before SKY-120 keeps its shields and delay; only the new fields get defaults.
    @Test func shotsAndTheGunAreNotSaved() throws {
        var state = flying()
        state.setFiring(true)
        state = Simulation.advance(state, ticks: 20)
        #expect(state.projectiles.count == 2)
        let loaded = try reload(state)
        #expect(loaded.projectiles == ProjectilePool())
        #expect(loaded.playerShip.gun == Gun())
        #expect(loaded.playerShip.energy == state.playerShip.energy)
    }

    @Test func olderSavesLoadWithContinuousShieldsOnline() throws {
        let health = try SavedGame.decode(Data(file(ship: #", "shields": 40, "shieldDelayTicks": 90"#).utf8))
            .state(galaxy: galaxy, commodities: commodities).playerShip.health
        #expect(health.shields == 40 && health.rechargeDelayRemaining == 90)
        #expect(health.shieldClass == .continuous && health.shieldsOfflineRemaining == 0)
        #expect(health.resetWaitRemaining == 0 && health.cooldownRemaining == 0)
    }

    @Test func jumpFuelIsSavedAndDefaultsToFull() throws {
        var state = flying()
        state.playerShip.fuel.amount = 37
        #expect(try reload(state).playerShip.fuel == state.playerShip.fuel)

        func fuel(_ ship: String) throws -> Int {
            try SavedGame.decode(Data(file(ship: ship).utf8))
                .state(galaxy: galaxy, commodities: commodities).playerShip.fuel.amount
        }
        #expect(try fuel("") == JumpFuel.defaultCapacity)
        #expect(try fuel(#","jumpFuel":0"#) == 0)
        // Above the tank: it may have shrunk since the save.
        #expect(try fuel(#","jumpFuel":9999"#) == JumpFuel.defaultCapacity)
        #expect(rejection(file(ship: #","jumpFuel":-1"#)) == .invalidValue(key: "ship.jumpFuel"))
    }

    /// A save made before the jump commits charges on its own flight, one made after never again.
    @Test(arguments: [false, true])
    func reloadingNeverChargesAJumpTwice(emergency: Bool) throws {
        var state = flying(at: Vector2(x: Jump.jumpRadius + 100, y: 0))
        state.currentSystemIndex = 1
        if emergency {
            state.playerShip.fuel.amount = 5
            #expect(state.setEmergencyJumpOrder(galaxy: galaxy, reduceMotion: false) == nil)
        } else {
            #expect(state.setJumpOrder(to: 0, galaxy: galaxy, reduceMotion: false) == nil)
        }
        let arrived = Simulation.advance(state, ticks: 1_200)
        #expect(arrived.currentSystemIndex == 0)
        #expect((arrived.playerShip.fuel != state.playerShip.fuel) == !emergency)
        #expect((arrived.credits != state.credits) == emergency)

        let aligning = try reload(state)
        #expect(aligning.jump == state.jump)
        while !state.isJumpTransitioning { state = Simulation.advance(state, ticks: 1) }
        for loaded in [Simulation.advance(aligning, ticks: 1_200), try reload(state)] {
            #expect(loaded.currentSystemIndex == 0)
            #expect(loaded.playerShip.fuel == arrived.playerShip.fuel)
            #expect(loaded.credits == arrived.credits)
        }
    }

    // MARK: - The route (SKY-56)

    /// Haven to Anvil by Vesper, plotted and, when `flown`, confirmed. The map is left open otherwise.
    private func routed(at position: Vector2 = .zero, flown: Bool = true) -> SimulationState {
        var state = flying(at: position)
        state.openMap(galaxy: galaxy)
        state.plotRoute(to: 3, galaxy: galaxy)
        if flown { #expect(state.flyRoute(reduceMotion: false) == nil) }
        return state
    }

    private func step(_ state: inout SimulationState, until done: (SimulationState) -> Bool) {
        var ticks = 0
        while !done(state), ticks < 100_000 {
            state = Simulation.advance(state, ticks: 1)
            ticks += 1
        }
        #expect(done(state))
    }

    @Test func anIdleRouteLoadsIdleWithTheMapClosed() throws {
        let state = routed(flown: false)
        #expect(state.mapOpen && state.route?.jumps.count == 2)
        let loaded = try reload(state)
        #expect(loaded.route == state.route)
        #expect(loaded.route?.isUnderway == false)
        #expect(!loaded.mapOpen && loaded.mapPlot == nil)
        #expect(loaded.autopilot.order == nil && loaded.jump == nil)
    }

    @Test func aRouteLeavingTheRadiusFliesOn() throws {
        var state = routed()
        step(&state) { $0.autopilot.order != nil }
        var loaded = try reload(state)
        expectSaved(loaded, equals: state)
        #expect(loaded.route == state.route && loaded.route?.isUnderway == true)
        step(&loaded) { $0.currentSystemIndex == 3 }
        #expect(loaded.route == nil)
    }

    @Test func anAligningRouteJumpLoadsAligningAndStillUnderway() throws {
        var state = routed()
        step(&state) { $0.jump != nil }
        let loaded = try reload(state)
        expectSaved(loaded, equals: state)
        #expect(loaded.route == state.route && loaded.jump?.phase == .aligning)
    }

    /// The load arrives, so the route moves on to its next leg; only the legs still to fly are saved.
    @Test func aTransitioningRouteJumpLoadsOnTheNextLeg() throws {
        var state = routed()
        step(&state) { $0.isJumpTransitioning }
        let loaded = try reload(state)
        let arrived = Simulation.advance(state, ticks: Jump.transitionTicks)
        #expect(loaded.currentSystemIndex == 1)
        #expect(loaded.route?.remaining == arrived.route?.remaining)
        #expect(loaded.route?.remaining.map(\.leg.to) == [3] && loaded.route?.isUnderway == true)
        #expect(try reload(arrived).route?.remaining == loaded.route?.remaining)
    }

    @Test func aRoutePlottedDuringAnEmergencyJumpStays() throws {
        var state = flying(at: Vector2(x: Jump.jumpRadius + 100, y: 0))
        state.currentSystemIndex = 1
        state.playerShip.fuel.amount = 5
        #expect(state.setEmergencyJumpOrder(galaxy: galaxy, reduceMotion: false) == nil)
        state.openMap(galaxy: galaxy)
        state.plotRoute(to: 3, galaxy: galaxy)
        let loaded = try reload(state)
        #expect(state.route != nil && loaded.route == state.route)
        #expect(loaded.jump?.isEmergency == true)
    }

    @Test func olderSavesLoadWithoutARoute() throws {
        let state = try SavedGame.decode(Data(file().utf8)).state(galaxy: galaxy, commodities: commodities)
        #expect(state.route == nil && !state.mapOpen)
    }

    /// Not a charted neighbour of the system before it: the game loads, the route does not.
    @Test(arguments: [
        #""route": ["anvil"]"#,
        #""route": ["haven"]"#,
        #""route": ["vesper", "vesper"]"#,
        #""route": []"#,
        #""route": ["vesper", "anvil"], "chartLanes": {"anvil|vesper": "unknown"}"#,
        #""route": ["vesper"], "chartSystems": {"vesper": "story-hidden"}"#,
    ])
    func aRouteThatIsNoLongerKnownIsDropped(keys: String) throws {
        let state = try SavedGame.decode(Data(file(#", "routeUnderway": true, "# + keys).utf8))
            .state(galaxy: galaxy, commodities: commodities)
        #expect(state.route == nil)
    }

    @Test func anUnknownSystemInTheRouteRejectsTheSave() {
        #expect(rejection(file(#", "route": ["vesper", "nowhere"]"#)) == .unknownID("nowhere"))
        // Even behind a leg that is already refused.
        #expect(rejection(file(#", "route": ["anvil", "nowhere"]"#)) == .unknownID("nowhere"))
    }

    @Test func extraKeysAreIgnored() {
        #expect(rejection(file(#", "fuel": 3"#, ship: #", "paint": 1"#)) == nil)
    }
}
