// StationMarketData.swift — the per-station price tables, loaded once and validated whole
// (028, SKY-53).
//
// The market's data half, beside `Commodity.swift`'s list: a price table for every station the
// shipped data covers, keyed by the station's stable body id (024 FR-001's ids), loaded once on
// the launch path and immutable for the whole session (contracts/market-data.md C6). The trade
// rules that *use* the data are in `Trade.swift`.
//
// This is the logic layer's Foundation file for the market (`Bundle.module`, `JSONDecoder`) —
// nothing here runs per frame (research R2, the `Commodity.swift` precedent).

import Foundation

/// One station's prices, indexed by commodity index in 022's list order (028 data-model):
/// whole credits per item, `buy` being what the player pays the station, `sell` what the station
/// pays the player. Inline storage like the hold's — a fixed 16-slot capacity, no heap.
public struct MarketPrices: Sendable, Equatable {
    /// The most commodities a table can price, equal to `CommodityList.maxCommodities`.
    public static let maxCommodities = 16

    /// Credits the player pays the station per item of the commodity at each index.
    public let buy: InlineArray<16, Int>

    /// Credits the station pays the player per item of the commodity at each index.
    public let sell: InlineArray<16, Int>

    /// Cargo units one item takes, from the commodity list the table was validated against (SKY-130).
    public let size: InlineArray<16, Int>

    /// How many commodity slots are priced — the validated list's own count, `1...16`; indices
    /// outside `0..<count` are not this table's to answer for (the trade rule's
    /// `unknownCommodity` check reads this).
    public let count: Int

    /// Both prices for the commodity at `index`, in whole credits per item.
    public subscript(commodityIndex: Int) -> (buy: Int, sell: Int) {
        (buy[commodityIndex], sell[commodityIndex])
    }

    init(buy: InlineArray<16, Int>, sell: InlineArray<16, Int>, size: InlineArray<16, Int>, count: Int) {
        self.buy = buy
        self.sell = sell
        self.size = size
        self.count = count
    }

    /// Equal when the count and every priced slot are (`InlineArray` is not `Equatable`, the
    /// `CargoHold.==` precedent).
    public static func == (lhs: MarketPrices, rhs: MarketPrices) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var i = 0
        while i < Self.maxCommodities {
            if lhs.buy[i] != rhs.buy[i] || lhs.sell[i] != rhs.sell[i] || lhs.size[i] != rhs.size[i] { return false }
            i += 1
        }
        return true
    }
}

/// Why a market could not be built (028 data-model). No partial data is ever returned — the
/// `CommodityListError` naming pattern (`Commodity.swift:36–48`).
public enum MarketDataError: Error, Equatable, Sendable {
    /// The bundled `market.json` is missing from the resource bundle.
    case fileMissing
    /// The file is not the shape the loader decodes, or names a commodity the list does not
    /// know; `reason` names what broke.
    case malformed(reason: String)
    /// More station tables than 024's bounds allow (8 systems × 16 bodies).
    case tooMany(max: Int)
    /// Two tables for the same station id.
    case duplicateStation(String)
    /// A table whose id is not one of the covered stations.
    case unknownStation(String)
    /// A covered station without a table.
    case missingStation(String)
    /// A table that does not price some commodity of the list.
    case missingPrice(station: String, commodity: String)
    /// A table that prices some commodity of the list twice.
    case duplicatePrice(station: String, commodity: String)
    /// A zero or negative price.
    case nonPositivePrice(station: String, commodity: String)
    /// A station whose `sell ≥ buy` for some commodity — no same-station round trip may profit
    /// (spec FR-002).
    case noSpread(station: String, commodity: String)
}

/// The loaded, validated market (028 contracts/market-data.md): one table per covered station,
/// keyed by the station's stable body id, built once on the launch path and never reloaded or
/// mutated (C6). `stationIDs` are the station body ids of the **launch system** — the one system
/// the game draws until jumping exists — handed in by the launch setup, which keeps this the one
/// integration point with 024's loader.
public struct StationMarketData: Sendable, Equatable {
    /// The most station tables the loader accepts, 024's bounds: 8 systems × 16 bodies.
    public static let maxTables = 128

    /// The market a launch whose load failed runs with (contracts/market-data.md C3): no table
    /// for any station, so Trade opens nothing and every trade reports `notDockedAtStation` —
    /// the safe degradation, equal to loading an empty file against no stations.
    public static let empty = StationMarketData(tables: [:])

    /// The tables, keyed by station body id. A dictionary on a loaded-once value: the lookups
    /// happen per applied intent, never per frame, and the keys are the data's own ids.
    private let tables: [String: MarketPrices]

    private init(tables: [String: MarketPrices]) {
        self.tables = tables
    }

    /// The station's table, or `nil` for a body that is not a station in the data — a planet, a
    /// star, an id typo (C5). Post-validation every covered station has exactly one table, so a
    /// `nil` answer always means "no market here".
    public func prices(ofStation id: String) -> MarketPrices? {
        tables[id]
    }

