import Foundation
import Testing

@testable import SwiftSkySimulation

/// The docking rules, headlessly (026, SKY-50): the hit-test's closed zone and its tie-breaks
/// (FR-001, contracts/docking.md C3, quickstart check 3), the docked condition's two inclusive
/// bounds and their just-outside neighbours (FR-006, C6, check 2), the docking flights — from rest,
/// from speed, mid-brake before the arrival tolerances, and past arrival until the speed decays
/// (FR-007, C7, C12, check 2) — and the data rules the loader enforces (FR-008, C11, check 6).
/// Every state comparison is bit for bit through `StateBits`, as the suite does today.
@Suite("Docking")
struct DockingTests {
    // MARK: - Test systems

    /// The star every system below carries: fixed at the origin, never dockable.
    private func star(size: Double = 600) -> StarSystemBody {
        StarSystemBody(id: "star", name: "Star", kind: .star, size: size, placement: .fixed(.zero))
    }

    /// A fixed station — the only kind of body the loader lets carry a docking radius.
    private func station(
        id: String,
        name: String = "Station",
        at x: Double,
        _ y: Double = 0,
        size: Double = 60,
        dockingRadius: Double?
    ) -> StarSystemBody {
        StarSystemBody(
            id: id,
            name: name,
            kind: .station,
            size: size,
            placement: .fixed(Vector2(x: x, y: y)),
            dockingRadius: dockingRadius
        )
    }

    private func system(_ bodies: StarSystemBody...) -> StarSystem {
        StarSystem(id: "s", name: "S", bodies: bodies)
    }

