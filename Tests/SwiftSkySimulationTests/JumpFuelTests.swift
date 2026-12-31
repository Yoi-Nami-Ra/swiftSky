import Testing

@testable import SwiftSkySimulation

/// Jump fuel, refuelling and the emergency jump (SKY-116).
@Suite("Jump fuel")
struct JumpFuelTests {
    private let galaxy: GalaxyMap
    private let haven = 0, vesper = 1, quill = 2, anvil = 3

    init() throws {
        galaxy = try GalaxyMap.load()
    }

    /// Outside the jump radius of `system`, at rest.
    private func state(in system: Int, fuel: Int, credits: Int = 1_000) -> SimulationState {
        var state = SimulationState(tickCount: 0, ship: Ship(
            position: Vector2(x: Jump.jumpRadius + 100, y: 0), velocity: .zero, heading: 0, angularVelocity: 0
        ))
        state.currentSystemIndex = system
        state.playerShip.fuel.amount = fuel
        state.credits = credits
        return state
    }

    @Test func costFollowsTheDistanceRoundedUp() {
        let fuel = JumpFuel(capacity: 10, unitsPerMapUnit: 0.5)
        #expect(fuel.cost(from: .zero, to: Vector2(x: 3, y: 4)) == 3)
        #expect(fuel.cost(from: Vector2(x: 3, y: 4), to: .zero) == 3)
        #expect(fuel.cost(from: .zero, to: Vector2(x: 0, y: 6)) == 3)
        #expect(fuel.cost(from: .zero, to: .zero) == 0)
    }

    /// At the shipped rate: a distance that costs a whole number costs exactly that.
    @Test func aWholeCostIsNotRoundedUp() {
        for units in 1...200 {
            #expect(JumpFuel.launch.cost(from: .zero, to: Vector2(x: Double(units * 5), y: 0)) == units)
        }
        #expect(JumpFuel.launch.cost(from: .zero, to: Vector2(x: 35.01, y: 0)) == 8)
    }

    @Test func shippedLanesAndRoutes() {
        let state = SimulationState()
        #expect(state.jumpFuelCost(to: vesper, galaxy: galaxy) == 26)
        #expect(state.jumpFuelCost(to: quill, galaxy: galaxy) == 25)
        #expect(state.jumpFuelCost(to: 99, galaxy: galaxy) == nil)
        let fuel = JumpFuel.launch
        #expect(fuel.cost(of: [haven, vesper, anvil], in: galaxy) == 26 + 27)
        #expect(fuel.cost(of: [haven], in: galaxy) == 0)
    }

    /// The tank's size is chosen for this: a careful player never needs the emergency jump.
    @Test func aFullTankFliesToEverySystemAndBack() throws {
        for index in galaxy.systems.indices {
            let route = try #require(galaxy.route(from: haven, to: index))
            #expect(2 * JumpFuel.launch.cost(of: route, in: galaxy) <= JumpFuel.defaultCapacity)
        }
    }

    @Test func fuelIsUsedOnceWhenTheJumpCommits() {
        var state = state(in: haven, fuel: 26)
        #expect(state.setJumpOrder(to: vesper, galaxy: galaxy, reduceMotion: false) == nil)
        #expect(state.playerShip.fuel.amount == 26)
        while !state.isJumpTransitioning {
            #expect(state.playerShip.fuel.amount == 26)
            state = Simulation.advance(state, ticks: 1)
        }
        #expect(state.playerShip.fuel.amount == 0)
        state = Simulation.advance(state, ticks: 1_200)
        #expect(state.currentSystemIndex == vesper)
        #expect(state.playerShip.fuel.amount == 0)
        #expect(state.credits == 1_000)
    }

    @Test func aCancelledJumpUsesNothing() {
        var state = state(in: haven, fuel: 50)
        state.setJumpOrder(to: vesper, galaxy: galaxy, reduceMotion: false)
        state.setOrder(to: Vector2(x: 7_000, y: 0))
        state = Simulation.advance(state, ticks: 1_200)
        #expect(state.playerShip.fuel.amount == 50)
    }

    @Test func tooLittleFuelIsRefusedAndChangesNothing() {
        var state = state(in: haven, fuel: 25)
        state.setOrder(to: Vector2(x: 7_000, y: 0))
        let before = state
        #expect(state.setJumpOrder(to: vesper, galaxy: galaxy, reduceMotion: false) == .insufficientFuel)
        #expect(state == before)
        #expect(state.setJumpOrder(to: quill, galaxy: galaxy, reduceMotion: false) == nil)
    }

