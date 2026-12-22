# Research (029)

- SKY-54 already landed: `GalaxyMap` with neighbours/route, loaded from `star-systems.json`;
  only Haven has stations, so market data stays Haven's tables — after a jump there is no
  station to dock at in Vesper/Quill/Anvil yet, which degrades safely (no dock targets).
- Every shipped system's star is fixed at the origin, so "system centre" is the origin and
  the radius rule needs no per-system data. Haven's outermost orbit radius is 4,800; 6,000
  puts the jump edge clear of all bodies in every shipped system.
- Alignment reuses `Ship.step` with a turn-only `ControlInput`, so turn limits and heading
  wrapping stay the one implementation (004).
- The docking transition precedent (026): state transitions live on `SimulationState`,
  evaluated in `Simulation.advance`'s loop, never in the shared `tick`, so path prediction
  never jumps.