    /// The launch system's shape: the star at the origin and Cradle — the one dockable body —
    /// fixed at (400, 0) with a docking radius of 100.
    private let haven = StarSystem(id: "haven", name: "Haven", bodies: [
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

    /// The station's target in `haven`: body index 1, fixed at (400, 0), radius 100.
    private let cradle = DockTarget(bodyIndex: 1, centre: Vector2(x: 400, y: 0), dockingRadius: 100)

    private func distance(_ a: Vector2, _ b: Vector2) -> Double {
        let dx = a.x - b.x
        let dy = a.y - b.y
        return (dx * dx + dy * dy).squareRoot()
    }

    /// The distance just beyond `radius` that the rules' own arithmetic still distinguishes from
    /// `radius` (FR-006's "just outside"). One `ulp` beyond the radius is *not* that: the hit-test
    /// and the condition compute `√(dx² + dy²)`, and one ulp above 100 squares to a value that
    /// rounds back to exactly 10,000 — its square root is exactly the radius again, so no rule
    /// can ever see the difference. The smallest honest "just outside" is a relative step big
    /// enough to survive the round trip (2⁻³⁰ of the radius, ~10⁻⁸ units at the station's 100),
    /// pinned here so both bounds' neighbours are tested at the arithmetic's own limit.
    private static func justBeyond(_ radius: Double) -> Double {
        radius * (1 + 0x1p-30)
    }

    // MARK: - The hit-test (C3, FR-001, check 3)

    @Test("A point at the exact radius hits — the bound is inclusive")
    func exactRadiusHits() {
        let target = Docking.dockTarget(under: Vector2(x: 500, y: 0), in: haven)
        #expect(target == cradle)
    }

    @Test("A point just outside the radius does not hit")
    func justOutsideMisses() {
        // A hair beyond the radius: the closed zone ends at exactly 100.
        let point = Vector2(x: 400 + Self.justBeyond(100), y: 0)
        #expect(distance(point, cradle.centre) > cradle.dockingRadius)
        #expect(Docking.dockTarget(under: point, in: haven) == nil)
    }

    @Test("The centre hits, and so does every point closer than the radius")
    func centreHits() {
        #expect(Docking.dockTarget(under: cradle.centre, in: haven) == cradle)
        #expect(Docking.dockTarget(under: Vector2(x: 340, y: 80), in: haven) == cradle)
    }

    @Test("Overlapping zones resolve to the nearest centre")
    func overlapResolvesToNearest() {
        let overlapping = system(
            star(),
            station(id: "near", at: 0, dockingRadius: 100),
            station(id: "far", at: 150, dockingRadius: 100)
        )
        // The point is inside both zones: 50 from the near body, 100 from the far one.
        let target = Docking.dockTarget(under: Vector2(x: 50, y: 0), in: overlapping)
        #expect(target?.bodyIndex == 1)
        #expect(target?.centre == .zero)
    }

    @Test("An exact tie resolves to the earlier body in the data order, never at random")
    func tieResolvesToEarlierBody() {
        let tied = system(
            star(),
            station(id: "a", at: 0, dockingRadius: 100),
            station(id: "b", at: 200, dockingRadius: 100)
        )
        // Exactly 100 from both centres: the earlier body wins — whichever body that is.
        #expect(Docking.dockTarget(under: Vector2(x: 100, y: 0), in: tied)?.bodyIndex == 1)
        #expect(Docking.dockTarget(under: Vector2(x: 100, y: 0), in: tied)?.centre == .zero)

        // The same point, the data order reversed: the earlier body in the reversed data wins
        // by the same rule — b, at index 1 now, not a.
        let reversed = system(
            star(),
            station(id: "b", at: 200, dockingRadius: 100),
            station(id: "a", at: 0, dockingRadius: 100)
        )
        #expect(Docking.dockTarget(under: Vector2(x: 100, y: 0), in: reversed)?.bodyIndex == 1)
        #expect(Docking.dockTarget(under: Vector2(x: 100, y: 0), in: reversed)?.centre
            == Vector2(x: 200, y: 0))
    }

    @Test("The star never matches, and a body without a docking radius never matches (FR-002)")
    func starAndRadiuslessBodiesNeverMatch() {
        // The star's centre, in a system whose only dockable body is 400 units away.
        #expect(Docking.dockTarget(under: .zero, in: haven) == nil)

        // A hand-built star carrying a radius — the loader rejects this, and the hit-test's
        // own defence never matches it either (FR-014: no match, no crash).
        let armedStar = system(
            StarSystemBody(
                id: "star", name: "Star", kind: .star, size: 600,
                placement: .fixed(.zero), dockingRadius: 100
            ),
            station(id: "station", at: 400, dockingRadius: 100)
        )
        #expect(Docking.dockTarget(under: .zero, in: armedStar) == nil)

        // A fixed planet without a radius, its centre included.
        let bare = system(
            star(),
            StarSystemBody(id: "p", name: "P", kind: .planet, size: 100, placement: .fixed(.zero)),
            station(id: "station", at: 400, dockingRadius: 100)
        )
        #expect(Docking.dockTarget(under: .zero, in: bare) == nil)

        // An orbiting body carrying a radius — likewise rejected at load, never matched here.
        let orbiting = system(
            star(),
            StarSystemBody(
                id: "o", name: "O", kind: .planet, size: 100,
                placement: .orbit(Orbit(centre: .zero, radius: 50, phase: 0, period: 600)),
                dockingRadius: 100
            )
        )
        #expect(Docking.dockTarget(under: Vector2(x: 50, y: 0), in: orbiting) == nil)
    }

    @Test("A non-finite point hits nothing (FR-001, 006 FR-001)", arguments: [
        Vector2(x: .nan, y: 0),
        Vector2(x: 0, y: .nan),
        Vector2(x: .infinity, y: 0),
        Vector2(x: 0, y: -.infinity),
    ])
    func nonFinitePointsHitNothing(point: Vector2) {
        #expect(Docking.dockTarget(under: point, in: haven) == nil)
    }

    @Test("The hit-test is pure: identical inputs give identical targets across ten runs (C12)")
    func hitTestIsPure() {
        let point = Vector2(x: 445, y: -33)
        var runs: [[UInt64]] = []
        for _ in 0..<10 {
            runs.append(bits(Docking.dockTarget(under: point, in: haven)))
        }
        #expect(runs.allSatisfy { $0 == runs[0] })
        #expect(runs[0] != bits(Docking.dockTarget(under: .zero, in: haven)))
    }

    // MARK: - The docked condition (C6, FR-006, check 2)

    /// A ship at `position` with `velocity` — the condition's own inputs, no flight needed.
    private func ship(at position: Vector2, velocity: Vector2) -> Ship {
        Ship(position: position, velocity: velocity, heading: 0, angularVelocity: 0)
    }

    @Test("Docked at distance exactly the radius and speed exactly dockSpeed — both bounds inclusive")
    func exactBoundsDock() {
        // Distance exactly the radius, at rest.
        let onTheEdge = ship(at: Vector2(x: 500, y: 0), velocity: .zero)
        #expect(distance(onTheEdge.position, cradle.centre) == cradle.dockingRadius)
        #expect(Docking.isDocked(ship: onTheEdge, target: cradle))

        // Speed exactly dockSpeed, inside the zone.
        let atDockSpeed = ship(at: Vector2(x: 450, y: 0), velocity: Vector2(x: Docking.dockSpeed, y: 0))
        #expect((atDockSpeed.velocity.x * atDockSpeed.velocity.x).squareRoot() == Docking.dockSpeed)
        #expect(Docking.isDocked(ship: atDockSpeed, target: cradle))

        // Both bounds at once, exactly.
        let both = ship(
            at: Vector2(x: 500, y: 0),
            velocity: Vector2(x: 0, y: Docking.dockSpeed)
        )
        #expect(Docking.isDocked(ship: both, target: cradle))
    }

    @Test("Just outside either bound does not dock at that tick")
    func justOutsideEitherBoundDoesNotDock() {
        // Just beyond the radius (see `justBeyond`), at rest.
        let outsideZone = ship(at: Vector2(x: 400 + Self.justBeyond(100), y: 0), velocity: .zero)
        #expect(!Docking.isDocked(ship: outsideZone, target: cradle))

        // One ulp above dockSpeed, inside the zone — speed compares directly, no round trip.
        let tooFast = ship(at: Vector2(x: 450, y: 0), velocity: Vector2(x: Docking.dockSpeed.nextUp, y: 0))
        #expect(!Docking.isDocked(ship: tooFast, target: cradle))

        // Just outside both at once.
        let both = ship(
            at: Vector2(x: 400 + Self.justBeyond(100), y: 0),
            velocity: Vector2(x: Docking.dockSpeed.nextUp, y: 0)
        )
        #expect(!Docking.isDocked(ship: both, target: cradle))
    }

    @Test("The condition is pure: identical inputs agree across ten runs (C12)")
    func conditionIsPure() {
        let ship = ship(at: Vector2(x: 480, y: 30), velocity: Vector2(x: 0.05, y: -0.02))
        let results = (0..<10).map { _ in Docking.isDocked(ship: ship, target: cradle) }
        #expect(results.allSatisfy { $0 == results[0] })
    }

    // MARK: - The docking flights (C7, C12, FR-007, check 2)

    /// One flight step's record, taken flying tick by tick: the boundary before the tick, the
    /// state after it, and what the phase was at each boundary until docking.
    private struct FlightRecord {
        /// The state the docking tick was evaluated from — the boundary where the condition held.
        let preDock: SimulationState
        /// The docked state, exactly as the transition left it.
        let docked: SimulationState
        /// Ticks flown from the order to the docking transition, inclusive.
        let ticks: Int
        /// The phases named at the boundaries before docking, in order.
        let phases: [AutopilotPhase?]
        /// The first boundary tick whose phase was `arrived`, or `nil` if the flight docked first.
        let arrivalTick: Int?
    }

    /// Flies `state`'s active dock order tick by tick until the ship docks (006 FR-011 makes this
    /// bit-identical to advancing many ticks at once; the condition is evaluated at every boundary
    /// either way). Records the boundary before the docking tick and every phase named on the way.
    private func flyToDock(_ state: SimulationState, maxTicks: Int = 20_000) -> FlightRecord? {
        var current = state
        var phases: [AutopilotPhase?] = []
        var arrivalTick: Int?
        for tick in 1...maxTicks {
            let before = current
            current = Simulation.advance(current, ticks: 1)
            if current.docked != nil {
                return FlightRecord(
                    preDock: before, docked: current, ticks: tick,
                    phases: phases, arrivalTick: arrivalTick
                )
            }
            phases.append(current.autopilot.phase)
            if current.autopilot.phase == .arrived, arrivalTick == nil { arrivalTick = tick }
        }
        return nil
    }

    /// The invariants of every docked state (contracts/docking.md C7's transition, in order):
    /// the order, phase and path are gone, the ship is at exact rest, `docked` records the target,
    /// and the tick count has advanced by every tick requested.
    private func expectDockedInvariants(_ record: FlightRecord, from start: SimulationState, ticks: Int) {
        let docked = record.docked
        #expect(docked.docked == record.preDock.autopilot.order?.dockTarget)
        #expect(docked.autopilot.order == nil)
        #expect(docked.autopilot.phase == nil)
        #expect(docked.plannedPath == .empty)
        #expect(bits(docked.ship.velocity) == bits(Vector2.zero))
        #expect(docked.ship.angularVelocity.bitPattern == 0.0.bitPattern)
        // The ship is inside the target's zone, at the position the boundary held.
        #expect(distance(docked.ship.position, (docked.docked ?? cradle).centre)
            <= (docked.docked ?? cradle).dockingRadius)
        #expect(bits(docked.ship.position) == bits(record.preDock.ship.position))
        #expect(docked.tickCount == start.tickCount + UInt64(ticks))
    }

