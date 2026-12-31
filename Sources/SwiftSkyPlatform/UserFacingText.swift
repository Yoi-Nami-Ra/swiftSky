import Foundation
import SwiftSkyRendering
import SwiftSkySimulation

/// Every user-facing string, looked up in this package's `Resources/Localizable.xcstrings` (SKY-15).
///
/// The platform layer owns all user-facing wording. A new string gets a key in the catalog and a member
/// here, with no `defaultValue`, so that a missing entry shows as its key and the tests catch it.
/// English is the only language. Debug-overlay text is developer-only and does not belong here.
public enum UserFacingText {
    /// The renderer-failure notice's heading and accessibility label (001 FR-024).
    static var failureTitle: String { String(localized: "failure.title", bundle: .module) }

    static var quit: String { String(localized: "failure.quit", bundle: .module) }

    /// The game surface's accessibility label (001 FR-009).
    static var surfaceAccessibilityLabel: String { String(localized: "surface.accessibilityLabel", bundle: .module) }

    /// The macOS Close menu item; public because the app target declares the menu.
    public static var closeMenuItem: String { String(localized: "menu.close", bundle: .module) }

    /// The docked screen's wording (027 FR-004, FR-006, FR-010, research R7, SKY-15): every string
    /// the docked screen shows or announces, through the catalog with no `defaultValue` like all
    /// the rest. The screen is a shipping feature, not a debug aid, so the members are compiled in
    /// every build; the screen's file (`Sources/SwiftSkyPlatform/Screens/DockedScreen.swift`) is
    /// their only reader among views.
    ///
    /// The title's format (FR-004): `%@` is the docked body's name — the format precedent is
    /// `failure.shipImageUnavailable`'s `String(format:)` member.
    static func dockedTitle(_ name: String) -> String {
        String(format: String(localized: "docked.title", bundle: .module), name)
    }

    /// The title's fallback (FR-004): an empty or absent name shows the localized "Docked" wording
    /// alone — never a blank title. Defensive: 024 validates every name non-empty at load.
    static var dockedTitleFallback: String { String(localized: "docked.titleFallback", bundle: .module) }

    /// The Leave control (FR-005): posts the `leave` intent through the loop's event queue.
    static var dockedLeave: String { String(localized: "docked.leave", bundle: .module) }

    /// The Trade entry (FR-006): posts the `openMarketRequested` intent, offered only at a station.
    static var dockedTrade: String { String(localized: "docked.trade", bundle: .module) }

    /// The title's accessibility label (FR-010, research R7). `%@` is the docked body's name —
    /// the element that receives assistive focus on open announces where the ship is.
    static func dockedTitleAccessibilityLabel(_ name: String) -> String {
        String(format: String(localized: "docked.title.accessibilityLabel", bundle: .module), name)
    }

    /// The Leave control's accessibility label (FR-005, FR-010).
    static var dockedLeaveAccessibilityLabel: String {
        String(localized: "docked.leave.accessibilityLabel", bundle: .module)
    }

    /// The Trade entry's accessibility label (FR-006, FR-010).
    static var dockedTradeAccessibilityLabel: String {
        String(localized: "docked.trade.accessibilityLabel", bundle: .module)
    }

    /// The Refuel control (SKY-116).
    static var dockedRefuel: String { String(localized: "docked.refuel", bundle: .module) }

    static var dockedRefuelAccessibilityLabel: String {
        String(localized: "docked.refuel.accessibilityLabel", bundle: .module)
    }

    /// The jump fuel plate (SKY-116); the docked screen shows the first line too.
    static func jumpFuel(_ fuel: Int, capacity: Int) -> String {
        String(format: String(localized: "jump.fuel", bundle: .module), fuel, capacity)
    }

    static func jumpNext(_ system: String, cost: Int) -> String {
        String(format: String(localized: "jump.next", bundle: .module), system, cost)
    }

    static func jumpNextNotEnoughFuel(_ system: String, cost: Int) -> String {
        String(format: String(localized: "jump.nextNotEnoughFuel", bundle: .module), system, cost)
    }

