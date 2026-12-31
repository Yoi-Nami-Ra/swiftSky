import Testing

@testable import SwiftSkySimulation

/// The plotted route, the map and the flight along the route (SKY-56).
@Suite("Jump route")
struct JumpRouteTests {
    private let galaxy: GalaxyMap
    private let haven = 0, vesper = 1, quill = 2, anvil = 3
    /// Longer than any flight here.
    private let limit = 100_000

    init() throws {
        galaxy = try GalaxyMap.load()
    }

    private func state(at position: Vector2 = .zero, fuel: Int = 120) -> SimulationState {
        var state = SimulationState(tickCount: 0, ship: Ship(
            position: position, velocity: .zero, heading: 0, angularVelocity: 0
        ))
        state.playerShip.fuel.amount = fuel
        return state
    }

    private var outside: Vector2 { Vector2(x: Jump.jumpRadius + 100, y: 0) }

    private func docked() throws -> SimulationState {
        let target = try #require(Docking.dockTarget(under: Vector2(x: 400, y: 0), in: galaxy.systems[haven].system))
        var state = state(at: target.centre)
        state.docked = target
        return state
    }

    private func plot(_ state: inout SimulationState, to destination: Int) {
        state.openMap()
        state.plotRoute(to: destination, galaxy: galaxy)
    }

    private func flying(_ start: SimulationState, to destination: Int) -> SimulationState {
        var state = start
        plot(&state, to: destination)
        let outcome1 = state.flyRoute(reduceMotion: false)
        #expect(outcome1 == nil)
        return state
    }

    /// Advances one tick at a time until `done`, and returns how many ticks that took.
    @discardableResult
    private func step(_ state: inout SimulationState, until done: (SimulationState) -> Bool) -> Int {
        var ticks = 0
        while !done(state), ticks < limit {
            state = Simulation.advance(state, ticks: 1)
            ticks += 1
        }
        #expect(done(state))
        return ticks
    }

    @Test("The player's destruction ends the flight, and the wreck gets no order")
    func destructionEndsTheFlight() {
        var state = flying(state(), to: anvil)
        state = Simulation.advance(state, ticks: 10)
        #expect(state.autopilot.order != nil)
        state.damage(10_000)
        state = Simulation.advance(state, ticks: 5)
        #expect(state.playerDestroyed)
        #expect(state.route?.isUnderway == false)
        #expect(state.autopilot.order == nil && state.jump == nil)
    }

    private func result(_ state: SimulationState, to destination: Int) -> MapPlotResult? {
        var state = state
        plot(&state, to: destination)
        return state.mapPlot?.result
    }

    // MARK: - Plotting

    @Test func plottingListsEveryLegAndItsFuel() throws {
        var state = state()
        plot(&state, to: anvil)
        let route = try #require(state.route)
        #expect(state.mapPlot == MapPlot(destination: anvil, result: .route(route)))
        #expect(route.jumps.map(\.leg.to) == [vesper, anvil])
        #expect(route.jumps.map(\.fuelCost) == [26, 27])
        #expect(route.fuelCost == 53)
        #expect(route.destination == anvil)
        #expect(route.jumps.allSatisfy { $0.leg.isLegal })
        #expect(!route.isUnderway)
    }

    @Test(arguments: [ChartState.knownUnlicensed, .unknown, .storyHidden])
    func plottingFollowsTheChart(chartState: ChartState) throws {
        var system = state()
        system.chart.setState(chartState, ofSystem: "anvil")
        var lane = state()
        lane.chart.setState(chartState, ofLaneBetween: "vesper", and: "anvil")
        if chartState == .knownUnlicensed {
            for start in [system, lane] {
                guard case .route(let route) = result(start, to: anvil) else {
                    Issue.record("no route")
                    return
                }
                #expect(route.jumps.map { $0.leg.isLegal } == [true, false])
            }
        } else {
            #expect(result(system, to: anvil) == .unreachable(.destinationNotCharted))
            #expect(result(lane, to: anvil) == .unreachable(.noKnownRoute))
        }
    }

    @Test func aSelectionWithoutARouteClearsTheRoute() {
        #expect(result(state(), to: 99) == .unreachable(.invalidIndex))
        for (destination, expected) in [(haven, MapPlotResult.alreadyHere), (99, .unreachable(.invalidIndex))] {
            var state = state()
            plot(&state, to: anvil)
            state.plotRoute(to: destination, galaxy: galaxy)
            #expect(state.mapPlot?.result == expected)
            #expect(state.route == nil)
        }
    }

