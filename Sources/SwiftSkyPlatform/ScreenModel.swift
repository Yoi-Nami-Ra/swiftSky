import Observation
import SwiftSkySimulation

/// The main-thread landing of the channel (025 FR-007, FR-011, contracts C11–C16, data-model §3):
/// the `@Observable` value the published snapshots land in, with one stored property per snapshot
/// field, so `apply` writes only the fields that differ and unchanged fields re-render nothing
/// (FR-007).
///
/// Owned by the platform layer's surface host — created once in `GameSurfaceView.buildSetup()`,
/// carried on `Setup`, handed to `FrameLoop` at construction and to the screens from the same
/// `Setup` (research R6). One model per surface host; no singleton, no global (001 FR-015 — the
/// POC's `static let shared` is rejected). `@MainActor` isolation makes the reference `Sendable`
/// (001 FR-030), so the loop can hold it and hop each publish across.
///
/// The properties are `private(set)` (C16's visibility rule, contract M3): SwiftUI reads them and
/// shows or hides the docked screen only from `isDocked` (027 M1, FR-002) and the market screen
/// only from `marketOpen` (028 contracts/market-screen.md), but nothing on the main thread writes
/// them except `apply` — no control closes a screen directly, only a published snapshot's flag
/// does. The loop touches the reference only inside the hop (C12). Compiled in every build — it
/// is the mechanism, not a debug aid.
///
/// Since 028 the model also holds the loaded `CommodityList` once (contracts/market-screen.md C12,
/// data-model §"The market screen model"): immutable, main-thread, so the market screen's rows
/// resolve names by index — the snapshot carries no strings, and the list is the one place the
/// names live. The launch path loads it in every build and hands it here at construction; `nil`
/// (a failed list load) leaves the market screen rowless — the market data cannot have loaded
/// without the list, so the market never opens (market-data.md C3's degradation).
@MainActor
@Observable
final class ScreenModel {
    /// Whether the ship is docked. SwiftUI's only source for showing or hiding the docked screen
    /// (027 contracts M1, C1/C2, FR-002).
    private(set) var isDocked: Bool

    /// The docked body's display name, or `nil` when not docked (027 S1, FR-004) — the title's
    /// data, applied per field so a flag-only publish re-renders nothing that reads it (M2).
    private(set) var dockedBodyName: String?

    /// The docked body's kind — planet or station — or `nil` when not docked (027 S1, FR-006):
    /// the fact the Trade entry's visibility derives from.
    private(set) var dockedBodyKind: BodyKind?

    /// Whether the market screen is open (028 contracts/market-screen.md, C1): SwiftUI's only
    /// source for showing or hiding the market screen — a pure function of this property in the
    /// host's conditional, never a screen's own decision.
    private(set) var marketOpen: Bool

    /// The wallet, in whole credits (C2): the market screen's credits figure, applied per field
    /// so a receipt-only publish re-renders nothing that reads it.
    private(set) var credits: Int

    /// The last applied trade (C3): the market screen renders its rejection message from this,
    /// and its `seq` is what makes a repeated identical rejection a publish at all.
    private(set) var tradeReceipt: TradeReceipt

    /// The docked station's price rows, per commodity index (C4): the market screen's rows read
    /// both prices from here.
    private(set) var marketPrices: InlineArray<16, MarketPriceRow>

    /// How many market rows are priced (C4): `0` while the market is closed.
    private(set) var marketPriceCount: Int

    /// Items of each commodity the hold carries (FR-013): the market screen's per-row held figure.
    private(set) var holdAmounts: InlineArray<16, Int>

    /// The hold's used cargo units (FR-013): the market screen's hold line.
    private(set) var holdUsed: Int

    /// The hold's capacity in cargo units (FR-013): the market screen's hold line; the free space is a
    /// pure derivation from these two.
    private(set) var holdCapacity: Int

    /// Whether the galaxy map is open (SKY-56), and while it is, its selection, the chart and the system the
    /// ship is in.
    private(set) var mapOpen = false
    private(set) var mapPlot: MapPlot?
    private(set) var chart = GalaxyChart.newGame
    private(set) var currentSystemIndex = 0

    /// Whether a screen is over the surface, which hides it from assistive technology (025 FR-014).
    var isScreenOpen: Bool { isDocked || marketOpen || mapOpen }

    /// Whether the game is paused (033 FR-008): the surface's accessibility value and action, and the
    /// announcement, follow it.
    private(set) var paused = false

    /// The jump fuel, cost and last refusal (SKY-116): the plate over the game, the docked screen's fuel
    /// line and the announcement follow it. `nil` until the loop's first frame.
    private(set) var jumpStatus: JumpStatus?

    private var lastAppliedJumpSequence: UInt64 = 0

    /// The highest pause sequence applied: pause is published apart from the snapshots, so it is
    /// ordered apart from them too (033 research R4).
    private var lastAppliedPauseSequence: UInt64 = 0

    /// Whether boost is on, can be started or ran the battery empty (SKY-126), ordered like the pause flag.
    private(set) var boost = BoostStatus.unavailable
    private var lastAppliedBoostSequence: UInt64 = 0

