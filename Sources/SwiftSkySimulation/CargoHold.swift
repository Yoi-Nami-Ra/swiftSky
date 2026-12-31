/// Why a hold refused an add or a remove (022 FR-005). A refusal never changes the hold.
public enum CargoRejection: Sendable, Equatable {
    /// The amount was below zero.
    case negativeAmount
    /// The commodity index is not one this hold knows.
    case unknownCommodity
    /// An add would take the load past the capacity.
    case overCapacity
    /// A remove asked for more than the hold has of that commodity.
    case notEnoughStock
}

/// A ship's cargo hold: whole items of each commodity, up to a total capacity in cargo units (022, SKY-130).
///
/// A plain value with inline storage, so it costs no heap and copies with the ship. The hold takes a
/// commodity *index* and knows nothing of the commodity list: mapping an id to an index is
/// `CommodityList.index(ofID:)` (022 data-model).
public struct CargoHold: Sendable, Equatable {
    /// The most commodities a hold can track, equal to `CommodityList.maxCommodities`.
    public static let maxCommodities = 16

    /// The capacity of the starting ship's hold, in cargo units, from her data
    /// (SKY-122; balance table: specs/sky-132-balance.md).
    public static let defaultCapacity = StartingShip.lisiaLapa.cargoCapacity

    /// The launch hold: capacity `defaultCapacity`, empty, accepting any slot index. The index API cannot see the
    /// commodity list, so a caller with an id uses `add(_:of:in:)` / `remove(_:of:in:)`, which reject an
    /// id that is not in the list (022 FR-004, FR-005).
    public static let launch = CargoHold(capacity: defaultCapacity, commodityCount: maxCommodities)

    /// The cargo units the hold can carry (never below zero).
    public let capacity: Int

    /// How many commodity slots are valid, 0...16.
    public let commodityCount: Int

    /// Items held per slot.
    private var amounts: InlineArray<16, Int>

    /// Cargo units per item in each slot, as last added or restored; meaningless for an empty slot.
    private var sizes: InlineArray<16, Int>

    /// Cargo units taken: the sum of amount × size over the slots. Above `capacity` only when a restored
    /// hold no longer fits (SKY-130).
    public private(set) var used: Int

    /// Creates an empty hold. A negative capacity becomes 0 and the count is clamped to 0...16.
    public init(capacity: Int, commodityCount: Int = CargoHold.maxCommodities) {
        self.capacity = max(0, capacity)
        self.commodityCount = min(max(0, commodityCount), Self.maxCommodities)
        self.amounts = InlineArray(repeating: 0)
        self.sizes = InlineArray(repeating: 0)
        self.used = 0
    }

    /// Rebuilds a saved hold from its amounts and the commodities' current sizes (SKY-130). The capacity
    /// is not checked: a commodity that has grown since the save leaves the hold over capacity and loses
    /// nothing. `nil` for a negative amount or a load that does not fit an `Int`.
    init?(capacity: Int, restoring amounts: InlineArray<16, Int>, sizes: InlineArray<16, Int>) {
        self.init(capacity: capacity)
        for index in 0..<Self.maxCommodities {
            let (units, unitsOverflow) = amounts[index].multipliedReportingOverflow(by: sizes[index])
            let (total, totalOverflow) = used.addingReportingOverflow(units)
            if amounts[index] < 0 || unitsOverflow || totalOverflow { return nil }
            used = total
        }
        self.amounts = amounts
        self.sizes = sizes
    }

    /// Cargo units left; negative while the hold is over capacity.
    public var free: Int { capacity - used }

    /// Items held of the commodity at `index`; 0 for an unknown index.
    public func amount(of index: Int) -> Int {
        isKnown(index) ? amounts[index] : 0
    }

    /// Cargo units per item of the commodity at `index`, as last added or
    /// restored; 0 for an unknown index. The size is not cleared when a slot
    /// empties, so it is stale there and only read where the amount is above
    /// zero — as a loot canister carries it, so pickup respects the item's
    /// size (SKY-64).
    public func size(of index: Int) -> Int {
        isKnown(index) ? sizes[index] : 0
    }

    /// Whether `amount` more items of `size` cargo units each fit. Never while the hold is over capacity,
    /// not even 0 items, and never for a size below 1. Dividing the free space forms no product that could
    /// overflow.
    public func hasSpace(for amount: Int, size: Int) -> Bool {
        size >= 1 && free >= 0 && amount <= free / size
    }

    /// Adds `amount` items of the commodity at `index`, each taking `size` cargo units (at least 1, and the
    /// same for every call with this index). Returns `nil` when accepted, else the reason; a rejection
    /// leaves the hold unchanged. Checks run in the order negative, unknown, capacity.
    public mutating func add(_ amount: Int, of index: Int, size: Int) -> CargoRejection? {
        if amount < 0 { return .negativeAmount }
        if !isKnown(index) { return .unknownCommodity }
        if !hasSpace(for: amount, size: size) { return .overCapacity }
        amounts[index] += amount
        sizes[index] = size
        used += amount * size
        return nil
    }

    /// Removes `amount` items of the commodity at `index`, of the `size` they were added with. Returns
    /// `nil` when accepted, else the reason; a rejection leaves the hold unchanged.
    public mutating func remove(_ amount: Int, of index: Int, size: Int) -> CargoRejection? {
        if amount < 0 { return .negativeAmount }
        if !isKnown(index) { return .unknownCommodity }
        if amount > amounts[index] { return .notEnoughStock }
        amounts[index] -= amount
        used -= amount * size
        return nil
    }

    /// Destroys the item at `roll`, in `0..<1`, of the cargo laid out by cargo unit, so a commodity that
    /// takes more of the load is hit more often (SKY-121).
    ///
    /// - Returns: the item's commodity index, or `nil` when the hold is empty.
    mutating func loseItem(at roll: Double) -> Int? {
        var unit = min(Int(roll * Double(used)), used - 1)
        var index = 0
        while index < Self.maxCommodities {
            let units = amounts[index] * sizes[index]
            if unit < units {
                guard amounts[index] > 0 else { return nil }
                return remove(1, of: index, size: sizes[index]) == nil ? index : nil
            }
            unit -= units
            index += 1
        }
        return nil
    }

    /// Equal when capacity, count, load and every slot are (`InlineArray` is not `Equatable`).
    public static func == (lhs: CargoHold, rhs: CargoHold) -> Bool {
        guard lhs.capacity == rhs.capacity, lhs.commodityCount == rhs.commodityCount,
              lhs.used == rhs.used else { return false }
        var i = 0
        while i < maxCommodities {
            if lhs.amounts[i] != rhs.amounts[i] { return false }
            i += 1
        }
        return true
    }

    private func isKnown(_ index: Int) -> Bool {
        index >= 0 && index < commodityCount
    }
}
