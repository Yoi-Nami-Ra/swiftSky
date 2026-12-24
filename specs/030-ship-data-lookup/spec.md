# Feature Specification: Ship Data Lookup by Key

**Feature Branch**: `030-ship-data-lookup` (spec number 030)
**Created**: 2026-12-23
**Status**: Draft
**Input**: SKY-99. Ship data, cargo hold included, is reached through a keyed lookup rather
than one hard-wired ship, so later tickets that need more than one ship (SKY-63, SKY-74,
SKY-78) build on identity and storage instead of reshaping the state again. Done when:
headless tests cover unique never-reused IDs, lookup, a full table, a missing ID, removal
and player-ship protection; existing behaviour is unchanged; lookup and ticking allocate
nothing on the heap and `allocs=0` holds on frames without input.

## Clarifications (settled in ticket refinement, 2026-12-23)

- Identity is a persistent `ShipID`, assigned once and never reused — not a slot index and
  not a name, class or owner. The state stores the next unused ID so SKY-57 can preserve it
  in a save; removing a ship from the active table never makes its ID available again.
- The active table holds at most **32** fully simulated ships (the current system's ships,
  not every ship in the world or the player's fleet), in fixed-capacity inline storage —
  no `Dictionary`, whose copy-on-write could allocate when the copied state is mutated.
- Only `ShipID` and `playerShipID` are new identity metadata. The existing `Ship` value
  keeps motion, limits, cargo hold and health unchanged. Fuel (SKY-116), energy (SKY-119),
  shield classes (SKY-120), armour/components (SKY-121), hull class/outfitting (SKY-74),
  owner/faction (SKY-82/83), Lisia Łapa's story identity (SKY-122) and save/load (SKY-57)
  add their fields in their own tickets.
- Inserting returns the new ID or an explicit full-table rejection; a rejected insert
  consumes no ID. Looking up a missing ID returns no ship, never a crash.
- The player's ship cannot be removed until another active ship is selected through
  `playerShipID`; selecting a missing ID changes nothing.
- Docking, jump, move order and planned path never carry over to another ship: selecting one
  is refused while docked or jumping, and otherwise clears the order and its path.
- Only the player's ship is flown, damaged, traded with and drawn, exactly as today. Other
  active ships are stored and looked up, not simulated — NPC behaviour is SKY-63's.

## Functional Requirements

- FR-001: `SimulationState` carries the active-ship table, `playerShipID` and the next
  unused `ShipID`; all are plain values copied with the state, with no heap storage.
- FR-002: The launch state holds exactly one ship — the launch ship, as today — selected
  as the player's, and the next unused ID is the one after it.
- FR-003: Inserting a ship assigns the next unused ID, advances it by one and returns the
  ID; at 32 active ships the insert is rejected by name, changes nothing and consumes no ID.
- FR-004: Lookup by ID returns the ship stored under it, cargo hold included, or `nil` for
  an ID no active ship holds (never assigned, or removed).
- FR-005: Removing an active non-player ship frees its slot for a later insert under a new
  ID; removing a missing ID is rejected by name; removing the player's ship is rejected by
  name until another active ship is selected.
- FR-006: Every current use of the one hard-wired ship — motion, autopilot, jumping,
  docking, trade, the market snapshot and the debug overlay — reads or mutates the ship
  identified by `playerShipID`, with visible behaviour unchanged.
- FR-007: Lookup and the per-tick path allocate nothing on the heap; the player ship is
  mutated in place in its slot, never by copying the table.
- FR-008: Tests cover ID uniqueness and non-reuse, lookup (cargo included), the full
  table, missing IDs, removal, player-ship protection and selection, and that an extra
  stored ship changes no player behaviour bit.
