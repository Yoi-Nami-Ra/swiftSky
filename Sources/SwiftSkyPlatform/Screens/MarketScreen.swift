import SwiftSkySimulation
import SwiftUI

/// The market screen (028 FR-012–FR-016, contracts/market-screen.md C6–C11, research R11;
/// 027's docked screen as the pattern): the second management screen under 001 FR-007a — a
/// SwiftUI view the surface host shows over the Metal surface as a plain conditional layer,
/// never a modal presentation, whose visibility is a pure function of the model's `marketOpen`
/// property (the host's single conditional is the whole of the rule). Nothing here shows,
/// hides or dismisses anything: only a published snapshot's flag closes the screen — Back posts
/// the close intent, and the closing publish on the applying frame is what removes the layer
/// (C1, C10). The docked screen beneath stays open the whole time; Back returns to it and posts
/// **only** `closeMarketRequested`, never the leave intent — Escape activating Back on macOS can
/// therefore never undock the ship (C10, research R11). No animation or transition exists
/// anywhere in this view, 027's precedent: insertion without one is what makes Reduce Motion a
/// no-op by construction.
///
/// The screen owns no simulation state (FR-017): every value it shows is a read of the model,
/// one property per snapshot field, and every action posts exactly one intent through
/// `poster`, the host's main-thread event path (the same queue and drain the move orders ride,
/// 025 FR-010) — the screen never mutates the wallet, the hold or any simulation state, and it
/// never decides a trade outcome: the state's own applied receipt is the only thing that
/// renders a rejection (Principle I's one-way flow). The one view-local state is the rows'
/// whole-number amounts — pure input state, validated at apply, never a copy of simulation truth.
/// There is no timer, no clock, no tick counter and no live-updating text (SKY-91's finding).
///
/// Accessibility (FR-013, FR-016, contracts C7, Principle IV): every element is labelled by its
/// own catalog wording in the visual order the layout gives; the two prices are told apart by
/// wording — "buy price" against "sell price" — never by colour (there is no colour state at
/// all); a rejection is announced, not silent: the receipt message receives assistive focus when
/// a rejected receipt lands, the same `@AccessibilityFocusState` mechanic as the title's on-open
/// focus (027's precedent). Default text styles follow Dynamic Type through the largest
/// accessibility size; every numeric text renders with fixed-width digits so an unchanged value
/// does not relayout (C9, 025 FR-004). The strings are the catalog members `UserFacingText`
/// defines (SKY-15, C12): this file holds no raw user-facing string literal — names and numbers
/// are data (022's commodity list, the wallet's whole credits), and the row amount control is a
/// stepper, which cannot produce a negative or a non-integer amount (research R11) — the whole
/// rule, sign included, is the apply's to enforce.
struct MarketScreen: View {
    /// The channel's main-thread landing (025 FR-007, 028 contracts/market-screen.md): the
    /// screen's only data source — read-only, `private(set)` on the model, so only a published
    /// snapshot writes it. Holds the market's open flag, the wallet, the receipt, the station's
    /// price rows, the hold facts and the loaded commodity list for the row names (C12).
    let model: ScreenModel

    /// Posts the screen's intents — the host's main-thread event path (025 FR-010): one queue,
    /// applied at a frame boundary in posted order. Back posts `closeMarketRequested`; each row
    /// action posts exactly one `tradeRequested` with its own direction, row index and amount.
    let poster: (SurfaceEvent) -> Void

    /// The assistive-focus landing on the title (027's mechanic): set in the layer's `onAppear`,
    /// so the open is announced rather than silent. UI focus mechanics, not a copy of the
    /// snapshot's data; it resets with the view when the layer leaves the hierarchy.
    @AccessibilityFocusState private var titleFocused: Bool

    /// The assistive-focus landing on the rejection message (C7): set when a published receipt
    /// names a rejection, so VoiceOver announces the message instead of the screen sitting
    /// silently on a no-op (FR-015's "never silent").
    @AccessibilityFocusState private var receiptFocused: Bool

