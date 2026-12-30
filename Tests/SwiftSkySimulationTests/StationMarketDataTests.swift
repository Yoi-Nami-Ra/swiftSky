import Foundation
import Testing

@testable import SwiftSkySimulation

/// The market data loader pinned exactly (028 US3, spec FR-001–FR-003, contracts/market-data.md
/// C1–C6, quickstart checks 2 and 3): the shipped `market.json` loads against the shipped
/// commodity list and the launch system's station ids, every covered station has a table, every
/// table prices every commodity of the list with positive whole credits and `buy > sell`
/// strictly (C1), at least one profitable two-station route exists in the data as shipped (C4,
/// FR-003, SC-003) — and every crafted broken file fails the whole load with the rule-naming
/// `MarketDataError`, never a partial market (C2). The bodies that are not stations price
/// nothing (C5), and the load-failed degradation is a market with no tables at all (C3).
///
/// The fixtures follow the `CommodityListTests` pattern (crafted files inlined, the shipped files
/// loaded through the bundled `Bundle.module`), and the crafted lists/markets are built through
/// the loader itself so every fixture is a value the launch path could really have loaded.
/// A missing or bad bundled system or commodity file fails these tests rather than passing them
/// vacuously.
@Suite("StationMarketData")
struct StationMarketDataTests {
    // MARK: - Fixtures (the landed siblings' shapes, T002)

    /// The shipped launch system (024 FR-008), loaded the way the launch path loads it: the one
    /// system the game draws, whose station bodies' ids are the market loader's `stationIDs`
    /// input (seam T002(a)) — Cradle (`"station"`) and Forge (`"station-b"`).
    private func launchSystem() throws -> StarSystem {
        try StarSystemList.load().systems[0]
    }

    /// The launch system's station body ids, resolved the way the launch setup resolves them
    /// (seam T002(a)): every body whose `kind == .station`, in data order.
    private func launchStationIDs() throws -> [String] {
        try launchSystem().bodies
            .filter { $0.kind == .station }
            .map(\.id)
    }

    /// The crafted commodity list the crafted markets validate against: two commodities, so
    /// every crafted table prices exactly two and the error cases can name them.
    private static let listJSON = """
    { "commodities": [
        { "id": "water", "name": "Water", "basePrice": 10 },
        { "id": "ore", "name": "Ore", "basePrice": 40 }
    ] }
    """

    private func list() throws -> CommodityList {
        try CommodityList(decoding: Data(Self.listJSON.utf8))
    }

    /// One crafted price row, shape-identical to the shipped file's.
    private func price(_ commodity: String, _ buy: Int, _ sell: Int) -> String {
        "{ \"commodity\": \"\(commodity)\", \"buy\": \(buy), \"sell\": \(sell) }"
    }

    /// A crafted table for `id`, and a crafted market of those tables.
    private func table(_ id: String, _ prices: [String]) -> String {
        "{ \"id\": \"\(id)\", \"prices\": [\(prices.joined(separator: ","))] }"
    }

    private func market(_ tables: [String]) -> String {
        "{ \"stations\": [\(tables.joined(separator: ","))] }"
    }

    /// The well-formed two-station market the broken variants derive from: both covered
    /// stations, both commodities priced once, positive, `buy > sell` — and (deliberately)
    /// **no** profitable route between the two stations (C4's second half: shape, never
    /// balance — this file loads fine).
    private func noRouteMarketJSON() -> String {
        market([
            table("station", [price("water", 10, 8), price("ore", 40, 30)]),
            table("station-b", [price("water", 8, 6), price("ore", 35, 28)])
        ])
    }

    /// A crafted market, built through the loader itself so the fixture is a value the launch
    /// path could really have loaded (validated whole, C2). The crafted list's own decode
    /// failure fails the test as an unexpected error — the fixture is a literal, not input.
    private func load(_ json: String, stationIDs: [String]) throws -> StationMarketData {
        try StationMarketData(decoding: Data(json.utf8), stationIDs: stationIDs, list: list())
    }

    /// Every broken-file case's shared pin (the `CommodityListTests` catch-site pattern): the
    /// rule-naming error, and no value the caller could hold — the throwing init never returns,
    /// so no partial market can escape a failed load (C2's "no partial data").
    private func expectError(_ json: String, stationIDs: [String], _ expected: MarketDataError) {
        do {
            _ = try load(json, stationIDs: stationIDs)
            Issue.record("loading succeeded, expected \(expected)")
        } catch let error as MarketDataError {
            #expect(error == expected)
        } catch {
            Issue.record("unexpected error type: \(error)")
        }
    }

    // MARK: - C1: the shipped file loads whole (quickstart check 2)

