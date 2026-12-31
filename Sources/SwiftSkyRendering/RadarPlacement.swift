import CoreGraphics
import SwiftSkySimulation

/// One frame's radar layer (SKY-44): an indicator for each body with nothing of it on screen, at most
/// `capacity` of them, the nearest to the camera's centre winning, slid along the screen edge so they
/// do not overlap each other, the pause and map buttons, the jump fuel plate (SKY-116) or the boost button (SKY-126).
///
/// Indicators are placed in the order they were added — the system's data order, the star first — so
/// an earlier one keeps its place and a later one moves to the nearest free spot along its lane. A
/// plain value of inline storage; building one allocates nothing.
struct RadarPlacement: Sendable {
    static let capacity = DrawnBodies.maxBodies

    /// Clear space between two indicators, and between an indicator and the button or plate, points.
    static let gapPoints: Double = 4

    /// How far one step of the search for a free spot moves along the edge, points.
    private static let stepPoints: Double = 4

    private(set) var count = 0
    private(set) var indicators = InlineArray<16, OffScreenArrowPlacement?>(repeating: nil)
    /// Squared world distance from the camera's centre, slot by slot.
    private var distances = InlineArray<16, Double>(repeating: 0)

    init() {}

    init(
        bodies: DrawnBodies, camera: Camera?, surface: RenderSurface,
        pauseButton: CGRect?, jumpPlate: CGRect?, boostButton: CGRect?
    ) {
        guard let camera else { return }
        // `while`, not `for … in`: an unspecialised range iterator allocates in Debug (011 R12).
        var index = 0
        while index < bodies.count {
            let body = bodies.storage[index]
            index += 1
            guard let indicator = OffScreenArrowPlacement(
                targetPosition: body.position, size: body.size, kind: body.kind,
                camera: camera, surface: surface
            ) else { continue }
            let dx = body.position.x - camera.centre.x
            let dy = body.position.y - camera.centre.y
            add(indicator, distance: dx * dx + dy * dy)
        }
        arrange(avoiding: pauseButton, plate: jumpPlate, boost: boostButton)
    }

    /// Adds an indicator; when full, it takes the farthest one's slot if it is nearer than that.
    mutating func add(_ indicator: OffScreenArrowPlacement, distance: Double) {
        var slot = count
        if count == Self.capacity {
            slot = 0
            var index = 1
            while index < count {
                if distances[index] > distances[slot] { slot = index }
                index += 1
            }
            guard distance < distances[slot] else { return }
        } else {
            count += 1
        }
        indicators[slot] = indicator
        distances[slot] = distance
    }

    /// Moves each indicator that overlaps an earlier one, `button`, `plate` or `boost` to the nearest free
    /// spot on its lane, either way round. With no free spot it stays where it was.
    mutating func arrange(avoiding button: CGRect?, plate: CGRect? = nil, boost: CGRect? = nil) {
        var index = 0
        while index < count {
            if var indicator = indicators[index], !isClear(indicator, before: index, button: button, plate: plate, boost: boost) {
                let lane = indicator.lane
                let perimeter = 2 * ((lane.highX - lane.lowX) + (lane.highY - lane.lowY))
                let start = Self.distanceAlong(lane, to: indicator.centre)
                var step = 1
                search: while Double(step) * Self.stepPoints <= perimeter / 2 + Self.stepPoints {
                    var sign = 1.0
                    while sign >= -1 {
                        var far = Double(step) * Self.stepPoints
                        indicator.centre = Self.point(on: lane, at: start + sign * far)
                        if isClear(indicator, before: index, button: button, plate: plate, boost: boost) {
                            // Halve back towards the last taken spot, so it slides without stepping.
                            var near = far - Self.stepPoints
                            var halvings = 0
                            while halvings < 10 {
                                let middle = (near + far) / 2
                                indicator.centre = Self.point(on: lane, at: start + sign * middle)
                                if isClear(indicator, before: index, button: button, plate: plate, boost: boost) {
                                    far = middle
                                } else {
                                    near = middle
                                }
                                halvings += 1
                            }
                            indicator.centre = Self.point(on: lane, at: start + sign * far)
                            indicators[index] = indicator
                            break search
                        }
                        sign -= 2
                    }
                    step += 1
                }
            }
            index += 1
        }
    }

    private static func isClear(_ indicator: OffScreenArrowPlacement, of rect: CGRect) -> Bool {
        let dx = indicator.centre.x - min(max(indicator.centre.x, rect.minX), rect.maxX)
        let dy = indicator.centre.y - min(max(indicator.centre.y, rect.minY), rect.maxY)
        let clearance = indicator.radius + gapPoints
        return dx * dx + dy * dy >= clearance * clearance
    }

    private func isClear(
        _ indicator: OffScreenArrowPlacement, before limit: Int, button: CGRect?, plate: CGRect?, boost: CGRect?
    ) -> Bool {
        let centre = indicator.centre
        if let button, !Self.isClear(indicator, of: button) { return false }
        if let plate, !Self.isClear(indicator, of: plate) { return false }
        if let boost, !Self.isClear(indicator, of: boost) { return false }
        var index = 0
        while index < limit {
            if let other = indicators[index] {
                let dx = centre.x - other.centre.x
                let dy = centre.y - other.centre.y
                let clearance = indicator.radius + other.radius + Self.gapPoints
                if dx * dx + dy * dy < clearance * clearance { return false }
            }
            index += 1
        }
        return true
    }

    /// How far round the lane, clockwise from its top-left corner, a point on its edge is.
    private static func distanceAlong(_ lane: OffScreenArrowPlacement.Lane, to point: Vector2) -> Double {
        let width = lane.highX - lane.lowX
        let height = lane.highY - lane.lowY
        let top = abs(point.y - lane.lowY), bottom = abs(point.y - lane.highY)
        let left = abs(point.x - lane.lowX), right = abs(point.x - lane.highX)
        // Two at a time: `min` of more than two builds an array on the heap.
        let nearest = min(min(top, bottom), min(left, right))
        if nearest == top { return point.x - lane.lowX }
        if nearest == right { return width + point.y - lane.lowY }
        if nearest == bottom { return width + height + lane.highX - point.x }
        return 2 * width + height + lane.highY - point.y
    }

    /// The point `distance` round the lane, wrapping either way.
    private static func point(on lane: OffScreenArrowPlacement.Lane, at distance: Double) -> Vector2 {
        let width = lane.highX - lane.lowX
        let height = lane.highY - lane.lowY
        let perimeter = 2 * (width + height)
        guard perimeter > 0 else { return Vector2(x: lane.lowX, y: lane.lowY) }
        var along = distance.truncatingRemainder(dividingBy: perimeter)
        if along < 0 { along += perimeter }
        if along <= width { return Vector2(x: lane.lowX + along, y: lane.lowY) }
        along -= width
        if along <= height { return Vector2(x: lane.highX, y: lane.lowY + along) }
        along -= height
        if along <= width { return Vector2(x: lane.highX - along, y: lane.highY) }
        return Vector2(x: lane.lowX, y: lane.highY - (along - width))
    }
}
