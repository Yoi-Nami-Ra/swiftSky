import CoreGraphics
import Testing

@testable import SwiftSkyPlatform
@testable import SwiftSkySimulation

/// The galaxy map's layout and wording (SKY-56, SC-003): pure values, no view, no GPU.
@Suite("Galaxy map screen")
@MainActor
struct GalaxyMapScreenTests {
    private let galaxy = GalaxyMap(
        systems: [("haven", "Haven", 0.0, 0.0), ("vesper", "Vesper", 120.0, 40.0), ("anvil", "Anvil", 230.0, -30.0)]
            .map { id, name, x, y in
                GalaxySystem(system: StarSystem(id: id, name: name, bodies: []), mapPosition: Vector2(x: x, y: y))
            },
        lanes: [(0, 1), (1, 2)]
    )

    private func plot(to destination: Int, chart: GalaxyChart = .newGame) throws -> MapPlot {
        var state = SimulationState()
        state.chart = chart
        state.openMap(galaxy: galaxy)
        state.plotRoute(to: destination, galaxy: galaxy)
        return try #require(state.mapPlot)
    }

    // MARK: - Layout

    @Test("The map is centred, +y up, inside the inset, with one scale for both axes")
    func layout() {
        let points = GalaxyMapLayout.points(
            for: [Vector2(x: 0, y: 0), Vector2(x: 100, y: 50)], in: CGSize(width: 240, height: 240), inset: 20
        )
        #expect(points == [CGPoint(x: 20, y: 170), CGPoint(x: 220, y: 70)])
    }

    @Test("The tighter axis sets the scale")
    func layoutFitsTheHeight() {
        let points = GalaxyMapLayout.points(
            for: [Vector2(x: 0, y: 0), Vector2(x: 10, y: 100)], in: CGSize(width: 440, height: 240), inset: 20
        )
        #expect(points == [CGPoint(x: 210, y: 220), CGPoint(x: 230, y: 20)])
    }

    @Test("One system sits in the middle; no system gives no point")
    func layoutWithoutExtent() {
        let size = CGSize(width: 200, height: 100)
        #expect(GalaxyMapLayout.points(for: [Vector2(x: 7, y: 7)], in: size, inset: 10) == [CGPoint(x: 100, y: 50)])
        #expect(GalaxyMapLayout.points(for: [], in: size, inset: 10).isEmpty)
    }

    // MARK: - Wording

    @Test(
        "Every chart state has its word, its own symbol, and a name only when the chart knows it",
        arguments: [
            (ChartState.licensed, "licensed", "Haven"),
            (.knownUnlicensed, "unlicensed", "Haven"),
            (.unknown, "unknown", "Unknown system"),
            (.storyHidden, "withheld", "Withheld system"),
        ]
    )
    func chartStates(state: ChartState, word: String, name: String) {
        var chart = GalaxyChart.newGame
        chart.setState(state, ofSystem: "haven")
        #expect(UserFacingText.mapState(state) == word)
        #expect(GalaxyMapScreen.name(of: galaxy.systems[0].system, chart: chart) == name)
        #expect(Set(ChartState.allCases.map(GalaxyMapScreen.symbol(for:))).count == ChartState.allCases.count)
    }

    @Test("The current and the selected system are said in words")
    func details() {
        #expect(GalaxyMapScreen.details(state: .licensed, isCurrent: false, isSelected: false) == "licensed")
        #expect(
            GalaxyMapScreen.details(state: .knownUnlicensed, isCurrent: true, isSelected: true)
                == "unlicensed, you are here, selected"
        )
    }

    @Test("A leg names both ends, its fuel and whether it is legal")
    func legs() throws {
        var chart = GalaxyChart.newGame
        chart.setState(.knownUnlicensed, ofLaneBetween: "vesper", and: "anvil")
        guard case .route(let route) = try plot(to: 2, chart: chart).result else {
            Issue.record("no route")
            return
        }
        let texts = route.remaining.map { GalaxyMapScreen.legText($0, galaxy: galaxy, chart: chart) }
        #expect(texts == [
            "Haven to Vesper: \(route.jumps[0].fuelCost) fuel, legal",
            "Vesper to Anvil: \(route.jumps[1].fuelCost) fuel, unlicensed",
        ])
    }

    @Test("Each result says what it found, or names why there is no route")
    func results() throws {
        var chart = GalaxyChart.newGame
        #expect(GalaxyMapScreen.headline(for: try plot(to: 2), galaxy: galaxy, chart: chart) == "Route to Anvil")
        #expect(GalaxyMapScreen.headline(for: try plot(to: 0), galaxy: galaxy, chart: chart) == "The ship is in Haven.")

        chart.setState(.unknown, ofSystem: "anvil")
        #expect(
            GalaxyMapScreen.headline(for: try plot(to: 2, chart: chart), galaxy: galaxy, chart: chart)
                == "Unknown system is not on the chart."
        )

        chart = .newGame
        chart.setState(.unknown, ofLaneBetween: "vesper", and: "anvil")
        #expect(
            GalaxyMapScreen.headline(for: try plot(to: 2, chart: chart), galaxy: galaxy, chart: chart)
                == "No known lanes lead to Anvil."
        )
    }

    @Test("The announcement carries the fuel and warns only when the tank is short")
    func announcement() throws {
        let plot = try plot(to: 2)
        guard case .route(let route) = plot.result else {
            Issue.record("no route")
            return
        }
        let enough = GalaxyMapScreen.announcement(for: plot, fuel: route.fuelCost, galaxy: galaxy, chart: .newGame)
        #expect(enough == "Route to Anvil\nWhole route: \(route.fuelCost) fuel")
        let short = GalaxyMapScreen.announcement(for: plot, fuel: route.fuelCost - 1, galaxy: galaxy, chart: .newGame)
        #expect(short == enough + "\nThe tank does not cover the whole route.")
    }

    @Test("The selection is the route underway only when the remaining jumps are the same")
    func underway() throws {
        guard case .route(let anvil) = try plot(to: 2).result, case .route(let vesper) = try plot(to: 1).result else {
            Issue.record("no route")
            return
        }
        var flown = anvil
        flown.isUnderway = true
        #expect(GalaxyMapScreen.isUnderway(anvil, underway: flown))
        #expect(!GalaxyMapScreen.isUnderway(vesper, underway: flown))
        #expect(!GalaxyMapScreen.isUnderway(anvil, underway: nil))
    }

    // MARK: - The surface under the map

    @Test("The open map hides the surface from assistive technology")
    func surfaceHiddenUnderTheMap() {
        let model = ScreenModel()
        #expect(!surfaceHidden(screenOpen: model.isScreenOpen))
        model.apply(ScreenSnapshot(isDocked: false, dockedBodyName: nil, dockedBodyKind: nil, mapOpen: true), sequence: 1)
        #expect(surfaceHidden(screenOpen: model.isScreenOpen))
        model.apply(ScreenSnapshot(isDocked: false, dockedBodyName: nil, dockedBodyKind: nil), sequence: 2)
        #expect(!surfaceHidden(screenOpen: model.isScreenOpen))
    }

    @Test("The surface offers to open the galaxy map")
    func surfaceAction() {
        let actions = surfaceActions(paused: false, boost: .unavailable)
        #expect(actions.map(\.name) == ["Pause", "Open galaxy map"])
        #expect(actions.last?.event == .mapOpenRequested)
    }
}
