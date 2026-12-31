import Foundation
import Testing

@testable import SwiftSkySimulation

/// Charted and licensed lanes (SKY-117): the four chart states, legality per leg,
/// unknown lanes excluded, visible-but-unreachable, jump rejections, save/load.
@Suite("Chart")
struct ChartTests {
    /// A galaxy of one-star systems with these ids, joined by `lanes` (a JSON array).
    private func galaxy(_ ids: [String], lanes: String) throws -> GalaxyMap {
        let systems = ids.map { id in
            """
            { "id": "\(id)", "name": "N", "mapPosition": [1, 2], "bodies": [
              { "id": "\(id)-star", "name": "S", "kind": "star", "size": 1, "fixed": { "position": [0, 0] } } ] }
            """
        }
        let json = "{ \"systems\": [\(systems.joined(separator: ","))], \"lanes\": \(lanes) }"
        return try GalaxyMap(decoding: Data(json.utf8))
    }

    @Test func newGameChartIsAllLicensed() throws {
        let map = try GalaxyMap.load()
        let chart = GalaxyChart.newGame
        for system in map.systems {
            #expect(chart.state(ofSystem: system.system.id) == .licensed)
        }
        #expect(chart.state(ofLaneBetween: "haven", and: "vesper") == .licensed)
        // The existing route answers are unchanged under the default chart.
        for destination in map.systems.indices {
            #expect(map.chartedRoute(from: 0, to: destination, chart: chart).systems
                == map.route(from: 0, to: destination))
            #expect(map.chartedRoute(from: 0, to: destination, chart: chart).isLegal)
        }
    }

    @Test func allFourStatesRoundTripThroughTheChart() {
        var chart = GalaxyChart.newGame
        chart.setState(.unknown, ofSystem: "a")
        chart.setState(.knownUnlicensed, ofSystem: "b")
        chart.setState(.storyHidden, ofLaneBetween: "c", and: "d")
        chart.setState(.knownUnlicensed, ofLaneBetween: "d", and: "e")
        #expect(chart.state(ofSystem: "a") == .unknown)
        #expect(chart.state(ofSystem: "b") == .knownUnlicensed)
        #expect(chart.state(ofSystem: "c") == .licensed)
        #expect(chart.state(ofLaneBetween: "d", and: "c") == .storyHidden)
        #expect(chart.state(ofLaneBetween: "e", and: "d") == .knownUnlicensed)
        #expect(!ChartState.unknown.isKnown && !ChartState.storyHidden.isKnown)
        #expect(ChartState.knownUnlicensed.isKnown && !ChartState.knownUnlicensed.isLegal)
        #expect(ChartState.licensed.isKnown && ChartState.licensed.isLegal)
        // Back to licensed is back to the new game's chart, nothing stored.
        chart.setState(.licensed, ofSystem: "a")
        chart.setState(.licensed, ofSystem: "b")
        chart.setState(.licensed, ofLaneBetween: "c", and: "d")
        chart.setState(.licensed, ofLaneBetween: "d", and: "e")
        #expect(chart == .newGame)
    }

    @Test func unlicensedLegIsFlaggedPerLeg() throws {
        let map = try galaxy(["a", "b", "c"], lanes: #"[["a", "b"], ["b", "c"]]"#)
        var chart = GalaxyChart.newGame
        chart.setState(.knownUnlicensed, ofLaneBetween: "b", and: "c")
        let route = map.chartedRoute(from: 0, to: 2, chart: chart)
        #expect(route.systems == [0, 1, 2])
        #expect(!route.isLegal)
        guard case .route(_, let legs) = route else { Issue.record("expected a route"); return }
        #expect(legs.map(\.isLegal) == [true, false])
        #expect(legs.map(\.state) == [.licensed, .knownUnlicensed])
    }

    @Test func unlicensedDestinationMakesLegIllegal() throws {
        let map = try galaxy(["a", "b"], lanes: #"[["a", "b"]]"#)
        var chart = GalaxyChart.newGame
        chart.setState(.knownUnlicensed, ofSystem: "b")
        let route = map.chartedRoute(from: 0, to: 1, chart: chart)
        #expect(route.systems == [0, 1])
        #expect(!route.isLegal)
        guard case .route(_, let legs) = route else { Issue.record("expected a route"); return }
        #expect(legs.map(\.state) == [.licensed])
        #expect(legs.map(\.destinationState) == [.knownUnlicensed])
        #expect(legs.map(\.isLegal) == [false])
        // A route from a system to itself is that system, and legal.
        #expect(map.chartedRoute(from: 0, to: 0, chart: chart).systems == [0])
        #expect(map.chartedRoute(from: 0, to: 0, chart: chart).isLegal)
    }

    @Test func unknownAndStoryHiddenLanesAreExcludedFromRouting() throws {
        // Direct a-c, or the long way a-b-c.
        let map = try galaxy(["a", "b", "c"], lanes: #"[["a", "c"], ["a", "b"], ["b", "c"]]"#)
        for state in [ChartState.unknown, .storyHidden] {
            var chart = GalaxyChart.newGame
            chart.setState(state, ofLaneBetween: "a", and: "c")
            #expect(map.chartedRoute(from: 0, to: 2, chart: chart).systems == [0, 1, 2])
            chart.setState(state, ofLaneBetween: "a", and: "b")
            #expect(map.chartedRoute(from: 0, to: 2, chart: chart) == .unreachable(.noKnownRoute))
        }
    }

    @Test func visibleButUnreachableSystem() throws {
        // "eden" is on the chart, joined only by an unknown lane.
        let map = try galaxy(["a", "b", "eden"], lanes: #"[["a", "b"], ["b", "eden"]]"#)
        var chart = GalaxyChart.newGame
        chart.setState(.knownUnlicensed, ofSystem: "eden")
        chart.setState(.unknown, ofLaneBetween: "b", and: "eden")
        #expect(chart.state(ofSystem: "eden").isKnown)
        #expect(map.chartedRoute(from: 0, to: 2, chart: chart) == .unreachable(.noKnownRoute))
        // Off the chart entirely is a different named reason.
        chart.setState(.storyHidden, ofSystem: "eden")
        #expect(map.chartedRoute(from: 0, to: 2, chart: chart) == .unreachable(.destinationNotCharted))
        #expect(map.chartedRoute(from: 0, to: 9, chart: chart) == .unreachable(.invalidIndex))
    }

    @Test func jumpRejectionsAndIllegalFlag() throws {
        let map = try galaxy(["a", "b"], lanes: #"[["a", "b"]]"#)
        func flying() -> SimulationState {
            var state = SimulationState()
            state.playerShip.position = Vector2(x: Jump.jumpRadius + 100, y: 0)
            return state
        }
        var unknown = flying()
        unknown.chart.setState(.unknown, ofLaneBetween: "a", and: "b")
        #expect(unknown.setJumpOrder(to: 1, galaxy: map, reduceMotion: false) == .laneUnknown)
        #expect(unknown.jump == nil)

        var hidden = flying()
        hidden.chart.setState(.storyHidden, ofLaneBetween: "a", and: "b")
        #expect(hidden.setJumpOrder(to: 1, galaxy: map, reduceMotion: false) == .laneStoryHidden)
        #expect(hidden.jump == nil)

        var unlicensed = flying()
        unlicensed.chart.setState(.knownUnlicensed, ofLaneBetween: "a", and: "b")
        #expect(unlicensed.setJumpOrder(to: 1, galaxy: map, reduceMotion: false) == nil)
        #expect(unlicensed.jump?.isIllegal == true)

        var licensed = flying()
        #expect(licensed.setJumpOrder(to: 1, galaxy: map, reduceMotion: false) == nil)
        #expect(licensed.jump?.isIllegal == false)

        // A known lane into a system off the chart still refuses, by name.
        var destUnknown = flying()
        destUnknown.chart.setState(.unknown, ofSystem: "b")
        #expect(destUnknown.setJumpOrder(to: 1, galaxy: map, reduceMotion: false)
            == .destinationUnknown)
        #expect(destUnknown.jump == nil)

        var destHidden = flying()
        destHidden.chart.setState(.storyHidden, ofSystem: "b")
        #expect(destHidden.setJumpOrder(to: 1, galaxy: map, reduceMotion: false)
            == .destinationStoryHidden)
        #expect(destHidden.jump == nil)

        // Entering a known-unlicensed system over a licensed lane is illegal.
        var destUnlicensed = flying()
        destUnlicensed.chart.setState(.knownUnlicensed, ofSystem: "b")
        #expect(destUnlicensed.setJumpOrder(to: 1, galaxy: map, reduceMotion: false) == nil)
        #expect(destUnlicensed.jump?.isIllegal == true)
    }

    @Test func chartStateSavesAndLoads() throws {
        let galaxy = try GalaxyMap.load()
        let commodities = try CommodityList.load()
        var state = SimulationState()
        state.chart.setState(.knownUnlicensed, ofSystem: "anvil")
        state.chart.setState(.storyHidden, ofSystem: "quill")
        state.chart.setState(.unknown, ofLaneBetween: "haven", and: "quill")
        state.chart.setState(.knownUnlicensed, ofLaneBetween: "vesper", and: "anvil")
        let data = try SavedGame(state, galaxy: galaxy, commodities: commodities).encoded()
        let loaded = try SavedGame.decode(data).state(galaxy: galaxy, commodities: commodities)
        #expect(loaded.chart == state.chart)

        // An older save without chart keys loads the new game's chart.
        let old = try SavedGame.decode(Data(
            #"{"version":1,"system":"haven","ship":{"position":{"x":0,"y":0}}}"#.utf8
        )).state(galaxy: galaxy, commodities: commodities)
        #expect(old.chart == .newGame)
    }
}
