import Testing

@testable import SwiftSkyPlatform

/// The pure accessibility mapping (025 FR-014, contracts C32–C33, quickstart check 4's suite):
/// `surfaceHidden` is the contract — `true` while a screen is open, `false` while closed — and it
/// is the ONLY input to the surface's hidden state. The mapping is a pure platform-layer value with
/// a single `Bool` parameter, so "the mapping is the only input" holds by construction: no view, no
/// device, no publish is involved, and the surface's 001 FR-009 label and traits — set once in
/// `MetalSurfaceView.configureAccessibility()`, which the mapping and the representable's update
/// path never touch — are unchanged by any call (the on-device reachability swap itself is
/// quickstart check 12, Principle II's visual exemption; these tests are its headless half).
@Suite("Surface accessibility mapping")
struct SurfaceAccessibilityTests {
    // MARK: - Both branches (C32's rule)

    @Test("Open hides the surface from assistive technology")
    func openHides() {
        #expect(surfaceHidden(screenOpen: true))
    }

    @Test("Closed shows the surface — the 001 FR-009 element is reachable again (FR-014)")
    func closedShows() {
        #expect(!surfaceHidden(screenOpen: false))
    }

    // MARK: - The mapping is the only input

    @Test("The hidden state toggles exactly with the open state — no other input exists")
    func togglesExactlyWithOpenState() {
        // Every open state maps to exactly one hidden state, and the two swap with each other:
        // open/closed is the whole rule (C32), nothing else participates in the decision.
        for screenOpen in [false, true] {
            #expect(surfaceHidden(screenOpen: screenOpen) == screenOpen)
        }
    }

    @Test("Calls are order-independent — no hidden state, no side channel (FR-014)")
    func orderIndependent() {
        // A pure mapping of one parameter: any call sequence yields the same results, so the
        // surface's reachability after a leave is exactly what it was before the screen opened —
        // the 001 FR-009 label and traits never change, only reachability does.
        let mixedOrder = [true, false, false, true, false, true, true, false]
        for screenOpen in mixedOrder {
            #expect(surfaceHidden(screenOpen: screenOpen) == screenOpen)
        }
        // And the last state wins: hidden always equals the open state it was given.
        #expect(surfaceHidden(screenOpen: mixedOrder.last!) == mixedOrder.last!)
    }
}
