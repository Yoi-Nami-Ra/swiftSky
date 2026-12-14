import SwiftSkySimulation
import Testing

@testable import SwiftSkyPlatform

@Suite("Order log line")
struct OrderLogLineTests {
    @Test("An applied order's line carries the planned path's end, tick, points and arrival")
    func orderedCarriesThePath() {
        var state = SimulationState()
        let destination = Vector2(x: 300, y: -200)
        let accepted = state.setOrder(to: destination)
        #expect(accepted)
        let path = state.plannedPath

        let line = OrderLogLine(.ordered(destination: destination, dockTarget: nil), viewPoint: Vector2(x: 12, y: 34), path: path)

        #expect(line.outcome == .ordered(destination: destination, dockTarget: nil))
        #expect(line.viewPoint == Vector2(x: 12, y: 34))
        #expect(line.predictedEnd == path.last)
        #expect(line.predictedTicks == path.endTick)
        #expect(line.points == path.count)
        #expect(line.arrives == path.reachesArrival)
        #expect(line.arrives)
    }

    @Test("A dropped request keeps its outcome and view point")
    func droppedKeepsOutcome() {
        let state = SimulationState()
        let line = OrderLogLine(.noCamera, viewPoint: Vector2(x: 5, y: 6), path: state.plannedPath)

        #expect(line.outcome == .noCamera)
        #expect(line.viewPoint == Vector2(x: 5, y: 6))
    }

    // MARK: - The dock fields (026, C15)

    @Test("A dock order's line carries the dock target beside the fields it writes today")
    func dockOrderCarriesTheTarget() {
        // The station's dock target in the shipped system: body index 3, fixed at (400, 0),
        // radius 100. The prediction reads only the order's destination (026 C5), so the plain
        // entry to the same point predicts the path a dock order to it predicts — the path the
        // line under test describes.
        let station = DockTarget(bodyIndex: 3, centre: Vector2(x: 400, y: 0), dockingRadius: 100)
        var state = SimulationState()
        let accepted = state.setOrder(to: station.centre)
        #expect(accepted)
        let path = state.plannedPath

        let line = OrderLogLine(
            .ordered(destination: station.centre, dockTarget: station),
            viewPoint: Vector2(x: 12, y: 34),
            path: path
        )

        // The dock fields: the outcome carries the target — the body's index, the identity the
        // order line writes (C1, C15) — and the path fields describe the new order as ever.
        #expect(line.outcome == .ordered(destination: station.centre, dockTarget: station))
        #expect(line.viewPoint == Vector2(x: 12, y: 34))
        #expect(line.predictedEnd == path.last)
        #expect(line.predictedTicks == path.endTick)
        #expect(line.points == path.count)
        #expect(line.arrives == path.reachesArrival)
    }

    @Test("A plain move order's line carries no dock target, exactly as before 026")
    func plainOrderCarriesNoTarget() {
        var state = SimulationState()
        let destination = Vector2(x: 300, y: -200)
        let accepted = state.setOrder(to: destination)
        #expect(accepted)
        let path = state.plannedPath

        let line = OrderLogLine(
            .ordered(destination: destination, dockTarget: nil),
            viewPoint: Vector2(x: 7, y: 8),
            path: path
        )

        #expect(line.outcome == .ordered(destination: destination, dockTarget: nil))
        if case .ordered(_, let dockTarget) = line.outcome {
            #expect(dockTarget == nil)
        }
    }

    @Test("A line is a few words, never a copy of the planned path")
    func lineIsSmall() {
        #expect(MemoryLayout<OrderLogLine>.size <= 128)
        #expect(MemoryLayout<OrderLogLine>.size * 16 < MemoryLayout<PlannedPath>.size)
    }
}
