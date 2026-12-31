import Metal
import QuartzCore
import SwiftSkySimulation
import SwiftUI

#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// C33 — the pure mapping (FR-014): while a screen is open, the surface is hidden from assistive
/// technology; when the screen closes, it is not — the surface's 001 FR-009 label and traits are
/// reachable again, exactly as `MetalSurfaceView.configureAccessibility()` set them, which this
/// mapping never touches (the mapping is the only input to the hidden state). The per-platform
/// spelling that applies it (`accessibilityElementsHidden` on the `UIView`,
/// `setAccessibilityHidden` on the `NSView` — see the note in `updateNSView`) is C32's mechanism,
/// applied below.
func surfaceHidden(screenOpen: Bool) -> Bool {
    screenOpen
}

/// Bridges the `CAMetalLayer`-backed view into SwiftUI.
///
/// This is the whole of SwiftUI's involvement in what the user sees: create a scene, host a surface.
/// It draws nothing (FR-007). A representable is the thinnest available bridge — SwiftUI has no native
/// way to host a Metal layer, and `MTKView` was rejected because it would take over the draw loop on the
/// main thread (research.md R5, R6).
///
/// One file serves both platforms, differing only in the protocol conformance and the `make…View`
/// signature. That is FR-014's "thinnest possible boundary" in practice.
struct MetalSurface {
    let device: any MTLDevice

    /// Whether a management screen is open over the surface (025 FR-014, contracts C32–C33): a plain
    /// input the body re-evaluation carries, so an open or close re-runs `update…View` with the new
    /// value and nothing else does — data publishes never re-evaluate the host (C16). The screen
    /// model's `isDocked` is its only source (027 M1: the docked screen's open state).
    let screenOpen: Bool

    /// Whether the game is paused (033 FR-008): the surface's accessibility value and its Pause or
    /// Resume action.
    let paused: Bool

    /// The boost status (SKY-126): the rest of the accessibility value, and the boost action.
    let boost: BoostStatus

    /// What the jump fuel plate says (SKY-116), as part of the surface's accessibility value.
    let jumpText: String?

    /// Called once with the layer the frame loop's display link should attach to. Returns the sink the
    /// view pushes surface events and, on iOS, taps into, which the loop drains at a frame boundary
    /// (FR-029, FR-031, 008 FR-004).
    let attach: (CAMetalLayer) -> (SurfaceEvent) -> Void

    /// `@MainActor` because everything it touches is: `MetalSurfaceView` is an `NSView`/`UIView`
    /// subclass, so its initialiser and properties are main-actor isolated.
    ///
    /// The annotation is needed even though both callers are already on the main actor. The isolation
    /// `NSViewRepresentable`/`UIViewRepresentable` confers reaches `makeNSView`/`makeUIView` in the
    /// extensions below, not this struct's own body — a conformance declared in an extension does not
    /// isolate the original type declaration. Without it, Swift 6 reports three main-actor violations
    /// here (SC-015).
    @MainActor
    fileprivate func makeSurfaceView() -> MetalSurfaceView {
        let view = MetalSurfaceView(device: device)
        view.onSurfaceChange = attach(view.metalLayer)
        return view
    }
}

#if os(macOS)

extension MetalSurface: NSViewRepresentable {
    func makeNSView(context: Context) -> MetalSurfaceView { makeSurfaceView() }

    func updateNSView(_ view: MetalSurfaceView, context: Context) {
        // The only update: the surface's VoiceOver reachability swaps with the screen's open state
        // (025 FR-014, C32). The mapping is C33; this spelling is the platform's own. C32 named
        // `setAccessibilityElementsHidden` for macOS, but AppKit has no such method in this SDK —
        // the compiler rejects it on `NSView` — so the representable applies the same mapping
        // through `setAccessibilityHidden`, AppKit's own accessibility-hidden attribute, which
        // VoiceOver treats the same way (verified in quickstart check 12). The view's own geometry
        // tracking is untouched — SwiftUI state still never drives what is drawn (FR-001, FR-012b).
        view.setAccessibilityHidden(surfaceHidden(screenOpen: screenOpen))
        // Hiding covers what is inside an element; the surface is one itself, so it also stops being one.
        view.setAccessibilityElement(!surfaceHidden(screenOpen: screenOpen))
        view.updateGameAccessibility(paused: paused, boost: boost, jumpText: jumpText)
    }
}

#else

extension MetalSurface: UIViewRepresentable {
    func makeUIView(context: Context) -> MetalSurfaceView { makeSurfaceView() }

    func updateUIView(_ view: MetalSurfaceView, context: Context) {
        // See the macOS note above.
        view.accessibilityElementsHidden = surfaceHidden(screenOpen: screenOpen)
        view.isAccessibilityElement = !surfaceHidden(screenOpen: screenOpen)
        view.updateGameAccessibility(paused: paused, boost: boost, jumpText: jumpText)
    }
}

#endif