    @Test func refuellingOnlyWhileDocked() throws {
        var state = state(in: haven, fuel: 3)
        let flying = state
        #expect(state.refuel() == .notDocked)
        #expect(state == flying)

        state.dock(at: try #require(Docking.dockTarget(at: 3, in: galaxy.systems[haven].system)))
        #expect(state.refuel() == nil)
        #expect(state.playerShip.fuel.isFull)
        #expect(state.credits == 1_000)
        #expect(state.refuel() == .tankFull)
    }

    @Test func emergencyFeeProtectsTheLastCredits() {
        #expect(EmergencyJump.fee(credits: 1_000) == 250)
        #expect(EmergencyJump.fee(credits: 350) == 250)
        #expect(EmergencyJump.fee(credits: 349) == 249)
        #expect(EmergencyJump.fee(credits: 100) == 0)
        #expect(EmergencyJump.fee(credits: 0) == 0)
    }

    /// From every other system, with an empty tank and an empty wallet, over no charted lane.
    @Test func noShipIsEverStranded() {
        for system in galaxy.systems.indices.dropFirst() {
            var state = state(in: system, fuel: 0, credits: 0)
            for neighbour in galaxy.neighbours(of: system) {
                state.chart.setState(
                    .storyHidden, ofLaneBetween: galaxy.systems[system].system.id,
                    and: galaxy.systems[neighbour].system.id
                )
            }
            #expect(state.setEmergencyJumpOrder(galaxy: galaxy, reduceMotion: false) == nil)
            state = Simulation.advance(state, ticks: 1_200)
            #expect(state.currentSystemIndex == haven)
            #expect(state.credits == 0)
        }
    }

    @Test func emergencyJumpIsChargedWhenItCommits() {
        var state = state(in: anvil, fuel: 30)
        #expect(state.setEmergencyJumpOrder(galaxy: galaxy, reduceMotion: false) == nil)
        #expect(state.jump?.isIllegal == false)
        #expect(state.credits == 1_000)
        while !state.isJumpTransitioning { state = Simulation.advance(state, ticks: 1) }
        #expect(state.credits == 750)
        state = Simulation.advance(state, ticks: 1_200)
        #expect(state.currentSystemIndex == haven)
        #expect(state.credits == 750)
        #expect(state.playerShip.fuel.amount == 30)
    }

    @Test func aCancelledEmergencyJumpCostsNothing() {
        var state = state(in: anvil, fuel: 30)
        #expect(state.setEmergencyJumpOrder(galaxy: galaxy, reduceMotion: false) == nil)
        state.setOrder(to: Vector2(x: 7_000, y: 0))
        state = Simulation.advance(state, ticks: 1_200)
        #expect(state.currentSystemIndex == anvil)
        #expect(state.credits == 1_000)
        #expect(state.playerShip.fuel.amount == 30)
    }

    @Test func emergencyJumpRefusalsChangeNothing() {
        // Vesper to Haven costs 26; Anvil to Haven 53, over Vesper.
        for (system, fuel, reason) in [
            (haven, 0, JumpRejection.alreadyHome),
            (vesper, 26, .enoughFuelToReachHome),
            (anvil, 53, .enoughFuelToReachHome),
        ] {
            var state = state(in: system, fuel: fuel)
            let before = state
            #expect(state.setEmergencyJumpOrder(galaxy: galaxy, reduceMotion: false) == reason)
            #expect(state == before)
        }
        var inside = state(in: vesper, fuel: 25)
        inside.playerShip.position = .zero
        #expect(inside.setEmergencyJumpOrder(galaxy: galaxy, reduceMotion: false) == .insideJumpRadius)
        #expect(inside.jump == nil)
        var jumping = state(in: anvil, fuel: 30)
        #expect(jumping.setJumpOrder(to: vesper, galaxy: galaxy, reduceMotion: false) == nil)
        #expect(jumping.setEmergencyJumpOrder(galaxy: galaxy, reduceMotion: false) == .alreadyJumping)
    }

    /// Neither the battery nor the shields take part in a jump (owner's decision, SKY-116).
    @Test func aJumpLeavesBatteryAndShieldsAlone() {
        var idle = state(in: haven, fuel: 120)
        _ = idle.playerShip.energy.draw(90)
        idle.damage(60)
        var jumping = idle
        #expect(jumping.setJumpOrder(to: vesper, galaxy: galaxy, reduceMotion: false) == nil)
        // Aligned and arrived well inside the 5 s, while battery and shields are still short of full.
        jumping = Simulation.advance(jumping, ticks: 300)
        idle = Simulation.advance(idle, ticks: 300)
        #expect(jumping.currentSystemIndex == vesper)
        #expect(jumping.playerShip.energy == idle.playerShip.energy)
        #expect(jumping.playerShip.energy.charge < 100)
        #expect(jumping.playerShip.health == idle.playerShip.health)
        #expect(jumping.playerShip.health.shields < 100)
    }
}
