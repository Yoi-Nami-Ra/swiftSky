# Contract: The Screen Model

The main-thread landing of the channel (spec FR-007, FR-011): who owns it, what it writes, and what
SwiftUI may do with it. C11–C16. Evidence: research [R5, R6, R10](../research.md).

- **C11 — Ownership**: `ScreenModel` is a `@MainActor @Observable` instance created once in
  `GameSurfaceView.buildSetup()` (the existing one-time, main-actor construction site —
  GameSurfaceView.swift:70–102), carried on `Setup`, handed to `FrameLoop` at construction and to
  the screens from the same `Setup`. One model per surface host; no singleton, no global
  (001 FR-015; the POC's `static let shared` is rejected research). The reference is `Sendable` by
  `@MainActor` isolation (001 FR-030).
- **C12 — Reach**: `FrameLoop` holds the reference and uses it only inside the C9 hop; it never
  reads or writes model properties from the loop thread. SwiftUI reads the model; the screens and
  the surface host are its only consumers.
- **C13 — Per-field apply**: `apply(_ snapshot: ScreenSnapshot, sequence: UInt64)` compares each
  field with the model's current value and writes only the fields that differ, so an unchanged
  field fires no observable mutation and re-renders nothing (FR-007). The write path is thin glue
  over the per-field comparison; the comparison itself is headless-testable.
- **C14 — Order and staleness**: the model keeps the highest sequence it has applied and silently
  drops any snapshot whose sequence is not greater — a late-arriving older publish can never
  overwrite a newer one (FR-005, research R5). Applied sequences are monotonic; the visible state
  after any sequence of hops equals the state the highest sequence carried.
- **C15 — Initial state, and the quiet exception**: the model is created closed, with zeroed data
  fields; every change arrives through `apply`. The single exception is the `--debug-docked-quiet`
  measurement mode, which creates the model with `isOpen = true` to match the same initial condition
  the argument gives the simulation — the channel is deliberately off in that mode, so the opening
  travels at construction (FR-012, research R10). The exception exists only in instrumented builds.
- **C16 — Visibility**: SwiftUI shows and hides a screen only from the model's `isOpen` property;
  no screen keeps local presentation state, no dismissal gesture exists, and no control closes a
  screen directly — only a published snapshot's open state does (FR-007, FR-011, 027's FR-002
  consumes this rule). The surface host reads `isOpen` only, so data publishes never re-evaluate it
  (per-field granularity, C13).
