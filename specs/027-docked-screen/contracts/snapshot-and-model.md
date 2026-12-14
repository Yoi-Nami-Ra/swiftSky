# Contract: The Docked Screen's Snapshot Fields and Model

**Feature**: `027-docked-screen` | **Spec**: [spec.md](../spec.md) | **Research**: R2, R6

This feature extends specs/025's snapshot and screen model **in place** with the docked screen's
fields. The channel's machinery — build, compare, publish decision, cadence, per-field model
application, the publish hop outside the counted stretch — is 025's tested contract and is not
touched (specs/025 FR-001–FR-007). This contract states only what changes and what the fields
guarantee. Shapes are in [../data-model.md](../data-model.md).

## The snapshot fields (additive; 025's `Equatable`, `Sendable` snapshot)

| # | Given | Then |
|---|-------|------|
| S1 | the docked state naming a body | the snapshot carries: docked = true, the body's display name (024's validated data), and the body's kind |
| S2 | no docked state | the snapshot carries docked = false with no name and no kind |
| S3 | building and comparing the snapshot, any state | no heap allocation: the name is a shared string value (copy-on-write retain, not a malloc), the kind a case value — 025 FR-002's rule holds with the new fields (research R2) |
| S4 | a docked screen's data unchanged since the last publish | nothing publishes — the ship is exactly at rest while docked (specs/026 FR-007) and the body cannot change without an undock, so steady state is structurally silent (spec FR-007/FR-008) |
| S5 | a dock or undock transition applied at the drain | the flag, name and kind change together, and the publish carrying them happens **on the applying frame**, ahead of the 1.0 s data cadence (specs/025 FR-005; spec FR-002) — the screen opens and closes within the channel's change latency, never waiting a cadence period |
| S6 | a snapshot equal to the last published one | never published (specs/025 FR-003) — a dock followed by an undock within one interval coalesces per the channel's rules; the screen never stays open on a stale docked flag past the next publish (spec Edge Cases) |

## The model properties (additive; 025's `@MainActor` `@Observable` model)

One stored property per field — `isDocked`, `dockedBodyName`, `dockedBodyKind` — owned by the
platform layer's surface host, one instance per surface (specs/025 FR-007; 001 FR-015).

| # | Given | Then |
|---|-------|------|
| M1 | a published snapshot whose docked flag differs | only `isDocked` is written; the view hierarchy follows it and nothing else re-renders (specs/025 FR-007; spec FR-002) |
| M2 | a published snapshot whose name or kind differs but flag does not | only that property is written — per-field granularity holds for the new fields (spec FR-007) |
| M3 | any code other than a published snapshot | cannot set the properties: the model is the screen's only source, and nothing on the main thread decides docked state (specs/025 FR-008; spec FR-002) |

## What retires with 025's verification screen (research R2, R6)

The speed and hold rows/capacity fields 025's verification screen showed are removed together
with that screen: the snapshot carries what an open screen shows (specs/025 FR-001, Assumptions;
specs/028's "closed means nothing is published for it" principle), and no reader remains. The
channel machinery and its headless tests are unchanged; the hold returns as specs/028's market
snapshot fields. `--debug-docked` is re-pointed at this screen (see
[intents-and-verification.md](./intents-and-verification.md)).
