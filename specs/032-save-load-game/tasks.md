# Tasks: Save and Load the Game (032, SKY-57)

Each phase is one commit and leaves `./Scripts/verify.sh` green. Signatures: [plan.md](plan.md);
keys, defaults and rules: [data-model.md](data-model.md).

## Phase 1: Logic

- [ ] T001 [P] `Sources/SwiftSkySimulation/SimulationState.swift`: factor the tail of both `setOrder`s
  into module-internal `fly(_:)` (undock, cancel aligning jump, give order, predict) (FR-006)
- [ ] T002 [P] `Sources/SwiftSkySimulation/Jump.swift`: extract module-internal
  `arrive(in:heading:)` from `advanceJump`; the arrival fade stays in `advanceJump` (FR-006)
- [ ] T003 [P] `Sources/SwiftSkySimulation/ShipHealth.swift`: module-internal
  `init(hull:shields:rechargeDelayRemaining:)` (FR-001, FR-006)
- [ ] T004 [US1] New `Sources/SwiftSkySimulation/SavedGame.swift` (imports Foundation): version-1
  `Codable` shape and `SaveRejection`; `init(state,…)`, `encoded()` with sorted keys; ids not indices,
  player's ship only, no path, market screen, receipt or fade; 0 t holdings not written (FR-001, FR-002, FR-004)
- [ ] T005 [US3] `SavedGame.decode`: version first, then the shape; non-essential keys default to the
  new game's values; extra keys ignored; every data-model rule rejects whole with its named reason,
  including two of `docked`/`order`/`jump` (FR-003, FR-005)
- [ ] T006 [US1] `SavedGame.state(galaxy:commodities:)`: restore order from plan.md; docked rebuilt
  with market closed; orders re-issued (plain never hit-tested, dock from body id); aligning jump
  re-ordered with saved `reduceMotion`, dropped if refused; transitioning loads arrived; an order
  already arrived loads arrived; unknown or non-dockable body is `unknownID` (FR-006, FR-007)
- [ ] T007 `Tests/SwiftSkySimulationTests/SavedGameTests.swift`: round trips of free, move order, dock
  order, aligning, transitioning (arrived, no fade) and docked states, exact values incl. `-0.0`
  (compare with `StateBits.swift`); arrived order; lane-gone jump (FR-001, FR-002, FR-004, FR-006,
  FR-007, SC-001)
- [ ] T008 `SavedGameTests.swift` and new `Tests/SwiftSkySimulationTests/Fixtures/save-v1-essential.json`
  (version, system, ship position): defaults load; every rejection reason, unknown ids, newer version
  with another shape; in `Package.swift` add `resources: [.copy("Fixtures")]` to the simulation test
  target (FR-003, FR-005, SC-002, SC-003)

## Phase 2: Platform store

- [ ] T009 [US3] New `Sources/SwiftSkyPlatform/SaveStore.swift`: `resume.json`/`checkpoint.json` in a
  given directory (created on write), atomic writes, `load`, `readCheckpoint`, `reset`; rejected or
  orphaned files renamed to `<slot>-rejected-N.json` (first free N, never overwrite); rename failure
  gives `savingEnabled: false`; one `save` log line per failure in every build (FR-009, FR-011,
  FR-014, FR-015, FR-016)
- [ ] T010 [P] [US2] New `Sources/SwiftSkyPlatform/SaveTriggers.swift`: the pure decision of which state
  goes to which slot, signatures in plan.md; a launch notes nothing, docking notes the docked state for
  both slots, undocking notes the state before (checkpoint) and after (resume) (FR-010, FR-011)
- [ ] T011 [US1] New `Sources/SwiftSkyPlatform/SaveWriter.swift`: serial queue encodes and writes
  off the caller's thread, in order; `waitUntilDone(seconds:)` via `DispatchGroup`; a failed write
  logs one line and keeps saving (FR-012, FR-013, FR-016)
