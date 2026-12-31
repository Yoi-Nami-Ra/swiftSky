import SwiftUI
import Testing

@testable import SwiftSkyPlatform

/// The default keys (033 FR-005).
@Suite("Key bindings")
struct KeyBindingsTests {
    @Test("Space pauses and B boosts by default")
    func defaults() {
        #expect(KeyBindings().pause.character == KeyEquivalent.space.character)
        #expect(KeyBindings().boost.character == "b")
    }
}
