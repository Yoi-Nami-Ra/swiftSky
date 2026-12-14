# Contract: Docking (logic layer)

The docking rules as the logic layer guarantees them — every clause headless and testable with no
GPU and no running app (constitution I, II). The frame-side integration is
[frame-docking.md](./frame-docking.md).

- **C1**: `DockTarget` is a value of a body's index in the system's body list (data order), its fixed
  world position and its docking radius. It is created only by the hit-test, and it is the same value
  the docked state records. It carries no heap storage; copying it never allocates (FR-014).
- **C2**: `Docking.dockSpeed` is 0.1 world units per second and `Docking.undockMargin` is 1 world
  unit — each the only place its value is written (004 FR-003's constants precedent). Both bounds
  below are inclusive (FR-005).
- **C3**: The hit-test `Docking.dockTarget(under:in:)` takes a world point and the loaded system and
  returns the dockable body whose closed zone contains the point: distance from the body's centre at
  most its docking radius. Among several containing zones the nearest centre wins; at exactly equal
  distance the earlier body in the data wins — the result is a pure function of its inputs, never
  random (FR-001). A body without a docking radius, and a star, never match (FR-002).
- **C4**: `SimulationState.setOrder(to:system:)` is the dock-aware order entry: it undocks first if
  docked (C8), then hit-tests the world point; a hit gives a dock order to that body, no hit gives a
  plain move order to the point — either way replacing any current order whole (006 FR-002) and
  predicting the planned path as ever (010). A non-finite point hits nothing and the move order is
  rejected as today (006 FR-001). The existing `setOrder(to:)` also undocks first, so every way of
  giving an order satisfies FR-004 (FR-001, FR-003, FR-004).
- **C5**: A dock order is a `MoveOrder` whose `destination` is the target body's world position and
  whose `dockTarget` is non-`nil`; a plain move order's is `nil`. The autopilot, its phases and the
  path prediction are unchanged: they read only the destination (FR-003; research R2).
- **C6**: While a dock order is active, at every tick boundary — before the tick, from the ship
  state at that boundary, the state the tick is evaluated from — the docked condition is evaluated
  against that order's target only: distance to the target's centre at most its docking radius AND
  speed at most `dockSpeed`, both inclusive (FR-006). Tests pin docked at each exact bound and not
  docked just outside each.
- **C7**: When the condition holds, the docking transition runs at that state: the order and the
  planned path are cleared, the ship's velocity and rate of turn are set to exactly zero, and
  `state.docked` becomes the target. The remaining ticks of the advance are no-ops for the ship and
  the tick count still advances by all requested ticks (FR-007; research R3). Arrival alone never
  completes a dock order; station keeping brings the speed under `dockSpeed`, so a dock order always
  completes by docking (FR-007).
- **C8**: `SimulationState.undock()` places the ship on the ray from the target's centre through the
  ship's docked position, at `dockingRadius + undockMargin` from the centre, with velocity and rate
  of turn exactly zero and the heading unchanged; the docked state is cleared and no order is created.
  When the docked position coincides with the centre the ship's heading gives the ray. Undocking a
  ship that is not docked changes nothing (FR-009).
- **C9**: With no dock order active nothing docks, and an undocked ship never re-docks: the condition
  is evaluated only while a dock order is active (FR-010, C6).
- **C10**: While `state.docked` is non-`nil` the ship is not advanced by any input — the
  explicit-input advance steps no tick of the ship, and the tick count still advances (FR-004,
  FR-007).
- **C11**: The body data's optional `dockingRadius` must be finite, at least
  `max(2 units, size·√2/2)` (the circumscribed radius of the body's drawn square), and carried only
  by a fixed planet or station. A star with one, an orbiting body with one, or a radius below the
  floor fails the whole system load — never a silently adjusted radius (FR-002, FR-008).
- **C12**: Every rule above is a pure function of its inputs: no clock, no randomness, no I/O, no
  global state (001 FR-015, FR-033), and no allocation in the hit-test, the condition, the docking or
  the undock transition (FR-014). Identical inputs give bit-identical states, verified through
  `StateBits`.
