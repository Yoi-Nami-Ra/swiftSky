# Tasks: Active Pause (033, SKY-94)

Signatures and decisions are in [plan.md](plan.md); each phase ends with `./Scripts/verify.sh` passing.

## Phase 1: The pause rule (US1, logic layer)

- [x] T001 `SimulationState.paused`, `==`, `Sources/SwiftSkySimulation/Pause.swift` `togglePause()` (FR-001)
- [x] T002 Both `inout previousPose` overloads of `Simulation.advance` return early while paused (FR-002)
- [x] T003 Tests in `Tests/SwiftSkySimulationTests/PauseTests.swift` and `StateBits.swift`: every
      Simulation case under "Tests" in the plan (SC-001)

## Phase 2: Key, loop, publishing, accessibility (US1, US2)

- [x] T004 `KeyBindings.swift`; `.onKeyPress(keys.pause, phases: .down)` in `GameSurfaceView` (FR-005)
- [x] T005 `SurfaceEvent.pauseToggleRequested`; `FrameLoop` applies it, holds the accumulator while
      paused and publishes the flag with its own sequence (FR-003, FR-004)
- [x] T006 `ScreenModel.paused` and `apply(paused:sequence:)`
- [x] T007 Announcement, surface value, Pause / Resume action on both platforms, iOS magic tap;
      strings in `UserFacingText` and the catalogue (FR-008, FR-009)
- [x] T008 Tests: key default, strings, stale pause sequence dropped

## Phase 3: The HUD (US2, US3)

- [x] T009 `PauseHUDPlacement` with its tests (FR-006, FR-007, SC-002)
- [x] T010 `ShipImageBitmap` init from a `CGImage`; `PauseHUD.swift` (images, textures, builder);
      `RendererError.pauseHUDUnavailable` and its wording; drawing in `Renderer`
- [x] T011 `PauseHUDBitmaps`; build at setup, rebuild on a Dynamic Type change, `pauseHUDChanged`
- [x] T012 iOS tap inside the button posts the toggle and never an order (FR-007)
- [x] T013 `--no-pause-hud` with its test, the Release strings check in `verify.sh`, 021's `probe.sh`

## Phase 4: Check and document

- [ ] T014 Run quickstart.md on macOS and the iOS simulator with the instrumented build and record the
      results there (SC-003, SC-004)
- [ ] T015 `CLAUDE.md` entries; ticket 94 to `done`; `/simplify`; `./Scripts/verify.sh` (SC-005)
