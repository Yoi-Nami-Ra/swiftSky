# Implementation Plan: Ship Data Lookup by Key (030, SKY-99)

> SKY-127 (2026-12-25) replaced the inline 8-slot table described here with a 32-slot array buffer and
> an in-place advance: research R2.

**Constitution**: v1.1.0 — the table and identity live in `SwiftSkySimulation`; rendering
and platform only change which accessor they read (`playerShip` for `ship`). Tests
headless in the simulation suite. No per-frame allocation: fixed-capacity inline storage,
linear lookup off the tick path, the player ship mutated in its slot (research R1, R3,
R4). The state grows by roughly 2 KB of inline table (research R2) — the one deliberate
footprint change, measured by the frame summaries in the quickstart. No new abstraction
beyond the table the ticket names; no fields for mechanics that have their own tickets.

## Design

- `ShipTable.swift` (new, simulation layer): `ShipID`, the two rejection enums, and
  `ShipTable` — `InlineArray<8, Entry>`, count, lookup by scan, internal slot subscript
  with `_modify`, insert/remove by slot. Equality compares count and every slot.
- `SimulationState`: `ship` replaced by `ships`, `playerShipID`, `nextShipID` and the
  cached player slot; `playerShip` computed get/set; `ship(withID:)`, `insertShip`,
  `removeShip`, `selectPlayerShip` transitions beside the state they change. Every
  internal use (`damage`, `setOrder`, `undock`, `dock`, `distanceRemaining`) goes through
  the player slot.
- `Simulation.advance`: the shared `tick` takes `&next.ships[next.playerShipSlot]`;
  health ticks, docking check and poses read the same slot. `Jump.swift` and `Trade.swift`
  extensions mutate the player slot in place.
- Platform/rendering: `FrameLoop`, `ScreenSnapshot` and `DebugOverlayShip` read
  `state.playerShip`. Tests rename `state.ship` to `state.playerShip` throughout;
  `StateBits` covers the player ship as before.
- `CLAUDE.md`: 030 joins the built-so-far list and the key locations.

## Verification

Headless: a new simulation suite for the table contract (C1–C9) plus every existing
suite unchanged in expectation. This environment has no Swift toolchain — tests are
written but must run on the Mac / CI (`./Scripts/verify.sh`). Manual on Mac: launch,
fly, dock, trade and jump as before; frame summaries show `allocs=0` on no-input frames
and no frame-time regression from the larger state copy.
