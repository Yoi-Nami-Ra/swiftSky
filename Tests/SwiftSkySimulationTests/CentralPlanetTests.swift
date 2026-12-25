import SwiftSkySimulation
import Testing

/// The central planet landmark (034 FR-001, SKY-40): fixed at the origin,
/// 200 world units across, and nothing else — no state, so nothing for the
/// autopilot, prediction, collision or gravity to consult.
@Suite("CentralPlanet")
struct CentralPlanetTests {
    @Test("The planet sits at the origin at 200 world units")
    func landmarkValues() {
        #expect(CentralPlanet.position == .zero)
        #expect(CentralPlanet.size == 200)
    }
}
