import SwiftUI

/// The keys the game answers to (033 FR-005): the one place a key-remapping setting would change.
struct KeyBindings {
    /// Pauses and resumes.
    var pause: KeyEquivalent = .space
    /// Starts and stops boosting (SKY-126).
    var boost: KeyEquivalent = "b"

    /// Opens the galaxy map (SKY-56).
    var map: KeyEquivalent = "m"

    /// Flies the plotted route (SKY-56), and orders the emergency jump home (SKY-116).
    var jump: KeyEquivalent = "j"
    var emergencyJump: KeyEquivalent = "e"

    #if SWIFTSKY_INSTRUMENTATION
    /// Under `--debug-shields` only: damages the ship, and asks for an on-demand regeneration.
    var debugHit: KeyEquivalent = "h"
    var debugRegenerate: KeyEquivalent = "g"
    /// Under `--debug-gun` only: starts and stops the gun.
    var debugFire: KeyEquivalent = "f"
    #endif
}
