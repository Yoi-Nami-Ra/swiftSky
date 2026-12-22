# Tasks: Jump Between Star Systems (029, SKY-55)

## Phase 1: Logic
- [x] T001 `Jump.swift`: constants, phases, rejection, pure radius/arrival/heading helpers
- [x] T002 `SimulationState`: current system + jump state, `setJumpOrder`, cancel on move order
- [x] T003 `Simulation.advance`: jump tick (align, transition, arrive, drift-cancel)
- [x] T004 Headless tests: radius rule, rejections, alignment, arrival both ways, Reduce Motion

## Phase 2: Platform
- [x] T005 Load galaxy once; frame loop resolves current system everywhere launch system was used
- [x] T006 `SurfaceEvent.jumpRequested` + drain + `j` key trigger with Reduce Motion

## Phase 3: Rendering
- [x] T007 `jump.png` resource + byte-identical verify check + Package.swift
- [x] T008 Transition drawing: sprite + fade; fade only under Reduce Motion

## Phase 4: Verify (needs Mac)
- [ ] T009 Run `./Scripts/verify.sh` and the test suites
- [ ] T010 Jump both ways on iOS and macOS; frame-time summaries within budget; Reduce Motion fade
