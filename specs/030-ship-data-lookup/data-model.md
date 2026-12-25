# Data Model (030)

- `ShipID`: a `UInt64` raw value, assigned once, never reused. `1` is the launch ship;
  `UInt64.max` is reserved, never assigned. The initialiser is module-internal — IDs are
  minted by insert, not forged by callers; SKY-57's save format re-mints them on load.
- `ShipTable`: fixed capacity 32. Each slot holds an optional `ShipID` and a `Ship`
  (the launch ship value in empty slots, reset on removal so equality is exact). `count`
  is the occupied slots. Lookup scans slots for the ID. The slots are one array buffer, shared by
  copies of the state until one is mutated (research R2, SKY-127).
- `SimulationState` gains: `ships: ShipTable`, `playerShipID: ShipID`,
  `nextShipID: ShipID` (the next unused ID, for SKY-57 to preserve), and the cached
  player slot (internal, derived — see research R3). `ship: Ship` is removed;
  `playerShip` is a computed get/set over the player slot.
- `ShipInsertRejection`: `full` (8 active ships), `idExhausted` (next ID is the reserved
  maximum). `ShipRemovalRejection`: `notFound`, `playerShip`.
- `Ship` itself is unchanged: motion, limits, cargo hold, health (004, 022, SKY-59).
