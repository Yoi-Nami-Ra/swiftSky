# Data Model (029)

- `JumpOrder`: originIndex, destinationIndex, heading (map travel direction, radians),
  phase (aligning | transitioning(ticksRemaining, totalTicks)), reduceMotion.
- `SimulationState.currentSystemIndex: Int` (0 at launch), `jump: JumpOrder?`.
- `JumpRejection`: notNeighbour, docked, insideJumpRadius, alreadyJumping.
- Arrival fade: `jumpFadeTicksRemaining` on the state, set at arrival to the transition
  length, counted down per tick; the renderer reads fade alpha from jump/fade progress.
