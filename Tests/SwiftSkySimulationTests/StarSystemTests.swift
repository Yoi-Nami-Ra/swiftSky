import Foundation
import Testing

@testable import SwiftSkySimulation

/// The star system's data contract, headlessly (024 SKY-49): the bundled file decodes exactly as
/// data-model.md's table records it, and every broken rule is rejected whole with its own error —
/// the throwing call yields, no partial list ever escapes (FR-006, FR-007,
/// contracts/star-system.md C11–C15, quickstart checks 3–4). US3's position tests (T020) extend
/// this suite in place.
@Suite("StarSystem")
struct StarSystemTests {
    // MARK: Part one — the bundled data (T018)

    private final class TestBundleMarker {}

    /// Decodes `json` — the throwing call that must yield, never hand back a partial list.
    private func decode(_ json: String) throws(StarSystemListError) -> StarSystemList {
        try StarSystemList(decoding: Data(json.utf8))
    }

    @Test func bundledFileLoadsExactlyAsShipped() throws {
        let loaded = try StarSystemList.load()
        #expect(loaded.count == 1)

        let system = loaded.systems[0]
        #expect(system.id == "haven")
        #expect(system.name == "Haven")
        #expect(system.bodies.count == 5)
        #expect(system.bodies.map(\.id) == ["star", "planet-a", "planet-b", "station", "station-b"])
        #expect(system.bodies.map(\.name) == ["Ember", "Thistle", "Marrow", "Cradle", "Forge"])
        #expect(system.bodies.map(\.kind) == [.star, .planet, .planet, .station, .station])
        #expect(system.bodies.map(\.size) == [600, 200, 150, 60, 60])

        // Ember — the star, fixed at the world origin where the ship spawns (the superseded
        // SKY-40 landmark).
        guard case .fixed(let ember) = system.bodies[0].placement else {
            Issue.record("Ember's placement is not fixed")
            return
        }
        #expect(ember == Vector2(x: 0, y: 0))

        // Thistle — planet, orbiting the origin every 21,600 ticks (six minutes at 60 Hz),
        // starting at phase 3π/2 (4.71238898038469 as shipped).
        guard case .orbit(let thistle) = system.bodies[1].placement else {
            Issue.record("Thistle's placement is not an orbit")
            return
        }
        #expect(thistle.centre == Vector2(x: 0, y: 0))
        #expect(thistle.radius == 1_800)
        #expect(thistle.phase == 3 * Double.pi / 2)
        #expect(thistle.period == 21_600)

        // Marrow — planet, orbiting the origin every 216,000 ticks (one hour), starting at
        // phase π/2 (1.5707963267948966 as shipped).
        guard case .orbit(let marrow) = system.bodies[2].placement else {
            Issue.record("Marrow's placement is not an orbit")
            return
        }
        #expect(marrow.centre == Vector2(x: 0, y: 0))
        #expect(marrow.radius == 4_800)
        #expect(marrow.phase == Double.pi / 2)
        #expect(marrow.period == 216_000)

        // Cradle — the first station, fixed 400 units to the right, 70 clear of the star's drawn edge.
        guard case .fixed(let cradle) = system.bodies[3].placement else {
            Issue.record("Cradle's placement is not fixed")
            return
        }
        #expect(cradle == Vector2(x: 400, y: 0))

        // Forge — the second station (028, SKY-53, research R3): the market's other table's home,
        // a fixed dockable body 2,200 units from the star — a short flight from Cradle along the
        // same ray — with its own docking radius, 024 FR-006's additive row exactly as designed.
        guard case .fixed(let forge) = system.bodies[4].placement else {
            Issue.record("Forge's placement is not fixed")
            return
        }
        #expect(forge == Vector2(x: 2200, y: 0))
        #expect(system.bodies[4].dockingRadius == 100)
    }

    @Test func tenIdenticalLoadsCompareEqual() throws {
        // US2's determinism bullet: a pure decode of an immutable bundled file is byte-identical
        // every time — ten loads, one value.
        let loads = try (0..<10).map { _ in try StarSystemList.load() }
        #expect(loads.allSatisfy { $0 == loads[0] })
    }

