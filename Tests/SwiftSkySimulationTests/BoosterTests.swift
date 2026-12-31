import Testing

@testable import SwiftSkySimulation

/// The booster (SKY-126): what it draws, when it stops, and that a boosted order still arrives.
@Suite("Booster")
struct BoosterTests {
    private static let far = Vector2(x: 6_000, y: 0)

    /// A launch state with `charge` in its battery, ordered to `destination`.
    private static func ordered(to destination: Vector2 = far, charge: Double = 100) -> SimulationState {
        var state = SimulationState()
        state.playerShip.energy = ShipEnergy(charge: charge)
        state.setOrder(to: destination)
        return state
    }

    private static func boosted(to destination: Vector2 = far, charge: Double = 100) -> SimulationState {
        var state = ordered(to: destination, charge: charge)
        #expect(state.toggleBoost() == nil)
        return state
    }

    /// Flies tick by tick until arrival and returns the state then, with the farthest the ship got past the
    /// destination along the launch line, and whether any braking or flipping tick drew energy.
    private static func fly(_ start: SimulationState, firing: Bool = false) -> (state: SimulationState, overshoot: Double) {
        var state = start
        let destination = state.autopilot.order!.destination
        let from = state.playerShip.position
        let dx = destination.x - from.x, dy = destination.y - from.y
        let length = (dx * dx + dy * dy).squareRoot()
        var overshoot = -Double.infinity
        for _ in 0..<PlannedPath.maxFlightTicks {
            let charge = state.playerShip.energy.charge
            state = Simulation.advance(state, ticks: 1)
            let ship = state.playerShip
            overshoot = max(overshoot, ((ship.position.x - destination.x) * dx + (ship.position.y - destination.y) * dy) / length)
            if !firing, state.autopilot.phase == .flipping || state.autopilot.phase == .braking {
                #expect(ship.energy.charge >= charge)
            }
            if state.autopilot.phase == .arrived { break }
        }
        return (state, overshoot)
    }

    @Test("A boosted burn has twice the thrust and draws its energy every tick")
    func thrustAndDraw() {
        let plain = Simulation.advance(Self.ordered(), ticks: 30)
        let boosted = Simulation.advance(Self.boosted(), ticks: 30)
        #expect(plain.autopilot.phase == .burning && boosted.autopilot.phase == .burning)
        #expect(abs(boosted.playerShip.velocity.x - 2 * plain.playerShip.velocity.x) < 1e-9)
        // Half a second at 60 drawn and 10 generated per second.
        #expect(abs(boosted.playerShip.energy.charge - 75) < 1e-9)
        #expect(plain.playerShip.energy.charge == 100)
    }

    @Test("Turning before the burn costs nothing")
    func turningIsFree() {
        var state = Self.boosted(to: Vector2(x: -6_000, y: 0))
        state = Simulation.advance(state, ticks: 10)
        #expect(state.autopilot.phase == .aligning && state.booster.isOn)
        #expect(state.playerShip.energy.charge == 100)
    }

    @Test(
        "A boosted order arrives without overshoot, where and when its path says",
        arguments: [
            Vector2(x: 60, y: 0), Vector2(x: 300, y: 0), Vector2(x: 1_500, y: 0), Vector2(x: 6_000, y: 0),
            Vector2(x: -900, y: 700), Vector2(x: 0, y: -4_000),
        ], [100.0, 12.0, 1.5]
    )
    func arrival(destination: Vector2, charge: Double) {
        let start = Self.boosted(to: destination, charge: charge)
        let (end, overshoot) = Self.fly(start)
        #expect(end.autopilot.phase == .arrived)
        #expect(overshoot <= end.autopilot.tolerances.position)
        #expect(!end.booster.isOn && end.playerShip.energy.charge >= 0)
        #expect(start.plannedPath.reachesArrival)
        #expect(start.plannedPath.endTick == end.tickCount)
        #expect(start.plannedPath.last == end.playerShip.position)
        // A boost of a tick or two only shifts the law's ticks, so it can cost up to two at the end.
        #expect(end.tickCount <= Self.fly(Self.ordered(to: destination)).state.tickCount + 2)
    }

    @Test("Boosting saves time on a long flight")
    func saves() {
        #expect(Self.fly(Self.boosted()).state.tickCount + 60 < Self.fly(Self.ordered()).state.tickCount)
    }

    @Test("Boost started and stopped mid-flight, in any phase, still arrives without overshoot")
    func toggledMidFlight() {
        for first in stride(from: 0, to: 600, by: 37) {
            var state = Simulation.advance(Self.ordered(), ticks: first)
            _ = state.toggleBoost()
            #expect(state.plannedPath.startTick == state.tickCount)
            state = Simulation.advance(state, ticks: 45)
            if state.booster.isOn { state.toggleBoost() }
            #expect(!state.booster.isOn)
            let (end, overshoot) = Self.fly(state)
            #expect(end.autopilot.phase == .arrived && overshoot <= 1)
            #expect(state.plannedPath.endTick == end.tickCount)
        }
    }