    @Test("A dock order flown from rest docks inside the zone at exact rest, order cleared (C7)")
    func flownFromRest() throws {
        var state = SimulationState()
        let order = state.setOrder(to: cradle.centre, system: haven)
        #expect(order?.dockTarget == cradle)

        let record = try #require(flyToDock(state))
        expectDockedInvariants(record, from: state, ticks: record.ticks)

        // Determinism (C12): the identical flight, flown again, is bit-identical docked.
        var again = SimulationState()
        _ = again.setOrder(to: cradle.centre, system: haven)
        let repeatRecord = try #require(flyToDock(again))
        #expect(record.ticks == repeatRecord.ticks)
        #expect(bits(record.docked) == bits(repeatRecord.docked))
    }

    @Test("A dock order flown from speed docks inside the zone at exact rest, order cleared (C7)")
    func flownFromSpeed() throws {
        let ship = Ship(
            position: Vector2(x: -2_000, y: 100),
            velocity: Vector2(x: 250, y: 0),
            heading: 0,
            angularVelocity: 0
        )
        var state = SimulationState(tickCount: 11, ship: ship)
        let order = state.setOrder(to: Vector2(x: 420, y: 10), system: haven)
        #expect(order?.dockTarget == cradle)

        let record = try #require(flyToDock(state))
        expectDockedInvariants(record, from: state, ticks: record.ticks)

        // Determinism (C12): bit-identical on the identical flight.
        var again = SimulationState(tickCount: 11, ship: ship)
        _ = again.setOrder(to: Vector2(x: 420, y: 10), system: haven)
        let repeatRecord = try #require(flyToDock(again))
        #expect(bits(record.docked) == bits(repeatRecord.docked))
    }

