// Commodity.swift — a tradeable good and the validated list loaded from the bundled data file (022, SKY-52).
//
// One of the logic layer's Foundation files, with `StarSystemList.swift` and
// `StationMarketData.swift` (for `Bundle.module` and `JSONDecoder`) and `SavedGame.swift`.
// Nothing here runs per frame; the hold itself works on plain indices (research R3).

import Foundation

/// One commodity: a stable id, a display name, a base price in whole credits and the size of one item.
public struct Commodity: Sendable, Equatable {
    public let id: String
    public let name: String
    public let basePrice: Int
    /// Cargo units one item takes, at least 1 (SKY-129).
    public let size: Int

    public init(id: String, name: String, basePrice: Int, size: Int) {
        self.id = id
        self.name = name
        self.basePrice = basePrice
        self.size = size
    }
}

/// Why a commodity list could not be built. No partial list is ever returned.
public enum CommodityListError: Error, Equatable, Sendable {
    case fileMissing
    case malformed(reason: String)
    case empty
    case tooMany(max: Int)
    case duplicateID(String)
    case emptyName(id: String)
    case emptyID
    case nonPositivePrice(id: String)
    case nonPositiveSize(id: String)
}

/// The ordered, validated commodity list (1...16 entries, unique non-empty ids and names, positive prices
/// and sizes).
public struct CommodityList: Sendable, Equatable {
    /// The most commodities a list (and a hold) can have.
    public static let maxCommodities = 16

    public let commodities: [Commodity]

    public var count: Int { commodities.count }

    public subscript(index: Int) -> Commodity { commodities[index] }

    /// The index of the commodity with this id, or `nil` when the list has none.
    public func index(ofID id: String) -> Int? {
        commodities.firstIndex { $0.id == id }
    }

    private struct FileShape: Decodable {
        struct Entry: Decodable {
            let id: String
            let name: String
            let basePrice: Int
            let size: Int?
        }
        let commodities: [Entry]
    }

    /// Decodes and validates `{ "commodities": [ { "id", "name", "basePrice", "size" } ] }`. A missing `size` means 1.
    public init(decoding data: Data) throws(CommodityListError) {
        let file: FileShape
        do {
            file = try JSONDecoder().decode(FileShape.self, from: data)
        } catch {
            throw .malformed(reason: String(describing: error))
        }
        if file.commodities.isEmpty { throw .empty }
        if file.commodities.count > Self.maxCommodities { throw .tooMany(max: Self.maxCommodities) }
        var seen = Set<String>()
        var list: [Commodity] = []
        list.reserveCapacity(file.commodities.count)
        for entry in file.commodities {
            if entry.id.isEmpty { throw .emptyID }
            if !seen.insert(entry.id).inserted { throw .duplicateID(entry.id) }
            if entry.name.isEmpty { throw .emptyName(id: entry.id) }
            if entry.basePrice <= 0 { throw .nonPositivePrice(id: entry.id) }
            let size = entry.size ?? 1
            if size < 1 { throw .nonPositiveSize(id: entry.id) }
            list.append(Commodity(id: entry.id, name: entry.name, basePrice: entry.basePrice, size: size))
        }
        commodities = list
    }

    /// Loads the list from the bundled `commodities.json`.
    ///
    /// A missing `commodities.json` inside the resource bundle throws `.fileMissing`. A missing resource
    /// bundle does not throw: SwiftPM's generated `Bundle.module` stops the process with `fatalError`
    /// before this code runs, as it does for the rendering layer's `ship.png`.
    public static func load() throws(CommodityListError) -> CommodityList {
        try load(from: .module)
    }

    /// Loads `commodities.json` from `bundle`. The testable path for `.fileMissing`.
    static func load(from bundle: Bundle) throws(CommodityListError) -> CommodityList {
        guard let url = bundle.url(forResource: "commodities", withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else { throw .fileMissing }
        return try CommodityList(decoding: data)
    }
}

extension CargoHold {
    /// Adds `amount` items of the commodity with this `id`, which must be in `list` (022 FR-004, US2 scenario 2).
    /// The checks run in the order negative, unknown id, then `add(_:of:size:)`'s own; a rejection leaves the
    /// hold unchanged. Callers holding an id use this, so an id outside the list is always
    /// `unknownCommodity`, even on the 16-slot launch hold.
    public mutating func add(_ amount: Int, of id: String, in list: CommodityList) -> CargoRejection? {
        if amount < 0 { return .negativeAmount }
        guard let index = list.index(ofID: id) else { return .unknownCommodity }
        return add(amount, of: index, size: list[index].size)
    }

    /// Removes `amount` items of the commodity with this `id`, which must be in `list` (022 FR-005). Same check
    /// order as `add(_:of:in:)`.
    public mutating func remove(_ amount: Int, of id: String, in list: CommodityList) -> CargoRejection? {
        if amount < 0 { return .negativeAmount }
        guard let index = list.index(ofID: id) else { return .unknownCommodity }
        return remove(amount, of: index, size: list[index].size)
    }
}