    @Test("An empty battery stops the boost by name, once, and it stays off")
    func emptyBattery() {
        // 25 points at a net 50 a second: half a second of boost.
        var state = Self.boosted(charge: 25)
        let predictedEnd = state.plannedPath.endTick
        var stops = 0
        var stopTick: UInt64 = 0
        for _ in 0..<120 {
            let wasOn = state.booster.isOn
            state = Simulation.advance(state, ticks: 1)
            #expect(state.playerShip.energy.charge >= 0)
            if wasOn, !state.booster.isOn {
                stops += 1
                stopTick = state.tickCount
            }
        }
        #expect(stops == 1 && (28...32).contains(stopTick))
        #expect(state.booster.rejection == .insufficientEnergy && state.boostStatus == .depleted)
        #expect(state.autopilot.phase == .burning)
        // Predicted again at the stop, and the first prediction had foreseen it.
        #expect(state.plannedPath.startTick == stopTick && state.plannedPath.endTick == predictedEnd)
        // The player can start it again.
        #expect(state.toggleBoost() == nil && state.boostStatus == .on)
    }

    @Test("A draw by another consumer shortens the boost, and the path follows")
    func otherConsumer() {
        var state = Self.boosted()
        state = Simulation.advance(state, ticks: 10)
        #expect(state.ships[state.playerShipSlot].energy.draw(80) == nil)
        while state.booster.isOn { state = Simulation.advance(state, ticks: 1) }
        let (end, overshoot) = Self.fly(state)
        #expect(overshoot <= 1 && state.plannedPath.endTick == end.tickCount)
    }

    @Test("The booster draws before the gun, and firing while boosting still arrives without overshoot")
    func firing() {
        var state = Self.boosted()
        state.setFiring(true)
        while state.booster.isOn, state.autopilot.phase != .arrived { state = Simulation.advance(state, ticks: 1) }
        #expect(state.booster.rejection == .insufficientEnergy)
        #expect(state.plannedPath.startTick == state.tickCount)
        let (end, overshoot) = Self.fly(state, firing: true)
        #expect(end.autopilot.phase == .arrived && overshoot <= 1)
        #expect(state.plannedPath.endTick == end.tickCount)
    }

    @Test("Advancing many ticks at once equals advancing them one by one, the battery stop included")
    func determinism() {
        let start = Self.boosted(charge: 10)
        var single = start
        for _ in 0..<200 { single = Simulation.advance(single, ticks: 1) }
        #expect(bits(single) == bits(Simulation.advance(start, ticks: 200)))
    }

    @Test("Boost is refused without enough energy, without an order, docked, jumping and destroyed")
    func refusals() {
        var empty = Self.ordered(charge: 0)
        let path = empty.plannedPath
        #expect(empty.toggleBoost() == .energy(.insufficientEnergy))
        #expect(empty.boostStatus == .depleted && empty.plannedPath == path)

        var idle = SimulationState()
        #expect(idle.toggleBoost() == .noOrder && idle.boostStatus == .unavailable)

        var arrived = Self.fly(Self.ordered(to: Vector2(x: 60, y: 0))).state
        #expect(arrived.toggleBoost() == .noOrder)

        var docked = Self.boosted()
        docked.dock(at: DockTarget(bodyIndex: 1, centre: .zero, dockingRadius: 100))
        #expect(!docked.booster.isOn && docked.toggleBoost() == .docked)

        var jumping = SimulationState()
        jumping.jump = JumpOrder(
            originIndex: 0, destinationIndex: 1, heading: 0, reduceMotion: false, isIllegal: false,
            isEmergency: false, fuelCost: 0, phase: .aligning
        )
        #expect(jumping.toggleBoost() == .jumping)

        var destroyed = Self.ordered()
        destroyed.damage(1_000)
        #expect(destroyed.toggleBoost() == .destroyed)
    }

    @Test("While paused the boost can be switched but draws nothing until the game resumes")
    func paused() {
        var state = Self.ordered()
        state.togglePause()
        #expect(state.toggleBoost() == nil && state.boostStatus == .on)
        state = Simulation.advance(state, ticks: 60)
        #expect(state.playerShip.energy.charge == 100)
        state.togglePause()
        state = Simulation.advance(state, ticks: 60)
        #expect(state.playerShip.energy.charge < 100)
    }

    @Test("A new order keeps a running boost and predicts its path with it")
    func newOrder() {
        var state = Simulation.advance(Self.boosted(), ticks: 20)
        state.setOrder(to: Vector2(x: 3_000, y: 500))
        #expect(state.booster.isOn)
        #expect(state.plannedPath.endTick == Self.fly(state).state.tickCount)
    }

    @Test("Explicit-input ticks never boost and never draw")
    func explicitInput() {
        let input = ControlInput(thrust: 1, turn: 0)
        let boosted = Simulation.advance(Self.boosted(), ticks: 60, input: input)
        let plain = Simulation.advance(Self.ordered(), ticks: 60, input: input)
        #expect(bits(boosted.playerShip) == bits(plain.playerShip))
        #expect(boosted.playerShip.energy.charge == 100)
    }
}
