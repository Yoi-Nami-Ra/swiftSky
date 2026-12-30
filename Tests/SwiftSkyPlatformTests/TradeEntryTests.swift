import Observation
import Synchronization
import SwiftSkySimulation
import Testing

@testable import SwiftSkyPlatform

/// A settable flag an observation-tracking `onChange` closure (which is `@Sendable`) can flip.
private final class ChangeFlag: Sendable {
    private let value = Mutex(false)
    func set() { value.withLock { $0 = true } }
    var isSet: Bool { value.withLock { $0 } }
}

/// The Trade entry (027 US3, FR-006, contracts/docked-screen.md C5–C6,
/// contracts/intents-and-verification.md T1–T3, research R3/R4, quickstart checks 3 and 5):
/// the entry's derivation — offered exactly at a station — the visibility's tracking of the
/// applied snapshot, the payload-less market intent's ride through the queue path, and the
/// intent's apply — the market-open transition specs/028 landed (trade.md C11): opened only
/// docked at a station with a loaded table, everything else a no-change — pure values,
/// headless, no view, no loop, no GPU (SC-004, SC-005; constitution II's exemption path only
/// governs the visual half, quickstart check 10).
///
/// Like the leave suite beside 026's undock tests, the apply tests here call exactly what the
/// frame loop's `openMarketRequested` drain calls on the state — since specs/028 that is the
/// logic transition `openMarket(markets:system:)` with the loaded market data and the loaded
/// launch system (the 027-era interim no-op's replacement, the seam this suite was built to
/// catch: `appliedMarket(_:)` below is that call). The transition's own open/close suite —
/// specs/028's `MarketStateTests`, T015 — pins the rest of the flag's behaviour.
@Suite("Trade entry")
@MainActor
struct TradeEntryTests {
    private func snapshot(docked: Bool, name: String?, kind: BodyKind?) -> ScreenSnapshot {
        ScreenSnapshot(isDocked: docked, dockedBodyName: name, dockedBodyKind: kind)
    }

    // MARK: - The derivation: offered ⇔ the published kind is station (C5, C6, R3)

    @Test(
        "The Trade entry is offered exactly while the docked body's kind is station",
        arguments: [
            (BodyKind.station, true),
            (BodyKind.planet, false),
            (BodyKind.star, false),
        ]
    )
    func offeredExactlyAtStations(kind: BodyKind, offered: Bool) {
        #expect(DockedScreen.offersTrade(kind: kind) == offered)
    }

    @Test("A non-station kind offers nothing — the planet case has no entry at all (C6)")
    func thePlanetCaseOffersNothing() {
        // C6's own case, stated on its own: a planet docked shows the title and Leave alone.
        #expect(!DockedScreen.offersTrade(kind: .planet))
    }

    @Test("No docked kind — the kindless snapshot — offers nothing")
    func kindlessOffersNothing() {
        // Not docked, or a dock the system cannot resolve (S2's degradation): no entry either.
        #expect(!DockedScreen.offersTrade(kind: nil))
    }

    // MARK: - The visibility follows an applied snapshot change, never a local decision (C5, C6, M2)

    @Test("The entry's visibility tracks the applied kind — a station publish offers, a planet publish withdraws")
    func visibilityFollowsTheAppliedKind() {
        let model = ScreenModel()
        // Undocked at launch: nothing offered.
        #expect(!model.isDocked)
        #expect(!DockedScreen.offersTrade(kind: model.dockedBodyKind))

        // Dock at a station: one publish, the derivation turns true — no local state anywhere.
        model.apply(snapshot(docked: true, name: "Cradle", kind: .station), sequence: 1)
        #expect(model.isDocked)
        #expect(DockedScreen.offersTrade(kind: model.dockedBodyKind))

        // A kind-only publish to a planet withdraws the entry (C6): the derivation follows the
        // snapshot alone, and the flag the host's layer conditional reads is untouched (M2).
        let flagChanged = ChangeFlag()
        withObservationTracking { _ = model.isDocked } onChange: { flagChanged.set() }
        model.apply(snapshot(docked: true, name: "Thistle", kind: .planet), sequence: 2)
        #expect(model.dockedBodyKind == .planet)
        #expect(!DockedScreen.offersTrade(kind: model.dockedBodyKind))
        #expect(!flagChanged.isSet)

        // A later station publish offers it again — the snapshot decides, both directions.
        model.apply(snapshot(docked: true, name: "Port", kind: .station), sequence: 3)
        #expect(DockedScreen.offersTrade(kind: model.dockedBodyKind))

        // The close clears the kind with the flag (S5): the derivation's input is exactly the
        // model's applied fields, and undocked offers nothing.
        model.apply(snapshot(docked: false, name: nil, kind: nil), sequence: 4)
        #expect(!model.isDocked)
        #expect(!DockedScreen.offersTrade(kind: model.dockedBodyKind))
    }

