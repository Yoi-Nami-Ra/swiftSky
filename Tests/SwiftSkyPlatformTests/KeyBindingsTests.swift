import SwiftUI
import Testing

@testable import SwiftSkyPlatform

/// The default keys (033 FR-005).
@Suite("Key bindings")
struct KeyBindingsTests {
    @Test("Space pauses by default")
    func pauseIsSpace() {
        #expect(KeyBindings().pause.character == KeyEquivalent.space.character)
    }
}
