# Research (030)

- R1. Why not `Dictionary<ShipID, Ship>`: `SimulationState` is copied across the layer
  boundary every frame and the copy is then mutated by the next advance. A dictionary's
  copy-on-write would allocate a fresh buffer on that mutation whenever a snapshot still
  shares it — a per-frame heap allocation in the hot path (constitution Principle III,
  `allocs=0`). Fixed-capacity `InlineArray` storage was chosen instead (replaced in R2 by SKY-127):
  `CargoHold` (022), `PlannedPath` (010), `DrawnBodies` (024).
- R2. Capacity is 32: the player, an escort wing, traders, a patrol and raiders in one
  system; distant economy ships stay abstract, SKY-88's spike owns that simulation. SKY-99
  shipped 8, because the table was inline: a `Ship` with its hold is 256 bytes, so 32 slots
  made the state about 13 KB, and unoptimised Debug code keeps so many copies of it that
  test suites overflowed the 544 KB stack of a test thread. SKY-127 (2026-12-25) moved the
  slots into one array buffer. Measured, Debug, macOS, before (8 slots) and after (32):
  the state 6,600 → 4,432 bytes, of which the planned path is 4,136; the largest test
  frame 380 KB (with 32 inline slots and the path boxed) → 188 KB. Making the ship and the
  path smaller instead kept the state near its old size and still overflowed.
  R1's objection to copy-on-write holds only while a snapshot shares the buffer, so the
  frame loop advances its state in place (`Simulation.advance(&state, …)`) and, after
  handing a state to the save writer, copies the buffer outside the counted stretch
  (`unshareStorage()`, since SKY-60 the projectiles' too). A test checks that an in-place advance keeps the buffer.
- R3. Lookup is a linear scan of at most 32 slots comparing `UInt64` IDs — no hashing, no
  allocation, and only on insert/remove/select/lookup, never per tick: the state caches
  the player ship's slot beside `playerShipID`, so the tick path touches the slot
  directly. The cache is derived state kept in step by the three transitions that can
  change it (insert never moves a ship; remove and select update it), and a test pins
  that `playerShip` always resolves through `playerShipID`.
- R4. Mutating the player ship in place: an internal slot subscript with `_modify` yields
  the stored `Ship` by reference, so `tick(&ships[slot], &autopilot)`, health ticks, jump
  arrival and trade's hold add/remove write through without copying the ship or table.
  The public `playerShip` computed property (get/set) is the cross-layer read and the
  tests' write path; it copies one `Ship` value, as `state.ship` reads did before.
- R5. ID exhaustion: IDs are `UInt64` from 1, `UInt64.max` is reserved and never
  assigned, so the next-unused ID always exists and insert can name its rejection
  (`idExhausted`) instead of wrapping into reuse. Unreachable in practice; the rule keeps
  "never reused" true by construction rather than by arithmetic luck.
- R6. Other active ships are not ticked, damaged or drawn. Simulating them is SKY-63
  (hostile NPC AI) and drawing them SKY-87's sprite work; storing them now with no
  behaviour is the foundation those tickets asked for, and a test pins that an extra
  stored ship changes no player bit.
