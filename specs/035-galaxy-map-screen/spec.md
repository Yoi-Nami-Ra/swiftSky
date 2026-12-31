# Feature Specification: Galaxy Map Screen

**Feature Branch**: `claude/sky-56-galaxy-map-173e2a` (spec number 035)
**Created**: 2026-12-31
**Status**: Draft
**Input**: SKY-56 (parent SKY-48). A map screen with the systems and lanes (SKY-54), their chart
states (SKY-117), the current system and the plotted route with its fuel cost (SKY-116). Selecting a
system plots the route; after an explicit confirm the ship flies it one lane at a time (SKY-55). A
SwiftUI management screen over the Metal surface (001 FR-007a), its data in through the snapshot channel
and its intents back through the one event queue (025).

## User Stories

### US1 — Plot a route (P1)

The player opens the map in flight or docked, selects a system and reads the way there: every leg, whether
it is legal, and the fuel for the whole route against the tank.

**Independent test**: headless tests of plotting and of the screen's wording; by hand, open, select, close.

1. **Given** Haven and the new game's chart, **When** Anvil is selected, **Then** the map shows Haven to
   Vesper and Vesper to Anvil, both legal, and 53 fuel.
2. **Given** an unlicensed lane or system on the way, **Then** that leg says "unlicensed" and the others "legal".
3. **Given** a system on the chart that no known lane reaches (New Eden's case), **When** it is selected,
   **Then** the map says so by name, and no route is offered.
4. **Given** 30 fuel, **When** Anvil is selected, **Then** the map says in words that the tank does not cover the route.
5. **Given** a selection, **Then** the ship does nothing until the player confirms.

### US2 — Fly it (P1)

1. **Given** a plotted route, **When** the player presses Fly route, **Then** the map closes and the ship flies
   out of the jump radius, jumps, and goes on from system to system until it arrives.
2. **Given** a docked ship, **Then** the button says it undocks, and it does.
3. **Given** a ship flying a route, **When** the player gives a move or dock order, **Then** the ship follows the
   order; the route stays plotted and can be flown again from the map or with the jump key.
4. **Given** the tank does not cover the next leg, **Then** the ship stops there and the reason is shown and announced.

### US3 — Read it without seeing it, or in large text (P1)

1. **Given** VoiceOver, **Then** each system reads its name, chart state, and whether the ship is there or it
   is selected, and each leg reads both ends, fuel and legality.
2. **Given** the largest text size, **Then** no text or control is clipped; the screen scrolls.
3. **Given** no colour vision, **Then** every state is told apart by a symbol's shape and by words.

### Edge Cases

- The current system is selected: the map says the ship is there; a plotted route that is not being flown is removed.
- Another system is selected while the ship flies a route: the new route is shown, and the ship keeps the old one
  until the new one is confirmed. Closing the map drops the new one.
- The ship docks: only a player's dock order does that, which has already ended the flight; the route is kept.
- A jump is refused when the player confirms: nothing changes, the route stays, the reason is shown on the map.
- The emergency jump home is accepted: the route is removed, since it starts from a system the ship leaves.
- A game is loaded: see FR-013. The map itself is closed and nothing is selected.
- The chart or the map data changed since the save, so a saved leg is no longer a known lane: the game loads
  without a route. A system id the data does not have rejects the save, like every other id (032 FR-005).
- The map is opened mid-jump: refused during the one-second transition, when the current system is about to
  change; while aligning it opens, and confirming another route replaces the jump.
- No galaxy data (failed load): the map does not open.

## Clarifications

### Session 2026-12-31

- Q: What happens to the game while the map is open in flight? → A: It holds, as in the active pause; docked,
  the world runs on as SKY-95 decided.
- Q: One confirm flies how much of the route? → A: All of it. The ship flies out, jumps and goes on by itself; it
  stops when fuel runs out, and any order from the player ends the flight but keeps the route.
- Q: May a route start that the tank does not cover? → A: Yes, with a text warning, when the tank covers the first leg.
- Q: Metal or SwiftUI for the map's drawing? → A: SwiftUI. _(assumed — 001 FR-007a names the galaxy map; four
  systems redrawn only on a publish need no pipeline)_
- Q: Do unknown and story-hidden systems appear? → A: As marks without their names, "Unknown system" and "Withheld
  system". Lanes in those states are not drawn. _(assumed — SKY-56 asks for all four states told apart; SKY-117
  keeps them off the chart, so names and lanes stay secret)_
