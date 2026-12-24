// ShipTable.swift — ship identity and the active-ship table (030, SKY-99): every ship
// the simulation holds is reached by a persistent `ShipID` through a fixed-capacity
// table in `SimulationState`, instead of the one hard-wired ship the state carried
// before. Later tickets that need more than one ship (SKY-63, SKY-74, SKY-78) build on
// this; the mechanic fields (fuel, energy, shield class, armour, owner, story identity)
// arrive in their own tickets and add nothing here.
//
// No `Dictionary`: the state is copied across the layer boundary every frame and the
// copy is then mutated, so a dictionary's copy-on-write could allocate in the hot path
// (030 research R1). Inline storage is the house pattern (`CargoHold`, `PlannedPath`).

/// A ship's persistent identity (030 FR-001): assigned once by
/// `SimulationState.insertShip`, never reused — removing a ship from the active table
/// does not make its ID available again, so a mission, a debt or a save (SKY-57) can
/// name a ship that is not currently active. `1` is the launch ship; `UInt64.max` is
/// reserved and never assigned, so the next unused ID always exists (research R5).
///
/// The initialiser is module-internal: IDs are minted by insert, not forged by callers.
public struct ShipID: Sendable, Equatable, Hashable {
    public let rawValue: UInt64

    init(rawValue: UInt64) {
        self.rawValue = rawValue
    }
}

/// Why inserting a ship was refused (030 FR-003). A refusal changes nothing and
/// consumes no ID.
public enum ShipInsertRejection: Error, Sendable, Equatable {
    /// The active table already holds `ShipTable.capacity` ships.
    case full
    /// The next unused ID is the reserved maximum; no ID can be minted without reuse.
    case idExhausted
}

/// Why removing a ship was refused (030 FR-005). A refusal changes nothing.
public enum ShipRemovalRejection: Sendable, Equatable {
    /// No active ship holds that ID — never assigned, or already removed.
    case notFound
    /// The player's ship: select another active ship first (`selectPlayerShip`).
    case playerShip
}

/// The ships fully simulated in the current system, by `ShipID` (030 FR-001).
///
/// Fixed-capacity inline storage, so the table copies with `SimulationState` and costs
/// no heap. Lookup is a linear scan of at most `capacity` slots — off the tick path,
/// which reaches the player's ship through the slot the state caches (research R3).
/// Ships other than the player's are stored and looked up, not simulated (SKY-63).
public struct ShipTable: Sendable, Equatable {
    /// The most ships active at once: the player and a few others in one
    /// system. Not a limit on the world or the player's fleet — distant
    /// ships stay abstract until their tickets simulate them. Small because every copy of
    /// the state carries the whole table; SKY-127 is to make room for more (research R2).
    public static let capacity = 8

    /// One slot: the ID of the ship it holds, or `nil` when empty. Empty slots hold the
    /// launch ship value, reset on removal, so equality over every slot is exact.
    struct Entry: Sendable, Equatable {
        var id: ShipID?
        var ship: Ship
    }

    private var entries: InlineArray<8, Entry>

    /// How many slots are occupied.
    public private(set) var count: Int

    /// A table holding only `ship`, under `id` — the launch state's one ship (FR-002).
    init(playerID id: ShipID, ship: Ship) {
        entries = InlineArray(repeating: Entry(id: nil, ship: Ship()))
        entries[0] = Entry(id: id, ship: ship)
        count = 1
    }

    /// The ship stored under `id`, cargo hold included, or `nil` when no active ship
    /// holds it (030 FR-004).
    public func ship(withID id: ShipID) -> Ship? {
        guard let slot = slot(of: id) else { return nil }
        return entries[slot].ship
    }

    /// The slot holding `id`, or `nil`. The scan is bounded by `capacity` and allocates
    /// nothing; the tick path never calls it (research R3).
    func slot(of id: ShipID) -> Int? {
        var slot = 0
        while slot < Self.capacity {
            if entries[slot].id == id { return slot }
            slot += 1
        }
        return nil
    }

    /// The ship in `slot`, mutated in place: the tick, jump and trade paths write
    /// through this without copying the ship or the table (030 FR-007, research R4).
    /// Module-internal — a slot is storage, not identity; callers outside the logic
    /// layer name ships by `ShipID`.
    subscript(slot: Int) -> Ship {
        get { entries[slot].ship }
        _modify { yield &entries[slot].ship }
    }

    /// Stores `ship` under `id` in the first empty slot. Answers `false`, changing
    /// nothing, when the table is full or the ID is already held — the state's insert
    /// mints fresh IDs, so a duplicate only means a broken invariant upstream.
    mutating func insert(id: ShipID, ship: Ship) -> Bool {
        guard count < Self.capacity, slot(of: id) == nil else { return false }
        var slot = 0
        while entries[slot].id != nil { slot += 1 }
        entries[slot] = Entry(id: id, ship: ship)
        count += 1
        return true
    }

    /// Empties the slot holding `id`, resetting it to the launch value. Answers
    /// `false`, changing nothing, when no active ship holds the ID.
    mutating func remove(_ id: ShipID) -> Bool {
        guard let slot = slot(of: id) else { return false }
        entries[slot] = Entry(id: nil, ship: Ship())
        count -= 1
        return true
    }

    /// Equal when the count and every slot are (`InlineArray` is not `Equatable`, the
    /// `CargoHold.==` precedent).
    public static func == (lhs: ShipTable, rhs: ShipTable) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var slot = 0
        while slot < capacity {
            if lhs.entries[slot] != rhs.entries[slot] { return false }
            slot += 1
        }
        return true
    }
}