    // MARK: - The intent: one bare case through the queue path (T1, T3, T4)

    @Test("The market intent is a bare case — no payload (T3)")
    func theCaseCarriesNoPayload() {
        // Two independently formed instances are equal: the case has no associated data to
        // differ, and nothing of the docked state travels with it (T3 — the docked state already
        // names the station, so the intent needs no data to deliver).
        #expect(SurfaceEvent.openMarketRequested == SurfaceEvent.openMarketRequested)
        // It is its own intent, not the leave's: the drain's cases stay distinct.
        #expect(SurfaceEvent.openMarketRequested != SurfaceEvent.screenLeaveRequested)
    }

    @Test("Trade's press posts exactly one market event, riding the queue in order beside the leave (T1, T4)")
    func postingRidesTheQueuePath() {
        // The host's event path, mirrored at the shape the loop's own `post` uses: append under
        // a lock and return — never a wait for a frame (L1's mechanics). The view's own press is
        // check 10's device half; pinned here headlessly: one event per press, in queue order,
        // plugging in beside the leave without changing it (T4).
        let queue = Mutex<[SurfaceEvent]>([])
        let poster: (SurfaceEvent) -> Void = { event in queue.withLock { $0.append(event) } }

        poster(.screenLeaveRequested)
        poster(.openMarketRequested)
        poster(.screenLeaveRequested)

        let events = queue.withLock { $0 }
        // T1: exactly one market event from one press, nothing else the press does.
        #expect(events.filter { $0 == .openMarketRequested }.count == 1)
        // Queue order survives: the market rides the same channel as the leave, behind it.
        #expect(events == [.screenLeaveRequested, .openMarketRequested, .screenLeaveRequested])
    }

    // MARK: - The apply: the market-open transition (028 trade.md C11)

    /// What the frame loop's `openMarketRequested` drain applies (028 contracts/trade.md C11):
    /// the logic transition `openMarket(markets:system:)` with the loaded market data and the
    /// loaded launch system — the docked body's kind and id resolve through the system exactly
    /// as the drain resolves them. The leave's drain calls `undock()` and the leave suite calls
    /// the same; this is the market's own call, filled in by specs/028 as this suite's shape
    /// anticipated.
    private func appliedMarket(_ state: SimulationState) throws -> SimulationState {
        var applied = state
        let system = try StarSystemList.load().systems[0]
        let stationIDs = system.bodies.filter { $0.kind == .station }.map(\.id)
        let market = try StationMarketData.load(stationIDs: stationIDs)
        applied.openMarket(markets: market, system: system)
        return applied
    }

    @Test(
        "Applying the market intent opens the market docked at a station, and changes nothing else; every other state is bit-for-bit unchanged",
        arguments: [
            "docked at a station",
            "docked at a planet",
            "flying an order",
            "at launch",
        ]
    )
    func applyingOpensOnlyAtStations(caseName: String) throws {
        // Four unlike states — the ones the press can meet: docked where Trade is offered,
        // docked where it is not, mid-flight, and fresh at launch. The docked-at-a-station
        // apply opens the market (C11) and touches nothing else; the other three are no-ops,
        // bit-for-bit — the whole state compared, wallet, receipt and flag included.
        let state: SimulationState
        switch caseName {
        case "docked at a station":
            var docked = SimulationState(tickCount: 21, ship: Ship(position: Vector2(x: 450, y: 0), velocity: .zero, heading: 0.7, angularVelocity: 0))
            docked.docked = DockTarget(bodyIndex: 3, centre: Vector2(x: 400, y: 0), dockingRadius: 100)
            state = docked
        case "docked at a planet":
            var docked = SimulationState(tickCount: 9, ship: Ship(position: Vector2(x: 200, y: 150), velocity: .zero, heading: 1.1, angularVelocity: 0))
            docked.docked = DockTarget(bodyIndex: 1, centre: Vector2(x: 100, y: 100), dockingRadius: 120)
            state = docked
        case "flying an order":
            var flying = SimulationState()
            flying.setOrder(to: Vector2(x: 300, y: 200))
            state = Simulation.advance(flying, ticks: 30)
        default:
            state = SimulationState()
        }

        let applied = try appliedMarket(state)
        if caseName == "docked at a station" {
            // The one change the intent exists to make (C11): the flag turns true, everything
            // else — tick, ship, order, path, docked fact, wallet, receipt — stays bit-for-bit.
            // `marketOpen` is the last element of `bits(_:)`, so the rest compares without it.
            #expect(applied.marketOpen)
            #expect(bits(applied).dropLast() == bits(state).dropLast())
        } else {
            #expect(!applied.marketOpen)
            #expect(bits(applied) == bits(state))
        }
    }
}

