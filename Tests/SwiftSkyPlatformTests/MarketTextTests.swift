import Testing

@testable import SwiftSkyPlatform
import SwiftSkySimulation

/// The market's strings (028 FR-013–FR-016, contracts/market-screen.md C12, C13, SKY-15;
/// quickstart check 13): every `UserFacingText` member the market screen reads resolves to
/// catalog wording — never its key, never a dangling format — and every `TradeRejection`
/// value the receipt can carry maps to a message, so no rejection can reach the screen
/// unworded (FR-015's "never a silent no-op" rests on the mapping being total). The screen holds
/// no raw user-facing string literal (FR-016) — the structural grep is quickstart check 14c's
/// (T023); these tests pin the runtime half: what the members resolve to. The members are
/// compiled in every build, so these tests run in every build too.
@Suite("Market text")
struct MarketTextTests {
    // MARK: - Every member resolves to catalog wording, not its key (C12)

    @Test("The fixed market strings resolve to their English wording")
    func fixedStringsResolve() {
        #expect(!UserFacingText.marketTitle.isEmpty)
        #expect(!UserFacingText.marketTitle.hasPrefix("market."))
        #expect(!UserFacingText.marketBuy.isEmpty)
        #expect(!UserFacingText.marketBuy.hasPrefix("market."))
        #expect(!UserFacingText.marketSell.isEmpty)
        #expect(!UserFacingText.marketSell.hasPrefix("market."))
        #expect(!UserFacingText.marketBack.isEmpty)
        #expect(!UserFacingText.marketBack.hasPrefix("market."))
    }

    @Test("The formatted market strings resolve with their numbers, no dangling formats")
    func formattedStringsResolve() {
        let credits = UserFacingText.marketCredits(1_000)
        #expect(credits.contains("1000"))
        #expect(!credits.contains("%"))
        #expect(!credits.hasPrefix("market."))

        #expect(UserFacingText.marketHold(used: 5, capacity: 20) == "5 / 20 cargo")
        #expect(UserFacingText.marketHoldFree(used: 5, capacity: 20) == "Free cargo space: 15")
        // Over capacity (SKY-130): the overfill shows, a negative free space does not.
        #expect(UserFacingText.marketHold(used: 60, capacity: 20) == "60 / 20 cargo")
        #expect(UserFacingText.marketHoldFree(used: 60, capacity: 20) == "Free cargo space: 0")
        #expect(
            UserFacingText.marketHoldAccessibilityLabel(used: 5, capacity: 20)
                == "Cargo capacity: 20, used: 5"
        )
        #expect(UserFacingText.marketItemSize(3) == "Cargo space per item: 3")

        let held = UserFacingText.marketAmountHeld(3)
        #expect(held.contains("3"))
        #expect(!held.contains("%"))
        #expect(!held.hasPrefix("market."))

