# Tasks: Engine and Thruster Flames (031, SKY-41)

## Phase 1: Logic
- [x] T001 `EngineActivity` + `SimulationState.lastEngineActivity`; `Ship.step`
  returns applied activity
- [x] T002 Record activity in both advance entry points and the jump tick;
  no-order/docked/transition record zero
- [x] T003 Headless tests: both entry points, no order, steady turn, spin-up

## Phase 2: Rendering
- [x] T004 `EngineFlamePlacement`: nozzle fractions, pair by sign, pixel maths
- [x] T005 Procedural flame shaders + `EngineFlames` pipeline; renderer draws
  flames with the ship from the blended pose
- [x] T006 Reduce Motion plumbing: environment → surface event → renderer uniform
- [x] T007 Placement tests at 1x/2x/3x and pair selection
- [x] T008 `CLAUDE.md` and `.specify/feature.json` to 031

## Phase 3: Verify (needs Mac)
- [ ] T009 Run `./Scripts/verify.sh` and the test suites
- [ ] T010 Four phases screenshot/recording; `--debug-ship-spin`; Reduce Motion;
  `allocs=0` and frame budget on iOS and macOS