    @Test("The shipped market.json loads against the shipped list and the launch system's stations (C1)")
    func shippedFileLoads() throws {
        let list = try CommodityList.load()
        let stationIDs = try launchStationIDs()
        let market = try StationMarketData.load(stationIDs: stationIDs)

        // Every launch-system station is covered: at least the two FR-003 needs, each with a
        // table (C1) — and priced against the shipped list, so the count is the list's own.
        #expect(stationIDs.count >= 2)
        for id in stationIDs {
            #expect(market.prices(ofStation: id) != nil)
            #expect(market.prices(ofStation: id)!.count == list.count)
        }

        // Every commodity priced, positive, and `buy > sell` strictly per station (C1, FR-001,
        // FR-002): the loader's own rule, asserted here against the file as shipped so a data
        // edit that breaks it fails the test even where the loader would have caught it first.
        for id in stationIDs {
            let prices = market.prices(ofStation: id)!
            var index = 0
            while index < list.count {
                let both = prices[index]
                #expect(both.buy > 0 && both.sell > 0)
                #expect(both.buy > both.sell)
                index += 1
            }
        }
    }

    // MARK: - C4: the profitable route, a property of the data as shipped (quickstart check 2)

    @Test("The shipped data makes at least one profitable two-station route (C4, FR-003, SC-003)")
    func shippedDataHasAProfitableRoute() throws {
        let list = try CommodityList.load()
        let stationIDs = try launchStationIDs()
        let market = try StationMarketData.load(stationIDs: stationIDs)

        // FR-003: at least one commodity whose sell at one station strictly exceeds its buy at
        // another — asserted against the file as shipped, a property the tests own (SC-003).
        var route: (from: String, to: String, commodity: String, buy: Int, sell: Int)?
        for from in stationIDs {
            for to in stationIDs where to != from {
                var index = 0
                while index < list.count {
                    let both = (buy: market.prices(ofStation: from)![index].buy,
                                sell: market.prices(ofStation: to)![index].sell)
                    if both.sell > both.buy {
                        route = (from, to, list[index].id, both.buy, both.sell)
                        break
                    }
                    index += 1
                }
                if route != nil { break }
            }
            if route != nil { break }
        }
        #expect(route != nil)
    }

    @Test("A well-formed market with no profitable route loads fine — shape, never balance (C4)")
    func noRouteMarketLoads() throws {
        // FR-003's second half: the loader validates per-entry shape only (FR-002); a data set
        // with no route is a balance question, not a load rule (quickstart check 2's converse).
        let market = try load(noRouteMarketJSON(), stationIDs: ["station", "station-b"])
        #expect(market.prices(ofStation: "station") != nil)
        #expect(market.prices(ofStation: "station-b") != nil)
    }

    // MARK: - C5: bodies that are not stations price nothing

    @Test("A planet or star id has no table — no market at non-stations (C5)")
    func nonStationsPriceNothing() throws {
        let system = try launchSystem()
        let market = try StationMarketData.load(stationIDs: try launchStationIDs())
        for body in system.bodies where body.kind != .station {
            #expect(market.prices(ofStation: body.id) == nil)
        }
    }

    // MARK: - C3: the load-failed degradation

