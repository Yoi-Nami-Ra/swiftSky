import Foundation
import Testing

@testable import SwiftSkySimulation

/// The galaxy map (SKY-54): loading, lane symmetry and fewest-jump routes.
@Suite("GalaxyMap")
struct GalaxyMapTests {
    /// A galaxy of one-star systems with these ids, joined by `lanes` (a JSON array).
    private func galaxy(_ ids: [String], lanes: String, position: String = "[1, 2]") throws(StarSystemListError) -> GalaxyMap {
        let systems = ids.map { id in
            """
            { "id": "\(id)", "name": "N", "mapPosition": \(position), "bodies": [
              { "id": "\(id)-star", "name": "S", "kind": "star", "size": 1, "fixed": { "position": [0, 0] } } ] }
            """
        }
        let json = "{ \"systems\": [\(systems.joined(separator: ","))], \"lanes\": \(lanes) }"
        return try GalaxyMap(decoding: Data(json.utf8))
    }

    @Test func bundledGalaxyLoadsAndIsConnected() throws {
        let map = try GalaxyMap.load()
        #expect(map.systems.map(\.system.id) == ["haven", "vesper", "quill", "anvil"])
        #expect(map.systems.map(\.mapPosition) == [
            Vector2(x: 0, y: 0), Vector2(x: 120, y: 40), Vector2(x: -80, y: 90), Vector2(x: 230, y: -30),
        ])
        #expect(map.systems.map(\.system) == (try StarSystemList.load().systems))
        for destination in map.systems.indices {
            #expect(map.route(from: 0, to: destination) != nil)
        }
        #expect(map.index(ofSystemID: "anvil") == 3)
        #expect(map.index(ofSystemID: "nowhere") == nil)
    }

    @Test func lanesRunBothWays() throws {
        let map = try galaxy(["a", "b", "c"], lanes: #"[["c", "a"], ["a", "b"]]"#)
        #expect(map.neighbours(of: 0) == [1, 2])
        #expect(map.neighbours(of: 1) == [0])
        #expect(map.neighbours(of: 2) == [0])
        #expect(map.neighbours(of: 3) == [])
    }

    @Test func routeHasTheFewestJumps() throws {
        // A long way round (a-b-c-d) and a short one (a-e-d).
        let map = try galaxy(
            ["a", "b", "c", "d", "e"],
            lanes: #"[["a", "b"], ["b", "c"], ["c", "d"], ["a", "e"], ["e", "d"]]"#
        )
        #expect(map.route(from: 0, to: 3) == [0, 4, 3])
        #expect(map.route(from: 3, to: 0) == [3, 4, 0])
        #expect(map.route(from: 2, to: 2) == [2])
        #expect(map.route(from: 0, to: 5) == nil)
        #expect(map.route(from: -1, to: 0) == nil)
    }

    @Test func noRouteBetweenDisconnectedSystems() throws {
        let map = try galaxy(["a", "b", "c", "d"], lanes: #"[["a", "b"], ["c", "d"]]"#)
        #expect(map.route(from: 0, to: 2) == nil)
        #expect(map.route(from: 3, to: 1) == nil)
    }

    @Test func brokenGalaxiesFailWhole() {
        #expect(throws: StarSystemListError.unknownLaneSystem("x")) {
            try self.galaxy(["a", "b"], lanes: #"[["a", "x"]]"#)
        }
        #expect(throws: StarSystemListError.laneToItself("a")) {
            try self.galaxy(["a"], lanes: #"[["a", "a"]]"#)
        }
        #expect(throws: StarSystemListError.duplicateLane("b", "a")) {
            try self.galaxy(["a", "b"], lanes: #"[["a", "b"], ["b", "a"]]"#)
        }
        #expect { try self.galaxy(["a"], lanes: #"[["a"]]"#) } throws: { isMalformed($0) }
        #expect { try self.galaxy(["a"], lanes: "[]", position: "[1]") } throws: { isMalformed($0) }
        #expect { try self.galaxy(["a"], lanes: "null") } throws: { isMalformed($0) }
    }

    private func isMalformed(_ error: any Error) -> Bool {
        if case .malformed = error as? StarSystemListError { return true }
        return false
    }
}
