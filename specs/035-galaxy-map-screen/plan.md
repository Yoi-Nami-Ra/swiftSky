# Implementation Plan: Galaxy Map Screen (035, SKY-56)

**Branch**: `claude/sky-56-galaxy-map-173e2a` | **Spec**: [spec.md](spec.md)
**Docs**: [research.md](research.md), [quickstart.md](quickstart.md) (no data model or contracts)

## Summary

The route becomes simulation state with every leg's heading and fuel worked out in advance, so a tick can fly
it without the galaxy. The map is a SwiftUI screen over the surface: its data goes out through `ScreenChannel`,
its intents come back through the event queue, and the ship is held while it is open in flight.

## Technical Context

Swift 6, iOS 26 / macOS 26. SwiftUI, CoreGraphics, Metal; no new dependency, shader or pipeline. The version-1
save gains two optional keys. Tests: Swift Testing through `swift test` (`verify.sh`), no Metal device.

## Constitution Check (v1.1.0)

| Principle | Result |
|---|---|
| I. Architecture | PASS: route rules in Simulation; Rendering gets one more bitmap and rectangle, no wording; screen, layout and words in Platform |
| II. Tests | PASS: route, save, channel, wording, layout and placement are tested; views and wiring by hand |
| III. Performance | PASS if measured: SC-005 `allocs=0` on frames without input while a route is flown |
| IV. Accessibility | PASS: words and shapes for every state, full list beside the drawing, focus on the title, announcements, Dynamic Type, Reduce Motion |
| V. Simplicity | PASS: one route, one selection, no panning, choosing between routes or settings |

Re-checked after design: unchanged.

## Logic

New `JumpRoute.swift`:

```swift
public struct RouteJump: Sendable, Equatable { public let leg: RouteLeg; public let heading: Double; public let fuelCost: Int }
public struct JumpRoute: Sendable, Equatable {
    public let jumps: [RouteJump]
    public internal(set) var nextIndex: Int, reduceMotion: Bool, isUnderway: Bool, stopReason: JumpRejection?
    public var next: RouteJump?; public var remaining: ArraySlice<RouteJump>
    public var destination: Int; public var fuelCost: Int          // of `remaining`, saturating
    public init?(legs: [RouteLeg], galaxy: GalaxyMap, fuel: JumpFuel)   // nil for no legs
}
public enum MapPlotResult: Sendable, Equatable { case route(JumpRoute), alreadyHere, unreachable(RouteRejection) }
public struct MapPlot: Sendable, Equatable { public let destination: Int; public let result: MapPlotResult }
extension SimulationState {
    public var isHeld: Bool                                  // paused || (mapOpen && docked == nil)
    public mutating func openMap(galaxy: GalaxyMap)          // no-op over the market or in a transition
    public mutating func closeMap()                          // clears mapPlot
    public mutating func plotRoute(to: Int, galaxy: GalaxyMap)   // only while open
    @discardableResult public mutating func flyRoute(reduceMotion: Bool) -> JumpRejection?
    public mutating func setRouteReduceMotion(_ value: Bool)
    mutating func continueRoute(); mutating func endRouteFlight()
}
// SimulationState: public internal(set) var route: JumpRoute?, mapPlot: MapPlot?, mapOpen: Bool
```

- `openMap` selects the existing route's destination. `plotRoute` writes `mapPlot`, and `route` too unless a
  route is underway (research R3); a result with no route then clears `route`.
- `flyRoute` takes `mapPlot`'s route if it has one, else `route`. In order: the same remaining jumps already
  underway (close the map, `nil`); `.alreadyJumping` in a transition; `.noRoutePlotted` (new case) without a
  next leg from the current system; `.insufficientFuel` for the first leg. Then it closes the map, undocks,
  clears the order, path, booster and aligning jump, and marks the route underway.
- `continueRoute` runs in `advance(_:ticks:previousPose:)` at the start of each tick that is not docked, before
  the jump branch. It does nothing unless underway with no jump. Next leg too dear: not underway, `stopReason`
  set, no order. Outside the radius: `beginJump`. Inside with no order: `fly` 200 units past the radius (R4).
- `beginJump(_ order: JumpOrder)` is a new overload; the current `beginJump` builds its order and calls it.
- `arrive`: if `next` is the leg just flown, `nextIndex += 1` (the last one removes the route); any other
  arrival removes the route. An accepted emergency jump and `selectPlayerShip` remove it too.
- Both public `setOrder`s call `endRouteFlight()` once the order is accepted; `fly(_:)` does not (R5).
- `isHeld` replaces `paused` in both `advance` guards. `togglePause` and `openMarket` refuse while the map is open.
- `GalaxyMap.chartedLeg(from:to:chart:) -> RouteLeg?` (a neighbour over a known lane to a known system),
  used by `chartedRoute` and by loading.
- `SavedGame`: optional `route: [String]?` (remaining destination ids) and `routeUnderway: Bool`. Restored
  after the chart and before the order or jump. An unknown id rejects the save; a leg `chartedLeg` refuses
  loads without a route. `stopReason`, `mapOpen` and `mapPlot` are not saved.
