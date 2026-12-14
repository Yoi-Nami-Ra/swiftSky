# Data Model: Dock at a Planet or Station (SKY-50)

The types and data this feature adds or extends, from [spec.md](./spec.md) FR-001–FR-014 and
[research.md](./research.md) R1–R12. Logic-layer values unless a row says otherwise; every one is a
`Sendable` value with no heap storage, following `SimulationState`'s rules
(Sources/SwiftSkySimulation/SimulationState.swift:19).

## New logic-layer types (one file: `Sources/SwiftSkySimulation/Docking.swift`)

### DockTarget — the body an order docks at, or the body a docked ship is moored to

| Field | Type | Meaning | Rule |
|-------|------|---------|------|
| `bodyIndex` | `Int` | The body's index in the system's body list, in data order | Created only by the hit-test; the id and name resolve through the system at the edges (R4) |
| `centre` | `Vector2` | The body's fixed world position, snapshotted at order time | Fixed bodies only (user decision 2026-12-14), so the snapshot can never go stale |
| `dockingRadius` | `Double` | The body's docking zone radius, world units | From the body's data; validated at load (below) |

One type serves both uses: the order's target (what completes the order) and the docked state's
record (where the ship is moored). `Sendable`, `Equatable`, allocation-free.

### Docking — the constants and the pure rules

| Member | Value | Meaning |
|--------|-------|---------|
| `dockSpeed` | `0.1` u/s | The docking speed threshold, inclusive (FR-005; between `settleSpeed` 0.001 and the arrival tolerance 1, Autopilot.swift:48, AutopilotLaw.swift:42) |
| `undockMargin` | `1.0` unit | Distance beyond the docking radius undocking places the ship (equal to the arrival position tolerance) |
| `minimumRadius` | `2.0` units | The data floor: twice the arrival position tolerance, so a station-keeping ship is always inside its zone (FR-008) |
| `dockTarget(under:in:)` | `DockTarget?` | The hit-test (FR-001): the nearest dockable body whose closed zone contains the world point; ties broken by data order; bodies without a docking radius — and the star — never match |
| `isDocked(ship:target:)` | `Bool` | The condition (FR-006): distance to `target.centre` ≤ `target.dockingRadius` AND speed ≤ `dockSpeed`, both inclusive |
| `undockPlacement(ship:target:)` | `Vector2` | Undock's position (FR-009): on the ray from `centre` through the ship's position, at `dockingRadius + undockMargin` from `centre`; the ship's heading gives the ray when the positions coincide |

## Extended types

