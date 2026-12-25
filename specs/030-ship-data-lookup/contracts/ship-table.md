# Contract: The Active-Ship Table and Player Selection

**Feature**: `030-ship-data-lookup` | **Module**: `SwiftSkySimulation`

Shapes in [data-model.md](../data-model.md), reasons in [research.md](../research.md)
(R1–R6).

## Surface

```swift
public struct ShipID: Sendable, Equatable, Hashable { public let rawValue: UInt64 }
public enum ShipInsertRejection: Error, Sendable, Equatable { case full, idExhausted }
public enum ShipRemovalRejection: Sendable, Equatable { case notFound, playerShip }

public struct ShipTable: Sendable, Equatable {
    public static let capacity = 32
    public private(set) var count: Int
    public func ship(withID id: ShipID) -> Ship?
}

extension SimulationState {
    public private(set) var ships: ShipTable
    public private(set) var playerShipID: ShipID
    public private(set) var nextShipID: ShipID
    public var playerShip: Ship { get set }
    public func ship(withID id: ShipID) -> Ship?
    public mutating func insertShip(_ ship: Ship) -> Result<ShipID, ShipInsertRejection>
    public mutating func removeShip(_ id: ShipID) -> ShipRemovalRejection?
    public mutating func selectPlayerShip(_ id: ShipID) -> Bool
}
```

## Guarantees

| # | Given | Then |
|---|-------|------|
| C1 | the launch state | one active ship, the launch ship, selected as the player's; `nextShipID` is the ID after it (FR-002) |
| C2 | fewer than 32 active ships | insert returns a fresh ID, the ship is found by it with its cargo, and `nextShipID` has advanced past it (FR-003, FR-004) |
| C3 | 32 active ships | insert fails with `.full`, the table and `nextShipID` are unchanged — no ID is consumed (FR-003) |
| C4 | an ID never assigned or since removed | lookup returns `nil`; removal answers `.notFound` and changes nothing (FR-004, FR-005) |
| C5 | a removed ship's slot reused by a later insert | the new ship's ID differs from the removed one's; IDs are never reused (FR-003, FR-005) |
| C6 | removal of `playerShipID` | rejected `.playerShip`, nothing changes; after `selectPlayerShip` to another active ship the old player ship removes cleanly (FR-005) |
| C7 | `selectPlayerShip` with a missing ID | answers `false`, selection unchanged; with an active ID, `playerShip` is that ship (FR-005, FR-006) |
| C7a | `selectPlayerShip` with another active ship's ID | while docked or jumping: answers `false`, nothing changes; otherwise the move order and planned path, made for the old ship, are cleared (FR-005) |
| C8 | any advance, order, jump, dock, trade, snapshot or overlay read | it acts on the ship `playerShipID` names, bit-identical to the pre-030 behaviour for the launch ship (FR-006) |
| C9 | lookup, insert, remove, select, and every tick | no heap allocation; the player ship is mutated in its slot (FR-007) |
