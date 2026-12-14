# Contract: Docking in the frame (platform and rendering)

How the frame loop, the logs and the overlay carry [docking.md](./docking.md) without changing the
input path's rules (001 FR-029–FR-031, 023 FR-008, 011 FR-004). Boundaries to the sibling features
(024, 025, 027) are named where they occur.

- **C13**: The frame loop owns the loaded system — 024's shared immutable per-app context, loaded once
  on the launch path that loads the commodity list (024 FR-008; Sources/SwiftSkyPlatform/
  GameSurfaceView.swift:171–181) — and passes it by value where it is needed, as it passes the
  camera. Nothing reloads or mutates it (constitution I's one-context rule).
- **C14**: `MoveOrderRequest.apply(to:camera:system:)` converts the view position through
  `lastDrawnCamera` exactly as today (023 FR-008) and calls the dock-aware order entry (C4). The
  request value, its event case, the queue, the drain and its ordering are unchanged: of several
  queued orders the last is the order flown (008 FR-005). `nil` camera and non-finite points drop
  the request as today. The outcome carries the dock target when the order is a dock order
  (research R1).
- **C15**: The order log line (Debug and instrumented Release builds) identifies a dock order and its
  target body beside the fields it writes today; the line is noted inside the counted stretch and
  written after it, as ever (011 check 10; Sources/SwiftSkyPlatform/OrderLogLine.swift,
  FrameLoop.swift:303–311).
- **C16**: Docking writes one `docked` line per dock order — the body and the tick — noted at the
  frame that first sees `state.docked != nil`, written after the counted stretch beside the arrival
  line it sits next to (FR-013; research R8). The `arrived` line still fires for a dock order that
  passes through arrival.
- **C17**: The debug overlay's order line (015, Debug and instrumented Release builds) writes `dock`
  before the phase while a dock order is active, and `docked` with the target body's name while
  docked, in the existing line style and 4 Hz refresh; the name reaches the overlay as the commodity
  names do (022). The plain move order line is unchanged (FR-012).
- **C18**: `OrderOverlay` draws a dock order exactly as a move order — marker centred on the
  destination, ring, planned path — with two exceptions: the marker is drawn as corner brackets,
  distinct by shape and not by colour, and the overlay does not clear on arrival; it clears when the
  order completes by docking, which clears the order (FR-011; research R7). A plain move order's
  overlay is bit-for-bit as in 014. The brackets pipeline — one new vertex function sharing
  `swiftsky_overlay_fragment` — is built once at renderer setup; nothing per frame is created.
- **C19**: `SimulationState.docked` is the logic-layer fact of docking: 025's snapshot publishes it
  (or its name-bearing projection) and 027's docked screen shows it; neither keeps a second copy nor
  decides it. 027's Leave maps its undock intent to `SimulationState.undock()` (C8) at a frame
  boundary through the existing event queue; this feature adds no `SurfaceEvent` case and builds no
  screen (Principle V; the boundaries are theirs).
- **C20**: Nothing in this feature changes what the app draws in plain Release beyond the overlay's
  dock marker (gameplay UI, drawn in every build as 014 is); the order and docked log lines and the
  debug overlay's dock fields exist only in Debug and instrumented Release builds, under
  `SWIFTSKY_INSTRUMENTATION` as ever (001 FR-021d's split; 003, 019).
- **C21**: The per-tick dock check, the order-time hit-test and the transitions allocate nothing;
  frames without input keep `allocs=0` on both platforms and event frames report their allocations
  under `eventallocs=` as ever (FR-014; 011 FR-004). The before/after evidence is the quickstart's
  performance check, one build mode, one workload, both platforms, before and after (constitution
  III).
