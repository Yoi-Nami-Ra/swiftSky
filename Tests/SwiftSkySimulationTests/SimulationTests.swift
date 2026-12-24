import Testing

@testable import SwiftSkySimulation

/// The launch system's shape for the docking flights: the star at the origin and one dockable
/// station, Cradle, fixed at (400, 0) with a docking radius of 100 (026).
private let dockSystem = StarSystem(id: "haven", name: "Haven", bodies: [
    StarSystemBody(id: "star", name: "Ember", kind: .star, size: 600, placement: .fixed(.zero)),
    StarSystemBody(
        id: "station",
        name: "Cradle",
        kind: .station,
        size: 60,
        placement: .fixed(Vector2(x: 400, y: 0)),
        dockingRadius: 100
    ),
])

/// The station's dock target in `dockSystem` (026).
private let cradle = DockTarget(bodyIndex: 1, centre: Vector2(x: 400, y: 0), dockingRadius: 100)

/// `Simulation.advance` is a pure function, so these tests need no setup, no teardown, no clock, and
/// no GPU. That is the property SC-013 and SC-007 both depend on.
@Suite("Simulation")
struct SimulationTests {
    @Test("A fresh state has advanced no ticks")
    func startsAtZero() {
        #expect(SimulationState().tickCount == 0)
    }

    @Test("Advancing zero ticks leaves the state untouched")
    func zeroTicksIsIdentity() {
        let state = SimulationState(tickCount: 42)
        #expect(Simulation.advance(state, ticks: 0) == state)
    }

    @Test("Negative tick counts are treated as zero rather than rewinding time")
    func negativeTicksIsIdentity() {
        let state = SimulationState(tickCount: 42)
        #expect(Simulation.advance(state, ticks: -3) == state)
    }

    @Test("Advancing n ticks increases the count by exactly n", arguments: [1, 2, 4, 60, 1000])
    func advancesByExactly(count: Int) {
        let advanced = Simulation.advance(SimulationState(), ticks: count)
        #expect(advanced.tickCount == UInt64(count))
    }

    @Test("The tick count never decreases across a run")
    func monotonic() {
        var state = SimulationState()
        var previous = state.tickCount
        for ticks in [1, 0, 3, 0, 0, 2, 4] {
            state = Simulation.advance(state, ticks: ticks)
            #expect(state.tickCount >= previous)
            previous = state.tickCount
        }
    }

    // MARK: - Determinism (SC-013)

    @Test("An identical tick sequence produces byte-identical state across ten runs")
    func byteIdenticalAcrossRuns() {
        let sequence = [1, 0, 2, 4, 0, 1, 3, 0, 0, 2]

        func run() -> SimulationState {
            sequence.reduce(SimulationState()) { Simulation.advance($0, ticks: $1) }
        }

        let reference = run()
        for _ in 0..<10 {
            #expect(run() == reference)
        }
        // Sanity: the sequence actually did something, so identity isn't passing trivially.
        #expect(reference.tickCount == 13)
    }

    @Test("Advancing in one step equals advancing in many, for the same total")
    func associativeOverTicks() {
        let oneStep = Simulation.advance(SimulationState(), ticks: 10)
        let manySteps = (0..<10).reduce(SimulationState()) { state, _ in
            Simulation.advance(state, ticks: 1)
        }
        #expect(oneStep == manySteps)
    }

    // MARK: - Accumulator and simulation together

