# Feature Specification: Engine and Thruster Flames

**Feature Branch**: `031-engine-thrusters` (spec number 031)
**Created**: 2026-12-25
**Status**: Draft
**Input**: SKY-41. Show the ship's engines firing — a main-engine plume while it burns
and small rotation-thruster jets while its turn rate changes — so the autopilot's turn,
burn, flip and brake can be read at a glance.

## Clarifications (settled 2026-12-24)

- Flames are procedural Metal shader shapes from the start. No mock, sprite or other
  art from `design/`, and no new design files.
- Acceptance is visual: screenshot/recording of turn, burn, flip and brake, plus the
  ticket's done-when. Nothing fires while keeping station at rest.
- Reduce Motion keeps the flames and their intensity readable but removes flicker.
- Sound, particle trails, damage/fuel effects and redrawing `ship.png` are out of scope.

## User Scenarios

1. Given a move order, when the autopilot turns, burns, flips and brakes, then rotation
   jets, the main plume, rotation jets and the main plume show in that order.
2. Given a steady turn or a ship keeping station at rest, then no thruster jet shows.
3. Given `--debug-ship-spin`, then thrusters fire only while the spin speeds up.
4. Given Reduce Motion, then flames hold steady instead of flickering.

## Functional Requirements

- FR-001: The logic layer records the last tick's main thrust (0...1) and signed
  angular acceleration actually applied, for autopilot, explicit-input and jump ticks.
  A no-order, docked or jump-transition tick records zeros.
- FR-002: The main nozzle is at the tail; four rotation nozzles sit nose-left,
  nose-right, tail-left and tail-right, positioned as fractions of ship length in
  GameSpace and matched to `ship.png` by eye.
- FR-003: Counter-clockwise angular acceleration fires nose-right and tail-left;
  clockwise fires nose-left and tail-right; zero fires neither pair. The jets
  point outward, so the reaction pushes each end toward the opposite side: a
  nose-right jet shoves the nose left and a tail-left jet shoves the tail right,
  which is the counter-clockwise couple (research R3).
- FR-004: Flames are drawn with the ship from the same blended pose as the sprite.
  Main plume length and brightness follow thrust; thruster jets follow the magnitude
  of angular acceleration. A deadband keeps noise dark: thrust at or below 0.02 of
  full and angular acceleration at or below 0.02 of the ship's limit draw nothing,
  and intensity above the deadband is rescaled from it so flames grow from zero.
- FR-005: Flames are procedural in a Metal shader, built once, drawn in one instanced
  draw of at most three flames, with no per-frame heap allocation.
- FR-006: Reduce Motion removes flicker only; intensity remains visible.
- FR-007: Tests cover recorded activity for both advance entry points and no order,
  thruster pair by sign, and placement maths at 1x, 2x and 3x.

## Success Criteria

- SC-001: The four autopilot phases are distinguishable from the flames alone.
- SC-002: Check 25 still reports `allocs=0` on no-input frames on iOS and macOS.
- SC-003: Frame times stay within budget with flames firing.
