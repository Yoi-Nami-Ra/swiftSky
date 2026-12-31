import Testing

@testable import SwiftSkySimulation

/// The numbers of `specs/sky-132-balance.md`, computed from the shipped data: a data change that moves
/// one of them fails here, so the table is updated with it (SKY-132).
@Suite("Balance table")
struct BalanceTests {
    struct Route: Sendable {
        let commodity: String, from: String, to: String
        /// Items in a full hold, their price, the profit on them, and on what 1,000 credits buy.
        let items: Int, capital: Int, holdProfit: Int, launchProfit: Int
    }

    @Test("The trade routes between Haven's two stations", arguments: [
        Route(commodity: "ore", from: "station", to: "station-b",
              items: 13, capital: 442, holdProfit: 143, launchProfit: 143),
        Route(commodity: "electronics", from: "station", to: "station-b",
              items: 40, capital: 8_400, holdProfit: 800, launchProfit: 80),
        Route(commodity: "food", from: "station", to: "station-b",
              items: 40, capital: 1_200, holdProfit: 240, launchProfit: 198),
        Route(commodity: "metals", from: "station-b", to: "station",
              items: 40, capital: 2_640, holdProfit: 320, launchProfit: 120),
        Route(commodity: "machinery", from: "station-b", to: "station",
              items: 10, capital: 1_050, holdProfit: 350, launchProfit: 315),
    ])
    func route(_ route: Route) throws {
        let system = try StarSystemList.load().systems[0]
        let commodities = try CommodityList.load()
        let market = try StationMarketData.load(
            stationIDs: system.bodies.filter { $0.kind == .station }.map(\.id)
        )
        let index = try #require(commodities.index(ofID: route.commodity))
        let buy = try #require(market.prices(ofStation: route.from)).buy[index]
        let sell = try #require(market.prices(ofStation: route.to)).sell[index]
        let items = StartingShip.lisiaLapa.cargoCapacity / commodities[index].size

        #expect(items == route.items)
        #expect(items * buy == route.capital)
        #expect(items * (sell - buy) == route.holdProfit)
        #expect(min(items, SimulationState().credits / buy) * (sell - buy) == route.launchProfit)
    }

    @Test("A leg between the two stations, dock to dock, in ticks")
    func travelTime() throws {
        let system = try StarSystemList.load().systems[0]
        var state = SimulationState()
        func flyTo(_ id: String) throws -> Int {
            let body = try #require(system.bodies.first { $0.id == id })
            guard case .fixed(let position) = body.placement else { throw CancellationError() }
            _ = state.setOrder(to: position, system: system)
            var ticks = 0
            while state.docked == nil, ticks < 3_600 {
                state = Simulation.advance(state, ticks: 1)
                ticks += 1
            }
            return ticks
        }
        _ = try flyTo("station")
        #expect(try flyTo("station-b") == 485)
        #expect(try flyTo("station") == 447)
    }

    @Test("Jump fuel along the shipped lanes")
    func jumpFuel() throws {
        let galaxy = try GalaxyMap.load()
        func cost(_ ids: [String]) throws -> Int {
            JumpFuel.launch.cost(of: try ids.map { id in
                try #require(galaxy.systems.firstIndex { $0.system.id == id })
            }, in: galaxy)
        }
        #expect(try cost(["haven", "vesper"]) == 26)
        #expect(try cost(["haven", "quill"]) == 25)
        #expect(try cost(["vesper", "anvil"]) == 27)
    }
}
