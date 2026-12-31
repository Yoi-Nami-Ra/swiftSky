// Trade.swift — the trade rules: the wallet, the market-open flag, the receipt and the
// buy/sell transition (028, SKY-53).
//
// The whole money side of the market in one file, beside the state fields it extends
// (`SimulationState`'s `credits`, `marketOpen`, `tradeReceipt` — the `setOrder` precedent's
// discipline: the transition lives in the logic layer where the state it changes lives).
// Every rule is a pure function of its inputs — no clock, no randomness, no I/O, no global
// state — and none allocates: whole-credit integer arithmetic only, overflow-checked and
// never wrapping (spec FR-009, research R4, R14). The hold's own `add`/`remove` stay the last
// word on cargo (spec FR-010); the money checks layer around them and add no hold rule.

/// Which way money flows at a station (028 data-model): the player paying the station for
/// cargo, or the station paying the player for it.
public enum TradeDirection: Sendable, Equatable {
    /// The player buys: the wallet pays the station's asking price, the hold gains items.
    case buy
    /// The player sells: the station pays its bid price, the hold loses items.
    case sell
}

/// Why a trade was rejected (028 spec FR-006, FR-007, FR-009, FR-011). A reason is a value —
/// the display wording is the platform layer's catalog (FR-016).
public enum TradeRejection: Sendable, Equatable {
    /// The ship is not docked, or the body it is docked at is not a station with a loaded table.
    case notDockedAtStation
    /// The amount is negative. Whole items only; zero is legal and changes nothing.
    case negativeAmount
    /// The commodity index is not one the priced list knows.
    case unknownCommodity
    /// The trade's cost or proceeds would overflow whole-credit arithmetic — rejected, never
    /// wrapped (FR-009).
    case amountOverflow
    /// A buy that takes more cargo units than the hold has free.
    case notEnoughHoldSpace
    /// A buy costing more than the wallet holds.
    case notEnoughCredits
    /// A sell of more items than the hold holds of that commodity.
    case notEnoughCargoHeld
}

/// One applied trade's outcome (028 data-model).
public enum TradeOutcome: Sendable, Equatable {
    /// The wallet and hold moved by exactly `amount × price`; the receipt records the acceptance.
    case accepted
    /// The named rule was violated: the wallet and hold are bit-for-bit unchanged, and only the
    /// receipt changed (spec FR-011, SC-002's exact scope).
    case rejected(TradeRejection)
}

/// The last applied trade (028 research R6): direction, commodity, amount, outcome and, on a
/// rejection, the reason — plus a `seq` that increments on **every** applied trade, accepted or
/// rejected. The `seq` is what makes a repeated identical rejection a publishable change: the
/// screen's change-driven publishing would otherwise swallow the second "not enough credits"
/// of a double-tap, because the receipt value would be equal (FR-015, C3's stale-screen case).
///
/// A value type with no display strings (FR-016): wording is the catalog's, mapped from
/// `rejection` in the platform layer.
public struct TradeReceipt: Sendable, Equatable {
    /// How many trades have been applied before this one, plus one — monotonic, starting at 0
    /// for the launch receipt (no trade applied yet). `&+`-incremented by the transition.
    public let seq: UInt64
    /// Which way money flowed.
    public let direction: TradeDirection
    /// The commodity index the trade named.
    public let commodityIndex: Int
    /// How many items the trade asked for.
    public let amount: Int
    /// Whether the trade moved the wallet and hold.
    public let accepted: Bool
    /// The rule a rejected trade violated, or `nil` for an accepted one (and for the launch
    /// receipt, which names no trade).
    public let rejection: TradeRejection?

    public init(
        seq: UInt64,
        direction: TradeDirection,
        commodityIndex: Int,
        amount: Int,
        accepted: Bool,
        rejection: TradeRejection?
    ) {
        self.seq = seq
        self.direction = direction
        self.commodityIndex = commodityIndex
        self.amount = amount
        self.accepted = accepted
        self.rejection = rejection
    }
}

/// The most items of one commodity the player can buy now, and why not even one can be (SKY-131).
///
/// For display: `SimulationState.trade` stays the rule. The two agree on every loaded price and size: a buy
/// of `maximum` items is accepted, one more is rejected, and `blocked` is the reason a buy of 1 item reports.
/// The one exception is a hold over capacity, where the rule rejects even a buy of 0 items.
public struct BuyLimit: Sendable, Equatable {
    /// Whole items, never below 0.
    public let maximum: Int
    /// Why `maximum` is 0, or `nil` when at least one item can be bought.
    public let blocked: TradeRejection?

