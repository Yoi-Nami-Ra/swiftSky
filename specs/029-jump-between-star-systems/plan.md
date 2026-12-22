# Implementation Plan: Jump Between Star Systems (029, SKY-55)

**Constitution**: v1.1.0 — logic/rendering/platform separation kept: rules in
`SwiftSkySimulation/Jump.swift`, transition drawing in `SwiftSkyRendering`, galaxy loading,
event and key trigger in `SwiftSkyPlatform`. Tests headless in the simulation suite.
No per-frame allocation: jump state is scalars; the fade reuses the fullscreen quad with a
new alpha pipeline built once; the jump sprite texture is built once at renderer init.

## Design

- `Jump.swift`: constants (radius 6,000; transition 60 ticks; Reduce Motion 15),
  `JumpPhase` (aligning / transitioning), `JumpOrder` value, `JumpRejection`,
  pure helpers `isOutsideJumpRadius`, `arrivalPosition`, `travelHeading`, and the
  `SimulationState` transitions `setJumpOrder` / per-tick `advanceJump`.
- `Simulation.advance` runs the jump tick instead of the autopilot tick while a jump is
  active (docking check skipped: a jump order clears the move order). Explicit-input
  advance is unchanged (prediction/debug spin never jump).
- `SimulationState.setOrder` cancels an aligning jump (a new order replaces it).
- Platform: `GameSurfaceView` loads `GalaxyMap` once; `FrameLoop` holds it and resolves
  the current system from `state.currentSystemIndex` for bodies, orders, market, snapshot.
  `SurfaceEvent.jumpRequested(reduceMotion:)`; drain resolves the first neighbour
  (interim trigger, SKY-56 selects). `j` key in `GameSurfaceView` posts it with the
  environment's Reduce Motion value.
- Rendering: `jump.png` copied byte-identical from `design/sprites/` (verify.sh check
  added beside the body sprites), drawn at the ship scaled/faded by transition progress;
  black fade quad over everything except text. Reduce Motion: fade only.

## Verification

Headless: simulation tests (this environment has no Swift toolchain — tests are written
but must be run on the Mac / CI). Manual on Mac: fly out past 6,000, press `j`, jump
Haven→Vesper and back, Reduce Motion on/off, frame summaries within budget.
