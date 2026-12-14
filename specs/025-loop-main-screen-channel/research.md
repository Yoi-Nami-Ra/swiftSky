# Research: Loop-to-Main Screen Channel

Phase 0 decision record for [spec.md](./spec.md). Each entry names the decision, the rationale, and
the alternatives considered, with the file and line evidence it was read from. No research agents
were dispatched in this environment; every citation below was read directly in this session.

## R1 — Where the publish sits in the frame callback

**Decision**: The publish check runs in `metalDisplayLink(needsUpdate:)` *after* the counted stretch
has closed — after `sky_alloc_frame_end()` and `writePendingLogLines()` — on every frame callback,
regardless of the frame's outcome.

**Rationale**: The counted stretch brackets exactly steps 1–5 of `drawFrame`
(Sources/SwiftSkyPlatform/FrameLoop.swift:370–380: `sky_alloc_frame_begin()`, `drawFrame`,
`sky_alloc_frame_end()`, then `writePendingLogLines()` — step 6, instrumentation, already sits
outside it). FR-006 places the hop outside that stretch, so the check joins step 6's side of the
bracket. Running it unconditionally (not only on presented frames) matters: events apply at step 1
*before* the step-2 renderability guard (FrameLoop.swift:404–409), so a leave applied on a
notRenderable frame — a zero-area surface, a hidden window's last drain — must still publish its
closed state on that frame (FR-005), and the launch edge case (screen open at launch on the first
frame) holds even if the first frame is skipped.

**Alternatives considered**: inside `drawFrame` as a step (rejected: it would sit inside the counted
stretch and count the hop's allocations against the frame — exactly what FR-006 forbids); publishing
from the intent's application site directly (rejected: two publish sites, and the open *state*
changes by more than intents — the initial condition opens it with no event at all).

## R2 — What the snapshot is: three fields, the hold embedded, nothing new invented

**Decision**: `ScreenSnapshot` is a small `Sendable`, `Equatable` struct of three fields: the
screen's open state (`Bool`), the ship's current speed (`Double`, the magnitude of
`state.ship.velocity`), and the cargo hold (`CargoHold` itself — capacity, commodity count, per-slot
tons).

**Rationale**: The hold is *already* the bounded, heap-free value FR-002 asks the snapshot's rows to
be: `CargoHold` stores its amounts in an `InlineArray<16, Int>` (Sources/SwiftSkySimulation/CargoHold.swift:36),
is `Sendable` (it rides inside the `Sendable` `SimulationState`), and is `Equatable` by capacity,
count and every slot (CargoHold.swift:84). Embedding it gives the 16-row cap, the overflow rule
(slots past `commodityCount` are simply not valid), and allocation-free building in one move; a new
row type would duplicate a value that exists and is tested. The whole snapshot is a stack value of
roughly 150 bytes — building and comparing it allocates nothing (FR-002). It is built from the
frame's final state — the callback's `state` after step 4's advance — which is the latest tick, never
the drawn, interpolated pose (FR-001, 015's precedent for reading the latest tick for on-screen
information).

**Alternatives considered**: rows of `(id, tons)` pairs in a new inline array (rejected: a second
copy of `CargoHold`'s shape); rows carrying commodity names as `String` (rejected: a `String` is
heap storage — it would break FR-002's no-heap rule; names are resolved on the main side, R9).

## R3 — The cadence clock: reuse the frame's one timestamp

**Decision**: The cadence compares against the frame's existing clock value — `update.targetTimestamp`
as read once at step 3 (FrameLoop.swift:419, `let now = update.targetTimestamp`) — stored by the
channel when a data publish happens. The constant is 1.0 s, a named `Sendable`-free constant taken
from SKY-91's "1 Hz or lower" (`.tickets/91.yaml:52–61`).

**Rationale**: 001 FR-033 reads the clock exactly once per frame; a second `CACurrentMediaTime()`
for the channel would be a second clock read in the callback. On frames that never reach step 3
(notRenderable — the step-2 guard returns first) there is no fresh timestamp; those frames still
prompt-publish open-state changes (no clock needed, R1) and simply cannot fire a cadence tick, which
is correct: nothing is being drawn, and the next renderable frame resumes the cadence.

**Alternatives considered**: counting frames like the POC's 60-frame interval (rejected: the frame
budget is learned, not fixed at 60 Hz — 016; a frame count is the wrong unit for "1 Hz or lower");
`DispatchTime`/`Date` per check (rejected: a second clock source, and `Date` allocates through
`Foundation`).

## R4 — Change-driven, and the closed screen skips the data fields entirely

