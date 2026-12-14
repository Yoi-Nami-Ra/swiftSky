# Research: Dock at a Planet or Station (SKY-50)

Phase 0 decision record for [plan.md](./plan.md). Every citation below was read on this checkout
(bundle branch `sky-49/model-a-star-system-with-planets-and`, 2026-12-14). SKY-49's implementation does
**not** exist on this checkout yet — `Sources/SwiftSkySimulation/` holds no star-system file and
`Resources/` only `commodities.json` — so everything that touches 024 is written against its final
spec (`specs/024-star-system-model/spec.md`), and R10 records the sequencing consequence.

- **R1 — Where the dock decision happens: the logic layer, at the order entry, fed the system by value**
  - Decision: the hit-test lives in the logic layer as a dock-aware order entry —
    `SimulationState.setOrder(to:system:)` beside today's `setOrder(to:)`
    (Sources/SwiftSkySimulation/SimulationState.swift:54) — and the platform layer hands it the loaded
    system alongside the camera it already hands in: `MoveOrderRequest.apply(to:camera:system:)`
    (Sources/SwiftSkyPlatform/MoveOrderRequest.swift:44–56). The request stays a view position; the
    conversion through `lastDrawnCamera` is untouched
    (Sources/SwiftSkyPlatform/FrameLoop.swift:303–311).
  - Rationale: FR-001 puts the hit-test in the logic layer at order time; the system is the frame's
    shared immutable context, loaded once at launch and owned by the frame loop (024's clarification
    "handed to the frame's context"; the launch path that loads the commodity list is
    Sources/SwiftSkyPlatform/GameSurfaceView.swift:171–181). Passing it by value into the order entry
    is the exact precedent of `apply(to:camera:)` (023 research R6).
  - Alternatives: hit-testing in the rendering or platform layer — rejected: it would put a gameplay
    rule outside the logic layer and make it untestable headlessly (FR-001, Principle I). Storing the
    system inside `SimulationState` — rejected: the state is copied every advance and every frame
    (Sources/SwiftSkySimulation/Simulation.swift:38–48); the system is immutable content, not changing
    state, and the dock order can snapshot what it needs (R4) so the per-tick check needs nothing from
    it.

