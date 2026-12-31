import Foundation

/// A vertical scroll as a zoom factor (SKY-45): exponential, so equal scrolls zoom by equal ratios and
/// scrolling back returns to the same scale.
enum ScrollZoom {
    /// Per point of a trackpad's precise delta: about 140 points double the scale.
    static let precisePerPoint = 0.005
    /// Per line of a mouse wheel's delta: about 10% a notch.
    static let wheelPerLine = 0.1

    static func factor(deltaY: Double, isPrecise: Bool) -> Double {
        guard deltaY.isFinite else { return 1 }
        return exp(deltaY * (isPrecise ? precisePerPoint : wheelPerLine))
    }
}