    var body: some View {
        ZStack {
            // The opaque cover (027 FR-001's pattern): a solid colour, full-scene including
            // under the safe-area insets exactly like the surface beneath (001 FR-003), near-black
            // rather than black so the cover is distinguishable from the surface's own black sky.
            Color(white: 0.12)
                .ignoresSafeArea()

            // The content (FR-013): the title, the wallet, the hold's used and free space, one row
            // per commodity and Back. The scroll view is what makes the largest Dynamic Type size
            // and the narrowest Split View width usable: the rows wrap and scroll instead of
            // clipping (C7, C8). Default text styles, no fixed sizes (027's rule); the layer
            // declares the dark colour scheme for its content like the docked screen does.
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(UserFacingText.marketTitle)
                        .font(.title2)
                        .accessibilityFocused($titleFocused)

                    // The wallet and the hold (FR-013), fixed-width digits so a publish that
                    // changed nothing relayouts nothing (C9).
                    Text(UserFacingText.marketCredits(model.credits))
                        .monospacedDigit()
                    Text(
                        UserFacingText.marketHold(
                            used: model.holdUsed,
                            capacity: model.holdCapacity
                        )
                    )
                    .monospacedDigit()
                    .accessibilityLabel(
                        UserFacingText.marketHoldAccessibilityLabel(
                            used: model.holdUsed,
                            capacity: model.holdCapacity
                        )
                    )
                    // The free space is an element of its own, so VoiceOver reads it apart (SKY-131).
                    Text(
                        UserFacingText.marketHoldFree(
                            used: model.holdUsed,
                            capacity: model.holdCapacity
                        )
                    )
                    .monospacedDigit()

                    // The last applied trade's rejection, when there is one (FR-015): the
                    // reason's catalog message — never a silent no-op, never a colour-only cue.
                    // The zero receipt (no trade applied yet) and an accepted receipt show
                    // nothing; a repeated identical rejection still lands here, its `seq` having
                    // made it a publish at all (C3).
                    if let message = Self.rejectionMessage(for: model.tradeReceipt) {
                        Text(message)
                            .accessibilityFocused($receiptFocused)
                    }

                    // One row per commodity of the loaded list (FR-013, FR-014): the name from
                    // the list the model holds (C12 — the snapshot carries no strings), both of
                    // the station's prices and the items held from the published rows, the item
                    // size and the most that can be bought (SKY-131), the
                    // whole-number amount control and the two actions. A list that failed to load
                    // shows no rows — the degraded launch's market never opens (C3's total
                    // degradation).
                    if let commodities = model.commodities {
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(0..<commodities.count, id: \.self) { index in
                                MarketRow(
                                    index: index,
                                    name: commodities[index].name,
                                    size: commodities[index].size,
                                    row: model.marketPrices[index],
                                    buyLimit: BuyLimit(
                                        credits: model.credits,
                                        price: model.marketPrices[index].buy,
                                        size: commodities[index].size,
                                        free: model.holdCapacity - model.holdUsed
                                    ),
                                    amountHeld: model.holdAmounts[index],
                                    poster: poster
                                )
                            }
                        }
                    }

                    // Back (C10): posts the close intent and nothing else — the market closes to
                    // the docked screen beneath, which is still open, and the ship stays docked.
                    // On macOS, Escape activates Back as the button's keyboard shortcut — the
                    // platform's expected dismissal key — and the screen has no other shortcut:
                    // no key can undock the ship from here.
                    Button(UserFacingText.marketBack) {
                        poster(.closeMarketRequested)
                    }
                    #if os(macOS)
                        .keyboardShortcut(.escape, modifiers: [])
                    #endif
                }
                .padding(24)
                .frame(maxWidth: 640, alignment: .leading)
            }
        }
        .colorScheme(.dark)
        // The focus move (027's mechanic): the layer enters the hierarchy exactly when the
        // model's market flag turns true, and the state set here lands on the title above, so
        // VoiceOver announces the open.
        .onAppear { titleFocused = true }
        // The rejection announcement (C7, FR-015): a published receipt that names a rejection
        // moves assistive focus to the message, so it is read rather than missed. The publish's
        // cadence carries the receipt (C2); the focus is a UI mechanic, not data.
        .onChange(of: model.tradeReceipt) { _, receipt in
            if Self.rejectionMessage(for: receipt) != nil {
                receiptFocused = true
            }
        }
    }

    /// The message a receipt's rejection shows, or `nil` when the receipt names no rejection
    /// (C13): the accepted trades, the zero launch receipt and — defensively — a receipt with
    /// no reason all show nothing. Pure and `nonisolated` (a `View`'s static members are
    /// main-actor-isolated by default; this derives from pure values only), so the mapping is
    /// headless-testable (`MarketTextTests`, quickstart check 13) from any context, and this
    /// view is its only caller.
    nonisolated static func rejectionMessage(for receipt: TradeReceipt) -> String? {
        guard !receipt.accepted, let rejection = receipt.rejection else { return nil }
        return message(for: rejection)
    }

    /// A row's buy maximum, with the reason when nothing can be bought (SKY-131). Pure and `nonisolated`,
    /// like `rejectionMessage(for:)`.
    nonisolated static func buyLimitText(for limit: BuyLimit) -> String {
        if let blocked = limit.blocked {
            return UserFacingText.marketBuyBlocked(message(for: blocked))
        }
        return UserFacingText.marketBuyMaximum(limit.maximum)
    }

    /// The rejection reason's catalog wording (C13, FR-015): every `TradeRejection` value maps
    /// to a message, the user-reachable reasons by name and the ones the controls cannot
    /// produce through the generic safety wording (contracts C12's mapping). Pure and
    /// `nonisolated`, so the totality is headless-testable — no reason can reach the screen
    /// unworded.
    nonisolated static func message(for rejection: TradeRejection) -> String {
        switch rejection {
        case .notEnoughCredits: UserFacingText.marketRejectionNotEnoughCredits
        case .notEnoughHoldSpace: UserFacingText.marketRejectionNotEnoughHoldSpace
        case .notEnoughCargoHeld: UserFacingText.marketRejectionNotEnoughCargoHeld
        case .notDockedAtStation: UserFacingText.marketRejectionNotDocked
        case .negativeAmount, .unknownCommodity, .amountOverflow: UserFacingText.marketRejectionGeneric
        }
    }
}

