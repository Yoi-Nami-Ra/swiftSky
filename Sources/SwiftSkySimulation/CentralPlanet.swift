// CentralPlanet.swift — the landmark planet at the world origin (034, SKY-40).
//
// A fixed reference point the ship flies around: a world position and a size,
// and nothing else. It is deliberately not part of `SimulationState` and not a
// `StarSystemBody`: it has no collision and no gravity, and the autopilot and
// path prediction ignore it — the ship flies over it. Keeping it two constants
// means the per-tick state stays exactly as it was (no heap, nothing to save),
// and the rendering layer reads the same values the tests pin down.

/// The central planet: a landmark at the world origin (034 FR-001).
public enum CentralPlanet {
    /// The planet's world position: the origin, fixed for the whole run.
    public static let position = Vector2.zero

    /// The edge of its drawn square, world units (034 FR-002). The disc the
    /// off-screen arrow tests against is the inscribed circle, radius 100.
    public static let size: Double = 200
}
