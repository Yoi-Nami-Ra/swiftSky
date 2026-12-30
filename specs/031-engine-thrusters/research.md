# Research: Engine and Thruster Flames (031)

- R1 Recorded angular acceleration is the actual change in rate over the tick, not
  the requested target: `Ship.step` snaps onto the target rate within one step, so
  near the target the applied acceleration is smaller than the limit. The flame must
  show what fired, and steady turn must read exactly zero.
- R2 No-order ticks record zero even though the neutral input spins the ship down:
  the ticket settles this, and station-keeping must read quiet.
- R3 Pair geometry: heading zero is +x and positive angular acceleration is
  counter-clockwise (004 FR-004), so in (forward, left) ship axes left is the
  counter-clockwise side. Jets point outward, away from the hull, and the reaction
  on the ship is opposite the exhaust: a nose-right jet (exhaust to the right)
  pushes the nose left, and a tail-left jet pushes the tail right — both torques
  counter-clockwise, so that pair fires for positive angular acceleration. The
  mirrored pair (nose-left + tail-right) produces clockwise torque. (An earlier
  draft had the pair inverted, as if the exhaust direction were the force on the
  ship; Iskra's review caught it.)
- R4 One instanced draw of at most three quads with `setVertexBytes` follows the
  order-overlay pattern and allocates nothing; no vertex buffer, no per-frame objects.
- R5 Premultiplied "over" blending (`one`/`oneMinusSourceAlpha`), with the alpha at
  2.5 times the plume's strength, clamped to 1. The dim edge then covers more than it
  lights, so it draws a dark orange outline over the nearly white star, where a normal
  launch puts the ship; over the dark space background there is little to cover and the
  plume still reads as a glow. The sprite drawn after covers nozzle roots. (First
  version: additive, `one`/`one`. Added light cannot show over the star: the jets were
  invisible there and the main plume barely visible.)
- R6 Flicker is a shader function of the frame timestamp the renderer already
  receives; Reduce Motion sets the flicker amount uniform to zero, leaving shape and
  intensity untouched. The setting arrives by `SurfaceEvent`, like the jump intent's.
