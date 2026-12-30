# Implementation Plan: Engine and Thruster Flames (031, SKY-41)

**Constitution**: v1.1.0 — activity recording is simulation logic with headless tests
(Principle II); placement maths is pure rendering-layer value code, also tested; the
shader/pipeline are visual and verified manually (Principle II exemption). One pipeline
built once, one instanced draw, stack values through `setVertexBytes`/`setFragmentBytes`
— no hot-path allocation (Principle III). Reduce Motion honoured (Principle IV). No
particle system or general effects abstraction (Principle V).

## Design

- `EngineActivity` (simulation): thrust + signed angular acceleration of the last
  tick, stored on `SimulationState` as `lastEngineActivity`. `Ship.step` returns the
  activity it applied — angular acceleration is the actual rate change over dt, so a
  snap onto the target rate records the smaller real value. Both `Simulation.advance`
  entry points and the jump tick record it; no-order/docked/transition ticks record
  `.zero`.
- `EngineFlamePlacement` (rendering): pure placement from pose, camera, surface and
  activity. Nozzle positions are fractions of `GameSpace.shipLength`; the centre is
  snapped to a whole pixel exactly as `ShipSpritePlacement` snaps the sprite, so
  flames and sprite share the drawn pose. At most three flames: main plus one pair.
- `EngineFlames` (rendering): one pipeline, premultiplied blending (R5), instanced quads
  expanded in the vertex shader; fragment shader shapes a teardrop plume with a hot
  core, cooling edge and optional flicker. Uniforms carry surface size, time and
  flicker amount (0 under Reduce Motion).
- `Renderer.encodeShip` draws flames immediately before the sprite, so nozzles are
  covered by the hull and `--no-ship` hides flames too. `Renderer.reduceMotion` is
  set from the platform layer through a `SurfaceEvent`, read on the main thread from
  SwiftUI's environment — the loop and logic never read accessibility settings.
- `CLAUDE.md`: 031 joins built-so-far and key locations.

## Verification

Headless: new simulation suite for recorded activity; new rendering suite for pair
selection and placement at 1x/2x/3x. This environment has no Swift toolchain — tests
run on the Mac / CI (`./Scripts/verify.sh`). Manual: four-phase screenshot/recording,
`--debug-ship-spin`, Reduce Motion on/off, `allocs=0`, frame budget, iOS and macOS.