    /// - Parameters:
    ///   - credits: The wallet.
    ///   - price: Credits the player pays per item. The zeroed rows of a closed market have no price; money
    ///     sets no limit then.
    ///   - size: Cargo units one item takes.
    ///   - free: The hold's free cargo units, negative while it is over capacity.
    public init(credits: Int, price: Int, size: Int, free: Int) {
        // Divisions only, so no product can overflow.
        let fitting = size >= 1 && free >= 0 ? free / size : 0
        let affordable = price >= 1 ? max(0, credits) / price : Int.max
        maximum = min(fitting, affordable)
        // Space before credits, the trade rule's order.
        blocked = fitting == 0 ? .notEnoughHoldSpace : affordable == 0 ? .notEnoughCredits : nil
    }
}

extension SimulationState {
    /// The one trade rule (028 spec FR-006–FR-009, contracts/trade.md C3–C10, research R4):
    /// checks in one fixed order, so the reason a rejection reports is deterministic —
    ///
    /// 1. docked at a station with a table — `notDockedAtStation` for a docked planet, no
    ///    docking at all, a body the system cannot resolve or a station whose table is not
    ///    loaded (the docked body's kind and id resolve through `system` exactly as
    ///    `ScreenSnapshot.init(state:system:)` resolves them);
    /// 2. a negative amount — `negativeAmount` (zero is legal, FR-008);
    /// 3. an unpriced commodity index — `unknownCommodity` (never a crash, the hold's index-API
    ///    trust boundary);
    /// 4. a cost or proceeds that would overflow — `amountOverflow`, never a wrap (FR-009);
    /// 5. per direction: a buy checks the hold's free space then the wallet; a sell checks the
    ///    stock held (and that the grown wallet would not overflow).
    ///
    /// On acceptance the wallet and hold move by exactly `amount × price` — the buy through
    /// `CargoHold.add`, the sell through `remove`, whose rules stay the last word (FR-010) —
    /// and the receipt records the acceptance with `seq + 1`. On rejection the wallet and hold
    /// are bit-for-bit unchanged and only the receipt changes (FR-011). Pure, given the state,
    /// the loaded market and the loaded system: headless-testable, allocation-free.
    ///
    /// - Parameters:
    ///   - direction: Which way money flows.
    ///   - commodity: The commodity index the request named; validated here.
    ///   - amount: Whole items; `0` is legal and changes nothing but the receipt.
    ///   - market: The loaded station market — the launch system's stations' tables.
    ///   - system: The loaded launch system, which the docked body's kind and id resolve
    ///     through. `nil` — no system, or the load failed — means no body is a station with a
    ///     table and every trade reports `notDockedAtStation` (the safe degradation).
    @discardableResult
    public mutating func trade(
        _ direction: TradeDirection,
        commodity: Int,
        amount: Int,
        market: StationMarketData,
        system: StarSystem?
    ) -> TradeOutcome {
        // 1. Docked at a station whose table is loaded — the docked body's identity and kind
        //    resolve through the launch system (026's docked state names the body by index).
        guard let docked,
              let body = system?.body(at: docked.bodyIndex),
              body.kind == .station,
              let prices = market.prices(ofStation: body.id)
        else {
            return reject(.notDockedAtStation, direction: direction, commodity: commodity, amount: amount)
        }
        // 2. Whole items only; a negative amount is a rule violation, zero is a legal no-op.
        if amount < 0 {
            return reject(.negativeAmount, direction: direction, commodity: commodity, amount: amount)
        }
        // 3. The priced list's own bound — an index outside it is unknown, never a crash
        //    (the hold's index-API trust boundary, CargoHold's `isKnown` precedent).
        guard commodity >= 0, commodity < prices.count else {
            return reject(.unknownCommodity, direction: direction, commodity: commodity, amount: amount)
        }
        // 4. The exact cost or proceeds, overflow-checked — a crafted price near `Int.max` is
        //    rejected here, never wrapped (FR-009, research R14's crafted-price edge case).
        let price = direction == .buy ? prices[commodity].buy : prices[commodity].sell
        let (total, overflow) = amount.multipliedReportingOverflow(by: price)
        if overflow {
            return reject(.amountOverflow, direction: direction, commodity: commodity, amount: amount)
        }
        // 5. Per direction: the amount-only constraint first, the money constraint second, so
        //    the order a test pins is stable whichever side a crafted case violates (R4).
        let size = prices.size[commodity]
        if direction == .buy {
            if !playerShip.hold.hasSpace(for: amount, size: size) {
                return reject(.notEnoughHoldSpace, direction: direction, commodity: commodity, amount: amount)
            }
            if total > credits {
                return reject(.notEnoughCredits, direction: direction, commodity: commodity, amount: amount)
            }
            credits -= total
            _ = ships[playerShipSlot].hold.add(amount, of: commodity, size: size)
        } else {
            if amount > playerShip.hold.amount(of: commodity) {
                return reject(.notEnoughCargoHeld, direction: direction, commodity: commodity, amount: amount)
            }
            // The grown wallet is bounded by `Int.max` (R14): proceeds that stay within it but
            // overflow the wallet's sum are rejected exactly like the product itself.
            let (grown, walletOverflow) = credits.addingReportingOverflow(total)
            if walletOverflow {
                return reject(.amountOverflow, direction: direction, commodity: commodity, amount: amount)
            }
            credits = grown
            _ = ships[playerShipSlot].hold.remove(amount, of: commodity, size: size)
        }
        record(receiptFor: direction, commodity: commodity, amount: amount, rejection: nil)
        return .accepted
    }