    @Test func theMapOpensOnTheRouteAndClosingKeepsIt() {
        var state = state()
        state.plotRoute(to: anvil, galaxy: galaxy)
        #expect(state.route == nil && state.mapPlot == nil)
        plot(&state, to: anvil)
        let route = state.route
        state.closeMap()
        #expect(!state.mapOpen && state.mapPlot == nil && state.route == route)
        state.openMap()
        #expect(state.mapPlot?.destination == anvil && state.route == route)
    }

    @Test func theMapStaysShutOverTheMarketAndInATransition() throws {
        var market = try docked()
        market.marketOpen = true
        market.openMap()
        #expect(!market.mapOpen)

        var jumping = state(at: outside)
        jumping.setJumpOrder(to: vesper, galaxy: galaxy, reduceMotion: false)
        step(&jumping) { $0.isJumpTransitioning }
        jumping.openMap()
        #expect(!jumping.mapOpen)
    }

    // MARK: - Confirming

    @Test func refusalsChangeNothing() {
        var none = state()
        let outcome2 = none.flyRoute(reduceMotion: false)
        #expect(outcome2 == .noRoutePlotted)
        #expect(bits(none) == bits(state()))
        plot(&none, to: haven)
        let outcome3 = none.flyRoute(reduceMotion: false)
        #expect(outcome3 == .noRoutePlotted)
        #expect(none.mapOpen)

        var short = state(fuel: 25)
        plot(&short, to: anvil)
        let before = short
        let outcome4 = short.flyRoute(reduceMotion: false)
        #expect(outcome4 == .insufficientFuel)
        #expect(short == before)

        var jumping = state(at: outside)
        plot(&jumping, to: anvil)
        jumping.closeMap()
        jumping.setJumpOrder(to: vesper, galaxy: galaxy, reduceMotion: false)
        step(&jumping) { $0.isJumpTransitioning }
        let transitioning = jumping
        let outcome5 = jumping.flyRoute(reduceMotion: false)
        #expect(outcome5 == .alreadyJumping)
        #expect(jumping == transitioning)
    }

    @Test(arguments: [false, true])
    func aTwoJumpRouteIsFlownHoweverTicksAreGrouped(fromDock: Bool) throws {
        let start = flying(fromDock ? try docked() : state(), to: anvil)
        #expect(start.docked == nil && !start.mapOpen && start.route?.isUnderway == true)

        var stepped = start
        let first = step(&stepped) { $0.currentSystemIndex != haven }
        #expect(stepped.currentSystemIndex == vesper)
        #expect(stepped.route?.nextIndex == 1 && stepped.route?.isUnderway == true)
        #expect(stepped.playerShip.fuel.amount == 120 - 26)

        let second = step(&stepped) { $0.currentSystemIndex != vesper }
        #expect(stepped.currentSystemIndex == anvil)
        #expect(stepped.route == nil)
        #expect(stepped.playerShip.fuel.amount == 120 - 53)

        let batch = Simulation.advance(start, ticks: first + second)
        #expect(bits(batch) == bits(stepped))
        #expect(batch == stepped)
        let middle = Simulation.advance(start, ticks: first + second / 2)
        var other = start
        var ticks = 0
        while ticks < first + second / 2 {
            other = Simulation.advance(other, ticks: 1)
            ticks += 1
        }
        #expect(bits(middle) == bits(other) && middle.route == other.route)
    }

    @Test func aTankThatRunsShortStopsTheFlightThere() {
        var state = flying(state(fuel: 30), to: anvil)
        step(&state) { $0.route?.isUnderway == false }
        #expect(state.currentSystemIndex == vesper)
        #expect(state.route?.stopReason == .insufficientFuel)
        #expect(state.route?.next?.leg.to == anvil)
        #expect(state.autopilot.order == nil && state.jump == nil)
        let later = Simulation.advance(state, ticks: 600)
        #expect(later.jump == nil && later.autopilot.order == nil)
    }

    // MARK: - While flying

    @Test(arguments: [false, true])
    func anOrderEndsTheFlightAndKeepsTheRoute(aligning: Bool) {
        var state = flying(state(), to: anvil)
        step(&state) { aligning ? $0.jump != nil : $0.autopilot.order != nil }
        let outcome6 = state.setOrder(to: Vector2(x: 500, y: 500))
        #expect(outcome6)
        #expect(state.jump == nil && state.route?.isUnderway == false && state.route?.next?.leg.to == vesper)
        state = Simulation.advance(state, ticks: 600)
        #expect(state.jump == nil && state.autopilot.order?.destination == Vector2(x: 500, y: 500))
        let outcome7 = state.flyRoute(reduceMotion: false)
        #expect(outcome7 == nil)
        step(&state) { $0.currentSystemIndex == vesper }
    }

