#if SWIFTSKY_INSTRUMENTATION
import SwiftUI

/// The verification screen (025 FR-013, contracts C27–C29, research R9): the instrumented-builds-only
/// proof of the whole channel — a SwiftUI management screen under 001 FR-007a, shown **over** the
/// surface, drawing nothing into or under the game world, reading the screen model and nothing else.
/// The whole file is compiled only under `SWIFTSKY_INSTRUMENTATION` (contract C27): in any other
/// build the screen, its arguments and its wording do not exist (FR-012, 001 check 27). When 027's
/// real docked screen lands it takes this screen's place, per 027 FR-011.
///
/// What it shows (C28): the title; the ship's current speed — the changing field, live data at the
/// channel's cadence; the hold's rows and capacity — the static fields, proving per-field
/// granularity (unchanged fields re-render nothing); and a Leave control that posts
/// `screenLeaveRequested` back through the loop's event queue (C21 — the case and its `closeScreen()`
/// handler exist from T005, so the control works end to end). No live tick counter, no timers, no
/// scheduled text (FR-004): every value on screen is a read of the model, which only publishes
/// change. Numeric text uses fixed-width digits, so unchanged values do not relayout (FR-004, FR-013).
///
/// Principle IV (FR-013): the default text styles follow Dynamic Type; every element carries a
/// VoiceOver label in reading order; information is carried by text, never by colour alone.
struct VerificationScreen: View {
    /// The channel's main-thread landing (C11). The screen's only data source: reads it, never
    /// writes it — only a published snapshot does (C16).
    let model: ScreenModel

    /// The commodity names in slot-index order, loaded once in `buildSetup()` (R9, contract C28).
    /// A slot past the list (or an empty list from a failed load) shows `?`, as the overlay does.
    let commodityNames: [String]

    /// Posts `screenLeaveRequested` — the same sink and queue as every surface event (C22): the
    /// closure handed here is the surface-event sink's own path (`LoopHost.post`), so the intent
    /// allocates on the posting thread and lands in the same drain as move orders.
    let leave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(UserFacingText.verificationTitle)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            speedRow

            Divider()

            holdSection

            Button(UserFacingText.verificationLeave, action: leave)
                .frame(maxWidth: .infinity)
        }
        .padding(16)
        .frame(maxWidth: 320, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    // MARK: - The changing field

    /// The ship's speed, in world units per second (C28): the one row whose value changes during
    /// play, at the channel's cadence — `--debug-docked`'s visible proof that live data crosses.
    /// The value and unit are fixed-width digits, and the row reads as one element to VoiceOver.
    private var speedRow: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(UserFacingText.verificationSpeedLabel)
            Spacer(minLength: 12)
            Text(Self.speedText(model.shipSpeed))
                .monospacedDigit()
            Text(UserFacingText.verificationSpeedUnit)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(UserFacingText.verificationSpeedLabel)
        .accessibilityValue("\(Self.speedText(model.shipSpeed)) \(UserFacingText.verificationSpeedUnit)")
    }

    // MARK: - The static fields

    /// The hold's rows and capacity (C28): the fields that do not change while flying — the proof
    /// that a data publish re-renders only what differs (C13). Rows are the hold's valid slots,
    /// `0..<commodityCount`; slots past the count are not rows (FR-002's omission rule). Names come
    /// from the loaded commodity list by slot index, resolved once on the main thread (R9).
    private var holdSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(0..<model.holdCommodityCount, id: \.self) { slot in
                let tons = model.holdTons[slot]
                HStack(alignment: .firstTextBaseline) {
                    Text(rowName(slot))
                    Spacer(minLength: 12)
                    Text("\(tons) t")
                        .monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(UserFacingText.verificationRowAccessibilityLabel(name: rowName(slot), tons: tons))
            }
            Text(UserFacingText.verificationHoldCapacity(model.holdCapacity))
                .monospacedDigit()
        }
    }

    /// The commodity name of one slot, or `?` when the loaded list has none there (R9 — the
    /// overlay's rule for the same lookup).
    private func rowName(_ slot: Int) -> String {
        slot < commodityNames.count ? commodityNames[slot] : "?"
    }

    /// The speed, one decimal, in the fixed C locale `String(format:)` uses — never a
    /// locale-grouped form, so the digits stay fixed-width (FR-004).
    private static func speedText(_ speed: Double) -> String {
        String(format: "%.1f", speed)
    }
}
#endif
