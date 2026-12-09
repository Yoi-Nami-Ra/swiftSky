import SwiftUI
import SwiftSkyPlatform

/// macOS entry point.
///
/// Everything here is scene declaration and the Close menu command (FR-014). The interesting
/// choice is `Window` rather than `WindowGroup`, and it is doing three jobs at once:
///
///   * exactly one window can exist (FR-006c)
///   * no New Window command, and no Window menu entry that opens or lists a window (FR-006c)
///   * closing the window terminates the app (FR-006d)
///
/// None of them needs custom code. The first and third are `Window`'s documented behaviour. The second
/// is observed, not documented: Apple's `Window` page says the Windows menu lists singleton windows, yet
/// with this as the primary scene none was listed on macOS 27.2 (001 quickstart, check 9). An OS update
/// could change that, so re-run check 9 after one. `WindowGroup` with
/// `.commandsRemoved()` would have suppressed the menu item but left the app running with no window and
/// no way to get one back — a dead end that would then have needed explicit termination logic
/// (research.md R7).
@main
struct SwiftSkyApp: App {
    var body: some Scene {
        Window("swiftSky", id: "main") {
            GameSurfaceView()
                // FR-006a: minimum 640×360, enforced through content minimums by
                // `.windowResizability(.contentMinSize)` below. Aspect ratio is deliberately NOT
                // locked — the surface must fill any legal size, and full screen imposes the display's
                // own aspect anyway.
                .frame(minWidth: 640, minHeight: 360)
                .background(.black)
        }
        // FR-006a: opens at 1280×720.
        .defaultSize(width: 1280, height: 720)
        .windowResizability(.contentMinSize)
        // `Window` adds no File menu, so there is no Close item. This one acts as the close button of
        // the key window: the game window (FR-006d), or the About panel when that is in front.
        .commands {
            CommandGroup(replacing: .saveItem) {
                Button(UserFacingText.closeMenuItem) { NSApp.keyWindow?.performClose(nil) }
                    .keyboardShortcut("w")
            }
        }
    }
}
