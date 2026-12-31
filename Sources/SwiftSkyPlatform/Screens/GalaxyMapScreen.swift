import SwiftSkySimulation
import SwiftUI

/// The galaxy map (SKY-56, 035 FR-003 to FR-007, FR-014): a management screen under 001 FR-007a, over the
/// surface and any other screen, shown by the host exactly while the model's published `mapOpen` says so.
/// Like the other screens it owns no state and closes nothing itself: every action posts one intent, and only
/// a published snapshot removes it. Nothing is animated.
///
/// The drawing is for the eye only and hidden from assistive technology; the list below has the same
/// systems in full words and at the full text size (research R10). Every state is told by a symbol's shape
/// and by words, never by colour.
struct GalaxyMapScreen: View {
    let model: ScreenModel
    let poster: (SurfaceEvent) -> Void

    @AccessibilityFocusState private var titleFocused: Bool

    /// Carried by the fly intent, as the surface's jump key carries it.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let keys = KeyBindings()

    var body: some View {
        ZStack {
            // The opaque cover takes every tap and click, as the docked screen's does.
            Color(white: 0.12)
                .ignoresSafeArea()

            GeometryReader { proxy in
                // Side by side where there is room, so a selection's result shows without scrolling.
                let isWide = proxy.size.width >= 640 && !dynamicTypeSize.isAccessibilitySize
                let layout = isWide
                    ? AnyLayout(HStackLayout(alignment: .top, spacing: 24))
                    : AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text(UserFacingText.mapTitle)
                            .font(.title2)
                            .accessibilityFocused($titleFocused)

                        if let galaxy = model.galaxy {
                            layout {
                                GalaxyDrawing(
                                    galaxy: galaxy,
                                    chart: model.chart,
                                    currentSystemIndex: model.currentSystemIndex,
                                    plot: model.mapPlot,
                                    poster: poster
                                )
                                panel(galaxy)
                                    .frame(width: isWide ? 280 : nil, alignment: .leading)
                            }
                            systemList(galaxy)
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: 960, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        // A button has one shortcut; the map key closes the map too, through this unseen one.
        .background {
            Button(UserFacingText.closeMenuItem) {
                poster(.mapCloseRequested)
            }
            .keyboardShortcut(keys.map, modifiers: [])
            .opacity(0)
            .accessibilityHidden(true)
        }
        .colorScheme(.dark)
        .onAppear { titleFocused = true }
        // What a selection did, said without moving focus from the list.
        .onChange(of: model.mapPlot) { _, plot in
            guard let plot, let galaxy = model.galaxy else { return }
            AccessibilityNotification.Announcement(
                Self.announcement(for: plot, fuel: model.jumpStatus?.fuel, galaxy: galaxy, chart: model.chart)
            ).post()
        }
    }

    /// Beside or under the drawing: the tank, the selection's result and the two actions.
    private func panel(_ galaxy: GalaxyMap) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let status = model.jumpStatus {
                Text(UserFacingText.jumpFuel(status.fuel, capacity: status.capacity))
                    .monospacedDigit()
            }

            selection(galaxy)

            // The logic's last refusal: the map covers the fuel plate. The host announces it.
            if let rejection = model.jumpStatus?.rejection {
                Text(UserFacingText.jumpRejection(rejection))
            }

            // A tank short of the first leg is refused by the logic, with its reason above.
            if case .route = model.mapPlot?.result {
                Button(model.isDocked ? UserFacingText.mapUndockAndFly : UserFacingText.mapFly) {
                    poster(.jumpRequested(reduceMotion: reduceMotion))
                }
                .keyboardShortcut(keys.jump, modifiers: [])
            }

            Button(UserFacingText.closeMenuItem) {
                poster(.mapCloseRequested)
            }
            .keyboardShortcut(.escape, modifiers: [])
        }
    }

    private func systemList(_ galaxy: GalaxyMap) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(0..<galaxy.systems.count, id: \.self) { index in
                let system = galaxy.systems[index].system
                let state = model.chart.state(ofSystem: system.id)
                let isCurrent = index == model.currentSystemIndex
                let isSelected = index == model.mapPlot?.destination
                let name = Self.name(of: system, chart: model.chart)
                let details = Self.details(state: state, isCurrent: isCurrent, isSelected: isSelected)
                Button {
                    poster(.routePlotRequested(systemIndex: index))
                } label: {
                    HStack(spacing: 12) {
                        // A check mark symbol brings the "selected" trait with it.
                        SystemMark(state: state, isCurrent: isCurrent, isSelected: isSelected)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading) {
                            Text(name)
                                .font(.headline)
                            Text(details)
                        }
                        .multilineTextAlignment(.leading)
                    }
                }
                .accessibilityLabel("\(name), \(details)")
            }
        }
    }

    /// The selection's result: the route leg by leg, or why there is none.
    @ViewBuilder
    private func selection(_ galaxy: GalaxyMap) -> some View {
        if let plot = model.mapPlot {
            VStack(alignment: .leading, spacing: 8) {
                Text(Self.headline(for: plot, galaxy: galaxy, chart: model.chart))
                    .font(.headline)
                if case .route(let route) = plot.result {
                    ForEach(route.remaining, id: \.leg.from) { jump in
                        Text(Self.legText(jump, galaxy: galaxy, chart: model.chart))
                            .monospacedDigit()
                    }
                    Text(UserFacingText.mapTotal(route.fuelCost))
                        .monospacedDigit()
                    if let status = model.jumpStatus {
                        if route.fuelCost > status.fuel {
                            Text(UserFacingText.mapFuelShort)
                        }
                        if Self.isUnderway(route, underway: status.underwayRoute) {
                            Text(UserFacingText.mapUnderway)
                        }
                    }
                }
            }
        } else {
            Text(UserFacingText.mapSelectPrompt)
        }
    }

    // MARK: - Wording and symbols

    /// SF Symbols of different outlines (research R11).
    nonisolated static func symbol(for state: ChartState) -> String {
        switch state {
        case .licensed: "checkmark.circle.fill"
        case .knownUnlicensed: "exclamationmark.triangle.fill"
        case .unknown: "questionmark.diamond"
        case .storyHidden: "lock.square"
        }
    }

    /// A system the chart does not know is not named.
    nonisolated static func name(of system: StarSystem, chart: GalaxyChart) -> String {
        switch chart.state(ofSystem: system.id) {
        case .licensed, .knownUnlicensed: system.name
        case .unknown: UserFacingText.mapSystemUnknown
        case .storyHidden: UserFacingText.mapSystemWithheld
        }
    }

    nonisolated static func details(state: ChartState, isCurrent: Bool, isSelected: Bool) -> String {
        [
            UserFacingText.mapState(state),
            isCurrent ? UserFacingText.mapSystemHere : nil,
            isSelected ? UserFacingText.mapSystemSelected : nil,
        ]
        .compactMap(\.self)
        .joined(separator: ", ")
    }

    nonisolated static func legText(_ jump: RouteJump, galaxy: GalaxyMap, chart: GalaxyChart) -> String {
        UserFacingText.mapLeg(
            from: name(of: galaxy.systems[jump.leg.from].system, chart: chart),
            to: name(of: galaxy.systems[jump.leg.to].system, chart: chart),
            fuel: jump.fuelCost,
            isLegal: jump.leg.isLegal
        )
    }

    /// The route's heading, or the named reason there is no route.
    nonisolated static func headline(for plot: MapPlot, galaxy: GalaxyMap, chart: GalaxyChart) -> String {
        let system = name(of: galaxy.systems[plot.destination].system, chart: chart)
        return switch plot.result {
        case .route: UserFacingText.mapResultRoute(system)
        case .alreadyHere: UserFacingText.mapResultHere(system)
        case .unreachable(.destinationNotCharted): UserFacingText.mapResultNotCharted(system)
        case .unreachable(.noKnownRoute): UserFacingText.mapResultNoLanes(system)
        case .unreachable(.invalidIndex): UserFacingText.jumpRejection(.notNeighbour)
        }
    }

    /// What a selection announces: the headline and, for a route, its fuel and the warning. `fuel` is what
    /// the tank holds, `nil` while unknown.
    nonisolated static func announcement(
        for plot: MapPlot, fuel: Int?, galaxy: GalaxyMap, chart: GalaxyChart
    ) -> String {
        var parts = [headline(for: plot, galaxy: galaxy, chart: chart)]
        if case .route(let route) = plot.result {
            parts.append(UserFacingText.mapTotal(route.fuelCost))
            if let fuel, route.fuelCost > fuel { parts.append(UserFacingText.mapFuelShort) }
        }
        return parts.joined(separator: "\n")
    }

    /// Whether confirming `selected` would only close the map: `flyRoute`'s comparison.
    nonisolated static func isUnderway(_ selected: JumpRoute, underway: JumpRoute?) -> Bool {
        underway?.remaining == selected.remaining
    }
}