**Decision**: The channel keeps the last published snapshot and compares candidates against it. While
the screen is closed on both sides — the state says closed and the last published snapshot says
closed — the check is a single `Bool` compare and builds nothing. The full snapshot (open state plus
speed plus hold) is built and compared only while the screen is open on either side.

**Rationale**: FR-003 makes the channel silent in steady state; 028's settled clarification makes it
explicit for the *market's* snapshot — "the snapshot exists only while the market screen is open;
closed means nothing is published for it… a snapshot with no consumer is work for nothing"
(specs/028-station-market/spec.md:126–128) — and the same reasoning is structural here: a flying ship
with the screen closed changes speed every tick, so a full-snapshot compare while closed would
publish at 1 Hz into a model nobody reads. Skipping the build while closed keeps even that waste
off the loop thread and makes "closed ⇒ silent" a fact rather than a coincidence.

**Alternatives considered**: always building the full candidate (rejected: publishes with no
consumer while flying closed — the exact idle cost SKY-91's change-driven rule exists to remove);
publishing the open state on a schedule while closed to detect openings (rejected: openings are
seen on the very frame they apply — the state flip is the change, FR-005).

## R5 — The hop and ordering: one `Task { @MainActor }` per publish, guarded by a sequence number

**Decision**: A publish hops as `Task { @MainActor in model.apply(snapshot, sequence: n) }` — one
unstructured task per publish, at most one per second on a data change plus the rare open-state
publish. Each publish carries a monotonically increasing `UInt64` sequence number owned by the
channel; the model stores the highest sequence it has applied and silently drops any snapshot whose
sequence is not higher.

**Rationale**: The POC's hop is the mechanism (poc/ui-approach-swiftui at 18e52a9,
`Task { @MainActor in DockedPOCModel.shared.consume(snapshot) }`), and FR-006 already accepts its
allocation outside the counted stretch. But unstructured `Task`s enqueued from the loop thread have
**no FIFO guarantee** against each other — two publishes close together (an open-state publish and
the next cadence tick) could apply out of order, leaving a stale snapshot installed until the next
change. FR-005's "a published snapshot MUST never be overwritten by an older one" is exactly this;
a four-line sequence guard makes it a structural fact, and the guard itself is pure and
headless-testable.

**Alternatives considered**: an `AsyncStream`/actor mailbox between loop and model (rejected: a
second channel with its own buffering machinery to keep drained, for a rate of ≤1 Hz — Principle V);
hopping only from the main thread via `MainActor.run` (rejected: same non-FIFO ordering, no fix);
serialising publishes through the model's own queue (rejected: the model would need a lock or actor
indirection where a monotonic counter suffices).

## R6 — The model: created once in `buildSetup`, held by the loop, applied per field

**Decision**: `ScreenModel` is a `@MainActor @Observable final class` with one stored property per
snapshot field (`isOpen`, `shipSpeed`, `holdCapacity`, `holdTons`), created once in
`GameSurfaceView.buildSetup()` and carried on `Setup`; `LoopHost` passes it to `FrameLoop` at
construction, and the SwiftUI side reads it from the same `Setup`. `apply(_:sequence:)` compares each
field with the incoming snapshot and writes only the fields that differ.

**Rationale**: `buildSetup()` is already the one-time, `@MainActor` construction site for everything
device-shaped (GameSurfaceView.swift:70–89, `Setup` with `device` and `renderer`; the `@MainActor`
`lazy var setup` at GameSurfaceView.swift:100–102), and it already loads `CommodityList` once on the
main thread for the overlay's names (GameSurfaceView.swift:176–181) — the model joins the same
one-time site. A `@MainActor`-isolated class reference is `Sendable` by isolation, so handing it to
`FrameLoop` satisfies 001 FR-030's compiler-checked crossing; the loop stores it and never touches
its properties off the main actor. Per-field compare-then-write is what makes FR-007's "unchanged
fields re-render nothing" literal: the `@Observable` macro's tracked properties fire only on actual
assignment. The initial state is closed (FR-007); the one exception is the quiet measurement mode
(R10).

**Alternatives considered**: the POC's `static let shared` singleton (rejected: 001 FR-015, and the
spec's Clarifications already reject it); an `EnvironmentObject`/`@Environment` injection (rejected:
the model's lifetime is the surface host's, not the SwiftUI environment's, and the loop needs it
before any view exists); observing `ScreenSnapshot` as one `@Observable` property (rejected: one
property means every publish re-renders every consumer — SKY-91's per-field granularity is the whole
point).

## R7 — Screen state in the logic layer: a `Bool` with a 026-shaped seam

