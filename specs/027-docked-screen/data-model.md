# Data Model: The Docked Screen

**Feature**: `027-docked-screen` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

All values are `Sendable`. The screen owns no state: every field below either lives in the logic
layer (026's docked state), is a fact of 024's system data, or is a per-field property of 025's
screen model that only a published snapshot writes. Shapes and guarantees are in
[contracts/docked-screen.md](./contracts/docked-screen.md),
[contracts/snapshot-and-model.md](./contracts/snapshot-and-model.md) and
[contracts/intents-and-verification.md](./contracts/intents-and-verification.md); reasons in
[research.md](./research.md).

## The docked state (consumed, unchanged — specs/026)

Not this feature's to define or extend. The logic layer's simulation state holds the docked state:
the body the ship is docked at, or none (specs/026 FR-007, Key Entities). Docking sets it
(`SimulationState`'s dock transition, ship made exactly at rest); the undock operation clears it
and places the ship on the docked ray outside the radius (specs/026 FR-009). This feature's screen
state **is** this state — 025's "screen state (docked or not)" and 026's docked state are one fact
in the logic layer; the screen is visible exactly while it is set.

## The docked body's facts (consumed, unchanged — specs/024)

| Field | Type | Meaning | Invariant |
|-------|------|---------|-----------|
| `name` | `String` | the body's display name | non-empty — validated at data load (specs/024: "every name non-empty") |
| `kind` | body kind enum (024) | star, planet or station | dockable kinds are planet and station only; a star is never dockable (specs/026 FR-002) |

Both reach the main thread only as snapshot fields (below). While a ship is docked, neither can
change: re-docking at another body requires an undock, which clears the state first.

## The snapshot's docked-screen fields (extended in place — specs/025's snapshot)

Additive fields on 025's screen snapshot (`Equatable`, `Sendable`, built and compared without heap
allocation, specs/025 FR-001/FR-002):

| Field | Type | Meaning | Invariant |
|-------|------|---------|-----------|
| docked flag | `Bool` | the screen's open state — 026's docked state as one bit | set exactly when the docked state names a body |
| docked body name | `String` (shared value) | the docked body's display name | copied by reference from 024's loaded data; build/compare allocate nothing (research R2) |
| docked body kind | 024's kind enum (or the dockable subset) | the docked body's kind | planet or station only, never a star |

Fields removed with 025's verification screen (research R2/R6): the ship's speed and the hold's
rows and capacity — no reader remains for them on the docked screen; the hold returns as market
data in specs/028. The channel's list cap (16 rows, specs/025 FR-002) is unaffected — these fields
carry no lists.

**Publish behaviour** (all inherited, specs/025 FR-003–FR-006): change-driven — an equal snapshot
is never published; data-field publishes at least 1.0 s apart; the docked flag's change publishes
on the frame that applies it, ahead of the cadence. The dock/undock transition changes flag, name
and kind together, so one publish carries all three. Steady state while docked: the ship is at
rest, the body cannot change, so nothing publishes at all — the 0.0 ms figure is structural
(research R2, spec FR-008).

## The screen model's docked-screen properties (extended in place — specs/025's model)

Per-field stored properties on 025's `@MainActor` `@Observable` screen model (specs/025 FR-007):
`isDocked: Bool`, `dockedBodyName: String?`, `dockedBodyKind` (kind or absent). Applying a
published snapshot writes only the changed properties (specs/025's per-field rule); SwiftUI shows
and hides the screen only from `isDocked`, which only a snapshot sets. The model stays owned by
the platform layer's surface host, one instance per surface — no singleton (001 FR-015).

## The docked screen (new, platform layer)

A SwiftUI view, source only in `Sources/SwiftSkyPlatform/Screens/` (001 FR-007a). Inputs: the
screen model (read-only) and the intent poster (the same main-thread event path `MoveOrderRequest`
uses, `GameSurfaceView.swift:109`). Derived values (pure, headless-testable):

| Derivation | Rule | Spec |
|------------|------|------|
| screen visible | ⇔ model `isDocked` | FR-002 |
| title text | the localized "Docked at %@" format with the name; the localized "Docked" alone if the name is empty or absent | FR-004 |
| Trade offered | ⇔ `dockedBodyKind == station` | FR-006, research R3 (specs/028's delegated decision) |
| Leave offered | ⇔ the screen is visible (structurally: the view exists only then) | FR-005 |

No other state, no timers, no direct reads of the simulation, the loop or the renderer (FR-007).

## The intents (one reused, one new — `SurfaceEvent` cases)

| Case | Payload | Poster | State effect when applied at the frame-boundary drain |
|------|---------|--------|------------------------------------------------------|
| `leave` (specs/025 FR-010, existing) | none | the Leave action | the logic layer's undock operation (specs/026 FR-009): ship placed on the docked ray outside the radius at exact rest, docked state cleared, no order created; a second application while undocked is the no-op 026 FR-009 defines (research R5) |
| `openMarketRequested` (new, bare — research R4) | none | the Trade action | none in this feature — a logged no-op at the drain; specs/028's tasks replace the no-op with the market-open state transition (specs/028 FR-012) |

Both ride the loop's one existing event queue, applied at a frame boundary in queue order
(001 FR-031); posting allocates on the posting thread, never on the frame loop's (specs/025
FR-010). In Debug and instrumented Release builds every applied intent writes one log line in the
existing subsystem and category, outside the counted stretch (specs/025 FR-010).

## The debug launch arguments (re-pointed, instrumented builds only — specs/025 FR-012)

| Argument | Effect | Invariant |
|----------|--------|-----------|
| `--debug-docked` | the simulation **starts** docked: the docked-state transition applied at the dockable body nearest the ship's launch position, bypassing only the docking condition, never the channel; the real docked screen then behaves exactly as a real docking's (spec FR-011, research R6) | parsed where the existing debug arguments are parsed; exists only in instrumented builds (019) |
| `--debug-docked-quiet` | the screen shown with publishing suppressed — the A/B measurement aid (SKY-91's method, specs/025 FR-012) | unchanged in meaning; instrumented builds only |

Neither exists in Debug-check or plain Release builds' behaviour surface: the arguments, their
parsing and the debug initial condition compile under the instrumentation conditional, like every
debug launch argument (CLAUDE.md; 023 FR-009's pattern).

## State transitions

```text
flying ──dock (specs/026 FR-007: inside radius, ≤ docking speed)──▶ docked ──┐
   ▲                                                                       │
   └──undock (specs/026 FR-009: ray placement, exact rest)◀── leave intent ─┘
                                          (specs/025 FR-009 ◀ composed, research R5)

screen:  hidden ◀── isDocked = false ──┤ published snapshot, on the applying frame (specs/025 FR-005)
        shown  ◀── isDocked = true  ──┘ (dock transition; the screen appears, assistive focus moves to the title)
```

The screen has no transition of its own: every arrow above is the logic layer's or the channel's;
the view exists exactly when the model says docked (FR-002, research R1).
