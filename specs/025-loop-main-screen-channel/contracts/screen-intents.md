# Contract: Screen State and Screen Intents

The logic layer's screen state and the main → loop half of the mechanism (spec FR-008 – FR-010):
the state's owner, the intent case, its application, and its log line. C17–C26. Evidence: research
[R7, R8, R12](../research.md).

## Screen state (the logic layer's fact)

- **C17 — Ownership and shape**: `SimulationState` gains `screenOpen: Bool` (default `false`) —
  the screen state, "docked or not", held in the simulation state beside `tickCount` and the ship,
  never in a frame-loop variable, a SwiftUI property or any second copy (FR-008). `StateBits`
  gains the field so whole-state bit-for-bit comparisons keep covering it
  (Tests/SwiftSkySimulationTests/StateBits.swift:8–10).
- **C18 — Transitions**: opened only as an initial condition (the `init(tickCount:ship:screenOpen:)`
  entry point) or a logic-layer decision; closed only by `closeScreen()`, applied at the
  frame-boundary drain. `closeScreen()` is open → closed, closed → no change, and touches nothing
  else — not the ship, its order, its autopilot, its hold (FR-009). Everything here is
  headless-testable with no GPU and no running app (001 FR-011).
- **C19 — The 026 seam (named boundary)**: dock order (SKY-50, specs/026) widens this `Bool` into
  its docked state — "the body the ship is docked at, or none"
  (specs/026-dock-order/spec.md:382) — and the snapshot's `screenOpen` then publishes its "is
  docked". 025 ships the `Bool` and these transitions; 026 owns the widening; nothing here changes
  when it lands.
- **C20 — The initial condition's one chooser**: the launch value of `screenOpen` is a constructor
  parameter; the only thing that ever passes `true` is the instrumented-builds-only
  `--debug-docked` (and its quiet twin), parsed in `buildSetup` (FR-012). In every other build the
  state starts closed, and in Phase 1 the real opener (docking, SKY-50) has not landed.

## Screen intents (main → loop)

- **C21 — The case**: `SurfaceEvent.screenLeaveRequested` — a bare case, no payload; an intent case
  carries a `Sendable` payload only when the intent has data (FR-010). `leave` is the first;
  027's `undock` and `openMarket`, and 028's trade intents, arrive as further cases through the
  same queue and are out of scope here.
- **C22 — Posting**: posted from the main thread through the loop's existing event queue — the same
  sink and queue as move orders (008's `MoveOrderRequest` path,
  Sources/SwiftSkyPlatform/MetalSurfaceRepresentable.swift:22–27) — so posting allocates on the
  posting thread, never on the frame loop's (FR-010). Queue order is preserved among all events.
- **C23 — Application**: applied in `applyPendingEvents`'s drain, at a frame boundary (001
  FR-031), in queue order with every other queued event; the leave case calls `state.closeScreen()`
  (C18). An intent posted while a frame draws waits for the next boundary; a leave and a move order
  in one drain both apply, in order, and neither disturbs the other.
- **C24 — Round trip, no shortcuts**: the applied intent's effect reaches the screen only through
  the next published snapshot — the frame that applied the change publishes it under C6
  (screen-snapshot.md), and the screen closes only then. No screen state is decided, held or
  optimistically mirrored on the main thread (FR-011, FR-007).
- **C25 — The log line**: in Debug and instrumented Release builds, each applied screen intent
  notes one line in the drain — scalars only, shaped like `OrderLogLine`
  (Sources/SwiftSkyPlatform/OrderLogLine.swift:4–8) — and `writePendingLogLines()` writes it after
  the counted stretch: `screen leave applied`, subsystem `com.swiftsky.app`, category `frame`
  (FR-010). Argument names and log lines are never user-facing (SKY-15).
- **C26 — Allocation accounting**: a frame that applied intents is an event frame — its allocations
  report under `eventallocs=` (011 FR-004) — and the C10 rule keeps the hop outside the counted
  stretch regardless, so frames without input still read `allocs=0` (FR-006, SC-003). A drain with
  no events allocates nothing, which stays the common case.