    static func jumpEmergency(_ system: String, fee: Int) -> String {
        String(format: String(localized: "jump.emergency", bundle: .module), system, fee)
    }

    /// A line with the key that does it.
    static func jumpKeyHint(_ line: String, key: String) -> String {
        String(format: String(localized: "jump.keyHint", bundle: .module), line, key)
    }

    /// The galaxy map's title, which the fuel plate names when no route is plotted (SKY-56).
    static var mapTitle: String { String(localized: "map.title", bundle: .module) }

    /// The galaxy map's wording (SKY-56), beside its title.
    static var mapActionOpen: String { String(localized: "map.action.open", bundle: .module) }

    static var mapFly: String { String(localized: "map.fly", bundle: .module) }

    static var mapUndockAndFly: String { String(localized: "map.undockAndFly", bundle: .module) }

    static var mapFuelShort: String { String(localized: "map.fuelShort", bundle: .module) }

    static var mapUnderway: String { String(localized: "map.underway", bundle: .module) }

    static var mapSelectPrompt: String { String(localized: "map.selectPrompt", bundle: .module) }

    static func mapLeg(from: String, to: String, fuel: Int, isLegal: Bool) -> String {
        let legality = isLegal ? String(localized: "map.leg.legal", bundle: .module) : mapState(.knownUnlicensed)
        return String(format: String(localized: "map.leg", bundle: .module), from, to, fuel, legality)
    }

    static func mapTotal(_ fuel: Int) -> String {
        String(format: String(localized: "map.total", bundle: .module), fuel)
    }

    static func mapResultRoute(_ system: String) -> String {
        String(format: String(localized: "map.result.route", bundle: .module), system)
    }

    static func mapResultHere(_ system: String) -> String {
        String(format: String(localized: "map.result.here", bundle: .module), system)
    }

    static func mapResultNoLanes(_ system: String) -> String {
        String(format: String(localized: "map.result.noLanes", bundle: .module), system)
    }

    static func mapResultNotCharted(_ system: String) -> String {
        String(format: String(localized: "map.result.notCharted", bundle: .module), system)
    }

    static func mapState(_ state: ChartState) -> String {
        switch state {
        case .licensed: String(localized: "map.state.licensed", bundle: .module)
        case .knownUnlicensed: String(localized: "map.state.unlicensed", bundle: .module)
        case .unknown: String(localized: "map.state.unknown", bundle: .module)
        case .storyHidden: String(localized: "map.state.withheld", bundle: .module)
        }
    }

    static var mapSystemHere: String { String(localized: "map.system.here", bundle: .module) }

    static var mapSystemSelected: String { String(localized: "map.system.selected", bundle: .module) }

    static var mapSystemUnknown: String { String(localized: "map.system.unknown", bundle: .module) }

    static var mapSystemWithheld: String { String(localized: "map.system.withheld", bundle: .module) }

    /// Why a jump order was refused.
    static func jumpRejection(_ rejection: JumpRejection) -> String {
        switch rejection {
        case .insufficientFuel: String(localized: "jump.rejection.insufficientFuel", bundle: .module)
        case .insideJumpRadius: String(localized: "jump.rejection.insideJumpRadius", bundle: .module)
        case .alreadyJumping: String(localized: "jump.rejection.alreadyJumping", bundle: .module)
        case .docked: String(localized: "jump.rejection.docked", bundle: .module)
        case .noRoutePlotted: String(localized: "jump.rejection.noRoutePlotted", bundle: .module)
        case .alreadyHome: String(localized: "jump.rejection.alreadyHome", bundle: .module)
        case .enoughFuelToReachHome: String(localized: "jump.rejection.enoughFuelToReachHome", bundle: .module)
        case .notNeighbour, .laneUnknown, .laneStoryHidden, .destinationUnknown, .destinationStoryHidden:
            String(localized: "jump.rejection.noRoute", bundle: .module)
        }
    }

