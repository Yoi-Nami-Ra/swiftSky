# Tasks: Galaxy Map Screen (035, SKY-56)

Signatures and decisions are in [plan.md](plan.md) and [research.md](research.md). Each phase compiles and ends with
`swift test` passing on its own, using nothing from a later phase. Phases run in order.

## Phase 1: Route rules (US1, US2, logic layer)

- [x] T001 New `Sources/SwiftSkySimulation/JumpRoute.swift`: `RouteJump`, `JumpRoute`, `MapPlotResult`, `MapPlot`;
      `GalaxyMap.chartedLeg(from:to:chart:)` in `Chart.swift`, used by `chartedRoute` (FR-005, FR-006, research R1, R2)
- [x] T002 `route`, `mapPlot`, `mapOpen` in `SimulationState.swift` (with `==`); `openMap`, `closeMap`, `plotRoute`
      (FR-001, FR-005, research R3); `isHeld` in place of `paused` in both `Simulation.advance` guards;
      `togglePause` (`Pause.swift`) and `openMarket` (`Trade.swift`) refuse while the map is open (FR-002)
- [x] T003 `flyRoute`, `setRouteReduceMotion`, `continueRoute`, `endRouteFlight`; `beginJump(_:)` overload and `arrive`
      (`Jump.swift`); emergency jump (`JumpFuel.swift`) and `selectPlayerShip` remove the route; both public `setOrder`s
      end the flight, `fly(_:)` does not (FR-007 to FR-010, research R4, R5, R8)
- [x] T004 `JumpRejection.noRoutePlotted`, with its wording in this phase so Platform's exhaustive switch compiles:
      `UserFacingText.swift`, `Localizable.xcstrings`, the case list in `JumpStatusTests.swift` (FR-007, FR-015)
- [x] T005 Tests in `Tests/SwiftSkySimulationTests/JumpRouteTests.swift`, `StateBits.swift` gains `route`, `mapPlot`,
      `mapOpen`: each plot result and chart state, each `flyRoute` refusal, two-jump flight in one advance and tick by
      tick (equal states), held map (docked ticks run), orders, emergency jump, fuel stop (SC-001)

## Phase 2: Save and load (US2)

- [x] T006 `SavedGame.swift`: optional `route: [String]?` and `routeUnderway`, restored after the chart and before the
      order or jump; unknown id rejects; a leg `chartedLeg` refuses loads without a route; `stopReason`, `mapOpen`,
      `mapPlot`, `reduceMotion` not saved (FR-013)
- [x] T007 Tests in `SavedGameTests.swift`: round trip idle, leaving, aligning, transitioning; older save; lane no
      longer known; unknown id; loaded game has the map closed (SC-002, FR-001)

## Phase 3: Events, loop, publishing (Platform without views)

- [x] T008 `SurfaceEvent` `mapOpenRequested`, `mapCloseRequested`, `routePlotRequested(systemIndex:)`;
      `KeyBindings.map = "m"`; `FrameLoop` applies them, `jumpRequested` flies the route, `reduceMotionChanged` also
      calls `setRouteReduceMotion`, `ticks` is 0 while `isHeld` (FR-002, FR-007, FR-012)
- [x] T009 `ScreenSnapshot` (`mapOpen`; while open `mapPlot`, `chart`, `currentSystemIndex`), `ScreenChannel` ("open" =
      docked or map open; `mapOpen`/`mapPlot` publish at once), `ScreenModel` applies the four and holds `galaxy`
      (pass it where `GameSurfaceView.buildSetup()` creates the model) (FR-005, FR-012, research R7)
- [x] T010 `JumpStatus`: destination and cost from `route.next`, `isUnderway`, the hint without a route; remove
      `destination(for:galaxy:)`, its `FrameLoop` use and its tests; the publisher compares the route, treats a new
      `stopReason` as a refusal and publishes nothing during a transition; update the callers of `lines`; strings in
      `UserFacingText` and the catalogue (FR-009, FR-011, FR-015, research R8, R9)
- [x] T011 New `DebugChart.swift` `DebugChartOption` (`--debug-chart=<id>:<state>,…`, bad entries ignored, implies
      `--no-save`), applied to the new game at setup; `debug-chart` in `Scripts/verify.sh`'s Release strings (FR-016)
- [x] T012 Tests in `Tests/SwiftSkyPlatformTests/`: key, plate lines, publish rules, model sequence order,
      `--debug-chart`, no allocation in the counted stretch (SC-003, SC-005)

## Phase 4: The screen (US1, US3)

- [x] T013 Pure `Screens/GalaxyMapLayout.swift` (+y up, aspect kept, inset) with tests (FR-003, research R10)
- [x] T014 `Screens/GalaxyMapScreen.swift`: title with focus, hidden `Canvas` drawing with a button per system, system
      list, legs, total, fuel warning or refusal, Fly route (says it undocks when docked; jump key), Close (Escape, `m`),
      `ScrollView`, symbols of R11; wording in static functions, `UserFacingText` and the catalogue
      (FR-003 to FR-007, FR-014, FR-015)
- [x] T015 `GameSurfaceView`: third overlay, `m` opens, surface jump key ignored while docked, focus given up and keys
      `.ignored` while open, docked and market layers disabled and hidden; `screenOpen` includes `mapOpen`
      (`MetalSurfaceRepresentable`); "Open galaxy map" action in `MetalSurfaceView` (FR-014)
- [x] T016 `DockedScreen.swift`: Galaxy map button (`m` on macOS), its Escape inactive while the map is open (FR-014)
- [x] T017 Tests: wording of every chart state, leg and reason; surface hidden while the map is open; the action
      (SC-003)

## Phase 5: The iOS map button

- [x] T018 `PauseHUDPlacement.mapButtonRect` and `mapButtonContains`, `labelRect` avoids both buttons;
      `RadarPlacement` is given the union of both rectangles (`OffScreenArrow.swift`/`Renderer`), with tests (SC-003)
- [x] T019 `map` in `PauseHUDImages` and `PauseHUDTextures` (`PauseHUD.swift`), drawn by `PauseHUDBitmaps`, shown
      exactly when the pause button is; drawing in `Renderer` (one change across both modules)
- [x] T020 `FrameLoop`: a tap on the drawn map button opens the map and never orders; tests (FR-001, SC-003)

## Phase 6: Check and document (orchestrator, not a subagent)

- [x] T021 Run [quickstart.md](quickstart.md) on macOS and the iOS simulator, performance and accessibility included,
      and record the results there (SC-004, SC-005); one app instance at a time.
      Not run: macOS row 10, iOS row 6 and parts of rows 2 and 4, spoken VoiceOver (see Results)
- [x] T022 `CLAUDE.md` entries; ticket 56 to `done`; `/simplify`; `./Scripts/verify.sh` (SC-006)
