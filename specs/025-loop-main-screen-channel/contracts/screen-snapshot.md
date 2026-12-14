# Contract: The Screen Snapshot and the Publish Channel

The loop → main half of the mechanism (spec FR-001 – FR-007): the snapshot value, the publish
decision, and where publishing sits in the frame. C1–C10. Evidence and alternatives: research
[R1–R5](../research.md).

## The value

- **C1 — Shape**: `ScreenSnapshot` is a `Sendable`, `Equatable` value of three fields: the screen's
  open state (`Bool`), the ship's current speed (`Double`, world units per second), and the cargo
  hold (`CargoHold`: capacity, commodity count, per-slot tons). Compiler-checked `Sendable`
  (001 FR-030); a copy, never an alias into the loop's state (FR-001).
- **C2 — Sources, read-only**: built from the frame's final simulation state — the latest tick after
  step 4's advance, never the drawn, interpolated pose (FR-001). The loop's only UI-facing storage
  beyond the state itself is the channel's `lastPublished` (FR-001).
- **C3 — Heap-free, cap and omission**: building and comparing the snapshot allocates nothing; the
  hold's `InlineArray<16, Int>` storage is the bounded row carrier, and its slot validity
  (`0..<commodityCount`) is the omission rule — at most 16 rows, slots past the count are not rows
  (FR-002). Equality is exact, field by field; no tolerances (data-model §1).

## The publish decision (the channel, a pure value on the loop thread)

- **C4 — Change-driven**: a candidate equal to `lastPublished` is never published. With the screen
  closed and the last published snapshot closed, and with the screen open and the data unchanged,
  the channel is silent — zero publishes in steady state (FR-003).
- **C5 — Closed screens are not watched in detail**: while the state and the last published snapshot
  both say closed, the check is one `Bool` compare and no candidate is built; the full snapshot is
  built only while a screen is open on either side. A closed screen's data is never published — no
  consumer exists (research R4; 028's no-consumer rule).
- **C6 — Prompt open/close**: a change in the open state publishes on the frame that applies it,
  ahead of the cadence — user- or simulation-caused, never idle (FR-005, decided 2026-12-14). This
  covers the launch edge case: a screen opened at launch publishes on the first frame, screen open
  even if that frame is skipped or not renderable.
- **C7 — Data cadence**: a publish carrying changed *data* fields (speed, hold) happens only when
  the frame's timestamp is at least `publishInterval` — the named constant, 1.0 s, from SKY-91's
  "1 Hz or lower" — after the previous publish's timestamp. The clock is the frame's existing
  step-3 timestamp, read once per frame (001 FR-033); frames that never reach step 3 cannot fire a
  cadence tick but still prompt-publish open-state changes (C6). No live tick counter or scheduled
  value exists anywhere downstream (FR-004).
- **C8 — Cadence interplay**: every publish, prompt or cadenced, becomes the new cadence anchor; an
  open-state publish therefore also postpones the next data publish by the full interval.

## The hop

- **C9 — One hop per publish, ordered**: a publish crosses as one unstructured `Task { @MainActor }`
  hop carrying the snapshot and a monotonic `UInt64` sequence number owned by the channel; the model
  drops any sequence it has already met or passed (FR-005's publish ordering; research R5). Snapshots
  publish at most at the C7 rate plus the rare C6 prompt — never per frame.
- **C10 — Outside the counted stretch**: the check and any hop run in the frame callback *after*
  `sky_alloc_frame_end()` — beside `writePendingLogLines()` (Sources/SwiftSkyPlatform/FrameLoop.swift:379–380) —
  on every frame regardless of outcome, so no publish's allocations are counted against the draw path
  (011 FR-001, FR-002) and frames without input still report `allocs=0` (FR-006, SC-003). The
  per-frame check itself allocates nothing (C3, C5).