    @Test("A ship already inside the zone at rest docks at the first boundary of its order (C6)")
    func alreadyInsideDocksAtFirstBoundary() throws {
        // Inside the zone, at rest: distance 50, speed 0 — the condition holds at once.
        let ship = ship(at: Vector2(x: 450, y: 0), velocity: .zero)
        var state = SimulationState(tickCount: 5, ship: ship)
        let order = state.setOrder(to: Vector2(x: 460, y: 10), system: haven)
        #expect(order?.dockTarget == cradle)

        let advanced = Simulation.advance(state, ticks: 1)
        #expect(advanced.docked == cradle)
        #expect(advanced.autopilot.order == nil)
        #expect(bits(advanced.ship.velocity) == bits(Vector2.zero))
        #expect(bits(advanced.ship.position) == bits(ship.position))
        #expect(advanced.tickCount == 6)

        // The remaining ticks of the same advance are no-ops for the ship; the count still
        // advances by all of them (C7).
        let longAdvance = Simulation.advance(state, ticks: 120)
        #expect(longAdvance.tickCount == 125)
        #expect(bits(longAdvance.ship.position) == bits(ship.position))
        #expect(bits(longAdvance.ship.velocity) == bits(Vector2.zero))
        #expect(bits(longAdvance) == bits(Simulation.advance(advanced, ticks: 119)))
    }

    @Test("A from-speed flight crossing the zone still braking docks mid-brake, before arrival (spec Edge Cases)")
    func docksMidBrakeBeforeArrival() throws {
        // Braking hot across the zone: 80 u/s at 60 units from the centre cannot stop within the
        // arrival tolerance — the ship is still braking when its speed decays under dockSpeed
        // inside the zone. That is the condition working as specified, not an error.
        let ship = Ship(
            position: Vector2(x: 340, y: 0),
            velocity: Vector2(x: 80, y: 0),
            heading: 0,
            angularVelocity: 0
        )
        var state = SimulationState(tickCount: 3, ship: ship)
        let order = state.setOrder(to: cradle.centre, system: haven)
        #expect(order?.dockTarget == cradle)

        let record = try #require(flyToDock(state))
        expectDockedInvariants(record, from: state, ticks: record.ticks)

        // Mid-brake, before the arrival tolerances: the boundary the condition held at was still
        // naming `braking`, and the ship was outside the arrival position tolerance (1 unit).
        #expect(record.preDock.autopilot.phase == .braking)
        #expect(record.preDock.autopilot.order?.dockTarget == cradle)
        let distanceAtDock = distance(record.preDock.ship.position, cradle.centre)
        #expect(distanceAtDock > ArrivalTolerances.default.position)
        #expect(distanceAtDock <= cradle.dockingRadius)
        // And the flight never named `arrived` before docking.
        #expect(record.arrivalTick == nil)
        #expect(!record.phases.contains(.arrived))
    }

    @Test("An order that passes through arrival keeps flying the dock order until the speed decays (FR-007)")
    func arrivalThenDocking() throws {
        var state = SimulationState()
        _ = state.setOrder(to: cradle.centre, system: haven)

        let record = try #require(flyToDock(state))
        expectDockedInvariants(record, from: state, ticks: record.ticks)

        // The flight passed through arrival — the phase was named while the dock order was
        // still active — and kept flying it: only docking completed the order, later.
        #expect(record.arrivalTick != nil)
        #expect(record.phases.contains(.arrived))
        #expect(record.arrivalTick! < record.ticks)
    }