/// One commodity's market row (FR-013, FR-014): the name, the station's buy price, the
/// station's sell price, the item size, the items held, the most that can be bought, a whole-number amount control and the Buy and Sell
/// actions — each action posts exactly one `tradeRequested` for this row and nothing else. The
/// amount is view-local input state (`@State`), validated at apply and never a copy of
/// simulation truth; the stepper cannot produce a negative or a non-integer amount (research
/// R11), and the range's upper bound is a convenience of the control, not a rule — the trade
/// rule at apply is the last word on every amount.
private struct MarketRow: View {
    /// The row's commodity index — the snapshot row's, posted in the trade request and
    /// validated at apply.
    let index: Int

    /// The commodity's display name, from the list the model holds (C12).
    let name: String

    /// Cargo space one item takes (SKY-131).
    let size: Int

    /// The station's prices for this commodity (C4): `buy` what the player pays, `sell` what
    /// the station pays.
    let row: MarketPriceRow

    /// The most the player can buy now, or why nothing (SKY-131). Shown only: it disables no control, and
    /// the trade rule at apply decides.
    let buyLimit: BuyLimit

    /// The items of this commodity the hold carries (FR-013).
    let amountHeld: Int

    /// Posts the row's two actions' intents.
    let poster: (SurfaceEvent) -> Void

    /// The whole-number amount the row's actions trade — view-local, starting at 0.
    @State private var amount = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name)
                .font(.headline)

            // The two prices, told apart by wording never colour (FR-013), the item size, the items
            // held and the buy maximum — fixed-width digits throughout (C9). The layout wraps at the largest Dynamic Type
            // size and the narrowest widths: each text is its own wrapping line, no fixed
            // frames (C7, C8).
            VStack(alignment: .leading, spacing: 4) {
                Text(UserFacingText.marketBuyPrice(row.buy))
                    .monospacedDigit()
                Text(UserFacingText.marketSellPrice(row.sell))
                    .monospacedDigit()
                Text(UserFacingText.marketItemSize(size))
                    .monospacedDigit()
                Text(UserFacingText.marketAmountHeld(amountHeld))
                    .monospacedDigit()
                Text(MarketScreen.buyLimitText(for: buyLimit))
                    .monospacedDigit()
            }

            // The amount control (FR-014) and the two actions, each posting exactly one trade
            // intent for this row (FR-014) — no optimistic state change, no local outcome: the
            // published receipt is the only thing that renders what happened (FR-015).
            HStack(spacing: 16) {
                Stepper(value: $amount, in: 0...99) {
                    // A stepper draws no value of its own, so the label carries it.
                    Text(UserFacingText.marketAmount(amount))
                        .monospacedDigit()
                }
                .accessibilityLabel(UserFacingText.marketAmountAccessibilityLabel(name))
                .accessibilityValue(UserFacingText.marketAmountAccessibilityValue(amount))
                Button(UserFacingText.marketBuy) {
                    poster(.tradeRequested(TradeRequest(direction: .buy, commodityIndex: index, amount: amount)))
                }
                .accessibilityLabel(UserFacingText.marketBuyAccessibilityLabel(name))
                Button(UserFacingText.marketSell) {
                    poster(.tradeRequested(TradeRequest(direction: .sell, commodityIndex: index, amount: amount)))
                }
                .accessibilityLabel(UserFacingText.marketSellAccessibilityLabel(name))
            }
        }
    }
}