// MARK: - Bit-for-bit comparison (the platform suite's own copy of the discipline)

/// A state's exact bits, for the no-op's "bit-for-bit" assertions (004 SC-001, SC-004, research
/// R8): `==` on `Double` treats `+0` and `−0` as equal and `NaN` as unequal to itself, so it would
/// pass two states whose bits differ. The simulation suite owns a `StateBits` helper beside 026's
/// undock tests; test targets are separate modules, so this file carries the same coverage — every
/// state field, planned path, docked target, wallet, receipt and both screen flags included —
/// private and test-only. The market-open flag is the last element, so a test that expects exactly
/// that one change can compare the rest without it.
private func bits(_ state: SimulationState) -> [UInt64] {
    [state.tickCount] + bits(state.playerShip) + bits(state.autopilot) + bits(state.plannedPath)
        + bits(state.docked) + [state.screenOpen ? 1 : 0]
        + [UInt64(bitPattern: Int64(state.credits))] + bits(state.tradeReceipt)
        + [state.marketOpen ? 1 : 0]
}

/// A trade receipt's exact bits (028): the sequence, a direction code (1 buy, 2 sell), the
/// commodity index and amount, the acceptance flag, then a rejection code — 0 for none, 1…7 in
/// `TradeRejection`'s case order. The whole value, so bit-for-bit comparisons cover the receipt
/// the market's publishes carry.
private func bits(_ receipt: TradeReceipt) -> [UInt64] {
    let directionCode: UInt64 = receipt.direction == .buy ? 1 : 2
    let rejectionCode: UInt64 = switch receipt.rejection {
    case nil: 0
    case .notDockedAtStation: 1
    case .negativeAmount: 2
    case .unknownCommodity: 3
    case .amountOverflow: 4
    case .notEnoughHoldSpace: 5
    case .notEnoughCredits: 6
    case .notEnoughCargoHeld: 7
    }
    return [
        receipt.seq,
        directionCode,
        UInt64(bitPattern: Int64(receipt.commodityIndex)),
        UInt64(bitPattern: Int64(receipt.amount)),
        receipt.accepted ? 1 : 0,
        rejectionCode,
    ]
}

/// A dock target's exact bits: presence, then the body index and the centre and radius bits.
private func bits(_ target: DockTarget?) -> [UInt64] {
    guard let target else { return [0] }
    return [
        1,
        UInt64(bitPattern: Int64(target.bodyIndex)),
        target.centre.x.bitPattern,
        target.centre.y.bitPattern,
        target.dockingRadius.bitPattern,
    ]
}

/// The autopilot's exact bits: the two tolerances, an order-present flag and the destination,
/// then a phase code and the order's dock target's bits.
private func bits(_ autopilot: Autopilot) -> [UInt64] {
    let destination = autopilot.order?.destination
    let phaseCode: UInt64 = switch autopilot.phase {
    case nil: 0
    case .aligning: 1
    case .burning: 2
    case .flipping: 3
    case .braking: 4
    case .arrived: 5
    }
    return [
        autopilot.tolerances.position.bitPattern,
        autopilot.tolerances.speed.bitPattern,
        destination == nil ? 0 : 1,
        destination?.x.bitPattern ?? 0,
        destination?.y.bitPattern ?? 0,
        phaseCode,
    ] + bits(autopilot.order?.dockTarget)
}

/// The planned path's exact bits: the count, the three tick numbers, the arrival flag, then the
/// points' bits. Slots past `count` are not part of the path, so they are left out.
private func bits(_ path: PlannedPath) -> [UInt64] {
    var result: [UInt64] = [
        UInt64(path.count), path.startTick, UInt64(path.spacing), path.endTick, path.reachesArrival ? 1 : 0,
    ]
    for index in 0..<path.count {
        result += [path[index].x.bitPattern, path[index].y.bitPattern]
    }
    return result
}

/// The ship's exact bits: position, velocity, heading, angular velocity, then the three limits.
private func bits(_ ship: Ship) -> [UInt64] {
    [
        ship.position.x, ship.position.y,
        ship.velocity.x, ship.velocity.y,
        ship.heading, ship.angularVelocity,
        ship.limits.maxThrustAcceleration, ship.limits.maxAngularSpeed, ship.limits.maxAngularAcceleration,
    ].map(\.bitPattern)
}