    // MARK: - The data rules (C11, FR-008, check 6)

    private func decode(_ json: String) throws(StarSystemListError) -> StarSystemList {
        try StarSystemList(decoding: Data(json.utf8))
    }

    private func fixedBody(
        id: String,
        kind: String = "station",
        size: Double = 60,
        dockingRadius: String? = nil
    ) -> String {
        var body = """
        { "id": "\(id)", "name": "N", "kind": "\(kind)", "size": \(size), \
        "fixed": { "position": [10, 20] }
        """
        if let dockingRadius {
            body += ", \"dockingRadius\": \(dockingRadius)"
        }
        return body + " }"
    }

    private func orbitBody(id: String, kind: String = "planet", dockingRadius: String? = nil) -> String {
        var body = """
        { "id": "\(id)", "name": "N", "kind": "\(kind)", "size": 100, \
        "orbit": { "centre": [0, 0], "radius": 1000, "phase": 0, "period": 600 }
        """
        if let dockingRadius {
            body += ", \"dockingRadius\": \(dockingRadius)"
        }
        return body + " }"
    }

    /// A one-star, one-body system file around `body`, so the docking-radius rule is the only
    /// thing that can fail the load.
    private func file(around body: String) -> String {
        """
        { "systems": [ { "id": "s", "name": "S", \
        "bodies": [ { "id": "star", "name": "Star", "kind": "star", "size": 600, \
        "fixed": { "position": [0, 0] } }, \(body) ] } ] }
        """
    }

    @Test("A docking radius below the 2-unit floor fails the whole load")
    func belowFloorFails() {
        #expect(throws: StarSystemListError.dockingRadiusBelowFloor(id: "b")) {
            try decode(file(around: fixedBody(id: "b", dockingRadius: "1.9")))
        }
    }

    @Test("A docking radius smaller than the body's drawn square fails the whole load")
    func smallerThanTheBodyFails() {
        // size 100 circumscribes at 100·√2/2 ≈ 70.7: 70 is below the floor.
        #expect(throws: StarSystemListError.dockingRadiusBelowFloor(id: "b")) {
            try decode(file(around: fixedBody(id: "b", size: 100, dockingRadius: "70")))
        }
    }

    @Test("A docking radius on a star fails the whole load")
    func onStarFails() {
        let starWithRadius = """
        { "systems": [ { "id": "s", "name": "S", "bodies": [ \
        { "id": "star", "name": "Star", "kind": "star", "size": 600, \
        "fixed": { "position": [0, 0] }, "dockingRadius": 100 } ] } ] }
        """
        #expect(throws: StarSystemListError.dockingRadiusOnStar(id: "star")) {
            try decode(starWithRadius)
        }
    }

    @Test("A docking radius on an orbiting body fails the whole load")
    func onOrbitingBodyFails() {
        #expect(throws: StarSystemListError.dockingRadiusOnOrbitingBody(id: "b")) {
            try decode(file(around: orbitBody(id: "b", dockingRadius: "100")))
        }
    }

    @Test("A docking radius no double can hold fails the whole load")
    func nonFiniteFails() {
        // JSON cannot carry a non-finite number, so the parsable stand-in — an exponent no
        // double can represent — fails at parse as `.malformed`, never a value, exactly as
        // 024's own `nonFiniteNumber` precedent records. The `.dockingRadiusNotFinite` rule
        // is the loader's defense in depth for values JSON cannot express; the load still
        // fails whole, which is the contract's claim (C11).
        #expect(throws: StarSystemListError.self) {
            try decode(file(around: fixedBody(id: "b", dockingRadius: "1e999")))
        }
    }

    @Test("The shipped launch system loads with the station's docking radius 100 (FR-008)")
    func shippedFileLoads() throws {
        let system = try StarSystemList.load().systems[0]
        #expect(system.bodies[0].dockingRadius == nil)
        #expect(system.bodies[1].dockingRadius == nil)
        #expect(system.bodies[2].dockingRadius == nil)
        #expect(system.bodies[3].dockingRadius == 100)

        // And its one dockable body hit-tests exactly as shipped: the station's zone.
        let target = Docking.dockTarget(under: Vector2(x: 480, y: -10), in: system)
        #expect(target == DockTarget(bodyIndex: 3, centre: Vector2(x: 400, y: 0), dockingRadius: 100))
    }
}
