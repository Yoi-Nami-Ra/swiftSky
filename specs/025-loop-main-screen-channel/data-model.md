# Data Model: Loop-to-Main Screen Channel

Phase 1 design for [spec.md](./spec.md). Entities, fields, invariants and transitions; the
interface contracts they imply are in [contracts/](./contracts/), cross-referenced as C-numbers.
Every value below is headless-testable unless a line says otherwise.

## 1. ScreenSnapshot — what one publish carries

A small `Sendable`, `Equatable` value, built and compared without heap allocation (FR-001, FR-002,
contract [C1–C6](./contracts/screen-snapshot.md)).

| Field | Type | Meaning | Source (read-only) |
|-------|------|---------|-------------------|
| `screenOpen` | `Bool` | whether the screen is open — the logic layer's screen state | `state.screenOpen` |
| `shipSpeed` | `Double` | the ship's current speed in world units per second — the changing field | `magnitude of state.ship.velocity` |
| `hold` | `CargoHold` | capacity, commodity count and per-slot tons — the static fields | `state.ship.hold` (022) |

Invariants:

- **Heap-free**: `CargoHold` stores its slots in `InlineArray<16, Int>` (Sources/SwiftSkySimulation/CargoHold.swift:36),
  so the whole snapshot is a stack value; building and comparing it allocate nothing (FR-002).
- **Row cap 16**: the hold's own `maxCommodities` (16) *is* the cap; slots past `commodityCount`
  are not valid rows — the omission rule FR-002 asks for is the hold's existing slot validity.
