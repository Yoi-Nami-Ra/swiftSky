// SaveTriggers.swift — which state goes to which save slot (032 FR-010, FR-011). Pure; the noted
// copies are inline, so nothing here allocates.

import SwiftSkySimulation

struct SaveTriggers {
    /// What is waiting to be written; the last note of each slot wins.
    struct Pending {
        var checkpoint: SimulationState?
        var resume: SimulationState?
    }

    private var docked: Bool
    private var pending = Pending()

    /// `docked` is the loaded state's, so a launch writes nothing.
    init(docked: Bool) {
        self.docked = docked
    }

    /// Notes an undock: the docked state before the event to the checkpoint, so trades are in it.
    mutating func eventApplied(before: SimulationState, after: SimulationState) {
        docked = after.docked != nil
        guard before.docked != nil, after.docked == nil else { return }
        pending.checkpoint = before
        pending.resume = after
    }

    /// Notes a dock, which happens inside an advance.
    mutating func advanced(to state: SimulationState) {
        let isDocked = state.docked != nil
        if isDocked, !docked {
            pending.checkpoint = state
            pending.resume = state
        }
        docked = isDocked
    }

    mutating func takePending() -> Pending? {
        guard pending.checkpoint != nil || pending.resume != nil else { return nil }
        defer { pending = Pending() }
        return pending
    }
}