    @Test func emptyDrawnBodiesIsTheFailedLaunchHandOff() {
        // The value a load-failed launch hands the renderer (FR-008, C16): count 0, nothing
        // drawn, equal to every other empty.
        #expect(DrawnBodies.empty.count == 0)
        #expect(DrawnBodies.empty == DrawnBodies())
    }

    @Test func bundleWithoutTheFileThrowsFileMissing() {
        #expect(throws: StarSystemListError.fileMissing) {
            try StarSystemList.load(from: Bundle(for: TestBundleMarker.self))
        }
    }

    @Test func theListIsImmutableAfterLoad() throws {
        // Structural — no runtime probe exists: `systems` is a `let` of `let` structs with no
        // mutating member, so the loaded value cannot change. The test holds it in a `let` and
        // observes that the value is still exactly the loaded one.
        let list = try StarSystemList.load()
        let again = try StarSystemList.load()
        #expect(list == again)
    }

    // MARK: Part two — every validation rule (T019)

    private func fixedBody(id: String, name: String = "Body", kind: String = "planet",
                           size: Double = 100, x: Double = 10, y: Double = 20) -> String {
        "{ \"id\": \"\(id)\", \"name\": \"\(name)\", \"kind\": \"\(kind)\", "
            + "\"size\": \(size), \"fixed\": { \"position\": [\(x), \(y)] } }"
    }

    private func orbitBody(id: String, name: String = "Body", kind: String = "planet",
                           size: Double = 100, radius: Double = 1_000, phase: Double = 0,
                           period: UInt64 = 60) -> String {
        "{ \"id\": \"\(id)\", \"name\": \"\(name)\", \"kind\": \"\(kind)\", \"size\": \(size), "
            + "\"orbit\": { \"centre\": [0, 0], \"radius\": \(radius), \"phase\": \(phase), "
            + "\"period\": \(period) } }"
    }

    private func system(id: String, name: String = "System", bodies: [String]) -> String {
        "{ \"id\": \"\(id)\", \"name\": \"\(name)\", \"bodies\": [\(bodies.joined(separator: ", "))] }"
    }

    private func file(_ systems: [String]) -> String {
        "{ \"systems\": [\(systems.joined(separator: ", "))] }"
    }

    @Test func malformedJSON() {
        #expect {
            try self.decode("not json")
        } throws: { error in
            if case .malformed = error as? StarSystemListError { return true }
            return false
        }
    }

    @Test func aBodyWithBothPlacementKeysIsMalformed() {
        let both = """
            { "systems": [ { "id": "s", "name": "S", "bodies": [
              { "id": "a", "name": "A", "kind": "star", "size": 600,
                "fixed": { "position": [0, 0] },
                "orbit": { "centre": [0, 0], "radius": 10, "phase": 0, "period": 60 } } ] } ] }
            """
        #expect {
            try self.decode(both)
        } throws: { error in
            if case .malformed = error as? StarSystemListError { return true }
            return false
        }
    }

    @Test func aBodyWithNeitherPlacementKeyIsMalformed() {
        let neither = """
            { "systems": [ { "id": "s", "name": "S", "bodies": [
              { "id": "a", "name": "A", "kind": "star", "size": 600 } ] } ] }
            """
        #expect {
            try self.decode(neither)
        } throws: { error in
            if case .malformed = error as? StarSystemListError { return true }
            return false
        }
    }

    @Test func emptySystemsList() {
        #expect(throws: StarSystemListError.empty) { try self.decode(self.file([])) }
    }

    @Test func nineSystems() {
        let nine = (0..<9).map {
            self.system(id: "s\($0)", bodies: [self.fixedBody(id: "a\($0)", kind: "star")])
        }
        #expect(throws: StarSystemListError.tooManySystems(max: 8)) { try self.decode(self.file(nine)) }
    }

    @Test func seventeenBodies() {
        let bodies = [fixedBody(id: "a", kind: "star")] + (0..<16).map { fixedBody(id: "p\($0)") }
        #expect(throws: StarSystemListError.tooManyBodies(id: "s", max: 16)) {
            try self.decode(self.file([self.system(id: "s", bodies: bodies)]))
        }
    }

    @Test func duplicateSystemID() {
        let systems = [system(id: "dup", bodies: [fixedBody(id: "a", kind: "star")]),
                       system(id: "dup", bodies: [fixedBody(id: "b", kind: "star")])]
        #expect(throws: StarSystemListError.duplicateID("dup")) { try self.decode(self.file(systems)) }
    }

    @Test func duplicateBodyIDWithinASystem() {
        let bodies = [fixedBody(id: "a", kind: "star"), fixedBody(id: "a")]
        #expect(throws: StarSystemListError.duplicateID("a")) {
            try self.decode(self.file([self.system(id: "s", bodies: bodies)]))
        }
    }

    @Test func duplicateBodyIDAcrossSystems() {
        let systems = [system(id: "s1", bodies: [fixedBody(id: "a", kind: "star")]),
                       system(id: "s2", bodies: [fixedBody(id: "a", kind: "star")])]
        #expect(throws: StarSystemListError.duplicateID("a")) { try self.decode(self.file(systems)) }
    }

    @Test func bodyAndSystemIDNamespacesAreSeparate() throws {
        // The loader keeps one id namespace per kind: a body id that equals a system id is
        // legal — the duplicate rule binds within each kind (028 keys markets by station ids,
        // 026 by system ids).
        let json = file([system(id: "a", bodies: [fixedBody(id: "a", kind: "star")])])
        let loaded = try decode(json)
        #expect(loaded.count == 1)
        #expect(loaded.systems[0].bodies[0].id == "a")
    }

    @Test func emptySystemID() {
        let json = file([system(id: "", bodies: [fixedBody(id: "a", kind: "star")])])
        #expect(throws: StarSystemListError.emptyID) { try self.decode(json) }
    }

    @Test func emptyBodyID() {
        let json = file([system(id: "s", bodies: [fixedBody(id: "", kind: "star")])])
        #expect(throws: StarSystemListError.emptyID) { try self.decode(json) }
    }

    @Test func emptySystemName() {
        let json = file([system(id: "s", name: "", bodies: [fixedBody(id: "a", kind: "star")])])
        #expect(throws: StarSystemListError.emptyName(id: "s")) { try self.decode(json) }
    }

    @Test func emptyBodyName() {
        let json = file([system(id: "s", bodies: [fixedBody(id: "a", name: "", kind: "star")])])
        #expect(throws: StarSystemListError.emptyName(id: "a")) { try self.decode(json) }
    }

    @Test func aSystemWithNoBodiesHasWrongStarCountZero() {
        let json = file([system(id: "s", bodies: [])])
        #expect(throws: StarSystemListError.wrongStarCount(id: "s", count: 0)) { try self.decode(json) }
    }

    @Test func aSystemOfOnlyPlanetsHasWrongStarCountZero() {
        let json = file([system(id: "s", bodies: [fixedBody(id: "a", kind: "planet")])])
        #expect(throws: StarSystemListError.wrongStarCount(id: "s", count: 0)) { try self.decode(json) }
    }

    @Test func aSystemWithTwoStarsHasWrongStarCountTwo() {
        let bodies = [fixedBody(id: "a", kind: "star"), orbitBody(id: "b", kind: "star")]
        let json = file([system(id: "s", bodies: bodies)])
        #expect(throws: StarSystemListError.wrongStarCount(id: "s", count: 2)) { try self.decode(json) }
    }

    @Test func zeroSize() {
        let json = file([system(id: "s", bodies: [fixedBody(id: "a", kind: "star", size: 0)])])
        #expect(throws: StarSystemListError.nonPositiveSize(id: "a")) { try self.decode(json) }
    }

    @Test func negativeSize() {
        let json = file([system(id: "s", bodies: [fixedBody(id: "a", kind: "star", size: -5)])])
        #expect(throws: StarSystemListError.nonPositiveSize(id: "a")) { try self.decode(json) }
    }

    @Test func zeroRadius() {
        let bodies = [fixedBody(id: "a", kind: "star"), orbitBody(id: "b", radius: 0)]
        let json = file([system(id: "s", bodies: bodies)])
        #expect(throws: StarSystemListError.nonPositiveRadius(id: "b")) { try self.decode(json) }
    }

    @Test func negativeRadius() {
        let bodies = [fixedBody(id: "a", kind: "star"), orbitBody(id: "b", radius: -100)]
        let json = file([system(id: "s", bodies: bodies)])
        #expect(throws: StarSystemListError.nonPositiveRadius(id: "b")) { try self.decode(json) }
    }

    @Test func zeroPeriod() {
        let bodies = [fixedBody(id: "a", kind: "star"), orbitBody(id: "b", period: 0)]
        let json = file([system(id: "s", bodies: bodies)])
        #expect(throws: StarSystemListError.nonPositivePeriod(id: "b")) { try self.decode(json) }
    }

    @Test func phaseAtOneFullTurn() {
        // 2π itself is outside [0, 2π) — the phase's exclusive upper bound (C14).
        let bodies = [fixedBody(id: "a", kind: "star"),
                      orbitBody(id: "b", phase: 2 * Double.pi)]
        let json = file([system(id: "s", bodies: bodies)])
        #expect(throws: StarSystemListError.phaseOutsideOneTurn(id: "b")) { try self.decode(json) }
    }

    @Test func negativePhase() {
        let bodies = [fixedBody(id: "a", kind: "star"), orbitBody(id: "b", phase: -0.1)]
        let json = file([system(id: "s", bodies: bodies)])
        #expect(throws: StarSystemListError.phaseOutsideOneTurn(id: "b")) { try self.decode(json) }
    }

    @Test func aJSONNumberTheParserCannotRepresentFailsWholeAsMalformed() {
        // Amended 2026-12-14 (user decision, contract C14's amendment): on this platform
        // (Xcode 27 / macOS 26 Foundation) `JSONDecoder`/`JSONSerialization` reject `1e999` at
        // parse — it never decodes to `Double.infinity` — so the whole file fails as
        // `.malformed`, never a partial list; the validator's finite re-checks
        // (`.nonFiniteNumber`) stay as defense in depth, unreachable from JSON input.
        let overflow = """
            { "systems": [ { "id": "s", "name": "S", "bodies": [ { "id": "a", "name": "A",
              "kind": "star", "size": 1e999, "fixed": { "position": [0, 0] } } ] } ] }
            """
        #expect {
            try self.decode(overflow)
        } throws: { error in
            if case .malformed = error as? StarSystemListError { return true }
            return false
        }
    }

    @Test func aFileThatBreaksLateYieldsNoPartialList() {
        // The first system is valid and the second is not: the throwing call yields — the
        // valid prefix never escapes as a value (FR-007, C11).
        let json = file([
            system(id: "good", bodies: [fixedBody(id: "a", kind: "star")]),
            system(id: "bad", bodies: [fixedBody(id: "b", kind: "planet")]),
        ])
        #expect(throws: StarSystemListError.wrongStarCount(id: "bad", count: 0)) {
            try self.decode(json)
        }
    }

    // MARK: Part three — positions (T020)

    /// A position's exact bits — the `StateBits.swift` comparison technique, so `+0`/`−0` and
    /// every last ulp are seen (C3, SC-003).
    private func bits(_ position: Vector2) -> [UInt64] {
        [position.x.bitPattern, position.y.bitPattern]
    }

    /// A kind's code, so a drawn body's whole content fits one `[UInt64]` (C3).
    private func code(_ kind: BodyKind) -> UInt64 {
        switch kind {
        case .star: 0
        case .planet: 1
        case .station: 2
        }
    }

    /// The exact bits of a system's whole hand-off value at a tick: the count, then per live slot
    /// the kind code, the size's bits and the position's bits (C3, SC-003 — byte-identical runs).
    private func bits(_ system: StarSystem, atTick t: UInt64) -> [UInt64] {
        let drawn = system.drawnBodies(atTick: t)
        var result = [UInt64(drawn.count)]
        for index in 0..<drawn.count {
            let body = drawn.storage[index]
            result += [code(body.kind), body.size.bitPattern] + bits(body.position)
        }
        return result
    }

    /// The closed form written out independently of `position(atTick:)` — the same reduction and
    /// the same left-associative angle, `phase + 2π·steps/T`, so the reference is bit-identical to
    /// the implementation wherever both evaluate the same expression (C2, C5; the angle must
    /// associate exactly as `phase + ((2π·steps)/T)`, hence the shape below).
    private func closedForm(_ orbit: Orbit, atTick t: UInt64) -> Vector2 {
        let steps = t % orbit.period
        let angle = orbit.phase + 2 * Double.pi * Double(steps) / Double(orbit.period)
        return Vector2(x: orbit.centre.x + cos(angle) * orbit.radius,
                       y: orbit.centre.y + sin(angle) * orbit.radius)
    }

    /// The same closed form evaluated with a different (also valid) association — the angle as
    /// `phase + 2π·(steps/T)` — an independent double evaluation of the real closed form: its
    /// distance from the implementation is the two associations' rounding, which the 1e-9
    /// tolerance dwarfs (C5).
    private func independentClosedForm(_ orbit: Orbit, atTick t: UInt64) -> Vector2 {
        let steps = t % orbit.period
        let angle = orbit.phase + (2 * Double.pi) * (Double(steps) / Double(orbit.period))
        return Vector2(x: orbit.centre.x + orbit.radius * cos(angle),
                       y: orbit.centre.y + orbit.radius * sin(angle))
    }

    /// The distance between two positions, world units.
    private func distance(_ a: Vector2, _ b: Vector2) -> Double {
        ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
    }

    private func orbitOf(_ body: StarSystemBody) -> Orbit {
        guard case .orbit(let orbit) = body.placement else {
            Issue.record("\(body.id) does not orbit")
            fatalError("\(body.id) does not orbit")
        }
        return orbit
    }

    @Test func fixedBodiesReturnTheStoredPositionBitIdentically() throws {
        // FR-004, C1, check 5: the stored position at ticks 0, 1 and 10⁹ — the exact bits, so no
        // tick, however large, can move a fixed body.
        let system = try StarSystemList.load().systems[0]
        let awkward = StarSystemBody(id: "awkward", name: "Awkward", kind: .planet, size: 10,
                                     placement: .fixed(Vector2(x: -1_234.5678901234567, y: 987_654.321)))
        for t: UInt64 in [0, 1, 1_000_000_000] {
            #expect(bits(system.bodies[0].position(atTick: t)) == bits(Vector2(x: 0, y: 0)))
            #expect(bits(system.bodies[3].position(atTick: t)) == bits(Vector2(x: 400, y: 0)))
            #expect(bits(awkward.position(atTick: t))
                == bits(Vector2(x: -1_234.5678901234567, y: 987_654.321)))
        }
    }

    @Test func orbitingBodiesFollowTheExactRealClosedForm() throws {
        // FR-003, C2, C5, check 6: at t = 0, 1, T/4 and T — back at the phase position at T —
        // and with positions near 10⁶ units from the origin, the position is within 1e-9 world
        // units of the exact real-number closed form, and bit-identical to the same double
        // evaluation of it.
        let system = try StarSystemList.load().systems[0]
        let thistle = orbitOf(system.bodies[1])
        let marrow = orbitOf(system.bodies[2])
        // A position near 10⁶ units from the origin: the C5 regime, where a double's ulp is
        // ~2.3e-10 and the 1e-9 tolerance holds ~4 ulps of margin.
        let far = Orbit(centre: Vector2(x: 800_000, y: -500_000), radius: 4_950,
                        phase: 1.234_567, period: 21_600)

        for orbit in [thistle, marrow, far] {
            let quarter = orbit.period / 4
            for t: UInt64 in [0, 1, quarter, orbit.period] {
                let position = StarSystemBody(id: "o", name: "O", kind: .planet, size: 50,
                                              placement: .orbit(orbit)).position(atTick: t)
                let reference = closedForm(orbit, atTick: t)
                let independent = independentClosedForm(orbit, atTick: t)
                #expect(distance(position, reference) < 1e-9)
                #expect(distance(position, independent) < 1e-9)
                #expect(bits(position) == bits(reference))
                // The position stays on the circle, at the radius, at every named tick.
                #expect(abs(distance(position, orbit.centre) - orbit.radius) < 1e-9)
            }
            // Back at the phase position at T — bit-identical to tick 0 and to the phase
            // position `centre + radius·(cos θ₀, sin θ₀)` (the reduction makes the angle
            // exactly θ₀ again).
            let body = StarSystemBody(id: "o", name: "O", kind: .planet, size: 50,
                                       placement: .orbit(orbit))
            let atPeriod = body.position(atTick: orbit.period)
            #expect(bits(atPeriod) == bits(body.position(atTick: 0)))
            let phaseAngle = orbit.phase + 2 * Double.pi * Double(orbit.period % orbit.period)
                / Double(orbit.period)
            #expect(bits(atPeriod) == bits(Vector2(
                x: orbit.centre.x + cos(phaseAngle) * orbit.radius,
                y: orbit.centre.y + sin(phaseAngle) * orbit.radius)))
        }
    }

    @Test func theTickReductionIsExactAtOneBillion() {
        // C4, C7, check 7: `position(atTick: 10⁹)` is bit-identical to
        // `position(atTick: 10⁹ % T)` for several periods, including 1 — the exact-remainder
        // reduction's own test.
        let t: UInt64 = 1_000_000_000
        for period: UInt64 in [1, 2, 3, 7, 60, 512, 4_096, 21_600, 216_000, 999_999_937] {
            let orbit = Orbit(centre: Vector2(x: -3.5, y: 2.75), radius: 1_250.5,
                              phase: 4.321, period: period)
            let body = StarSystemBody(id: "o", name: "O", kind: .planet, size: 50,
                                      placement: .orbit(orbit))
            #expect(bits(body.position(atTick: t)) == bits(body.position(atTick: t % period)))
        }
        // C7: period 1 is legal — a full turn per tick — well defined at every tick, no error,
        // and 10⁹ reduces to 0 exactly.
        let one = Orbit(centre: Vector2(x: -3.5, y: 2.75), radius: 1_250.5, phase: 4.321, period: 1)
        let body = StarSystemBody(id: "one", name: "One", kind: .planet, size: 50,
                                  placement: .orbit(one))
        for t: UInt64 in [0, 1, 2, 59, 1_000_000_000] {
            #expect(bits(body.position(atTick: t)) == bits(body.position(atTick: 0)))
        }
    }

    @Test func theSameSystemAndTickIsByteIdenticalAcrossTenRuns() throws {
        // C3, SC-003, check 7: ten loads of the same file, the same ticks, one value — the
        // position law is a pure function of the tick count, so every run's bits are equal.
        let ticks: [UInt64] = [0, 12_345, 1_000_000_000]
        var runs: [[[UInt64]]] = []
        for _ in 0..<10 {
            let system = try StarSystemList.load().systems[0]
            runs.append(ticks.map { bits(system, atTick: $0) })
        }
        #expect(runs.allSatisfy { $0 == runs[0] })
    }

    @Test func drawnBodiesCarriesDataOrderKindSizeAndExactPositions() throws {
        // FR-009, C9, C10, check 8: the hand-off is one drawn body per body in data order,
        // kind and size copied, and the position `position(atTick:)`'s value, unchanged — the
        // exact bits, so the hand-off adds no interpretation at all.
        let system = try StarSystemList.load().systems[0]
        for t: UInt64 in [0, 5_400, 1_000_000_000] {
            let drawn = system.drawnBodies(atTick: t)
            #expect(drawn.count == system.bodies.count)
            for (index, body) in system.bodies.enumerated() {
                let slot = drawn.storage[index]
                #expect(slot.kind == body.kind)
                #expect(slot.size == body.size)
                #expect(bits(slot.position) == bits(body.position(atTick: t)))
            }
        }
        // Data order, not kind order: a system whose kinds are shuffled draws in its own order.
        let shuffled = StarSystem(id: "s", name: "S", bodies: [
            StarSystemBody(id: "st", name: "St", kind: .station, size: 60,
                           placement: .fixed(Vector2(x: 5, y: -5))),
            StarSystemBody(id: "star", name: "Star", kind: .star, size: 600,
                           placement: .fixed(Vector2(x: 0, y: 0))),
            StarSystemBody(id: "p", name: "P", kind: .planet, size: 100,
                           placement: .orbit(Orbit(centre: Vector2(x: 0, y: 0), radius: 50,
                                                   phase: 1, period: 600))),
        ])
        let drawn = shuffled.drawnBodies(atTick: 123)
        #expect(drawn.count == 3)
        #expect(drawn.storage[0].kind == .station && drawn.storage[0].size == 60)
        #expect(drawn.storage[1].kind == .star && drawn.storage[1].size == 600)
        #expect(drawn.storage[2].kind == .planet && drawn.storage[2].size == 100)
        #expect(bits(drawn.storage[0].position) == bits(Vector2(x: 5, y: -5)))
        #expect(bits(drawn.storage[2].position)
            == bits(shuffled.bodies[2].position(atTick: 123)))
    }
}