- [ ] T012 [P] [US4] `Sources/SwiftSkyPlatform/GameSurfaceView.swift`: `DebugSaveOption` under
  `SWIFTSKY_INSTRUMENTATION`: `--no-save` wins over `--reset-save`; `--debug-docked`,
  `--debug-docked-quiet`, `--debug-ship-spin` imply `--no-save` (FR-017)
- [ ] T013 `Tests/SwiftSkyPlatformTests/SaveStoreTests.swift` (temporary directories): write/read both
  slots; corrupt, unknown id, newer version give a new game with both renamed aside and original
  bytes; no overwrite; orphan checkpoint; rename failure; bad checkpoint on read; failed write keeps
  the old file; reset; writer order, last state wins, bounded wait (FR-009, FR-011, FR-014, FR-015,
  FR-016, SC-003)
- [ ] T014 [P] `Tests/SwiftSkyPlatformTests/SaveTriggersTests.swift` (real states docked, traded, left by
  Leave and by a new order; nothing noted at launch or in flight; the checkpoint state is always docked) and `DebugSaveOptionTests.swift`
  (FR-010, FR-011, FR-017, SC-003)

## Phase 3: Wiring and docs

- [ ] T015 [US1] `Sources/SwiftSkyPlatform/FrameLoop.swift`: both inits take `initialState` and
  `writer: SaveWriter?`; `previousPose` from the initial state; `dockedLogged` true when it is docked
  (FR-006, FR-007, FR-008)
- [ ] T016 [US2] `FrameLoop.swift`: feed `SaveTriggers`: `eventApplied` per event (copy the state before
  only while docked) and `advanced(to:)` after step 4; hand its pending states off beside `publishScreenSnapshot()` and in the paused branch of
  `runLoopMain`, outside the counted stretch, no allocation without input (FR-010, FR-011, FR-013)
- [ ] T017 [US1] `FrameLoop.swift`: `saveNow()` (request in a `Mutex`, served on the loop thread's
  next run-loop turn after applying events; 1 s bound in total; no loop thread is a no-op); on quit
  apply pending events and write the final state before `drained`, `stopAndDrain` waiting the rest of
  its 1 s (FR-010, FR-012)
- [ ] T018 [US1] `GameSurfaceView.swift`: `buildSetup` makes the store in Application Support/bundle id
  only when galaxy and commodities loaded; `LoopHost.start` resets and loads each time, a checkpoint
  never written from a non-docked state; `savingEnabled: false` or a failed reset means no writer;
  `--no-save` means no store; observers for iOS `didEnterBackground` and macOS `didResignActive` call
  `saveNow()`, removed in `stopAndDrain`; a quit before the first frame or a failed renderer start
  stays safe (FR-009, FR-010, FR-014, FR-015, FR-017)
- [ ] T019 [US4] Add `no-save|reset-save` to the Release strings check in `Scripts/verify.sh`;
  `specs/021-ios-gpu-frame-capture/probe.sh` and `probe-macos.sh` launch with `--no-save` (FR-017)
- [ ] T020 `CLAUDE.md`: built-so-far (032), key locations for the save files, `--no-save` /
  `--reset-save` and the implying arguments, `SavedGame.swift` among the logic layer's Foundation
  files; then `./Scripts/verify.sh` (SC-006)

## Phase 4: Verify (orchestrator, macOS and iOS simulator)

- [ ] T021 `verify.sh` and `./Scripts/build-instrumented.sh both` (SC-006)
- [ ] T022 [quickstart.md](quickstart.md) rows 1-10 on macOS and the iOS simulator; record evidence
  there (SC-005; FR-007, FR-008, FR-010, FR-012)
- [ ] T023 Rows 11-16 and both 021 probes leave the save folder unchanged; record evidence
  (FR-014 to FR-017)
- [ ] T024 Measured: `allocs=0 allocframes=0` on frames without input, before and after a save;
  `worst=`, `mainworst=` and quit time; record evidence (SC-004, FR-013)
