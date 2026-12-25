# Feature Specification: Active Pause

**Feature Branch**: `033-active-pause` (spec number 033; built on 032, whose event handling it extends)
**Created**: 2026-12-25
**Status**: Draft
**Input**: SKY-94. Space pauses and resumes the game outside a station. While paused nothing ticks, the
screen keeps drawing and orders can be given, which take effect on resume. A clear "Paused" indicator;
an on-screen control on iOS; refused while docked.

## User Stories

### US1 — Stop and think (P1)

The player presses Space, the game holds still, they look and give an order, press Space again, and
the ship flies it.

**Independent test**: headless tests of the pause rule; by hand on macOS.

1. **Given** a ship in flight, **When** Space is pressed, **Then** ship, bodies, jump and shields hold
   still, without a visible step at the moment of pausing or resuming.
2. **Given** a paused game, **When** a move, dock or jump order is given, **Then** it is accepted and
   shown as it is in flight, nothing moves, and it is flown on resume.
3. **Given** a docked ship, **When** Space is pressed, **Then** nothing changes.
4. **Given** Space is held down, **Then** the game toggles once.

### US2 — See and hear that it is paused (P1)

1. **Given** a paused game, **Then** the word "Paused" is on screen, readable at the player's text size.
2. **Given** VoiceOver, **When** the game pauses or resumes, **Then** it is announced, and the game
   surface's value says "Paused" while it is.

### US3 — Pause without a keyboard (P1, iOS)

1. **Given** iOS in flight, **When** the pause button is tapped, **Then** the game pauses and no move
   order is given; tapping it again resumes.
2. **Given** a docked ship, **Then** the button is not shown.
3. **Given** VoiceOver, **Then** the surface offers a Pause / Resume action and answers the magic tap.

### Edge Cases

- Paused mid-jump: the transition and its fade hold and continue on resume.
- Paused, then the app goes to the background or quits: the save (032) holds the state; a loaded
  game starts unpaused.
- Time spent paused is never caught up afterwards.
- An order given at the ship's own dock while paused docks on the first ticks after resume.

## Clarifications

### Session 2026-12-25

- Q: SwiftUI or the rendering pipeline for the indicator and the iOS button? → A: The rendering
  pipeline; they are HUD. _(assumed — 001 FR-007a)_
- Q: Is the pause saved? → A: No; a loaded game is unpaused. _(assumed — SKY-57's list of saved state)_
- Q: What can the player "look around" with? → A: Nothing new: the camera follows the ship (023) and
  has no other control yet. _(assumed — 023, SKY-45 is not built)_
- Q: Where is the button? → A: The top-right corner inside the safe area, at least 44 × 44 points.
  _(assumed — HIG target size; the debug overlay is top-left; no design exists)_
- Q: Does macOS get an on-screen control? → A: No, the key and the accessibility action.
  _(assumed — SKY-94 asks for it on iOS only)_

## Functional Requirements

- **FR-001**: The simulation state MUST hold whether the game is paused. Toggling MUST be refused,
  changing nothing, while docked. A new or loaded game is unpaused.
- **FR-002**: While paused no simulation tick runs, by any entry point, and the tick count holds.
- **FR-003**: Pausing and resuming MUST not step the drawn ship: the drawn pose holds exactly, and no
  time from the pause is caught up.
- **FR-004**: Orders given while paused MUST be accepted as in flight and take effect on resume.
- **FR-005**: The pause key MUST be Space by default, on macOS and with a hardware keyboard on iOS,
  toggle once per press, and be defined in one place a later key-remapping setting can change.
- **FR-006**: While paused, the localised word "Paused" MUST be drawn by the rendering pipeline, at the
  top centre inside the safe area, legible over any background, following the Dynamic Type size on iOS,
  also when that changes while running (macOS has no app-wide Dynamic Type: the standard title size). Frames keep being drawn.
- **FR-007**: On iOS a pause button MUST be drawn by the rendering pipeline whenever the ship is not
  docked, showing a pause or a resume symbol. A tap inside its target toggles and never orders.
- **FR-008**: Pausing and resuming MUST be announced to assistive technology; the surface's value MUST
  say "Paused" while paused; a Pause / Resume accessibility action MUST exist on both platforms, and
  the magic tap on iOS.
- **FR-009**: Every wording MUST come from the string catalogue; the rendering layer holds none.
- **FR-010**: Frames without input MUST stay at zero app allocations, paused or not.

## Success Criteria

- **SC-001**: Tests show that no tick runs while paused, that orders given while paused apply on resume,
  and that pausing is refused while docked.
- **SC-002**: Tests cover the button's placement and hit area and the indicator's placement on wide,
  tall and square surfaces at 1×, 2× and 3×, with safe-area insets.
- **SC-003**: Space on macOS and the button on iOS pause and resume a flight without a visible jump.
- **SC-004**: Instrumented builds report `allocs=0` on frames without input while paused and flying.
- **SC-005**: `./Scripts/verify.sh` passes.

## Out of Scope

A key-remapping setting; pausing automatically; free camera movement; a design for the look of the
indicator and button (sizes and colours are defaults until one exists).
