# Contract: Engine Flames (031)

- C1 After any advance of at least one tick, `lastEngineActivity` is the activity of
  the final tick; a zero-tick advance leaves it unchanged.
- C2 Autopilot ticks record the input the law chose; explicit-input ticks record that
  input; both record angular acceleration actually applied.
- C3 No-order, docked and jump-transition ticks record `.zero`; jump alignment
  records its turn-only activity.
- C4 Angular acceleration > 0 (counter-clockwise) selects nose-right + tail-left,
  < 0 nose-left + tail-right, = 0 neither. Thrust = 0 draws no main plume.
- C5 Flame origins derive from the same blended pose and whole-pixel centre as the
  sprite; lengths and widths scale with backing scale (1x/2x/3x).
- C6 Drawing allocates nothing per frame: one pipeline built once, stack instances
  and uniforms through `setVertexBytes`/`setFragmentBytes`.
- C7 Reduce Motion changes only flicker, never which flames show or their intensity.