| Type | Change | Rule |
|------|--------|------|
| `MoveOrder` (Autopilot.swift:4) | + `let dockTarget: DockTarget?` (default `nil`) | `nil` = a plain move order, exactly as before; non-`nil` = a dock order whose `destination` is the body's position (FR-003). `AutopilotLaw` reads only `destination` and is untouched (R2) |
| `SimulationState` | + `public var docked: DockTarget?` | `nil` = not docked; launch state is `nil` (004 FR-002's launch ship keeps flying as before). The logic-layer fact SKY-92's snapshot publishes and SKY-51's screen shows (025, 027) |
| `SimulationState.setOrder(to:system:)` | new dock-aware entry | Undocks first if docked (FR-004), hit-tests the world point through `Docking.dockTarget(under:in:)`, and gives a dock order on a hit or a plain move order otherwise — replacing the current order whole either way (006 FR-002). The existing `setOrder(to:)` (SimulationState.swift:54) stays as the primitive and also undocks first, so FR-004 holds by construction |
| `SimulationState.undock()` | new transition | The FR-009 placement: position from `Docking.undockPlacement`, velocity and `angularVelocity` exactly zero, heading unchanged, `docked = nil`, no order created; a no-op when not docked. The operation 027's Leave intent maps to (boundary in contracts/frame-docking.md) |
| `Simulation.advance(_:ticks:previousPose:)` | per-tick dock check | At each tick boundary, before the tick, from the state the tick is evaluated from (FR-006, R3): if the order carries a dock target and `Docking.isDocked` holds → dock (order and `plannedPath` cleared, velocity and `angularVelocity` exactly zero, `docked = target`); remaining ticks are no-ops; `tickCount` advances by all ticks |
| `Simulation.advance(_:ticks:input:)` | docked guard | The ship is not stepped while `docked != nil`; the tick count still advances (FR-007, R9) |
| 024's `Body` | + optional `dockingRadius: Double?` | A body is dockable iff it carries one (FR-002); the loader validates it (below). Names per 024's implementation (R10) |

## The data file (extends 024's bundled system data)

One optional numeric field per body — `dockingRadius`, world units — decoded alongside the body's
other data (024 FR-006's pattern). Validation, added to 024 FR-007's list, all failing the load whole
(FR-008):

| Rule | Rejection |
|------|-----------|
| Finite and ≥ `maximum(minimumRadius, size·√2/2)` — the circumscribed radius of the body's drawn square, so the zone covers the body's art (024 FR-010 draws squares of `size`) | A radius below the floor, non-finite, or smaller than the body |
| Only a fixed body may carry one (user decision 2026-12-14; an orbiting body carrying one fails) | A docking radius on an orbiting body |
| Never on a star (FR-002) | A docking radius on a star |

The shipped launch system: the fixed station (size 60, world (400, 0)) gains
`dockingRadius: 100`; the two orbiting planets and the star carry none (R6). A failed load follows
024's failure mode — logged once, no bodies drawn, therefore nothing dockable and every tap a plain
move order.

## State transitions

```text
                 setOrder (any) while docked
   ┌──────────┐  ────────────────────────────►  undock placement, then the new order
   │  docked  │                                   (position on the docked ray, radius+1 from
   └──────────┘                                    centre; velocity 0; heading kept)
        ▲    │
        │    │ undock() (027's Leave intent, later; no-op when not docked)
        │    ▼
   docked  condition at a tick boundary               ┌────────────────┐
   holds (≤ radius, ≤ dockSpeed, both                  │ plain move      │◄──┐
   inclusive), while a dock order is active            │ order or no     │   │ a tap in no zone:
        │                                             │ order, as today │   │ a move order
        ▼                                             └────────────────┘   │
   ┌──────────┐  order cleared, path cleared,      a tap in a zone ► dock order (replaces
   │ docking  │  velocity & turn rate = 0,                         any current order whole)
   └──────────┘  docked = target
```

Invariants: `docked != nil` ⇒ no order and the ship at exact rest; a dock order active ⇒ the check
runs every tick boundary against that order's target only; nothing re-docks without a dock order
(FR-010).

## Platform and rendering extensions

| Type | Change | Rule |
|------|--------|------|
| `MoveOrderRequest.apply(to:camera:system:)` (MoveOrderRequest.swift:44) | + `system` parameter; the outcome carries the dock target | The conversion through `lastDrawnCamera` is unchanged (023 FR-008); the hit-test happens in the logic layer through `setOrder(to:system:)` (R1) |
| `MoveOrderOutcome.ordered` | + the dock target (or its absence) | Drives the order log line's dock fields (FR-013) |
| `OrderLogLine` / `Instrumentation` | order line names a dock order and its body; one `docked` line per dock order | Noted inside the counted stretch, written after, like the arrival line (FrameLoop.swift:475–484, Instrumentation.swift:268; R8) |
| `DebugOverlayShip` / the order line | `dock` before the phase for a dock order; `docked` with the body's name while docked | 015's line style and 4 Hz refresh; the name arrives as the commodity names do (022) |
| `OrderOverlay` / `OrderOverlayStyle` / `OrderOverlayPipelines` | dock orders survive `arrived`; the marker draws as corner brackets | A third pipeline instance: one new vertex function sharing `swiftsky_overlay_fragment`, built once (R7); plain move markers unchanged |

## Test data

Headless tests construct systems, bodies and dock targets directly (the logic layer's value types),
pinning: both inclusive bounds of the condition (exact `dockingRadius`, exact `dockSpeed`, and just
outside each); the hit-test at the exact radius, just outside, overlapping zones, ties, the star and
radius-less bodies; the undock placement, its degenerate ray and the no-op; order-while-docked; the
frozen ship under explicit input; and the validation rejections. State comparisons are bit for bit
through `Tests/SwiftSkySimulationTests/StateBits.swift`, as the suite does today.
