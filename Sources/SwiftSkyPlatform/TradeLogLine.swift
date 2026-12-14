// TradeLogLine.swift — what one applied market intent's log line reports (028, SKY-53).
//
// Compiled only in the instrumentation builds (trade.md C16, C17): every applied
// `openMarketRequested`, `closeMarketRequested` and `tradeRequested` writes one line, and a
// plain Release build carries none of it — no line, no parsing, no formatting. Debug builds
// define the flag, so the value is tested headlessly there.

#if SWIFTSKY_INSTRUMENTATION
import SwiftSkySimulation

/// What one applied market intent's log line reports (028 contracts/trade.md C16, research R8),
/// taken when the intent is applied and written after the frame's counted stretch has closed —
/// writing a log line allocates, and inside the stretch it was counted against the frame (011
/// FR-006, the `OrderLogLine` precedent).
///
/// Scalars only, so the drain's noting allocates nothing: the trade's commodity stays an index
/// and the line's name resolves at write time, through the loaded commodity ids the frame loop
/// holds, exactly as the docked line resolves its body's name through the loaded system (the
/// index is the honest fallback).
enum TradeLogLine: Equatable {
    /// One applied open-market intent: `market open`.
    case marketOpen
    /// One applied close-market intent: `market close`.
    case marketClose
    /// One applied trade: the request and its outcome — `trade buy water 5 accepted` /
    /// `trade sell ore 3 rejected notEnoughCredits`.
    case trade(request: TradeRequest, outcome: TradeOutcome)
}
#endif
