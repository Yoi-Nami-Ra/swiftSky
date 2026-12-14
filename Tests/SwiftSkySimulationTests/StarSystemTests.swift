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
        #expect(system.bodies.count == 4)
        #expect(system.bodies.map(\.id) == ["star", "planet-a", "planet-b", "station"])
        #expect(system.bodies.map(\.name) == ["Ember", "Thistle", "Marrow", "Cradle"])
        #expect(system.bodies.map(\.kind) == [.star, .planet, .planet, .station])
        #expect(system.bodies.map(\.size) == [600, 200, 150, 60])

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

        // Cradle — the station, fixed 400 units to the right, 70 clear of the star's drawn edge.
        guard case .fixed(let cradle) = system.bodies[3].placement else {
            Issue.record("Cradle's placement is not fixed")
            return
        }
        #expect(cradle == Vector2(x: 400, y: 0))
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
}