- **R2 — How a dock order rides the existing order model: a dock target on `MoveOrder`**
  - Decision: `MoveOrder` (Sources/SwiftSkySimulation/Autopilot.swift:4–13) gains
    `let dockTarget: DockTarget?`, `nil` for a plain move order. The destination of a dock order is the
    body's position, so `AutopilotLaw` — which reads only `order.destination`
    (Sources/SwiftSkySimulation/AutopilotLaw.swift:63–70) — is unchanged, the phase naming is unchanged
    (020), and the path prediction (010), which flies copies through `Simulation.tick`
    (Sources/SwiftSkySimulation/Simulation.swift:69–73), is unchanged by construction.
  - Rationale: FR-003 flies the dock order under the existing autopilot to a fixed destination; the
    smallest change that satisfies it is one optional field on the order value. "A dock order is a move
    order whose destination is a body, plus the target that says what completes it" also keeps
    `OrderOverlay`'s and the log's access to the order trivial (FR-011, FR-013).
  - Alternatives: an `Order` enum with `.move`/`.dock` cases — rejected: it rewrites every
    `order.destination` read in the law (006's contract surface) for zero behavioural difference
    (Principle V); a separate dock-order field on `Autopilot` beside `order` — rejected: two order slots
    to keep mutually consistent.

- **R3 — Where the docked condition runs: at each tick boundary, before the tick, in `advance`'s loop**
  - Decision: in `Simulation.advance(_:ticks:previousPose:)`'s per-tick loop
    (Sources/SwiftSkySimulation/Simulation.swift:62–68), before each `tick`, evaluate the docked
    condition from the ship state at that boundary — the state the tick is evaluated from, exactly the
    state 020 settled on for phase naming (Sources/SwiftSkySimulation/AutopilotLaw.swift:70). If it
    holds: perform the docking transition (clear order and planned path, set velocity and
    `angularVelocity` to exactly zero — Sources/SwiftSkySimulation/Ship.swift:75–84 — record the docked
    state) and let the remaining ticks run as no-ops (no order → neutral input → a ship at exact rest
    does not move, Sources/SwiftSkySimulation/ShipMotion.swift:34–56). `tickCount` still advances by
    all requested ticks, so orbiting bodies keep moving (024 FR-003).
  - Rationale: FR-006's boundary reading (spec Clarifications, 2026-12-14) and the edge case of a
    ship already inside the zone at rest docking at the first boundary of its order. The check is
    deliberately **not** in `tick` (shared with the prediction, Simulation.swift:69–73), so a predicted
    path never docks mid-prediction — the spec's assumption that a dock order predicts like any order
    holds structurally.
  - Alternatives: checking after each tick (post-move state) — rejected: contradicts the 020-precedent
    boundary reading the spec clarified; checking inside `tick` — rejected: prediction shares `tick`
    and would need the docking rules threaded into 010.

- **R4 — Body identity in the dock target and the docked state: the body's index, not its id string**
  - Decision: `DockTarget` carries the body's **index in the system's body list** (data order), its
    fixed world position and its docking radius — three value fields, no heap. Consumers that need the
    body's id or name (the log line, the debug overlay, 025's snapshot, 027's screen) resolve them
    through the system the frame loop holds.
  - Rationale: FR-014 forbids allocation in the hit-test and the transitions. 024's bodies have stable
    ids and display names (024 FR-001) whose Swift type its implementation will choose — a `String`
    id longer than Swift's small-string buffer would allocate on every order that hits a zone, and the
    docked state is copied with every state copy. The index is allocation-free, stable for the life of
    the once-loaded immutable system (024 FR-008), and the spec's tie-break rule (FR-001) already keys
    on data order, so index order is load-bearing anyway.
  - Alternatives: copying the id string into the target/state — rejected on FR-014 and on the type
    being 024's to choose; an `Enum`-cased body identity — rejected: 024's file already fixes ids.

- **R5 — Undock placement arithmetic, including the degenerate ray**
  - Decision: undock places the ship on the ray from the body's centre through the docked position at
    `dockingRadius + undockMargin` (1 unit) from the centre, velocity and `angularVelocity` exactly
    zero, heading unchanged, docked state cleared, no order created (FR-009). When the docked position
    coincides with the centre the ray is degenerate; the ship's **heading** gives the direction
    (spec Clarifications, 2026-12-14). Undocking a ship that is not docked is a no-op (FR-009).
  - Rationale: deterministic at every input (001 FR-033) and testable at the exact degenerate boundary
    (constitution II); the heading is a finite fact already in the state, so no new choice of direction
    is introduced.
  - Alternatives: pinning world +x as the fallback — rejected: arbitrary where the heading is
    available and free; refusing to undock from the centre — rejected: a state the condition can
    genuinely produce (docking at distance 0) must have an exit.

- **R6 — The docking radius as 024's data, and its validation rules**
  - Decision: 024's body data gains an optional per-body `dockingRadius` (world units); a body is
    dockable iff it carries one (FR-002). Validation extends 024 FR-007's list: the radius must be
    finite, at least 2 units (twice 006's arrival position tolerance, Autopilot.swift:48) and at least
    the body's circumscribed radius — half the diagonal of its drawn square,
    `size·√2/2` (024 FR-010 draws bodies as squares of their size) — so the zone covers the body; a
    star carrying one, or an orbiting body carrying one, fails the load whole (the user decision of
    2026-12-14: dockable bodies stay fixed — recorded in 024's own clarifications). The shipped launch
    system gives the fixed station a docking radius of **100** (data tuning, like 024's other demo
    values; the station's size is 60, so 100 clears the circumscribed minimum of ~42.4 and gives a
    generous tap target); the two orbiting planets carry none.
  - Rationale: FR-008; the failure surface is 024's (load fails whole, logged once, no bodies drawn —
    024 FR-007/FR-008 — so nothing is dockable and taps are plain move orders, which is the safe
    degradation). The spec's "at least the body's own radius" is pinned as the circumscribed radius so
    a tap anywhere on the body's drawn square is inside its zone.
  - Alternatives: the inscribed radius (`size/2`) — rejected: taps on a square's corners could fall
    outside the zone and order a plain move onto the body; a separate dockability flag — rejected: the
    radius's presence already carries the flag (Principle V).

- **R7 — The overlay's dock distinction: a new marker shape on the existing pipelines**
  - Decision: `OrderOverlay` gains the dock distinction through the order it already reads: a
    `dockTarget != nil` order keeps the overlay alive through `arrived` (the guard at
    Sources/SwiftSkyRendering/OrderOverlay.swift:76–81 gains the dock-order exception), and the marker
    draws as **corner brackets** instead of the circle (style at OrderOverlay.swift:10–30) — a third
    pipeline instance in `OrderOverlayPipelines` (Sources/SwiftSkyRendering/OrderOverlayPipelines.swift:
    16–31), one new vertex function sharing the existing distance-field fragment
    (`swiftsky_overlay_fragment`), built once at renderer setup. The colour stays the overlay's: the
    shape alone carries the distinction (FR-011).
  - Rationale: FR-011 demands distinguishable-without-colour; brackets vs circle is a shape
    difference visible at any colour vision. The pipeline/fragment reuse follows 014's structure
    exactly; the marker stays centred on the destination (FR-011: exactly as a move order).
  - Alternatives: colour-only distinction — rejected by FR-011; a second overlay value just for
    docking — rejected: the overlay already reads the state's order (014 data-model).

- **R8 — Observability: the order log line, one `docked` line, and the debug overlay's order line**
  - Decision: `MoveOrderOutcome.ordered` gains the dock target (or its absence), so the order line
    (Sources/SwiftSkyPlatform/OrderLogLine.swift:10–39, written by
    Sources/SwiftSkyPlatform/FrameLoop.swift:303–311 and drained after the counted stretch) identifies
    a dock order and its body. Docking writes one `docked` line per dock order, noted beside the
    arrival flag (Sources/SwiftSkyPlatform/FrameLoop.swift:475–484) and written after the counted
    stretch through a new `Instrumentation` recorder beside `recordArrival`
    (Sources/SwiftSkyPlatform/Instrumentation.swift:268). The debug overlay's order line (015,
    Sources/SwiftSkyRendering/Debug/DebugOverlay.swift:55–160) writes `dock` before the phase for an
    active dock order and `docked` with the body's name while docked, the name reaching the overlay
    the way commodity names do (022, DebugOverlay.swift:246; loaded at
    Sources/SwiftSkyPlatform/GameSurfaceView.swift:171–181).
  - Rationale: FR-012 and FR-013; the arrival line still fires for a dock order (arrival is a real
    state of the flight), and the `docked` line lands like it: noted inside the counted stretch,
    written after (011 check 10's rules).
  - Alternatives: deriving docking in the logger from position alone — rejected: the state knows;
    logging on the tick it happens — rejected: log lines allocate, so they ride the existing
    note-then-write discipline.

- **R9 — A docked ship under explicit input: frozen, but the clock runs**
  - Decision: `advance(_:ticks:input:)` (Sources/SwiftSkySimulation/Simulation.swift:82–102) does not
    step the ship while `state.docked != nil`; the tick count still advances, so orbits continue
    (FR-004, FR-007). The autopilot-driven advance needs no such guard: docking clears the order, and a
    ship at exact rest under the neutral input does not move (Sources/SwiftSkySimulation/ShipMotion.swift:
    34–56).
  - Rationale: FR-007's "MUST NOT move under any input" covers `--debug-ship-spin`
    (Sources/SwiftSkyPlatform/GameSurfaceView.swift's debug arguments) and any later explicit-input
    caller; stopping the tick count would freeze the orbiting planets, which nothing in the spec
    allows.
  - Alternatives: undocking on explicit input — rejected: input is not an order and the debug aid must
    not change game state.

- **R10 — Bundle sequencing: this plan integrates with 024's spec, not its code**
  - Decision: the plan's source tree names 024's expected artifacts (`StarSystem` value types, the
    bundled system data file in the logic layer's resources, the frame loop's system hand-off) by
    024's spec entities; the tasks that touch them reconcile the real names when SKY-49 lands. The
    bundle shares one branch (`sky-49/model-a-star-system-with-planets-and`), SKY-49 is in progress,
    and its plan (specs/024-star-system-model/plan.md) is still the empty template — file and type
    names are not yet fixed anywhere.
  - Rationale: honest evidence. The integration boundary itself is fixed by 024's final spec: bodies
    with stable ids, names, kinds, sizes and placements (FR-001), positions pure in the tick (FR-003),
    the frame hand-off carrying bodies at the frame's tick (FR-009), the loader and its failure mode
    (FR-006–FR-008), and the launch system's fixed dockable station at world (400, 0) with a 60-unit
    size (024 Assumptions).
  - Alternatives: inventing 024's file names as facts — rejected: they are not; blocking this plan on
    024's implementation — rejected: the spec, not the code, is the settled contract (this task's
    constraints), and the plan's contract files name the boundary, not the filenames.

- **R11 — Performance: what the dock check costs, and how it is measured**
  - Decision: the per-tick docked condition, evaluated only while a dock order is active, is two
    subtractions, a multiply, a square root, a speed norm (another) and two comparisons — the same
    arithmetic `AutopilotLaw` already does per tick (Sources/SwiftSkySimulation/AutopilotLaw.swift:63–70)
    — and allocates nothing (stored Doubles, no boxing, R4's index identity). The order-time hit-test
    walks at most 16 fixed bodies (024 FR-005) with the same distance arithmetic. The undock and dock
    transitions write fields. The measurement plan: the instrumented Release build
    (`Scripts/build-instrumented.sh`, 019) on both platforms, the same build and method before and
    after. Docking cannot exist on the pre-change build, so the before-figures use the closest
    workload it can fly — launch, one move order, idle — and the after-figures repeat that workload
    and add the docking half (one dock order flown to docking, one undock-and-fly): the
    move-order and idle frames compare like for like, and the dock frames report the feature's own
    cost. Reading: 011's check-25 summary and frame times, under the method 011's quickstart records
    ("The Method", specs/011-draw-allocation-counter/quickstart.md).
  - Rationale: FR-014 and SC-004; the constitution's comparable-conditions rule (III) — one platform
    pair, one build mode, one method, the same comparable workload before and after, with the
    docking-only frames reported as the feature's added cost rather than compared against a
    workload the before-build could not run.
  - Alternatives: measuring only with a dock order active — rejected: the baseline (move order) is the
    comparable condition the before/after claim needs.

- **R12 — The docking speed's value is already defensible; it is not re-litigated here**
  - Decision: 0.1 u/s stands as specified (FR-005; spec Clarifications 2026-12-14): a hundred times
    the settle speed (Sources/SwiftSkySimulation/AutopilotLaw.swift:42) and a tenth of the arrival
    tolerance (Sources/SwiftSkySimulation/Autopilot.swift:48). Station keeping's cancellation brings a
    ship that arrives at up to 1 u/s under 0.1 within seconds (thrust 200 u/s²,
    Sources/SwiftSkySimulation/Ship.swift:41–47), so a dock order always completes by docking (FR-007).
  - Rationale: the spec settled it with the codebase's own two pinned speeds; nothing read since
    changes that.

**Open questions for the user: none.** The spec's one clarification was settled by the user on
2026-12-14 (fixed dockables), and the clarify-auto pass resolved the rest as documented assumptions
(spec → Clarifications).
