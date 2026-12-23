# Feature Specification: Jump Between Star Systems

**Feature Branch**: `sky-55-jump-between-star-systems` (spec number 029)
**Created**: 2026-12-22
**Status**: Draft
**Input**: SKY-55 (parent SKY-48). A jump order to a neighbouring system (SKY-54): the ship
must be outside the system's jump radius; it aligns with the destination's map direction, plays a
short jump transition, and arrives at the edge of the destination system, which replaces the
current one. Reduce Motion shortens the transition to a fade. Default jump effect art: SKY-87.
Done when: tests cover the jump-radius rule and the arrival position; a jump both ways works on
iOS and macOS with no frame-time spike beyond budget.

## Clarifications (clarify-auto assumptions, 2026-12-22)

- Jump radius is one constant for every system: 6,000 world units from the system centre
  (the origin every shipped system's star sits on; Haven's outermost orbit is 4,800).
  "Outside" is strict: distance > radius. Exactly on the radius cannot jump.
- Arrival is on the destination's edge on the side facing the origin system, at the jump
  radius, heading toward the destination centre (the map travel direction), at rest.
  The player then flies in; the next jump back needs flying out past the radius again.
- A jump order is rejected, changing nothing, when: the destination is not a lane neighbour
  of the current system (including itself / out of range), the ship is docked, the ship is
  inside the jump radius, or a jump is already in progress. Rejections are named values.
- Alignment turns the ship to the map direction with no thrust; drifting back inside the
  radius during alignment cancels the jump. A new move order cancels an aligning jump;
  a transitioning jump cannot be cancelled, and move orders given during it are ignored.
- Transition lasts 60 ticks (1 s); with Reduce Motion 15 ticks and the visual is a fade
  only. The normal visual fades through black with the SKY-87 jump sprite at the ship.
- Destination selection UI is SKY-56. Until then the interim trigger is the `j` key, which
  orders a jump to the first lane neighbour; the logic entry point takes an explicit
  destination index so SKY-56 needs no logic change.

## Functional Requirements

- FR-001: `SimulationState` carries `currentSystemIndex` (0 at launch) and the in-progress
  jump, if any; both are plain values, copied with the state.
- FR-002: `setJumpOrder(to:galaxy:reduceMotion:)` applies the rejection rules above in a
  fixed order and returns the rejection, or `nil` when accepted.
- FR-003: While aligning, each tick turns the ship toward the destination's map direction
  and nothing else flies it; alignment completes within a small heading tolerance.
- FR-004: While transitioning, the ship does not move; after the transition ticks the
  current system becomes the destination and the ship is placed at the arrival edge.
- FR-005: The platform layer loads the galaxy once, draws/orders/trades against the current
  system, and posts jump intents through the one event queue.
- FR-006: The renderer draws the jump transition (sprite + fade, or fade only under Reduce
  Motion) from state alone, allocating nothing per frame beyond existing paths.
- FR-007: Tests cover the radius rule (inside / on / outside), every rejection, alignment,
  cancellation, arrival position and heading both ways, and Reduce Motion duration.
