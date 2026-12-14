# Contract: The Docked Screen's Intents and Verification Arguments

**Feature**: `027-docked-screen` | **Spec**: [spec.md](../spec.md) | **Research**: R4, R5, R6

Both intents are `SurfaceEvent` cases riding the loop's **one existing** event queue, posted from
the main thread, applied at a frame boundary in queue order (001 FR-031; specs/025 FR-010). The
intent values are platform-owned, as `MoveOrderRequest` is; their state effects are logic-layer
transitions. Shapes are in [../data-model.md](../data-model.md).

## `leave` (existing case, specs/025 FR-010 — wired by this feature)

| # | Given | Then |
|---|-------|------|
| L1 | the screen open and Leave activated | one `leave` event is enqueued from the main thread through the host's event path (`GameSurfaceView.swift:109`); posting allocates on the posting thread, never on the frame loop's |
| L2 | `leave` applied while docked at a body | the logic layer performs specs/026 FR-009's undock — ship placed on the docked ray at radius + 1 unit, exact rest, heading unchanged, docked state cleared, no order created — and the frame that applied it publishes the cleared state, which is the only thing that closes the screen (spec FR-005, FR-002; research R5) |
| L3 | `leave` applied while not docked (a racing or repeated press) | no change, per 026 FR-009's not-docked no-op — one undock per docking (spec FR-005, FR-008's idempotence) |
| L4 | `leave` applied while an undock from another cause has already landed | the screen is already closed by that cause's publish — the rule is the state, not the button (spec FR-002, Story 2-4) |
| L5 | Debug or instrumented Release builds | the applied intent writes one log line in the existing subsystem and category (`com.swiftsky.app`, `frame`), outside the counted stretch, beside the docked/undock lines specs/026 FR-013 defines (specs/025 FR-010) |

## `openMarketRequested` (new bare case — the seam specs/028 answers)

| # | Given | Then |
|---|-------|------|
| T1 | Trade activated while docked at a station | one `openMarketRequested` event is enqueued; the action does nothing else — the market opens only through the state transition specs/028 defines, never by direct presentation (spec FR-006; specs/028 FR-012) |
| T2 | `openMarketRequested` applied in this feature (specs/028's tasks not yet landed) | a logged no-op: the drain handles the case, writes the L5 log line, changes no state — the press is wired end-to-end and becomes the market's opening handshake the moment specs/028 fills the apply (spec FR-006, decided by the user 2026-12-14; research R4) |
| T3 | the case, forever | carries no payload: the docked state already names the station; a later feature adds data only when an intent has data to deliver (specs/025 FR-010's rule) |
| T4 | later entries (outfitter, mission board) | arrive as their own cases through the same queue, plugging in beside Trade without changing this screen's contracts (spec FR-006) |

## The verification launch arguments (instrumented builds only, specs/025 FR-012)

| # | Given | Then |
|---|-------|------|
| D1 | an instrumented build launched with `--debug-docked` | the simulation **starts** docked: the docked-state transition applied at the dockable body nearest the ship's launch position, bypassing only specs/026's docking condition, never the channel — after which the screen, its data and its intents behave exactly as a real docking's, including the open-state publish on the first frame (spec FR-011; research R6) |
| D2 | an instrumented build launched with `--debug-docked-quiet` | the screen is shown with publishing suppressed — the A/B measurement aid, unchanged in meaning from specs/025 FR-012 (SKY-91's method) |
| D3 | any non-instrumented build, or an instrumented build without the arguments | neither the arguments nor their behaviour exists: parsing, initial condition and quiet mode compile under the instrumentation conditional, parsed where the existing debug launch arguments are parsed (the `DebugShipOptions`/`DebugCargoOption` precedent, `GameSurfaceView.swift:287`, `:314`; 019's build is the only carrier) |
| D4 | 025's verification screen | retired when this feature's screen lands: `--debug-docked` points at the real screen, never a second one (spec FR-011; research R6) |

## Tests (headless, no GPU, no running app — SC-004)

- The derivations: Trade offered ⇔ kind == station; title format and fallback; visible ⇔
  `isDocked` (model application, per-field writes) — platform tests on pure values.
- The composed transition: docked at a body → apply `leave` → 026 FR-009's postconditions and a
  closed screen state; `leave` while undocked → no change — simulation tests beside 026's.
- `openMarketRequested`: the case posts and applies as a no-op with the state unchanged (until
  specs/028 replaces T2).
- The arguments: `--debug-docked` docks at the nearest dockable body from the launch position
  (both a planet-at-origin and a station-nearer crafted system); quiet mode suppresses publishes;
  neither exists without the instrumentation conditional — platform tests, the
  `DebugWorldGridOption` precedent (specs/023 quickstart check 9).
