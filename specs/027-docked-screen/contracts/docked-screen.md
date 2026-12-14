# Contract: The Docked Screen

**Feature**: `027-docked-screen` | **Spec**: [spec.md](../spec.md) | **Research**: R1, R3, R7, R8

The docked screen is the first management screen under 001 FR-007a: a SwiftUI view over the Metal
surface whose visibility is a pure function of the published docked flag. Shapes are in
[../data-model.md](../data-model.md); the data it reads is in
[snapshot-and-model.md](./snapshot-and-model.md); the actions it posts are in
[intents-and-verification.md](./intents-and-verification.md).

## `DockedScreen` (SwiftUI view, `Sources/SwiftSkyPlatform/Screens/` only)

Presented by the surface host as a conditional opaque layer over the surface — never a modal
presentation (research R1). Inputs: the screen model (read-only) and the intent poster (the host's
main-thread event path). Content: one title, a Leave action, and a Trade entry offered only at a
station (research R3). Every string from the project's string catalog (SKY-15), via
`UserFacingText` members: `docked.title` ("Docked at %@"), `docked.titleFallback` ("Docked"),
`docked.leave`, `docked.trade`, and the accessibility labels.

### Guarantees

| # | Given | Then |
|---|-------|------|
| C1 | the model's `isDocked` false | the view is not in the hierarchy at all — no dismissal gesture or presentation state exists to bypass (FR-002, research R1) |
| C2 | the model's `isDocked` flips true | the layer appears over the surface, opaque, covering the whole scene: the world is not visible behind it and nothing shows through (FR-001, decided 2026-12-14) |
| C3 | the layer appearing | assistive focus moves to the title, so the open is announced rather than silent; the surface is hidden from VoiceOver for as long as the screen is open (FR-010, FR-003; the hidden flag itself is 025's mechanism, specs/025 FR-014) |
| C4 | the docked body's name from the snapshot | the title reads the localized "Docked at %@" format with that name; an empty or absent name falls back to the localized "Docked" alone — never a blank title (FR-004) |
| C5 | `dockedBodyKind == station` | the Trade entry is present and enabled; its action posts the `openMarketRequested` intent and does nothing else (FR-006, research R3/R4) |
| C6 | `dockedBodyKind == planet` (or any non-station) | no Trade entry is offered — the screen shows the title and Leave alone (research R3; specs/028's delegated decision) |
| C7 | Leave activated | the `leave` intent is posted through the loop's one event queue; the screen does not close, hide, or change optimistically — it closes only when a published snapshot says undocked (FR-005, FR-002; specs/025 FR-011) |
| C8 | Leave activated again (undock in flight, or already applied) | the extra intent is inert: one undock per docking, per specs/026 FR-009's not-docked no-op (FR-005) |
| C9 | a tap or click anywhere on the open screen (buttons or background) | no move order is created and no game input reaches the surface — the opaque layer is the isolation (FR-003, research R8); no `order` log line appears |
| C10 | macOS with a keyboard | Escape activates Leave (the button's keyboard shortcut); the screen has no other shortcut (FR-005) |
| C11 | any Dynamic Type size up to the largest accessibility size | text wraps and the actions stay visible and usable — no truncation, no clipped controls, nothing conveyed by colour alone (FR-010) |
| C12 | any window/scene shape the system gives, including iPad Split View at one-third width (001 FR-006b/c) | the layout fits and stays usable through resizes (FR-010) |
| C13 | Reduce Motion on or off | nothing differs: the layer's insertion uses no animation at all (FR-010, research R1) |
| C14 | the screen open, its snapshot unchanged | the view schedules no timers, publishes nothing, reads nothing but the model — static by construction (FR-007, FR-008) |
| C15 | a user-driven Dynamic Type change while open | the layout re-fits once for the size change; it does not re-layout per publish, and no publish happens to trigger one (FR-007/FR-008; SKY-91's 28–39 ms transient is the size change's own cost) |

### Not guaranteed (out of scope)

- The market's content, data or maths (specs/028) — this screen only posts the intent that opens
  it; until specs/028 lands the press is a logged no-op (research R4).
- Docking and undocking mechanics (specs/026) — consumed, not re-implemented.
- Any entrance/exit animation, confirmation dialog on Leave, or a way to close the screen without
  leaving — all explicitly absent (FR-002, FR-010, spec Clarifications).
