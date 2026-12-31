/// Advances the simulation.
///
/// `advance` is a pure function of the state, a whole number of ticks and, optionally, one control input
/// (without one, the state's autopilot chooses each tick's input, 006 FR-011): no clock,
/// no randomness, no I/O, no global state (FR-012c as extended by 004, FR-015, FR-033). The same inputs
/// always produce the same output, which is what SC-013's byte-identical guarantee across ten headless
/// runs rests on.
///
/// Note there is no actor, no lock, and no isolation annotation anywhere in this layer. Isolation is
/// the frame loop's responsibility (FR-028); these types simply don't need it, and adding it here
/// would force every simulation test to become asynchronous for no benefit (FR-012c, FR-012d).
public enum Simulation {
    /// Advances `state` by `ticks` fixed timesteps, flown by the autopilot.
    ///
    /// With an order, each tick's input is the one the autopilot chooses for that tick, from the state
    /// at its start, so advancing n ticks at once is bit-identical to advancing one tick n times
    /// (006 FR-011). Without an order every tick gets the neutral input, exactly as before 006 — which
    /// is why the frame loop's call is unchanged until something issues orders (004 FR-010).
    ///
    /// - Parameters:
    ///   - state: The current state.
    ///   - ticks: Whole ticks to advance. `0` is legal and returns `state` unchanged.
    /// - Returns: The state after `ticks` advances.
    public static func advance(_ state: SimulationState, ticks: Int) -> SimulationState {
        var previousPose = ShipPose(state.playerShip)
        return advance(state, ticks: ticks, previousPose: &previousPose)
    }

    /// `advance(_:ticks:)`, also recording the ship's pose from immediately before the last tick
    /// (013 FR-005, research R4).
    ///
    /// The returned state is bit-identical to `advance(_:ticks:)`'s. `previousPose` is left alone when
    /// `ticks` is 0, so on a frame that advances no tick the drawing keeps blending between the same two
    /// poses; on a multi-tick frame it is the pose one tick before the result, never the one before the
    /// frame.
    ///
    /// While the order carries a dock target, the docked condition is evaluated at **every tick
    /// boundary, before the tick, from the ship state at that boundary** — the state the tick is
    /// evaluated from (026 FR-006, the 020 precedent, research R3). When it holds, the docking
    /// transition (FR-007) runs at that state — the order, its phase and the planned path are cleared,
    /// velocity and rate of turn are set to exactly zero, `docked` records the target — and the
    /// remaining ticks of the advance are no-ops for the ship, while `tickCount` still advances by all
    /// requested ticks, so orbiting bodies keep moving (024 FR-003). The check is deliberately **not**
    /// in `tick`, which the path prediction shares: a predicted path never docks mid-prediction
    /// (research R3). Without a dock target the flight is bit-identical to before 026 — the check is
    /// one optional-field read.
    public static func advance(
        _ state: SimulationState,
        ticks: Int,
        previousPose: inout ShipPose
    ) -> SimulationState {
        var next = state
        advance(&next, ticks: ticks, previousPose: &previousPose)
        return next
    }

    /// `advance(_:ticks:previousPose:)` in place, for the frame loop: a state nothing else holds is
    /// advanced without copying its ship table, so without allocating (SKY-127).
    public static func advance(
        _ state: inout SimulationState,
        ticks: Int,
        previousPose: inout ShipPose
    ) {
        // Paused: no tick runs and the tick count holds (033 FR-002).
        guard ticks > 0, !state.paused else { return }
        var docked = false
        let boosting = state.booster.isOn
        var boostStopped = false
        for index in 0..<ticks {
            if index == ticks - 1 { previousPose = ShipPose(state.playerShip) }
            if !docked,
               let target = state.autopilot.order?.dockTarget,
               Docking.isDocked(ship: state.playerShip, target: target) {
                // The docking transition (026 FR-007, contracts/docking.md C7) — the state
                // method, where the state it changes lives. `docked` stops the loop: the
                // remaining ticks are no-ops, the tick count still advances below.
                state.dock(at: target)
                state.lastEngineActivity = .zero
                docked = true
            } else if !docked, state.jump != nil {
                // A jump flies instead of the autopilot (029 FR-003, FR-004): align,
                // transition, arrive — the docking check above cannot fire, since a
                // jump order cleared the move order it reads.
                state.lastEngineActivity = state.advanceJump()
            } else if !docked {
                state.lastEngineActivity = tick(
                    &state.ships[state.playerShipSlot], &state.autopilot, &state.booster
                )
            } else {
                // Docked mid-advance: the remaining ticks fire nothing (031 C3).
                state.lastEngineActivity = .zero
            }
            if state.jumpFadeTicksRemaining > 0 { state.jumpFadeTicksRemaining -= 1 }
            // Shields and battery recharge every tick, docked or not (SKY-59, SKY-95, SKY-119).
            state.ships[state.playerShipSlot].tickSystems()
            // The battery ran out this tick: the rest of the flight is unboosted (SKY-126).
            if boosting, !boostStopped, !state.booster.isOn {
                boostStopped = true
                state.predictPath(atTick: state.tickCount + UInt64(index + 1))
            }
        }
        state.tickCount += UInt64(ticks)
    }