    /// The market's opening handshake (028 spec FR-012, contracts/trade.md C11, research R5):
    /// `marketOpen` becomes `true` only while the ship is docked at a station whose table is in
    /// the loaded market — any other state leaves everything unchanged and answers `false`
    /// (the planet edge case included: a docked planet is not a station). The docked body's
    /// kind and id resolve through `system` exactly as `trade`'s first check resolves them.
    ///
    /// Opening a closed market drops a rejection left from an earlier visit, so the screen never
    /// opens on a message about a trade not made there. `seq` is kept: it stays monotonic.
    ///
    /// - Returns: Whether the market is open at a docked station with a table. Refused while the map is open.
    @discardableResult
    public mutating func openMarket(markets: StationMarketData, system: StarSystem?) -> Bool {
        guard !mapOpen,
              let docked,
              let body = system?.body(at: docked.bodyIndex),
              body.kind == .station,
              markets.prices(ofStation: body.id) != nil
        else { return false }
        if !marketOpen, tradeReceipt.rejection != nil {
            tradeReceipt = TradeReceipt(
                seq: tradeReceipt.seq, direction: .buy, commodityIndex: 0, amount: 0,
                accepted: false, rejection: nil
            )
        }
        marketOpen = true
        return true
    }

    /// The market's own back control (028 spec FR-012, contracts/trade.md C12): `marketOpen`
    /// becomes `false`. Closing while already closed changes nothing — idempotent, like
    /// `closeScreen()`'s. The receipt, the wallet and the hold are untouched.
    public mutating func closeMarket() {
        marketOpen = false
    }

    /// Records the receipt of a rejected trade: the wallet and the hold stay bit-for-bit
    /// unchanged, and the receipt — `seq + 1`, the reason, everything the screen needs to show
    /// the rejection — is the only change (FR-011, SC-002's exact scope).
    private mutating func reject(
        _ reason: TradeRejection,
        direction: TradeDirection,
        commodity: Int,
        amount: Int
    ) -> TradeOutcome {
        record(receiptFor: direction, commodity: commodity, amount: amount, rejection: reason)
        return .rejected(reason)
    }

    /// Records the receipt of one applied trade with `seq + 1` — every applied trade, accepted
    /// or rejected, advances the sequence (research R6). `&+`: the sequence is a `UInt64` that
    /// only a documentably unreachable number of trades could exhaust; wrapping is the honest
    /// failure, trapping is not.
    private mutating func record(
        receiptFor direction: TradeDirection,
        commodity: Int,
        amount: Int,
        rejection: TradeRejection?
    ) {
        tradeReceipt = TradeReceipt(
            seq: tradeReceipt.seq &+ 1,
            direction: direction,
            commodityIndex: commodity,
            amount: amount,
            accepted: rejection == nil,
            rejection: rejection
        )
    }
}

extension StarSystem {
    /// The body at `index` in the system's data order, or `nil` on a stale index — the
    /// nil-safe resolution `ScreenSnapshot.init(state:system:)` already makes, named once for
    /// the trade rule's docked-body lookups (028, seam T002(c)). A `DockTarget`'s index comes
    /// from the loaded system's own body list, so an out-of-range index only means the target
    /// was built against another system — no station of this one, and the trade reports
    /// `notDockedAtStation` rather than crashing.
    func body(at index: Int) -> StarSystemBody? {
        bodies.indices.contains(index) ? bodies[index] : nil
    }
}
