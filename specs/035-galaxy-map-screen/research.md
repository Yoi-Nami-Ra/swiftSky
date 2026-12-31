# Research: Galaxy Map Screen (035)

Decisions taken against the code at 4e8dd4f. [plan.md](plan.md) turns them into files and signatures.

**R1. The route is data with its legs worked out at confirm time.** `Simulation.advance` has no galaxy, and
starting jumps from the frame loop would tie the result to frame boundaries (FR-008). So `JumpRoute` holds, per leg, the
`RouteLeg`, the travel heading and the fuel cost, and a tick needs nothing else. A chart changed while a route is flown
does not reach it; nothing changes the chart in play today, and whoever adds that must drop the route.

**R2. The next leg is an index, not a shortened array.** Arrival advances `nextIndex`; removing from the array would
allocate on a frame without input (FR-012).

**R3. One route, flown or not, plus the map's selection.** `SimulationState.route` is what the key, the plate and
the save use. `mapPlot` is the map's selection with its result. Plotting writes both, except while a route is being
flown: then only `mapPlot`, so looking at the map never changes the flight. Closing the map clears `mapPlot`.

**R4. Leaving the jump radius** is an ordinary move order straight away from the centre, to 200 units past the radius: any
point outside will do, since the ship aligns afterwards, and after an arrival the edge is where the ship already is. At the
exact centre the leg's own heading is used. The order goes through the same internal `fly(_:)`, so the
overlay, path and booster work. The jump starts on the first tick that begins outside the radius.

**R5. Player orders are told apart by their entry point.** Both public `setOrder`s end the flight; the
route's own order and a loaded one call `fly(_:)` and do not.

**R6. The hold is one property.** `SimulationState.isHeld` = paused, or the map open while not docked. Both `advance`
overloads and the frame loop's accumulator use it in place of `paused`. The "Paused" label keeps following `paused`.

**R7. The map's data goes through `ScreenChannel`.** The snapshot gains `mapOpen` and, built only while it is
open, `mapPlot`, the chart and the current system. Copies retain shared storage and allocate nothing. The channel's "open"
becomes docked or map open; a changed `mapOpen` or `mapPlot` publishes at once (FR-005). Fuel and the last refusal are already
published in `JumpStatus`. The galaxy is constant, so the model holds it like the commodity list.

**R8. Refusals inside a tick** (FR-009) are kept in the route as `stopReason`; `JumpStatusPublisher` treats a new one like a
refused order, so the plate, the announcement and the map share one path.

**R9. The plate during a transition.** Fuel is charged when it starts but the leg counts until arrival, so the plate
would say "not enough" for a second. The publisher waits for the arrival; only a refusal is shown at once.

**R10. SwiftUI drawing.** Lanes and the route in a `Canvas`; each system a button at its place. The drawing is
hidden from assistive technology: the list below has the same buttons in full words and at the full text size, so the drawing's
name labels can stay small. A pure layout type fits the map positions, +y up, into the view.

**R11. Symbols** are SF Symbols of different outlines: licensed `checkmark.circle.fill`, unlicensed
`exclamationmark.triangle.fill`, unknown `questionmark.diamond`, withheld `lock.square`. The current system has a ring and the
selected one a square bracket or thicker frame, and both have words in the list.

**R12. `setJumpOrder` stays** as the rule for a single jump: the tests of 029 use it, and a saved aligning jump loads through
it. The frame loop no longer calls it.