    @Test("The empty market prices nothing anywhere — the safe degradation (C3)")
    func emptyMarketPricesNothing() throws {
        // C3's headless half: the market a failed launch runs with answers no station, so every
        // trade reports `notDockedAtStation` and Trade opens nothing — no crash, no partial
        // prices (the platform layer's launch path hands this value in; 024 FR-008's precedent).
        let empty = StationMarketData.empty
        #expect(empty.prices(ofStation: "station") == nil)
        #expect(empty.prices(ofStation: "station-b") == nil)

        var state = SimulationState(tickCount: 7)
        state.docked = DockTarget(bodyIndex: 3, centre: Vector2(x: 400, y: 0), dockingRadius: 100)
        let system = try launchSystem()
        #expect(state.trade(.buy, commodity: 0, amount: 1, market: empty, system: system)
            == .rejected(.notDockedAtStation))
        #expect(state.openMarket(markets: empty, system: system) == false)
        #expect(state.marketOpen == false)
    }

    // MARK: - C2: every crafted broken file fails whole, naming the rule (quickstart check 3)

    @Test("A covered station without a table is missingStation (C2)")
    func missingStation() {
        // Forge covered but unpriced: the whole load fails naming the station.
        expectError(
            market([table("station", [price("water", 10, 8), price("ore", 40, 30)])]),
            stationIDs: ["station", "station-b"],
            .missingStation("station-b")
        )
    }

    @Test("A table for an id the covered set does not name is unknownStation (C2)")
    func orphanTable() {
        expectError(
            market([
                table("station", [price("water", 10, 8), price("ore", 40, 30)]),
                table("station-b", [price("water", 10, 8), price("ore", 40, 30)]),
                table("ghost", [price("water", 10, 8), price("ore", 40, 30)])
            ]),
            stationIDs: ["station", "station-b"],
            .unknownStation("ghost")
        )
    }

    /// A second table for an id already built is `duplicateStation`, not `unknownStation`
    /// (C2's taxonomy, whole-file rejection either way): the covered set consumes the id when
    /// its first table is built, so the loader must test the built-tables map before the
    /// covered set — this pin guards that guard order.
    @Test("A second table for a covered id is duplicateStation, never unknownStation (C2)")
    func duplicateStation() {
        expectError(
            market([
                table("station", [price("water", 10, 8), price("ore", 40, 30)]),
                table("station", [price("water", 10, 8), price("ore", 40, 30)])
            ]),
            stationIDs: ["station", "station-b"],
            .duplicateStation("station")
        )
    }

    @Test("A table that skips a commodity of the list is missingPrice (C2)")
    func missingPrice() {
        expectError(
            market([
                table("station", [price("water", 10, 8)]),
                table("station-b", [price("water", 10, 8), price("ore", 40, 30)])
            ]),
            stationIDs: ["station", "station-b"],
            .missingPrice(station: "station", commodity: "ore")
        )
    }

    @Test("A table that prices a commodity twice is duplicatePrice (C2)")
    func duplicatePrice() {
        expectError(
            market([
                table("station", [price("water", 10, 8), price("water", 12, 9), price("ore", 40, 30)]),
                table("station-b", [price("water", 10, 8), price("ore", 40, 30)])
            ]),
            stationIDs: ["station", "station-b"],
            .duplicatePrice(station: "station", commodity: "water")
        )
    }

    @Test("A zero or negative price is nonPositivePrice (C2)")
    func nonPositivePrice() {
        expectError(
            market([
                table("station", [price("water", 0, 0), price("ore", 40, 30)]),
                table("station-b", [price("water", 10, 8), price("ore", 40, 30)])
            ]),
            stationIDs: ["station", "station-b"],
            .nonPositivePrice(station: "station", commodity: "water")
        )
        expectError(
            market([
                table("station", [price("water", 10, 8), price("ore", 40, 30)]),
                table("station-b", [price("water", -3, -5), price("ore", 40, 30)])
            ]),
            stationIDs: ["station", "station-b"],
            .nonPositivePrice(station: "station-b", commodity: "water")
        )
    }

    @Test("A station whose sell ≥ buy for any commodity is noSpread (C2, FR-002)")
    func noSpread() {
        // Sell above buy: a same-station round trip could profit — the load refuses it.
        expectError(
            market([
                table("station", [price("water", 8, 10), price("ore", 40, 30)]),
                table("station-b", [price("water", 10, 8), price("ore", 40, 30)])
            ]),
            stationIDs: ["station", "station-b"],
            .noSpread(station: "station", commodity: "water")
        )
        // Sell equal to buy: no spread at all — refused exactly the same.
        expectError(
            market([
                table("station", [price("water", 10, 8), price("ore", 30, 30)]),
                table("station-b", [price("water", 10, 8), price("ore", 40, 30)])
            ]),
            stationIDs: ["station", "station-b"],
            .noSpread(station: "station", commodity: "ore")
        )
    }

    @Test("A table naming a commodity the list does not know is malformed (C2)")
    func unknownCommodityRow() {
        expectError(
            market([
                table("station", [price("water", 10, 8), price("unobtanium", 40, 30)]),
                table("station-b", [price("water", 10, 8), price("ore", 40, 30)])
            ]),
            stationIDs: ["station", "station-b"],
            .malformed(reason: "station \"station\" prices unknown commodity \"unobtanium\"")
        )
    }

    @Test("A file that is not the decoded shape is malformed (C2)")
    func malformedFile() {
        // Not JSON at all, and a JSON object of the wrong shape: both malformed, the reason
        // the decoder's own description — the case is pinned, the reason named dynamically
        // (the `CommodityListTests.badJSON` pattern).
        #expect {
            try load("not json", stationIDs: ["station", "station-b"])
        } throws: { error in
            if case .malformed = error as? MarketDataError { return true }
            return false
        }
        #expect {
            try load("{ \"tables\": [] }", stationIDs: ["station", "station-b"])
        } throws: { error in
            if case .malformed = error as? MarketDataError { return true }
            return false
        }
    }

    @Test("More than 128 tables is tooMany (C2)")
    func tooManyTables() {
        let tables = (0...128).map { table("s\($0)", [price("water", 10, 8)]) }
        expectError(market(tables), stationIDs: ["station"], .tooMany(max: 128))
    }

    @Test("A bundle without market.json is fileMissing (C2)")
    func fileMissing() {
        // The testable `load(from:)` path: a bundle that carries no `market.json` fails the
        // market whole with `.fileMissing` — the runner's own bundle has none (the shipped
        // resource lives in `SwiftSkySimulation`'s `Bundle.module`, which the C1 tests load).
        do {
            _ = try StationMarketData.load(from: .main, stationIDs: ["station", "station-b"])
            Issue.record("loading succeeded, expected fileMissing")
        } catch {
            #expect(error == .fileMissing)
        }
    }
}
