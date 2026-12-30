/// When the frame loop publishes the pause flag to `ScreenModel` (033 FR-008, research R9): on its first
/// frame, because the model outlives the loop and may still hold the previous loop's flag, and then on
/// every change. The loop numbers the publishes with the system clock, so a new loop's always follow the
/// old one's.
struct PausePublisher {
    private var published: Bool?

    mutating func shouldPublish(_ paused: Bool) -> Bool {
        guard paused != published else { return false }
        published = paused
        return true
    }
}