- **A copy, never an alias**: no reference into the loop's state crosses; the snapshot is a value.
- **Latest tick, not drawn pose**: built from the frame's final `state` (after step 4's advance),
  never the blended pose (FR-001, 015's precedent).
- **Equatable exactly**: bit-for-bit field equality decides "changed" (FR-003); no tolerance — a
  1-ulp speed difference is a change, and the cadence (C7) alone bounds the publish rate.

Lifecycle: built per candidate check (only while a screen is open on either side, C5), compared
against the last published snapshot, published only when different. Nothing stores it beyond the
channel's `lastPublished` and the model's applied fields.

## 2. ScreenChannel — the publish decision, a pure value on the loop thread

The loop-thread state that decides whether a frame publishes, shaped like `DisplayIntervalLearner`
(016): a plain value, fed once per frame, headless-testable (contracts
[C4–C10](./contracts/screen-snapshot.md)).

| Field | Type | Meaning |
|-------|------|---------|
| `lastPublished` | `ScreenSnapshot?` | the last snapshot handed to the main thread; `nil` before the first publish |
| `lastDataPublishClock` | `Double?` | the frame timestamp of the last publish that carried data — the cadence anchor (R3) |
| `sequence` | `UInt64` | the monotonic publish counter, handed to the model with each snapshot (R5) |
| `suppressed` | `Bool` | the quiet measurement mode: never publish (FR-012, R10) |

State machine (one transition per frame callback, after the counted stretch, R1):

1. **Both closed** (`state.screenOpen == false` and `lastPublished?.screenOpen != true`): a single
   `Bool` compare; no candidate built, nothing published — the no-consumer rule (C5, FR-003).
2. **Open on either side**: build the full candidate snapshot (§1).
   - Open state differs from `lastPublished` → **publish now** (FR-005, the prompt rule).
   - Only data fields differ → publish only if the frame's timestamp is at least
     `publishInterval` (1.0 s, the named constant) after `lastDataPublishClock` (C7, FR-004).
   - Candidate equals `lastPublished` → publish nothing (C4, FR-003).
3. **Publish**: `sequence += 1`, `lastPublished = candidate`, `lastDataPublishClock = now`, hop
   `Task { @MainActor in model.apply(candidate, sequence: sequence) }` (C9, R5) — the hop's
   allocations are outside the frame's counted stretch (C10, FR-006).

## 3. ScreenModel — the main-thread landing, per-field

A `@MainActor @Observable final class`, one stored property per snapshot field, owned by the
platform layer's surface host (contracts [C11–C16](./contracts/screen-model.md)).

| Property | Type | Set by |
|----------|------|--------|
| `isOpen` | `Bool` | `apply` only (the single exception: created open in quiet mode, R10) |
| `shipSpeed` | `Double` | `apply` only |
| `holdCapacity` | `Int` | `apply` only |
| `holdTons` | `InlineArray<16, Int>` — the snapshot's hold read out for the view, with `holdCommodityCount` naming the valid slots (0..<count are rows, the rest not) | `apply` only |
| `lastAppliedSequence` | `UInt64` | `apply` only, private |

Behaviour:

- `apply(_ snapshot: ScreenSnapshot, sequence: UInt64)` drops any sequence not greater than
  `lastAppliedSequence` (C14, FR-005's publish ordering) — then compares each field and writes only
  the ones that differ, so unchanged fields re-render nothing (C13, FR-007).
- Created once, in `GameSurfaceView.buildSetup()`, carried on `Setup`, handed to `FrameLoop` at
  construction (R6); `@MainActor` isolation makes the reference `Sendable` (001 FR-030).
- Initial state: everything closed/zero, except quiet mode creates `isOpen = true` (C15, R10).
- No other writer exists: SwiftUI reads; nothing on the main thread writes back except by posting
  intents (Principle I).

## 4. Screen state — `SimulationState.screenOpen`, the logic layer's fact

The single owner of whether a screen is up (FR-008; contracts
[C17–C20](./contracts/screen-intents.md)).

| Member | Kind | Rule |
|--------|------|------|
| `screenOpen: Bool` | stored, `public var`, default `false` | true while the screen is open ("docked or not") |
| `init(tickCount:ship:screenOpen:)` | constructor entry | the initial condition — how the logic layer opens the screen (025: launch open under `--debug-docked`, chosen only in instrumented builds) |
| `closeScreen()` | `mutating func` | open → closed; closed → no change (idempotent, FR-009); touches nothing else — not the ship, the order, the autopilot, the hold |

Transitions:

```text
closed --(initial condition / a later logic-layer decision, 026's docking)--> open
open   --(leave intent applied at the frame-boundary drain)--> closed
closed --(leave intent applied)--> closed   (no change, nothing published)
```

- `StateBits` gains the field, so whole-state bit-for-bit comparisons keep covering it
  (Tests/SwiftSkySimulationTests/StateBits.swift:8–10).
- **The 026 seam**: dock order (SKY-50) widens this into "the body the ship is docked at, or none"
  (specs/026-dock-order/spec.md:382); the snapshot's `screenOpen` then publishes its "is docked".
  025 ships the `Bool` and the transitions; 026 owns the widening.

## 5. SurfaceEvent.screenLeaveRequested — the first intent

A bare `SurfaceEvent` case, no payload (FR-010, contracts [C21–C26](./contracts/screen-intents.md)):

```text
main thread                       frame boundary (drain)
    Leave control ──post──> queue ──apply──> state.closeScreen() ──publish──> model.isOpen = false
```

- Posted through the existing queue and sink (008's `MoveOrderRequest` path, R8); queue order with
  any other event; applied at the frame boundary (001 FR-031).
- In Debug and instrumented Release builds the drain notes one log line
  (`ScreenIntentLogLine`, shaped like `OrderLogLine`, scalars only — Sources/SwiftSkyPlatform/OrderLogLine.swift:4–8)
  and `writePendingLogLines()` writes it after the counted stretch: `screen leave applied` under
  `com.swiftsky.app`, category `frame` (FR-010, SC-002).
- Frames that applied intents report under `eventallocs=` (011 FR-004); the hop's allocations stay
  outside the stretch either way (C10).

## 6. VerificationScreen — the instrumented-only proof

A SwiftUI management screen under 001 FR-007a, source in `Sources/SwiftSkyPlatform/Screens/`,
compiled only under `SWIFTSKY_INSTRUMENTATION` (FR-012, FR-013; contracts
[C27–C33](./contracts/verification-screen.md)):

- Title, ship speed (changing), hold rows and capacity (static), Leave control — data from the
  model only; commodity names resolved once from `CommodityList` (R9).
- Strings through the catalog (SKY-15); Dynamic Type, VoiceOver labels, contrast (Principle IV).
- Arguments: `--debug-docked` (simulation starts `screenOpen = true`), `--debug-docked-quiet`
  (same, plus channel suppressed and the model created open) — parsed beside
  `DebugWorldGridOption` (GameSurfaceView.swift:187, 353), absent from non-instrumented builds.

## 7. The accessibility mapping — open → hidden, a pure value

`surfaceHidden(screenOpen:) → Bool`: `true` while a screen is open, `false` otherwise (FR-014,
contract C30). Applied at the representable level: `accessibilityElementsHidden = true` on the
`UIView`, `setAccessibilityElementsHidden(true)` on the `NSView` (R11); the surface's 001 FR-009
label and traits are untouched, only its reachability toggles.

## Relationships

```text
SimulationState.screenOpen ──(candidate build, §2)──> ScreenSnapshot ──(hop, ≤1 Hz data / prompt open-close)──> ScreenModel ──> SwiftUI (screens, VoiceOver hiding)
        ▲                                                                                                                        │
        └──────────────────────(SurfaceEvent.screenLeaveRequested, the existing queue, frame boundary)───────────────────────────┘
```

One way in each direction (Principle I): state flows out as snapshot copies; intents flow back as
queue events; nothing on the main thread mutates simulation state.