**Decision**: `SimulationState` gains `public var screenOpen: Bool` (default `false`), an
`init(tickCount:ship:screenOpen:)` entry point for the initial condition, and a `mutating func
closeScreen()` that sets it to `false` (idempotent: closed stays closed, FR-009). `StateBits` gains
the field so whole-state bit-for-bit comparisons keep covering it
(Tests/SwiftSkySimulationTests/StateBits.swift:8–10).

**Rationale**: The ticket and FR-008 put the screen state in the logic layer; `setOrder(to:)` is the
precedent for an intent's state transition living on the type that owns the state
(Sources/SwiftSkySimulation/SimulationState.swift:54). A `Bool` is the whole 025 contract — open or
closed — and the sibling that makes it richer is explicit that it extends, not replaces, this seam:
026's docked state is "the body the ship is docked at, or none… the fact SKY-92's snapshot will
publish" (specs/026-dock-order/spec.md:382), so 026 will widen `screenOpen` into the docked state
and the snapshot's open field keeps publishing its "is docked" — a named boundary, not a design
change here. The initial condition (launch open under `--debug-docked`) is a logic-layer
constructor parameter; the platform only *chooses* it in instrumented builds (FR-012), it never
writes the state outside the constructor and the drain.

**Alternatives considered**: an enum `ScreenState { closed, open }` (rejected: two cases encoding
one bit — Principle V); storing the state in `FrameLoop` (rejected: the ticket names it the thing
not to do); adding the docked-at-body shape now (rejected: 026's scope, not ours).

## R8 — The intent: a bare `SurfaceEvent` case, applied at the drain, logged after the stretch

**Decision**: `SurfaceEvent` gains `case screenLeaveRequested` — a bare case, no payload (FR-010) —
beside `moveOrderRequested` (Sources/SwiftSkyPlatform/SurfaceEvent.swift:43). It is applied in
`applyPendingEvents`'s drain by calling `state.closeScreen()`; in Debug and instrumented Release
builds the drain *notes* an intent log line and `writePendingLogLines()` writes it after the counted
stretch, exactly as `OrderLogLine` does (Sources/SwiftSkyPlatform/OrderLogLine.swift:4–8; the
pending-lines machinery at FrameLoop.swift:91–97 and 325–333). Posting happens from the main thread
through the same sink the taps use — the `attach` closure's `(SurfaceEvent) -> Void`
(Sources/SwiftSkyPlatform/MetalSurfaceRepresentable.swift:22–27) — so the one queue, its drain and
its ordering (001 FR-031, 008 FR-005) are reused, not duplicated.

**Rationale**: `MoveOrderRequest`'s path is the precedent the spec names (008): posted as a case,
applied at a frame boundary, in queue order, allocation-accounted as an event frame's (011 FR-004).
Writing the log line inside the stretch would count `Logger`'s ~23 allocations against the frame
(011 check 10's finding), so the note-here-write-after shape is mandatory, not stylistic.

**Alternatives considered**: a payload struct even for leave (rejected: FR-010 and the
Clarifications settled bare); applying the intent on the main thread where it is posted (rejected:
state mutation off the frame boundary — Principle I); a second queue for intents (rejected: the
ticket says "through the loop's existing event queue").

## R9 — The verification screen, its names, and its two arguments

**Decision**: The verification screen is `Sources/SwiftSkyPlatform/Screens/VerificationScreen.swift`,
compiled only under `SWIFTSKY_INSTRUMENTATION`, reading the model's fields and nothing else: a title,
the ship's speed (the changing field, FR-013), the hold's rows and capacity (the static fields),
and a Leave control that posts `screenLeaveRequested`. Commodity names for the rows come from
`CommodityList`, loaded once on the main thread in `buildSetup()` — the existing overlay names path
(GameSurfaceView.swift:176–181) — keyed by the slot index the snapshot's hold carries. Two arguments
join the existing debug set, parsed in `buildSetup` beside `DebugWorldGridOption`
(GameSurfaceView.swift:187, 353): `--debug-docked` (the simulation starts with `screenOpen = true`,
via the `FrameLoop` construction parameter, R7) and `--debug-docked-quiet` (the same initial
condition, plus the channel fully suppressed). Every user-facing string goes through the catalog:
a key in `Localizable.xcstrings` and a member in `UserFacingText` with no `defaultValue`
(Sources/SwiftSkyPlatform/UserFacingText.swift:4–8, SKY-15).

**Rationale**: 001 FR-007a fixes the screen's source location; 023's `--debug-world-grid` fixes the
argument pattern (an `Equatable` option struct, parsed in `buildSetup`, existing only under
`SWIFTSKY_INSTRUMENTATION`); the strings rule is project-wide. The quiet argument is the A/B handle
SKY-91 used (`.tickets/91.yaml:30–33`) and FR-012 requires: screen present, channel off, so the
screen's cost is measured apart from the publishing's.

**Alternatives considered**: showing real names by embedding `String`s in the snapshot (rejected:
R2 — heap); a third argument to close the screen from the launcher (rejected: Leave is the close
path and it already exists).

## R10 — Quiet mode: the one exception to "only a published snapshot sets the open state"

**Decision**: In `--debug-docked-quiet` the channel publishes nothing at all, and the model is
*created* with `isOpen = true` — matching the same initial condition the argument gives the
simulation. This is the single, instrumented-builds-only exception to FR-007's "which only a
published snapshot sets": the initial value still comes from the logic layer's initial condition, not
from SwiftUI, but it travels at construction rather than through a publish.

**Rationale**: A suppressed channel cannot carry the opening, yet FR-012 requires the screen to be
shown — the mode exists precisely to measure the screen with the channel off, so the opening must
arrive without the channel. Normal mode (`--debug-docked` alone) is untouched: the model starts
closed, the first frame's open-state change publishes on that frame (FR-005, the launch edge case),
and the screen appears within a frame or two of launch.

**Alternatives considered**: letting the open-state publish through in quiet mode and suppressing
only data publishes (rejected: the mode's purpose is "publish off"; SKY-91's A/B measured exactly
publishing-suppressed); starting every mode's model open (rejected: it would mask the launch-edge
behaviour FR-005 exists to guarantee).

## R11 — Hiding the surface from VoiceOver, driven per platform

**Decision**: While the model says open, the platform view is hidden from assistive technology:
`accessibilityElementsHidden = true` on the `UIView` (iOS) and
`setAccessibilityElementsHidden(true)` on the `NSView` (macOS), set from the representable's
`updateUIView`/`updateNSView` with the model's open state as input — the representable is the one
file that already spans both platforms with a thin `#if os` split
(Sources/SwiftSkyPlatform/MetalSurfaceRepresentable.swift:40–50). The view being hidden is
`MetalSurfaceView`, which today is the accessibility element with the label and the
`.allowsDirectInteraction` trait (Sources/SwiftSkyPlatform/MetalSurfaceView.swift:83–87). The
mapping — open → hidden, closed → shown — is a pure value in the platform layer, tested headlessly
(FR-014). `GameSurfaceView.body` reads *only* the model's `isOpen`, so the `@Observable` per-field
granularity means data publishes never re-evaluate the surface host — only an open or close does.

**Rationale**: FR-014 names the mechanisms and the representable level; both platforms expose the
same concept under those exact spellings, and the update path is driven by SwiftUI re-evaluating on
the open-state change only (R6's per-field granularity makes that cheap). The screen sits over the
surface in the z-order (027's FR-001 makes the real one an opaque cover; the verification screen
takes input before the surface can), so hiding the surface's accessibility is what keeps
VoiceOver's reach correct.

**Alternatives considered**: hiding from `GameSurfaceView` by removing the surface from the
accessibility tree at the SwiftUI level (rejected: the surface is a representable-hosted platform
view; its accessibility configuration belongs at the same level); an `UIAccessibility.post`
announcement on open (rejected: 027's focus-move requirement is its feature's scope, not the
channel's).

## R12 — What this plan deliberately does not build

**Decision**: No per-screen framework, no registry, no generic snapshot protocol: one concrete
snapshot, one model, one channel, one intent case, one screen. The market (028) adds its own
snapshot ("a snapshot of the wallet, the hold and the docked station's prices… only while the market
screen is open", specs/028-station-market/spec.md:408–411) and its own intents by following this
pattern; the docked screen (027) adds its fields to the snapshot and its `undock`/`open-market`
cases the same way. No debug-overlay line for the screen state; no HUD; nothing in the rendering
layer changes at all.

**Rationale**: Principle V. The mechanism is "build the general mechanism once" in the ticket's
sense — one working pattern with tests — not an abstraction over screens nobody has shipped. 027's
spec already commits to reading "SKY-92's channel… described here by their behaviour; where
specs/025's eventual wording differs, its wording wins" (specs/027-docked-screen/spec.md, last
Assumption), so the pattern's stability is the contract the bundle relies on.

**Alternatives considered**: a `Screen` protocol with per-screen snapshot associated types
(rejected: two consumers exist, one unbuilt — speculative); publishing one combined snapshot for
all future screens (rejected: 028 requires the market's snapshot to exist only while the market is
open, which a combined value cannot express).
