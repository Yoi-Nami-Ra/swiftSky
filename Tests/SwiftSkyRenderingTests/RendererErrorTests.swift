import Testing

@testable import SwiftSkyRendering

/// The renderer's initialisation failures as the FR-026 diagnostic sees them
/// (007 FR-005, contract C14).
@Suite("RendererError")
struct RendererErrorTests {
    @Test(
        "Every ship-image failure has the one stable code",
        arguments: ["ship.png is missing from the app", "its texture could not be created"]
    )
    func shipImageUnavailable(reason: String) {
        let error = RendererError.shipImageUnavailable(reason: reason)
        #expect(error.diagnosticCode == "ship_image_unavailable")
    }

    @Test(
        "Every body-image failure has the one stable code (024 FR-012, contract C28)",
        arguments: ["star.png is missing from the app", "planet.png: its texture could not be created"]
    )
    func bodyImageUnavailable(reason: String) {
        let error = RendererError.bodyImageUnavailable(reason: reason)
        #expect(error.diagnosticCode == "body_image_unavailable")
    }

    @Test("A background-image failure has its own stable code (SKY-35)")
    func backgroundImageUnavailable() {
        let error = RendererError.backgroundImageUnavailable(reason: "space.jpg is missing from the app")
        #expect(error.diagnosticCode == "background_image_unavailable")
    }

    @Test("A pause-HUD failure has its own stable code (033)")
    func pauseHUDUnavailable() {
        let error = RendererError.pauseHUDUnavailable(reason: "word: its texture could not be created")
        #expect(error.diagnosticCode == "pause_hud_unavailable")
    }

    @Test("Every case has its own diagnostic code")
    func codesAreDistinct() {
        let all: [RendererError] = [
            .noGraphicsDevice,
            .shaderLibraryUnavailable,
            .shaderFunctionMissing(name: "f"),
            .pipelineStateCreationFailed(underlying: "u"),
            .geometryBufferCreationFailed,
            .shipImageUnavailable(reason: "r"),
            .bodyImageUnavailable(reason: "r"),
            .backgroundImageUnavailable(reason: "r"),
            .pauseHUDUnavailable(reason: "r"),
        ]
        #expect(Set(all.map(\.diagnosticCode)).count == all.count)
    }
}