    /// The market screen's wording (028 FR-013–FR-016, contracts/market-screen.md C12, C13,
    /// SKY-15): every string the market screen shows or announces, through the catalog with no
    /// `defaultValue` like all the rest. The screen is a shipping feature, so the members are
    /// compiled in every build; the screen's file (`Sources/SwiftSkyPlatform/Screens/`
    /// `MarketScreen.swift`) is their only reader among views. Rejection reasons cross from the
    /// logic layer as values (`TradeRejection`) and are worded only here — the logic layer never
    /// sees a display string (FR-016).
    ///
    /// The price labels tell the two prices apart by wording — "buy price" is what the player
    /// pays, "sell price" what the station pays — never by colour (FR-013). The number formats'
    /// `%d`s are whole credits or items.

    /// The market screen's title.
    static var marketTitle: String { String(localized: "market.title", bundle: .module) }

    /// The wallet, with its whole-credit count.
    static func marketCredits(_ credits: Int) -> String {
        String(format: String(localized: "market.credits", bundle: .module), credits)
    }

    /// The hold's used and total cargo space.
    static func marketHold(used: Int, capacity: Int) -> String {
        String(format: String(localized: "market.hold", bundle: .module), used, capacity)
    }

    /// The hold line's accessibility label: the same two numbers in words, not around a slash (SKY-131).
    static func marketHoldAccessibilityLabel(used: Int, capacity: Int) -> String {
        String(format: String(localized: "market.hold.accessibilityLabel", bundle: .module), capacity, used)
    }

    /// The hold's free cargo space. A hold over capacity has 0 free, never less (SKY-130).
    static func marketHoldFree(used: Int, capacity: Int) -> String {
        String(format: String(localized: "market.holdFree", bundle: .module), max(0, capacity - used))
    }

    /// How much cargo space one item of a commodity takes (SKY-131).
    static func marketItemSize(_ size: Int) -> String {
        String(format: String(localized: "market.itemSize", bundle: .module), size)
    }

    /// The most items of one commodity the player can buy now (SKY-131).
    static func marketBuyMaximum(_ maximum: Int) -> String {
        String(format: String(localized: "market.buyMaximum", bundle: .module), maximum)
    }

    /// The same line when nothing can be bought. `reason` is a rejection message, a full sentence.
    static func marketBuyBlocked(_ reason: String) -> String {
        String(format: String(localized: "market.buyBlocked", bundle: .module), reason)
    }

    /// The station's buy price for one commodity — what the player pays per item.
    static func marketBuyPrice(_ price: Int) -> String {
        String(format: String(localized: "market.buyPrice", bundle: .module), price)
    }

    /// The station's sell price for one commodity — what the station pays per item.
    static func marketSellPrice(_ price: Int) -> String {
        String(format: String(localized: "market.sellPrice", bundle: .module), price)
    }

    /// How many items of one commodity are held.
    static func marketAmountHeld(_ amount: Int) -> String {
        String(format: String(localized: "market.amountHeld", bundle: .module), amount)
    }

    /// The row's amount control's label, with the chosen number of items.
    static func marketAmount(_ amount: Int) -> String {
        String(format: String(localized: "market.amount", bundle: .module), amount)
    }

    /// The amount control's accessibility label, naming the row's commodity.
    static func marketAmountAccessibilityLabel(_ commodity: String) -> String {
        String(format: String(localized: "market.amount.accessibilityLabel", bundle: .module), commodity)
    }

    /// The amount control's accessibility value: the chosen number of items.
    static func marketAmountAccessibilityValue(_ amount: Int) -> String {
        String(format: String(localized: "market.amount.accessibilityValue", bundle: .module), amount)
    }

    /// The row's Buy action — posts one `tradeRequested` buy.
    static var marketBuy: String { String(localized: "market.buy", bundle: .module) }

    /// The Buy action's accessibility label, naming the row's commodity.
    static func marketBuyAccessibilityLabel(_ commodity: String) -> String {
        String(format: String(localized: "market.buy.accessibilityLabel", bundle: .module), commodity)
    }

    /// The row's Sell action — posts one `tradeRequested` sell.
    static var marketSell: String { String(localized: "market.sell", bundle: .module) }