/// A system's symbol, with a ring round the current system and a square frame round the selected one.
private struct SystemMark: View {
    let state: ChartState
    let isCurrent: Bool
    let isSelected: Bool

    var body: some View {
        Image(systemName: GalaxyMapScreen.symbol(for: state))
            .padding(7)
            .overlay {
                if isCurrent {
                    Circle().stroke(lineWidth: 2)
                }
            }
            .padding(3)
            .overlay {
                if isSelected {
                    Rectangle().stroke(lineWidth: 2)
                }
            }
    }
}

/// The systems at their map positions, the known lanes between known systems and the selected route. Licensed
/// lanes and legal legs are solid, the others dashed; the route is drawn thicker over the lanes.
private struct GalaxyDrawing: View {
    let galaxy: GalaxyMap
    let chart: GalaxyChart
    let currentSystemIndex: Int
    let plot: MapPlot?
    let poster: (SurfaceEvent) -> Void

    var body: some View {
        Color.clear
            .aspectRatio(1.6, contentMode: .fit)
            .frame(maxWidth: .infinity, maxHeight: 280)
            // Its height follows its width only, so a longer panel beside it does not move the systems.
            .fixedSize(horizontal: false, vertical: true)
            .overlay {
                GeometryReader { proxy in
                    let points = GalaxyMapLayout.points(
                        for: galaxy.systems.map(\.mapPosition), in: proxy.size, inset: 48
                    )
                    ZStack {
                        lanes(points)
                        ForEach(0..<galaxy.systems.count, id: \.self) { index in
                            systemButton(index)
                                .position(points[index])
                        }
                    }
                }
            }
            // The names stay small so they do not cover each other; the list has them at full size.
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityHidden(true)
    }

