# Contract: Engine Flames (031)

- C1 After any advance of at least one tick, `lastEngineActivity` is the activity of
  the final tick; a zero-tick advance leaves it unchanged.
- C2 Autopilot ticks record the input the law chose; explicit-input ticks record that
  input; both record angular acceleration actually applied.
- C3 No-order, docked and jump-transition ticks record `.zero`; jump alignment
  records its turn-only activity.
- C4 Angular acceleration above the deadband (0.02 of the ship's limit) selects
  nose-right + tail-left when positive (counter-clockwise) and nose-left +
  tail-right when negative; at or below the deadband neither pair draws. Thrust
  at or below 0.02 draws no main plume. Intensity is rescaled from the deadband.
- C5 Flame origins derive from the same blended pose and whole-pixel centre as the
  sprite; lengths and widths scale with backing scale (1x/2x/3x).
- C6 Drawing allocates nothing per frame: one pipeline built once, stack instances
  and uniforms through `setVertexBytes`/`setFragmentBytes`.
- C7 Reduce Motion changes only flicker, never which flames show or their intensity.