    /// SC-013's second clause: one long elapsed span and many short ones agree on tick count *while
    /// within the clamp*, and differ by the discarded excess beyond it. Both halves are asserted so
    /// the clamp's cost is pinned down rather than left implicit.
    @Test("Within the clamp, one long span and many short spans agree")
    func longVersusShortWithinClamp() {
        let total = FixedTimestep.tickDuration * 3

        var single = TimeAccumulator()
        let singleTicks = single.consume(elapsed: total)

        var fragmented = TimeAccumulator()
        var fragmentedTicks = 0
        for _ in 0..<3 {
            fragmentedTicks += fragmented.consume(elapsed: FixedTimestep.tickDuration)
        }

        #expect(singleTicks == 3)
        #expect(fragmentedTicks == 3)
        #expect(Simulation.advance(SimulationState(), ticks: singleTicks)
            == Simulation.advance(SimulationState(), ticks: fragmentedTicks))
    }

    @Test("Beyond the clamp, one long span deliberately loses time that many short spans keep")
    func longVersusShortBeyondClamp() {
        var single = TimeAccumulator()
        let singleTicks = single.consume(elapsed: 1.0)

        var fragmented = TimeAccumulator()
        var fragmentedTicks = 0
        for _ in 0..<60 {
            fragmentedTicks += fragmented.consume(elapsed: FixedTimestep.tickDuration)
        }

        #expect(singleTicks == FixedTimestep.catchUpClamp)
        #expect(fragmentedTicks == 60)
        // Documented behaviour, not a defect: the clamp trades simulation time for frame stability.
        #expect(fragmentedTicks > singleTicks)
    }

    // MARK: - The previous pose (013 FR-005, SC-003)

    /// A moving, turning ship flying an order, so consecutive ticks differ in position and heading.
    static func flyingState() -> SimulationState {
        let ship = Ship(position: Vector2(x: 30, y: -12), velocity: Vector2(x: 80, y: 25), heading: 2.9, angularVelocity: 0.8)
        var state = SimulationState(tickCount: 7, ship: ship)
        state.setOrder(to: Vector2(x: -400, y: 300))
        return Simulation.advance(state, ticks: 5)
    }

    static let sentinel = ShipPose(position: Vector2(x: 123, y: 456), heading: -1)

    @Test("With the autopilot, the previous pose is the one before the frame's last tick", arguments: [0, 1, 2, 4])
    func previousPoseFlown(ticks: Int) {
        let state = Self.flyingState()
        var previous = Self.sentinel
        let next = Simulation.advance(state, ticks: ticks, previousPose: &previous)

        #expect(bits(next) == bits(Simulation.advance(state, ticks: ticks)))
        if ticks == 0 {
            #expect(bits(previous) == bits(Self.sentinel))
        } else {
            #expect(bits(previous) == bits(ShipPose(Simulation.advance(state, ticks: ticks - 1).playerShip)))
        }
    }

    @Test("With an explicit input, the previous pose is the one before the frame's last tick", arguments: [0, 1, 2, 4])
    func previousPoseWithInput(ticks: Int) {
        let state = Self.flyingState()
        let input = ControlInput(thrust: 1, turn: -1)
        var previous = Self.sentinel
        let next = Simulation.advance(state, ticks: ticks, input: input, previousPose: &previous)

        #expect(bits(next) == bits(Simulation.advance(state, ticks: ticks, input: input)))
        if ticks == 0 {
            #expect(bits(previous) == bits(Self.sentinel))
        } else {
            #expect(bits(previous) == bits(ShipPose(Simulation.advance(state, ticks: ticks - 1, input: input).playerShip)))
        }
    }

    @Test("Frame by frame, the previous pose always trails the state by exactly one tick")
    func previousPoseTrailsOneTick() {
        var state = Self.flyingState()
        var previous = ShipPose(state.playerShip)
        for ticks in [1, 0, 0, 2, 1, 4, 0, 3, 1] {
            let before = state
            state = Simulation.advance(state, ticks: ticks, previousPose: &previous)
            if ticks > 0 {
                #expect(bits(previous) == bits(ShipPose(Simulation.advance(before, ticks: ticks - 1).playerShip)))
                #expect(bits(ShipPose(Simulation.advance(before, ticks: ticks).playerShip)) == bits(ShipPose(state.playerShip)))
            }
        }
    }

    // MARK: - Dock orders fly under the untouched law (026, R2, C5)

    /// The flight's own bits — the ship, its planned path, the tick count and the phase and
    /// destination the law reads — everything the autopilot and the prediction touch, with the
    /// order's dock target and the docked state left out: those are the two halves a plain move
    /// order does not carry, and their difference is exactly what this section compares apart.
    private func flightBits(_ state: SimulationState) -> [UInt64] {
        let destination = state.autopilot.order?.destination
        let phaseCode: UInt64 = switch state.autopilot.phase {
        case nil: 0
        case .aligning: 1
        case .burning: 2
        case .flipping: 3
        case .braking: 4
        case .arrived: 5
        }
        return [state.tickCount, destination == nil ? 0 : 1,
                destination?.x.bitPattern ?? 0, destination?.y.bitPattern ?? 0, phaseCode]
            + bits(state.playerShip) + bits(state.plannedPath)
    }

    @Test("A dock order flies bit-identically to the same flight as a plain move order, until it docks")
    func dockOrderFliesLikeAMoveOrder() {
        // The same ship, the same destination — one order dock-aware, one plain. The law reads
        // only the destination (R2), so up to the docking tick the two flights are bit-identical:
        // ship, path, phase and all.
        let ship = Ship(
            position: Vector2(x: -1_500, y: 200),
            velocity: Vector2(x: 160, y: -20),
            heading: 0,
            angularVelocity: 0
        )
        var dockFlight = SimulationState(tickCount: 9, ship: ship)
        let dockOrder = dockFlight.setOrder(to: cradle.centre, system: dockSystem)
        var moveFlight = SimulationState(tickCount: 9, ship: ship)
        let moveAccepted = moveFlight.setOrder(to: cradle.centre)
        #expect(moveAccepted)
        #expect(dockOrder?.dockTarget == cradle)
        #expect(moveFlight.autopilot.order?.dockTarget == nil)
        #expect(dockOrder?.destination == moveFlight.autopilot.order?.destination)

        var docked = false
        for _ in 0..<20_000 {
            dockFlight = Simulation.advance(dockFlight, ticks: 1)
            moveFlight = Simulation.advance(moveFlight, ticks: 1)
            if dockFlight.docked != nil {
                docked = true
                break
            }
            // Identical flights, boundary by boundary, until the dock order docks.
            #expect(flightBits(dockFlight) == flightBits(moveFlight))
        }
        // The dock order did complete — by docking (FR-007), never by arrival alone.
        #expect(docked)
        #expect(dockFlight.docked == cradle)
        #expect(dockFlight.autopilot.order == nil)
        // The plain order is still flying its identical flight, order and all.
        #expect(moveFlight.autopilot.order != nil)
        #expect(moveFlight.docked == nil)
    }

    @Test("After docking, further autopilot-flown ticks move the ship not at all while the clock runs (C7)")
    func dockedShipDoesNotMove() {
        // Fly to a docked state: a ship already inside the zone at rest docks at the first boundary.
        let ship = Ship(position: Vector2(x: 470, y: -30), velocity: .zero, heading: 1, angularVelocity: 0)
        var state = SimulationState(tickCount: 41, ship: ship)
        let order = state.setOrder(to: Vector2(x: 460, y: -10), system: dockSystem)
        #expect(order?.dockTarget == cradle)
        let docked = Simulation.advance(state, ticks: 1)
        #expect(docked.docked == cradle)

        // Further autopilot-flown advances are no-ops for the ship — velocity exactly zero,
        // neutral input, the bits unchanged — while `tickCount` advances by all requested ticks.
        let atRest = docked.playerShip
        let stillDocked = Simulation.advance(docked, ticks: 600)
        #expect(stillDocked.tickCount == docked.tickCount + 600)
        #expect(stillDocked.docked == cradle)
        #expect(bits(stillDocked.playerShip) == bits(atRest))
        #expect(bits(stillDocked.playerShip.velocity) == bits(Vector2.zero))
        #expect(stillDocked.autopilot.order == nil)
        #expect(stillDocked.plannedPath == .empty)

        // And tick by tick, the same: each boundary leaves the ship bit-identical.
        var stepwise = docked
        for _ in 0..<10 {
            stepwise = Simulation.advance(stepwise, ticks: 1)
            #expect(bits(stepwise.playerShip) == bits(atRest))
        }
        #expect(stepwise.tickCount == docked.tickCount + 10)
    }

    // MARK: - The frozen ship and its exit under explicit input (026 C10, FR-007, FR-009, check 5)

    /// A docked state the cheap way: a ship already inside the zone at rest docks at the first
    /// boundary of its order (C6), exactly as the suite's earlier flight does.
    private func dockedState() -> SimulationState {
        let ship = Ship(position: Vector2(x: 470, y: -30), velocity: .zero, heading: 1, angularVelocity: 0)
        var state = SimulationState(tickCount: 41, ship: ship)
        _ = state.setOrder(to: Vector2(x: 460, y: -10), system: dockSystem)
        let docked = Simulation.advance(state, ticks: 1)
        #expect(docked.docked == cradle)
        return docked
    }

    @Test(
        "Explicit input steps no tick of a docked ship while the tick count advances (C10)",
        arguments: [1, 2, 7, 120]
    )
    func frozenShipUnderExplicitInput(ticks: Int) {
        let docked = dockedState()

        // Full thrust and hard turn: no input of any kind moves a moored ship — no tick is
        // stepped — while `tickCount` advances by all requested ticks and the docked fact,
        // the cleared order and the empty path all survive (FR-007, C10).
        let input = ControlInput(thrust: 1, turn: -1)
        let frozen = Simulation.advance(docked, ticks: ticks, input: input)
        #expect(frozen.tickCount == docked.tickCount + UInt64(ticks))
        #expect(frozen.docked == cradle)
        #expect(bits(frozen.playerShip) == bits(docked.playerShip))
        #expect(frozen.autopilot.order == nil)
        #expect(frozen.plannedPath == .empty)

        // The previous pose is the pose the ship holds: it does not move between ticks while
        // docked, so the renderer's blending draws the moored ship exactly where it is.
        var previous = Self.sentinel
        _ = Simulation.advance(docked, ticks: ticks, input: input, previousPose: &previous)
        #expect(bits(previous) == bits(ShipPose(docked.playerShip)))
    }

    @Test("The ship flies normally again the tick after undocking (C10, FR-009)")
    func fliesAgainAfterUndocking() {
        let docked = dockedState()

        var undocked = docked
        undocked.undock()
        #expect(undocked.docked == nil)
        #expect(bits(undocked.playerShip.velocity) == bits(Vector2.zero))
        #expect(undocked.tickCount == docked.tickCount)

        // The frozen rule is gone the same tick: under an explicit input the undocked ship
        // flies exactly its own steps — the advance is bit-identical to stepping the ship
        // by hand, the frozen branch behind it.
        let input = ControlInput(thrust: 1, turn: 0.5)
        let flown = Simulation.advance(undocked, ticks: 25, input: input)
        var manual = undocked.playerShip
        for _ in 0..<25 {
            manual.step(input)
        }
        #expect(bits(flown.playerShip) == bits(manual))
        #expect(flown.tickCount == undocked.tickCount + 25)
        #expect(bits(flown.playerShip.position) != bits(undocked.playerShip.position))

        // And exactly as a ship that was never docked: the same ship handed to the same
        // advance in a state with no docking history is bit-identical end to end — the
        // docked past leaves no trace in the flight (C10's second clause).
        let neverDocked = SimulationState(tickCount: undocked.tickCount, ship: undocked.playerShip)
        let identically = Simulation.advance(neverDocked, ticks: 25, input: input)
        #expect(bits(flown) == bits(identically))
    }
}