    private func lanes(_ points: [CGPoint]) -> some View {
        Canvas { context, _ in
            func stroke(from: Int, to: Int, isLegal: Bool, color: Color, width: CGFloat) {
                var path = Path()
                path.move(to: points[from])
                path.addLine(to: points[to])
                context.stroke(
                    path,
                    with: .color(color),
                    style: StrokeStyle(lineWidth: width, dash: isLegal ? [] : [8, 6])
                )
            }
            for from in galaxy.systems.indices
            where chart.state(ofSystem: galaxy.systems[from].system.id).isKnown {
                for to in galaxy.neighbours(of: from) where to > from {
                    if let leg = galaxy.chartedLeg(from: from, to: to, chart: chart) {
                        stroke(from: from, to: to, isLegal: leg.state.isLegal, color: .gray, width: 1.5)
                    }
                }
            }
            if case .route(let route) = plot?.result {
                for jump in route.remaining {
                    stroke(from: jump.leg.from, to: jump.leg.to, isLegal: jump.leg.isLegal, color: .white, width: 5)
                }
            }
        }
    }

    private func systemButton(_ index: Int) -> some View {
        let system = galaxy.systems[index].system
        return Button {
            poster(.routePlotRequested(systemIndex: index))
        } label: {
            SystemMark(
                state: chart.state(ofSystem: system.id),
                isCurrent: index == currentSystemIndex,
                isSelected: index == plot?.destination
            )
            .font(.title3)
            .background(Color(white: 0.12), in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            Text(GalaxyMapScreen.name(of: system, chart: chart))
                .font(.caption)
                .fixedSize()
                .alignmentGuide(.bottom) { $0[.top] }
                .allowsHitTesting(false)
        }
    }
}
