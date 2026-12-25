# Data Model: Engine and Thruster Flames (031)

- `EngineActivity`: `thrust: Double` in 0...1, `angularAcceleration: Double` signed
  rad/s², positive counter-clockwise. `.zero` is both fields zero. Plain value,
  copied with `SimulationState.lastEngineActivity`; launch value `.zero`.
- `EngineFlamePlacement.Flame`: kind (main, noseLeft, noseRight, tailLeft,
  tailRight), origin and unit direction in surface pixels, length and half-width in
  pixels, intensity 0...1. At most three per placement, in fixed inline storage.
- Nozzle fractions of ship length (forward, left): main (-0.40, 0), nose
  (0.28, ±0.14), tail (-0.30, ±0.36), matched to `ship.png` by eye: at 0.28
  forward the hull is only about 0.15 lengths half-wide.