    private struct FileShape: Decodable {
        struct PriceEntry: Decodable {
            let commodity: String
            let buy: Int
            let sell: Int
        }
        struct StationEntry: Decodable {
            let id: String
            let prices: [PriceEntry]
        }
        let stations: [StationEntry]
    }

    /// Decodes and validates `{ "stations": [ { "id", "prices": [ { "commodity", "buy", "sell" } ] } ] }`
    /// against the covered `stationIDs` and the shipped commodity `list` (028 contracts/market-
    /// data.md C1, C2, spec FR-002). Every covered station has exactly one table and no table
    /// names an uncovered id; every table prices every commodity of the list exactly once, every
    /// price is a positive whole number of credits and per commodity `buy > sell` strictly; at
    /// most 128 tables. Any broken rule fails the whole load with the rule-naming error — no
    /// partial data is ever returned.
    public init(decoding data: Data, stationIDs: [String], list: CommodityList) throws(MarketDataError) {
        let file: FileShape
        do {
            file = try JSONDecoder().decode(FileShape.self, from: data)
        } catch {
            throw .malformed(reason: String(describing: error))
        }
        if file.stations.count > Self.maxTables { throw .tooMany(max: Self.maxTables) }

        var covered = Set(stationIDs)
        var tables: [String: MarketPrices] = [:]
        var size = InlineArray<16, Int>(repeating: 0)
        for index in 0..<list.count { size[index] = list[index].size }
        tables.reserveCapacity(file.stations.count)
        for station in file.stations {
            // A second table for an id already built is a duplicate; a table for an id the
            // covered set does not name is an orphan (C2). The duplicate check comes first:
            // the covered set consumes the id when its first table is built, so a duplicated
            // table would otherwise fail the covered check and misreport `unknownStation`.
            guard tables[station.id] == nil else { throw .duplicateStation(station.id) }
            guard covered.contains(station.id) else { throw .unknownStation(station.id) }
            covered.remove(station.id)

            var buy = InlineArray<16, Int>(repeating: 0)
            var sell = InlineArray<16, Int>(repeating: 0)
            var seen = Set<Int>()
            seen.reserveCapacity(list.count)
            for entry in station.prices {
                // A row naming a commodity the list does not know prices nothing the list
                // covers — a shape violation against the given list, named by `malformed`.
                guard let index = list.index(ofID: entry.commodity) else {
                    throw .malformed(reason: "station \"\(station.id)\" prices unknown commodity \"\(entry.commodity)\"")
                }
                if !seen.insert(index).inserted {
                    throw .duplicatePrice(station: station.id, commodity: entry.commodity)
                }
                if entry.buy <= 0 || entry.sell <= 0 {
                    throw .nonPositivePrice(station: station.id, commodity: entry.commodity)
                }
                if entry.sell >= entry.buy {
                    throw .noSpread(station: station.id, commodity: entry.commodity)
                }
                buy[index] = entry.buy
                sell[index] = entry.sell
            }
            // Every commodity of the list, exactly once (C2): a table that skips one fails the
            // whole load, naming the first commodity the shipped list has that this table lacks.
            if seen.count < list.count {
                for commodity in list.commodities where !seen.contains(list.index(ofID: commodity.id)!) {
                    throw .missingPrice(station: station.id, commodity: commodity.id)
                }
            }
            tables[station.id] = MarketPrices(buy: buy, sell: sell, size: size, count: list.count)
        }
        // No covered station without a table (C2) — the spec's edge case: a station without
        // prices is a data error, in `stationIDs` order for a deterministic name.
        for id in stationIDs where tables[id] == nil {
            throw .missingStation(id)
        }
        self.tables = tables
    }

    /// Loads the market from the bundled `market.json`, covering `stationIDs`.
    ///
    /// A missing `market.json` inside the resource bundle throws `.fileMissing`. A missing
    /// resource bundle does not throw: SwiftPM's generated `Bundle.module` stops the process with
    /// `fatalError` before this code runs — the `CommodityList.load()` precedent.
    public static func load(stationIDs: [String]) throws(MarketDataError) -> StationMarketData {
        try load(from: .module, stationIDs: stationIDs)
    }

    /// Loads `market.json` from `bundle`, covering `stationIDs`. The testable path for
    /// `.fileMissing`; also loads the bundle's `commodities.json`, the list the tables are
    /// validated against — a list the bundle cannot supply fails the market whole, named as
    /// `malformed` (the market cannot validate against nothing).
    static func load(from bundle: Bundle, stationIDs: [String]) throws(MarketDataError) -> StationMarketData {
        guard let url = bundle.url(forResource: "market", withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else { throw .fileMissing }
        let list: CommodityList
        do {
            list = try CommodityList.load(from: bundle)
        } catch {
            throw .malformed(reason: "commodity list unavailable: \(error)")
        }
        return try StationMarketData(decoding: data, stationIDs: stationIDs, list: list)
    }
}