- `reduceMotion` is not saved either: the loop passes `reduceMotionChanged`, posted at launch, to
  `setRouteReduceMotion`, so a loaded flight keeps the setting.

## Platform

- `SurfaceEvent`: `mapOpenRequested`, `mapCloseRequested`, `routePlotRequested(systemIndex: Int)`.
  `jumpRequested(reduceMotion:)` now means "fly the plotted route" (the jump key and Fly route).
  `KeyBindings.map = "m"`.
- `FrameLoop`: `ticks` is 0 while `state.isHeld`; a tap on the drawn map button opens the map.
- `ScreenSnapshot` gains `mapOpen`, and, built only while open, `mapPlot`, `chart`, `currentSystemIndex`.
  `ScreenChannel` counts docked or map open as "open"; a changed `mapOpen` or `mapPlot` publishes at once.
  `ScreenModel` applies the four and holds the constant `galaxy`.
- `JumpStatus`: destination and cost from `route.next`, plus `isUnderway`. The jump key is named only when
  not underway and affordable; with no route and keys, "Galaxy map (press M)". The publisher compares the
  route, treats a new `stopReason` as a refused order (R8) and publishes only refusals during a transition (R9).
  `destination(for:galaxy:)` goes.
- `Screens/GalaxyMapLayout.swift` (pure): map positions to points in a size, +y up, aspect kept, inset.
- `Screens/GalaxyMapScreen.swift`: title (takes focus), `Canvas` of lanes and route with a button per system
  (hidden from assistive technology), then a panel (fuel, legs, total,
  fuel warning or refusal, Fly route, which says it undocks when docked, and Close) beside the drawing, or under it when narrow or
  with accessibility text sizes, and the system list last; all in a `ScrollView`, symbols as R11, wording in static functions.
  Close takes Escape and `m`; Fly route takes the jump key.
- `GameSurfaceView`: third overlay; `m` opens. The surface's jump key is ignored while docked, so it never undocks
  from behind a screen. While `mapOpen` the surface gives up focus and its key handlers
  return `.ignored`; `screenOpen` includes it; the docked and market layers are disabled and hidden.
- `MetalSurfaceView`: an "Open galaxy map" accessibility action on both platforms.
- `DockedScreen`: a Galaxy map button (`m` on macOS); its Escape shortcut is inactive while the map is open. The screen
  scrolls when large text makes it taller than the display: the added button pushed Leave out of reach.
- `DebugChart.swift`: `DebugChartOption` parses `--debug-chart=<id>:<state>,…`, ignores bad entries, applies to
  the new game and implies `--no-save`.
- `UserFacingText` and the catalog: map wording, `noRoutePlotted`, the hint, the docked button, the action.

## Rendering

- `PauseHUDPlacement.mapButtonRect(surface:)`, left of the pause button with an 8 pt gap, and
  `mapButtonContains(_:surface:showsButton:)`; `labelRect` avoids both buttons.
- `PauseHUDImages` and `PauseHUDTextures` gain `map` (drawn by `PauseHUDBitmaps`), shown exactly when the pause
  button is. `RadarPlacement` is given the union of the two button rectangles.

## Files

```text
Sources/SwiftSkySimulation/  JumpRoute (new); SimulationState, Simulation, Jump, JumpFuel, Chart, Pause, Trade, SavedGame
Sources/SwiftSkyRendering/   PauseHUDPlacement, PauseHUD, Renderer
Sources/SwiftSkyPlatform/    Screens/GalaxyMap{Screen,Layout}, DebugChart (new); SurfaceEvent, KeyBindings, FrameLoop,
                             ScreenSnapshot, ScreenChannel, ScreenModel, JumpStatus, GameSurfaceView,
                             MetalSurface{Representable,View}, PauseHUDBitmaps, Screens/DockedScreen,
                             UserFacingText, catalog
Tests (three targets, StateBits.swift gains route, mapPlot, mapOpen), Scripts/verify.sh (Release strings:
debug-chart), CLAUDE.md
```

## Tests

| Target | Covers |
|---|---|
| Simulation | SC-001: each plot result, chart states, each `flyRoute` refusal, two-jump flight in one advance and tick by tick (equal states), held map, orders, emergency jump, fuel stop. SC-002: round trip idle, leaving, aligning, transitioning; older save; lane no longer known; unknown id |
| Rendering | SC-003: map button rect and hits, label avoids both, whole pixels; radar avoids the union |
| Platform | SC-003: wording of every state, leg and reason; layout; key; plate lines; publish rules and model order; accessibility; `--debug-chart` |

## Memory and performance

One more 44 pt texture at 3x. A route holds at most one entry per system, allocated on the event frame that
plots it; flying only moves `nextIndex`, so arrival does not copy the array. Publishes and plate builds stay
outside the counted stretch. Acceptance: quickstart "Performance", compared with `main`.

## Complexity Tracking

| Addition | Why needed | Simpler alternative rejected |
|---|---|---|
| Legs precomputed in the state | Ticks have no galaxy (R1) | Starting jumps from the loop depends on frame grouping |
| `mapPlot` beside `route` | Looking must not change a flight (R3) | One value loses the flown route |
| `setRouteReduceMotion` | The setting is not saved with a route | A third save key would keep a stale setting |
