import Foundation

/// The view's scale in points per world unit, and its smoothed change (SKY-45).
///
/// Input gives a factor, never a scroll delta, so any gesture can drive it. The target clamps to
/// `minimum...maximum`; the drawn value follows it, or jumps to it under Reduce Motion. A plain value:
/// changing it allocates nothing.
public struct CameraZoom: Sendable, Equatable {
    /// Zoomed all the way out: twice the default span.
    public static let minimum = 0.5
    /// Zoomed all the way in: half the default span.
    public static let maximum = 2.0
    /// One world unit is one point.
    public static let standard = 1.0

    /// The time constant of the approach to the target, in seconds.
    static let smoothingSeconds = 0.08
    /// Closer to the target than this ratio's distance from 1, the value snaps to it.
    static let snapTolerance = 0.001

    /// The scale to draw with.
    public private(set) var current = CameraZoom.standard
    /// The scale the player asked for, always within the limits.
    public private(set) var target = CameraZoom.standard

    public init() {}

    /// Multiplies the target by `factor` (above 1 zooms in), clamped. A factor that is not finite and
    /// positive changes nothing.
    public mutating func zoom(by factor: Double) {
        guard factor.isFinite, factor > 0 else { return }
        target = min(max(target * factor, Self.minimum), Self.maximum)
    }

    /// Moves `current` towards the target by one frame of `seconds`, evenly in ratio terms.
    public mutating func advance(seconds: Double, reduceMotion: Bool) {
        guard current != target else { return }
        let remaining = seconds.isFinite && seconds > 0 ? exp(-seconds / Self.smoothingSeconds) : 1
        let next = target * pow(current / target, remaining)
        current = reduceMotion || abs(next / target - 1) < Self.snapTolerance ? target : next
    }
}
