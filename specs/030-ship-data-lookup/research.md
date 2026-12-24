# Research (030)

- R1. Why not `Dictionary<ShipID, Ship>`: `SimulationState` is copied across the layer
  boundary every frame and the copy is then mutated by the next advance. A dictionary's
  copy-on-write would allocate a fresh buffer on that mutation whenever a snapshot still
  shares it — a per-frame heap allocation in the hot path (constitution Principle III,
  `allocs=0`). Fixed-capacity `InlineArray` storage is the house pattern instead:
  `CargoHold` (022), `PlannedPath` (010), `DrawnBodies` (024).
- R2. Capacity is 8. Refinement settled on 32 (the player, an escort wing, traders, a
  patrol and raiders in one system; distant economy ships stay abstract, SKY-88's spike
  owns that simulation), but a `Ship` with its hold is ~264 bytes, so 32 slots took the
  ~4.2 KB state to ~13 KB, and unoptimised Debug code keeps so many copies of it that
  test suites overflowed the 544 KB stack of a test thread. 8 slots add roughly 2 KB.
  SKY-127 cuts the copying so the table can grow again. The copy is a flat value copy with
  no heap; the frame summaries on the Mac are the evidence (quickstart), and the constant
  can change without changing `ShipID`.
- R3. Lookup is a linear scan of at most 8 slots comparing `UInt64` IDs — no hashing, no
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