    /// The Sell action's accessibility label, naming the row's commodity.
    static func marketSellAccessibilityLabel(_ commodity: String) -> String {
        String(format: String(localized: "market.sell.accessibilityLabel", bundle: .module), commodity)
    }

    /// The market's back control — posts `closeMarketRequested`, closing to the docked screen.
    static var marketBack: String { String(localized: "market.back", bundle: .module) }

    /// The rejection messages (FR-015, C13), mapped from the receipt's `TradeRejection` value in
    /// the screen: the user-reachable reasons by name, the unreachable ones
    /// (`negativeAmount`, `unknownCommodity`, `amountOverflow` — the controls cannot produce
    /// them) through the generic safety wording.
    static var marketRejectionNotEnoughCredits: String {
        String(localized: "market.rejection.notEnoughCredits", bundle: .module)
    }

    static var marketRejectionNotEnoughHoldSpace: String {
        String(localized: "market.rejection.notEnoughHoldSpace", bundle: .module)
    }

    static var marketRejectionNotEnoughCargoHeld: String {
        String(localized: "market.rejection.notEnoughCargoHeld", bundle: .module)
    }

    static var marketRejectionNotDocked: String {
        String(localized: "market.rejection.notDocked", bundle: .module)
    }

    static var marketRejectionGeneric: String {
        String(localized: "market.rejection.generic", bundle: .module)
    }

    /// The pause (033 FR-008, FR-009): `pausePaused` is also the surface's accessibility value while
    /// paused, and both it and `pauseResumed` are announced.
    static var pausePaused: String { String(localized: "pause.paused", bundle: .module) }

    static var pauseResumed: String { String(localized: "pause.resumed", bundle: .module) }

    /// The surface's accessibility actions.
    static var pauseActionPause: String { String(localized: "pause.action.pause", bundle: .module) }

    static var pauseActionResume: String { String(localized: "pause.action.resume", bundle: .module) }

    /// The surface's boost action (SKY-126).
    static var boostActionStart: String { String(localized: "boost.action.start", bundle: .module) }

    static var boostActionStop: String { String(localized: "boost.action.stop", bundle: .module) }

    /// The boost part of the surface's accessibility value, or `nil` while there is nothing to say.
    static func boostState(_ status: BoostStatus) -> String? {
        switch status {
        case .unavailable, .ready: nil
        case .on: String(localized: "boost.on", bundle: .module)
        case .depleted: String(localized: "boost.depleted", bundle: .module)
        }
    }

    /// What a change of boost status announces, or `nil` for one the player need not hear.
    static func boostAnnouncement(from old: BoostStatus, to new: BoostStatus) -> String? {
        if let state = boostState(new) { return state }
        return old == .on ? String(localized: "boost.off", bundle: .module) : nil
    }

    /// What failed, for the renderer-failure notice and the FR-026 log line.
    static func explanation(for error: RendererError) -> String {
        switch error {
        case .noGraphicsDevice:
            String(localized: "failure.noGraphicsDevice", bundle: .module)
        case .shaderLibraryUnavailable:
            String(localized: "failure.shaderLibraryUnavailable", bundle: .module)
        case .shaderFunctionMissing(let name):
            String(format: String(localized: "failure.shaderFunctionMissing", bundle: .module), name)
        case .pipelineStateCreationFailed(let underlying):
            String(format: String(localized: "failure.pipelineStateCreationFailed", bundle: .module), underlying)
        case .geometryBufferCreationFailed:
            String(localized: "failure.geometryBufferCreationFailed", bundle: .module)
        case .shipImageUnavailable(let reason):
            String(format: String(localized: "failure.shipImageUnavailable", bundle: .module), reason)
        case .bodyImageUnavailable(let reason):
            String(format: String(localized: "failure.bodyImageUnavailable", bundle: .module), reason)
        case .backgroundImageUnavailable(let reason):
            String(format: String(localized: "failure.backgroundImageUnavailable", bundle: .module), reason)
        case .pauseHUDUnavailable(let reason):
            String(format: String(localized: "failure.pauseHUDUnavailable", bundle: .module), reason)
        }
    }
}