    @Test func aDockOrderEndsTheFlight() {
        var state = flying(state(), to: anvil)
        let outcome8 = state.setOrder(to: Vector2(x: 400, y: 0), system: galaxy.systems[haven].system)
        #expect(outcome8 != nil)
        step(&state) { $0.docked != nil }
        #expect(state.route?.isUnderway == false)
    }

    @Test func lookingAtAnotherSystemLeavesTheFlightAlone() throws {
        var state = flying(state(), to: anvil)
        step(&state) { $0.autopilot.order != nil }
        let route = try #require(state.route)
        plot(&state, to: quill)
        #expect(state.route == route)
        #expect(state.mapPlot?.destination == quill)
        state.closeMap()
        #expect(state.route == route && state.mapPlot == nil)

        let before = state
        state.openMap()
        let outcome9 = state.flyRoute(reduceMotion: false)
        #expect(outcome9 == nil)
        #expect(state == before)
    }

    @Test func confirmingAnotherRouteReplacesTheFlight() {
        var state = flying(state(), to: anvil)
        step(&state) { $0.jump != nil }
        plot(&state, to: quill)
        let outcome10 = state.flyRoute(reduceMotion: false)
        #expect(outcome10 == nil)
        #expect(state.jump == nil && state.route?.destination == quill && state.route?.isUnderway == true)
        step(&state) { $0.currentSystemIndex != haven }
        #expect(state.currentSystemIndex == quill && state.route == nil)
    }

    @Test func driftingBackInsideWhileAligningRecovers() {
        var start = state(at: Vector2(x: Jump.jumpRadius + 1, y: 0))
        start.playerShip.velocity = Vector2(x: -200, y: 0)
        var state = flying(start, to: vesper)
        step(&state) { $0.jump != nil }
        step(&state) { $0.jump == nil }
        #expect(state.route?.isUnderway == true)
        step(&state) { $0.currentSystemIndex == vesper }
    }

    @Test func reduceMotionChangesTheNextJump() {
        var state = flying(state(), to: anvil)
        step(&state) { $0.jump != nil }
        state.setRouteReduceMotion(true)
        #expect(state.jump?.reduceMotion == false)
        step(&state) { $0.currentSystemIndex == vesper }
        step(&state) { $0.jump != nil }
        #expect(state.jump?.reduceMotion == true)
    }

    @Test func anEmergencyJumpRemovesTheRoute() {
        var state = state(at: outside, fuel: 0)
        state.currentSystemIndex = vesper
        plot(&state, to: anvil)
        state.closeMap()
        let outcome11 = state.setEmergencyJumpOrder(galaxy: galaxy, reduceMotion: false)
        #expect(outcome11 == nil)
        #expect(state.route == nil)
    }

    @Test func anotherShipHasNoRoute() throws {
        var state = state()
        plot(&state, to: anvil)
        state.closeMap()
        let other = try state.insertShip(StartingShip.lisiaLapa.makeShip()).get()
        let outcome12 = state.selectPlayerShip(other)
        #expect(outcome12)
        #expect(state.route == nil)
    }

    @Test func aJumpElsewhereRemovesTheRoute() {
        var state = state(at: outside)
        plot(&state, to: anvil)
        state.closeMap()
        state.setJumpOrder(to: quill, galaxy: galaxy, reduceMotion: false)
        step(&state) { $0.currentSystemIndex == quill }
        #expect(state.route == nil)
    }

    // MARK: - The held game

    @Test func theMapHoldsTheShipInFlight() {
        var state = state()
        state.setOrder(to: Vector2(x: 500, y: 0))
        state.openMap()
        #expect(state.isHeld)
        #expect(Simulation.advance(state, ticks: 60) == state)
        #expect(Simulation.advance(state, ticks: 60, input: ControlInput(thrust: 1, turn: 0)) == state)
        state.togglePause()
        #expect(!state.paused)
        state.closeMap()
        #expect(Simulation.advance(state, ticks: 60).tickCount == 60)
    }

    @Test func docksRunOnUnderTheMapWhichKeepsTheMarketShut() throws {
        var state = try docked()
        state.openMap()
        #expect(!state.isHeld)
        #expect(Simulation.advance(state, ticks: 60).tickCount == 60)
        let markets = try StationMarketData.load(
            stationIDs: galaxy.systems[haven].system.bodies.filter { $0.kind == .station }.map(\.id))
        let opened = state.openMarket(markets: markets, system: galaxy.systems[haven].system)
        #expect(!opened)
    }
}
