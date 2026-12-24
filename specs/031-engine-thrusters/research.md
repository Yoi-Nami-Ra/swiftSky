# Research: Engine and Thruster Flames (031)

- R1 Recorded angular acceleration is the actual change in rate over the tick, not
  the requested target: `Ship.step` snaps onto the target rate within one step, so
  near the target the applied acceleration is smaller than the limit. The flame must
  show what fired, and steady turn must read exactly zero.
- R2 No-order ticks record zero even though the neutral input spins the ship down:
  the ticket settles this, and station-keeping must read quiet.
- R3 Pair geometry: with forward/left ship axes, a sideways jet at the nose-left or
  tail-right produces counter-clockwise torque; the mirrored pair produces clockwise.
  Jets point outward, away from the hull.
- R4 One instanced draw of at most three quads with `setVertexBytes` follows the
  order-overlay pattern and allocates nothing; no vertex buffer, no per-frame objects.
- R5 Additive blending (`one`/`one`) suits a glowing plume over the space background
  and makes overlapping core/edge falloff brighten naturally; the sprite drawn after
  covers nozzle roots.
- R6 Flicker is a shader function of the frame timestamp the renderer already
  receives; Reduce Motion sets the flicker amount uniform to zero, leaving shape and
  intensity untouched. The setting arrives by `SurfaceEvent`, like the jump intent's.
