// Pause.swift — the active pause (033, SKY-94): the one transition of `SimulationState.paused`.
// Both `Simulation.advance` overloads obey the flag; orders are accepted as in flight.

extension SimulationState {
    /// Pauses or resumes (033 FR-001). Does nothing while docked or while the map is open.
    public mutating func togglePause() {
        guard docked == nil, !mapOpen else { return }
        paused.toggle()
    }
}