    /// One tick flown by the autopilot: the input it chooses for `ship`, then the ship stepped with it.
    ///
    /// The phase the autopilot records is evaluated from the ship at the start of the tick (006 research
    /// R6). Shared by `advance(_:ticks:)` and the path prediction, so a predicted path is the real flight
    /// by construction rather than by keeping two copies of these lines in step (010 FR-002, research R3).
    /// - Returns: the tick's engine activity (031 FR-001), or `.zero` with no order:
    ///   the neutral input still spins the ship down, but a no-order tick records
    ///   nothing firing, so station-keeping reads quiet (031 research R2). The path
    ///   prediction ignores the return — it flies copies, never the real state.
    @inline(__always)
    @discardableResult
    static func tick(
        _ ship: inout Ship, _ autopilot: inout Autopilot, _ booster: inout Booster
    ) -> EngineActivity {
        let (input, boostDemand) = autopilot.command(for: ship)
        // An order that has arrived has no burn left: the booster goes off with it (SKY-126).
        if autopilot.phase == .arrived { booster = .off }
        let multiplier = booster.fire(demand: boostDemand, energy: &ship.energy)
        let activity = ship.step(input, thrustMultiplier: multiplier)
        return autopilot.order == nil ? .zero : activity
    }

    /// Advances `state` by `ticks` fixed timesteps, every one of them driven by `input`.
    ///
    /// Every tick of one call gets the same input, so advancing n ticks at once is bit-identical to
    /// advancing one tick n times (004 FR-011). The autopilot is bypassed and left untouched: its order
    /// and phase survive, and it resumes from the resulting ship on the next autopilot-driven advance
    /// (006 FR-011, clarifications). The booster is the autopilot's, so these ticks never boost and never
    /// draw for it (SKY-126).
    ///
    /// While `state.docked` is non-`nil` the ship is not stepped at all — the frozen-ship rule: no
    /// input of any kind moves a moored ship (026 FR-007, contracts/docking.md C10, research R9). The
    /// tick count still advances by all requested ticks, and the ship flies normally again the tick
    /// after `undock()`.
    ///
    /// - Parameters:
    ///   - state: The current state.
    ///   - ticks: Whole ticks to advance. `0` is legal and returns `state` unchanged.
    ///   - input: What the ship is asked to do on each of those ticks.
    /// - Returns: The state after `ticks` advances.
    public static func advance(
        _ state: SimulationState,
        ticks: Int,
        input: ControlInput
    ) -> SimulationState {
        var previousPose = ShipPose(state.playerShip)
        return advance(state, ticks: ticks, input: input, previousPose: &previousPose)
    }

    /// `advance(_:ticks:input:)`, also recording the ship's pose from immediately before the last tick,
    /// exactly as `advance(_:ticks:previousPose:)` does (013 FR-005).
    public static func advance(
        _ state: SimulationState,
        ticks: Int,
        input: ControlInput,
        previousPose: inout ShipPose
    ) -> SimulationState {
        var next = state
        advance(&next, ticks: ticks, input: input, previousPose: &previousPose)
        return next
    }

    /// `advance(_:ticks:input:previousPose:)` in place (SKY-127).
    public static func advance(
        _ state: inout SimulationState,
        ticks: Int,
        input: ControlInput,
        previousPose: inout ShipPose
    ) {
        // Paused: no tick runs and the tick count holds (033 FR-002).
        guard ticks > 0, !state.paused else { return }
        if state.docked == nil {
            for _ in 1..<ticks {
                state.lastEngineActivity = state.ships[state.playerShipSlot].step(input)
            }
            previousPose = ShipPose(state.playerShip)
            state.lastEngineActivity = state.ships[state.playerShipSlot].step(input)
        } else {
            state.lastEngineActivity = .zero
            // The frozen ship (C10): no tick is stepped, so the docked ship keeps its exact bits;
            // the tick count still advances below. `previousPose` is the pose it holds — the ship
            // does not move between ticks while docked.
            previousPose = ShipPose(state.playerShip)
        }
        // Shields and battery recharge whether or not the ship moved (SKY-59, SKY-95, SKY-119).
        for _ in 0..<ticks {
            state.ships[state.playerShipSlot].tickSystems()
        }
        state.tickCount += UInt64(ticks)
    }
}