- Q: What is a route after the chart changes? → A: The confirmed systems; it is never replotted silently.
  _(assumed — SKY-56's refinement)_
- Q: What do the `j` key and the plate's "Next jump" use? → A: The plotted route only. 029's first-neighbour choice
  was interim "until SKY-56" and goes. _(assumed — 029, code comments)_
- Q: How does the map open? → A: `m` and an accessibility action on both platforms, a button left of the pause button on
  iOS, and a button on the docked screen. _(assumed — 033's pattern: an on-screen control on iOS only)_

## Functional Requirements

- **FR-001**: Whether the map is open MUST be part of the simulation state, closed in a new or loaded game. It opens in
  flight and docked, not over the market and not during a jump's transition.
- **FR-002**: While the map is open in flight no simulation tick runs and no time is caught up afterwards, by the
  same rule as the pause (033). Docked, ticks run. The pause cannot be toggled while the map is open.
- **FR-003**: The screen MUST show every system in the data at its map position and in a list, each with its chart
  state in words and as a symbol of its own shape; systems the chart does not know are not named. The current and
  the selected system are marked in words and shape too.
- **FR-004**: Known lanes MUST be drawn, licensed and unlicensed told apart by line style; unknown and story-hidden
  lanes, and lanes to a system in one of those states, MUST not be shown.
- **FR-005**: Selecting a system MUST plot the route over known lanes only (`GalaxyMap.chartedRoute`) and publish it on
  the next frame, not at the 1 Hz data cadence. Without a route the reason MUST be named: not on the
  chart, no known lanes, or already there.
- **FR-006**: A plotted route MUST list each leg with both ends, its fuel and "legal" or "unlicensed", and the
  whole route's fuel; when the tank holds less, text MUST say so.
- **FR-007**: The ship MUST fly a route only after the player confirms: the Fly route button or the jump key.
  Confirming closes the map, undocks a docked ship and ends any earlier order. It is refused, changing nothing, with a
  named reason when no route is plotted, when the tank does not cover the first leg, and during a transition.
- **FR-008**: A ship flying a route MUST fly out of the jump radius by its shortest way, jump, and repeat from each
  arrival until the last system, one lane at a time by the rules of 029 (alignment, transition, fuel taken when the jump
  commits, unlicensed legs flagged illegal). The result MUST not depend on how ticks are grouped into frames.
- **FR-009**: A leg the tank does not cover MUST stop the flight before the ship leaves for it, with
  the reason on the fuel plate and announced. The route stays.
- **FR-010**: Any move or dock order MUST end the flight and keep the route. An accepted emergency jump, and choosing
  another ship, MUST remove the route.
- **FR-011**: The jump key and the plate's "Next jump" MUST both use the plotted route's next leg. Without a route the plate names no
  jump and the key is refused with "no route plotted".
- **FR-012**: The screen MUST own no simulation state: data through the published snapshot, intents (open, close, plot,
  fly) through the event queue. Frames without input MUST stay at zero app allocations, flying a route included.
- **FR-013**: The save MUST keep the route's remaining systems and whether it is being flown, so a loaded game goes on as
  it was. An older save has no route.
- **FR-014**: VoiceOver MUST read what FR-003, FR-005 and FR-006 show; the surface and any screen under the map are
  hidden from it and from the keyboard while the map is open; opening moves focus to the title. Escape and
  `m` close the map on macOS.
- **FR-015**: Every wording MUST come from the string catalogue through `UserFacingText`.
- **FR-016**: Instrumented builds MUST have `--debug-chart=<id>:<state>,…` (a lane is `<id>|<id>`) to start a new game with
  those chart states, since the shipped chart is all-licensed. It implies `--no-save`.

## Success Criteria

- **SC-001**: Tests cover plotting (legal, unlicensed, unreachable, uncharted, current), confirming and each refusal, the flight
  of a two-jump route both in one advance and tick by tick with equal states, interruption, and running out of fuel.
- **SC-002**: Tests cover the save round trip of a route in each state, an older save, and a route that is no longer known.
- **SC-003**: Tests cover the wording of every chart state, leg and reason, the map's layout and the button's placement.
- **SC-004**: On macOS and iOS the map opens and closes, and a two-jump route is plotted and flown.
- **SC-005**: Instrumented builds report `allocs=0` on frames without input while a route is flown.
- **SC-006**: `./Scripts/verify.sh` passes.

## Out of Scope

Buying licences or charts, New Eden's data, faction tints (SKY-86), avoiding unlicensed lanes or choosing between routes,
refuelling stops, a way to change the chart in play, panning and zooming the map.