        // The stepper draws no value of its own: the label must show the chosen amount.
        #expect(UserFacingText.marketAmount(7) == "Amount: 7")
    }

    @Test("A row shows the most that can be bought, or why nothing can (SKY-131)")
    func buyLimitWording() {
        // The same money and space, for an item of size 1 and of size 3.
        #expect(MarketScreen.buyLimitText(for: BuyLimit(credits: 1_000, price: 10, size: 1, free: 20)) == "Most you can buy: 20")
        #expect(MarketScreen.buyLimitText(for: BuyLimit(credits: 1_000, price: 10, size: 3, free: 20)) == "Most you can buy: 6")
        #expect(
            MarketScreen.buyLimitText(for: BuyLimit(credits: 9, price: 10, size: 1, free: 20))
                == "Most you can buy: 0. Not enough credits."
        )
        #expect(
            MarketScreen.buyLimitText(for: BuyLimit(credits: 1_000, price: 10, size: 3, free: 2))
                == "Most you can buy: 0. Not enough hold space."
        )
        // Over capacity: the same reason, not a negative maximum.
        #expect(
            MarketScreen.buyLimitText(for: BuyLimit(credits: 1_000, price: 10, size: 1, free: -40))
                == "Most you can buy: 0. Not enough hold space."
        )
    }

    @Test("A row's controls name their commodity to assistive technology (C7)")
    func rowControlsNameTheCommodity() {
        #expect(UserFacingText.marketAmountAccessibilityLabel("Water") == "Water amount")
        #expect(UserFacingText.marketAmountAccessibilityValue(7) == "7")
        #expect(UserFacingText.marketBuyAccessibilityLabel("Water") == "Buy Water")
        #expect(UserFacingText.marketSellAccessibilityLabel("Water") == "Sell Water")
    }

    @Test("The two prices are told apart by wording, never by colour (FR-013, C7)")
    func pricesDifferByWording() {
        // The same number, different labels: the only way the player — and VoiceOver — tells
        // the station's two prices apart is the wording around them.
        let buy = UserFacingText.marketBuyPrice(12)
        let sell = UserFacingText.marketSellPrice(12)
        #expect(buy != sell)
        #expect(buy.contains("12"))
        #expect(sell.contains("12"))
        #expect(!buy.hasPrefix("market."))
        #expect(!sell.hasPrefix("market."))
    }

    // MARK: - Every rejection reason maps to a message (C13, FR-015)

    @Test("Every TradeRejection maps to non-empty catalog wording")
    func everyRejectionMapsToAMessage() {
        let all: [TradeRejection] = [
            .notDockedAtStation, .negativeAmount, .unknownCommodity, .amountOverflow,
            .notEnoughHoldSpace, .notEnoughCredits, .notEnoughCargoHeld,
        ]
        for rejection in all {
            let message = MarketScreen.message(for: rejection)
            #expect(!message.isEmpty)
            #expect(!message.hasPrefix("market."))
        }
    }

    @Test("The user-reachable reasons map to their own names; the others to the generic one")
    func namedRejectionsMapByName() {
        // The four the controls can provoke, each with its own wording (FR-015's named reasons).
        let named: [TradeRejection: String] = [
            .notEnoughCredits: UserFacingText.marketRejectionNotEnoughCredits,
            .notEnoughHoldSpace: UserFacingText.marketRejectionNotEnoughHoldSpace,
            .notEnoughCargoHeld: UserFacingText.marketRejectionNotEnoughCargoHeld,
            .notDockedAtStation: UserFacingText.marketRejectionNotDocked,
        ]
        for (rejection, wording) in named {
            #expect(MarketScreen.message(for: rejection) == wording)
        }
        // The three the controls cannot produce (a stepper cannot post a negative amount or a
        // non-integer, and the row indices come from the list itself) map to the generic safety
        // wording, so even a stale or crafted request still shows something (C12's mapping).
        let generic = UserFacingText.marketRejectionGeneric
        #expect(MarketScreen.message(for: .negativeAmount) == generic)
        #expect(MarketScreen.message(for: .unknownCommodity) == generic)
        #expect(MarketScreen.message(for: .amountOverflow) == generic)
    }

    @Test("A receipt shows a message only when it names a rejection (C13)")
    func receiptMessageDerivation() {
        // The zero launch receipt: no trade applied, nothing shown.
        let launch = TradeReceipt(
            seq: 0, direction: .buy, commodityIndex: 0, amount: 0, accepted: false, rejection: nil
        )
        #expect(MarketScreen.rejectionMessage(for: launch) == nil)

        // An accepted trade: the numbers refresh, no message.
        let accepted = TradeReceipt(
            seq: 1, direction: .buy, commodityIndex: 0, amount: 3, accepted: true, rejection: nil
        )
        #expect(MarketScreen.rejectionMessage(for: accepted) == nil)

        // A rejection: its reason's message.
        let rejected = TradeReceipt(
            seq: 2, direction: .buy, commodityIndex: 1, amount: 5, accepted: false,
            rejection: .notEnoughCredits
        )
        #expect(
            MarketScreen.rejectionMessage(for: rejected)
                == UserFacingText.marketRejectionNotEnoughCredits
        )

        // A repeated identical rejection differs in seq alone — the message shows again (C3).
        let repeated = TradeReceipt(
            seq: 3, direction: .buy, commodityIndex: 1, amount: 5, accepted: false,
            rejection: .notEnoughCredits
        )
        #expect(
            MarketScreen.rejectionMessage(for: repeated)
                == UserFacingText.marketRejectionNotEnoughCredits
        )
        #expect(repeated != rejected)
    }
}
