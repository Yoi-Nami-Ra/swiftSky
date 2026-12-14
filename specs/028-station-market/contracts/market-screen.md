# Contract: The Market Screen, its Snapshot Fields and its Strings

**Feature**: `028-station-market` | **Module**: `SwiftSkyPlatform`

The player-facing half: the screen's data path (025's channel), the SwiftUI screen (001 FR-007a,
027's pattern), and the strings (SKY-15). Shapes in [data-model.md](../data-model.md), reasons in
[research.md](../research.md) (R9–R11). The intents the screen posts are [trade.md](./trade.md)'s.

## Snapshot fields (additive to 025's screen snapshot and model)

```swift
// The snapshot gains (all Equatable, Sendable, allocation-free to build and compare):
marketOpen: Bool                              // open-state field
credits: Int                                 // data field
tradeReceipt: TradeReceipt                   // data field (seq makes every applied trade a change)
marketPrices: InlineArray<16, MarketPriceRow> // data field; built only while marketOpen
// MarketPriceRow = { buy: Int, sell: Int }  — per commodity index; zeroed while closed
// The hold's rows, capacity, used, free are 025's existing fields, read as they are.
```

### Guarantees

| # | Given | Then |
|---|-------|------|
| C1 | an open- or close-market intent applied on a frame | the `marketOpen` change is published on that frame — the screen appears and disappears without waiting for the cadence (025 FR-005; spec FR-012) |
| C2 | an accepted or rejected trade applied while the market is open | the changed `credits`/rows/receipt publish within the 1.0 s data cadence plus the hop — visible within 1.5 s, inside 025 SC-001 (spec FR-015) |
| C3 | a rejection identical to the previous one (the same reason, commodity and tons) | it still publishes: the receipt's `seq` differs, so the change-driven rule never swallows a repeated rejection (research R6) |
| C4 | the market closed, in the steady closed state (the closing transition's own publish is C1's, and is what removes the screen) | no market rows are built, no publish happens for the market, and the per-frame change check allocates nothing it did not allocate before this feature (025 FR-002/FR-003; research R9, R12) |
| C5 | a publish | it runs outside the frame's counted stretch; frames without input still read `allocs=0` on both platforms (025 FR-006; SC-005) |

## The screen model (025 FR-007's per-field rule, extended)

One stored property per new field — `marketOpen`, `credits`, `receipt`, `marketPrices` — so an
unchanged field re-renders nothing. The model also holds the loaded `CommodityList` once
(immutable, main-thread) so rows resolve names by index; the snapshot carries no strings. SwiftUI
shows and hides the market only from `marketOpen`, which only a published snapshot sets.

## `MarketScreen` (`Sources/SwiftSkyPlatform/Screens/`, 001 FR-007a's audit boundary)

An opaque full-scene management screen over the surface (027 FR-001's pattern), shown while
`marketOpen`, covering the docked screen beneath it (which is still open — closing the market
returns to it). Content per spec FR-013/FR-014/FR-015:

- a title; the wallet's credits; the hold's used and free tons;
- one row per commodity of the list: name, the station's buy price, the station's sell price,
  tons held, a whole-ton amount control, and Buy and Sell actions — each action posts exactly one
  `tradeRequested(TradeRequest)` for that commodity (spec FR-014);
- the receipt, when it names a rejection, rendered as a message with the reason's catalog wording
  (spec FR-015) — never a silent no-op;
- a Back control posting `closeMarketRequested`; Escape activates Back on macOS.

### Guarantees

| # | Given | Then |
|---|-------|------|
| C6 | the screen open | the surface beneath is hidden from VoiceOver and unreachable as a target (025 FR-014 / 027 FR-003's rule, driven by the open-state property); the screen's own labelled elements are what assistive technology reaches |
| C7 | VoiceOver running, or Dynamic Type at its largest accessibility size | every row, price, amount control and action is labelled in the visual order the layout gives; text wraps without truncation or clipped controls; the two prices are told apart by wording, never by colour; the rejection message is announced, not colour-only (spec FR-013, FR-016; Principle IV) |
| C8 | iPad Split View at one-third width, or any window shape the system gives | the rows and controls remain usable (027 FR-010's platform rule, applied to the market) |
| C9 | a number whose value did not change | it does not relayout — fixed-width digits on every numeric text (025 FR-004) |
| C10 | Back (or Escape on macOS) | the market closes to the docked screen; it does NOT post Leave — undocking stays the docked screen's act (research R11) |
| C11 | the ship undocking while the market is open | the undock clears `marketOpen`, the published close removes the market, and the docked screen closes with it — no screen outlives its docking (spec FR-012, trade.md C12) |

## Strings (SKY-15; the `UserFacingText.swift` pattern, lines 11–38)

Every user-facing string is a catalog key with a `UserFacingText` member, no `defaultValue`,
English only; the rendering layer holds none; rejection reasons cross as values, worded only
here. Keys this feature adds: `market.title`, `market.credits`, `market.hold`,
`market.buyPrice`, `market.sellPrice`, `market.tonsHeld`, `market.amount`, `market.buy`,
`market.sell`, `market.back`, the row controls' `market.amount.accessibilityLabel`,
`market.amount.accessibilityValue`, `market.buy.accessibilityLabel` and
`market.sell.accessibilityLabel`, and `market.rejection.notEnoughCredits`,
`market.rejection.notEnoughHoldSpace`, `market.rejection.notEnoughCargoHeld`,
`market.rejection.notDocked` (the user-reachable reasons; `negativeAmount`, `unknownCommodity`
and `amountOverflow` cannot come from the controls and map to a generic `market.rejection.generic`
for safety). A missing entry shows as its key, and the platform tests catch it.

| # | Given | Then |
|---|-------|------|
| C12 | the platform test suite | every market `UserFacingText` member resolves to a catalog key — no raw string literals in the screen (spec FR-016) |
| C13 | a rejection shown | its message names the reason from the catalog, mapped from the receipt's `TradeRejection` value (trade.md); the logic layer never sees a display string |
