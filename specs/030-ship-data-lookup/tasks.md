# Tasks: Ship Data Lookup by Key (030, SKY-99)

## Phase 1: Logic
- [x] T001 `ShipTable.swift`: `ShipID`, rejection enums, 32-slot inline table, lookup,
  slot subscript with `_modify`
- [x] T002 `SimulationState`: table + `playerShipID` + `nextShipID` + cached player slot,
  `playerShip`, insert/remove/select transitions; internal uses through the player slot
- [x] T003 `Simulation.advance`, `Jump.swift`, `Trade.swift`: tick, health, jump and trade
  mutate the player slot in place
- [x] T004 Headless tests: ID uniqueness/non-reuse, lookup with cargo, full table,
  missing ID, removal, player protection and selection, extra ship changes no player bit

## Phase 2: Call sites
- [x] T005 Platform/rendering reads (`FrameLoop`, `ScreenSnapshot`, `DebugOverlayShip`)
  and every test's `state.ship` renamed to the player-ship lookup
- [x] T006 `CLAUDE.md` built-so-far and key locations; `.specify/feature.json` to 030

## Phase 3: Verify (needs Mac)
- [ ] T007 Run `./Scripts/verify.sh` and the test suites
- [ ] T008 Launch, fly, dock, trade, jump; frame summaries `allocs=0` on no-input frames,
  no frame-time regression from the larger state