    /// The loaded commodity list, held once for row names (C12): immutable and main-thread, read
    /// by the market screen to resolve each row's name by index — the snapshot carries no
    /// strings. `nil` when the launch list failed to load.
    let commodities: CommodityList?

    /// The loaded galaxy, constant like the commodity list: the map's systems and lanes (SKY-56). `nil` when it
    /// failed to load, and then the map never opens.
    let galaxy: GalaxyMap?

    /// The highest publish sequence applied (C14): any snapshot whose sequence is not greater is
    /// dropped, so a late-arriving older publish can never overwrite a newer one (FR-005, research
    /// R5 — unstructured hops give no FIFO, the guard makes the ordering structural).
    private var lastAppliedSequence: UInt64 = 0

    /// Creates the model. Undocked with no body data and a closed market by default (C15): every
    /// change arrives through `apply`. The single exception is the `--debug-docked-quiet`
    /// measurement mode, which passes `initiallyDocked: true` to match the same initial condition
    /// the argument gives the simulation — a suppressed channel cannot carry the docking, so it
    /// travels at construction (FR-012, research R10). The exception exists only in instrumented
    /// builds. The market's data fields start at the closed-market constants; the market is never
    /// open at launch (trade.md C1), so no initial condition exists for it.
    init(initiallyDocked: Bool = false, commodities: CommodityList? = nil, galaxy: GalaxyMap? = nil) {
        self.isDocked = initiallyDocked
        self.commodities = commodities
        self.galaxy = galaxy
        self.marketOpen = false
        self.credits = 0
        self.tradeReceipt = ScreenSnapshot.noTrade
        self.marketPrices = InlineArray(repeating: MarketPriceRow(buy: 0, sell: 0))
        self.marketPriceCount = 0
        self.holdAmounts = InlineArray(repeating: 0)
        self.holdUsed = 0
        self.holdCapacity = 0
    }

    /// Applies a published snapshot (C13, C14). First the order guard: a sequence not greater than
    /// the last applied changes nothing — the visible state after any sequence of hops equals the
    /// state the highest sequence carried. Then each field is compared with the model's current
    /// value and only the ones that differ are written: the `@Observable` tracked properties fire
    /// only on actual assignment, so an unchanged field re-renders nothing (FR-007, research R6).
    /// A dock or undock transition changes the flag, name and kind together, and a market open or
    /// close changes its flag and data together, so one publish carries the whole change (027 S5,
    /// 028 C1) — the per-field rule still spares every field a publish does not touch.
    func apply(_ snapshot: ScreenSnapshot, sequence: UInt64) {
        guard sequence > lastAppliedSequence else { return }
        lastAppliedSequence = sequence

        if isDocked != snapshot.isDocked { isDocked = snapshot.isDocked }
        if dockedBodyName != snapshot.dockedBodyName { dockedBodyName = snapshot.dockedBodyName }
        if dockedBodyKind != snapshot.dockedBodyKind { dockedBodyKind = snapshot.dockedBodyKind }
        if marketOpen != snapshot.marketOpen { marketOpen = snapshot.marketOpen }
        if credits != snapshot.credits { credits = snapshot.credits }
        if tradeReceipt != snapshot.tradeReceipt { tradeReceipt = snapshot.tradeReceipt }
        if marketPriceCount != snapshot.marketPriceCount { marketPriceCount = snapshot.marketPriceCount }
        if !ScreenSnapshot.rowsEqual(marketPrices, snapshot.marketPrices) {
            marketPrices = snapshot.marketPrices
        }
        if !ScreenSnapshot.amountsEqual(holdAmounts, snapshot.holdAmounts) {
            holdAmounts = snapshot.holdAmounts
        }
        if holdUsed != snapshot.holdUsed { holdUsed = snapshot.holdUsed }
        if holdCapacity != snapshot.holdCapacity { holdCapacity = snapshot.holdCapacity }
        if mapOpen != snapshot.mapOpen { mapOpen = snapshot.mapOpen }
        if mapPlot != snapshot.mapPlot { mapPlot = snapshot.mapPlot }
        if chart != snapshot.chart { chart = snapshot.chart }
        if currentSystemIndex != snapshot.currentSystemIndex { currentSystemIndex = snapshot.currentSystemIndex }
    }

    /// Applies a published pause flag, dropping a sequence not greater than the last applied.
    func apply(paused: Bool, sequence: UInt64) {
        guard sequence > lastAppliedPauseSequence else { return }
        lastAppliedPauseSequence = sequence
        if self.paused != paused { self.paused = paused }
    }

    /// Applies a published boost status, dropping a sequence not greater than the last applied.
    func apply(boost: BoostStatus, sequence: UInt64) {
        guard sequence > lastAppliedBoostSequence else { return }
        lastAppliedBoostSequence = sequence
        if self.boost != boost { self.boost = boost }
    }

    /// Applies a published jump status, dropping a sequence not greater than the last applied.
    func apply(jumpStatus: JumpStatus, sequence: UInt64) {
        guard sequence > lastAppliedJumpSequence else { return }
        lastAppliedJumpSequence = sequence
        if self.jumpStatus != jumpStatus { self.jumpStatus = jumpStatus }
    }
}
