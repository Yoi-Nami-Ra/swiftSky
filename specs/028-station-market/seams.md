# Seams: the landed siblings' concrete shapes (T002)

This feature's implementation-time working note (tasks.md T002). The bundle lands 024 → 025 →
026 → 027 → this feature; every later task names its files from here. Pinned against HEAD
`0c88012` — the branch as 027 left it, before any 028 task. Where a landed shape differs from a
contract's assumption, the task's naming follows the code; the contracts' guarantees are
unchanged. (No material difference was found: every contract name below matches the code as
landed. The one naming shorthand to watch: market-screen.md's model paragraph writes "`receipt`"
for the field its own code block names `tradeReceipt` — `tradeReceipt` is the name, matching
trade.md and the simulation state.)

## (a) 024's systems data — the market loader's `stationIDs` input and T003's row

- **File**: `Sources/SwiftSkySimulation/Resources/star-systems.json`, declared in `Package.swift`
  as `.copy("Resources/star-systems.json")` in the `SwiftSkySimulation` target (line 74, beside
  `commodities.json` — where `market.json`'s line goes in T006).
- **Format**: JSON, top-level `{"systems": […]}`; each system `{id, name, bodies: […]}`; each body
  `{id, name, kind: "star"|"planet"|"station", size, fixed: {position: [x, y]} XOR
  orbit: {centre, radius, phase, period}, dockingRadius?}` — `dockingRadius` optional and only on a
  fixed planet or station (never a star, never orbiting; finite and ≥ `max(2, size·√2/2)`). Decoded
  and validated by `StarSystemList.init(decoding:)` (`Sources/SwiftSkySimulation/StarSystemList.swift`),
  `StarSystemList.load()` reads `Bundle.module`. **One body-id namespace across the whole file** —
  ids unique across systems, not just within one — and at most 16 bodies per system (024 FR-006's
  "at least one station" binds the data, FR-007's 16-body ceiling leaves room for the second station).
- **Launch system**: `StarSystemList.load().systems.first` — `haven` (Haven), bodies in data order:
  `star` (Ember, star, size 600, fixed (0, 0)), `planet-a` (Thistle, orbit 1800), `planet-b`
  (Marrow, orbit 4800), `station` (Cradle, station, size 60, fixed (400, 0), dockingRadius 100).
- **Launch system's station body ids**: exactly one today — **`"station"`**. T003's second station
  is one more body row in `haven`'s `bodies` array (a sibling of the `station` row): a unique stable
  id, `kind: "station"`, a size, a `fixed` position ~2,000–2,500 world units from the star and a
  short flight from Cradle, and a `dockingRadius` above the loader's floor. `market.json` (T006)
  keys its tables by these id strings.
- **`stationIDs` input** (T005/T009): the launch system's station bodies' `id` strings, resolved by
  the launch setup from `launchSystem.bodies` where `kind == .station` (`StarSystemBody.id`,
  `Sources/SwiftSkySimulation/StarSystem.swift:46`).

## (b) 025's snapshot and screen model — T014's market fields' home

- **`ScreenSnapshot`** — `Sources/SwiftSkyPlatform/ScreenSnapshot.swift`: fields `isDocked: Bool`,
  `dockedBodyName: String?`, `dockedBodyKind: BodyKind?`, plus `init(isDocked:dockedBodyName:`
  `dockedBodyKind:)` and `init(state: SimulationState, system: StarSystem?)`, which resolves the
  docked body's name and kind through the launch system by `docked.bodyIndex` (`nil`-safe on a
  stale index). T014 adds `marketOpen`, `credits`, `tradeReceipt`, `marketPrices`
  (`InlineArray<16, MarketPriceRow>`) to this struct and both its inits, built from the state plus
  the loaded market data.
- **`ScreenModel`** — `Sources/SwiftSkyPlatform/ScreenModel.swift`: `@MainActor @Observable final
  class ScreenModel`, one `private(set) var` per snapshot field, `func apply(_ snapshot:
  ScreenSnapshot, sequence: UInt64)` guarded by `lastAppliedSequence` and writing only the fields
  that differ. T014's four new fields follow the same per-field rule; the model also gains the
  loaded `CommodityList` held once for row names (market-screen.md C12 — note the list is *not*
  currently loaded in plain builds: `buildSetup()` loads commodity **names** for the overlay only
  inside `#if SWIFTSKY_INSTRUMENTATION`, `GameSurfaceView.swift:274–278`; T014 loads the
  `CommodityList` itself in every build and hands it to the model).
- **`ScreenChannel`** — `Sources/SwiftSkyPlatform/ScreenChannel.swift`: `mutating func
  decide(stateOpen:candidate:timestamp:) -> ScreenSnapshot?`; open-state changes (the `isDocked`
  analogue for `marketOpen`) publish on the applying frame, data-only changes at the 1.0 s cadence.
  The snapshot build site is `FrameLoop.swift:506` — `candidate: { ScreenSnapshot(state: state,
  system: launchSystem) }` — which T014 extends with the market arguments.
- **Test suites** (T014): 025's suites are `Tests/SwiftSkyPlatformTests/ScreenSnapshotTests.swift`,
  `ScreenModelTests.swift`, `ScreenChannelTests.swift`. Plan.md's source tree names
  `ScreenSnapshot+MarketTests.swift` — that name stands (new file, the shipped suites untouched).

## (c) 026's docked state and undock site — what `trade`/`openMarket` read, where `marketOpen` clears

- **Shape**: `SimulationState.docked: DockTarget?` (`Sources/SwiftSkySimulation/`
  `SimulationState.swift:55`), where `DockTarget` (`Sources/SwiftSkySimulation/Docking.swift`)
  records `bodyIndex: Int` (the body's **index in the launch system's body list, in data order —
  not an id string; ids/names/kinds resolve through the loaded system), `centre: Vector2` and
  `dockingRadius: Double`, both snapshotted at order time. **Identity and kind for
  `trade`/`openMarket`** (trade.md C5, C11): `docked != nil` plus
  `launchSystem.bodies[docked.bodyIndex].kind == .station` — exactly the resolution
  `ScreenSnapshot.init(state:system:)` already makes — and the body's `id` string for the market
  table lookup.
- **Undock site**: `SimulationState.undock()` (`SimulationState.swift:134–140`) — places the ship on
  the undock ray, zeroes velocity and angular velocity, clears `docked`. **T004's one edit inside
  026's landed undock goes here**: `marketOpen = false` beside `docked = nil` (trade.md C12). The
  drain applies `undock()` for `screenLeaveRequested` (`FrameLoop.swift:415–431`) and both order
  entries call it first (`setOrder(to:)`/`setDockOrder…`), so the clear reaches every undock path
  unchanged.

## (d) 027's open-market event case — T008 reuses it, adds nothing of that meaning

- **Exists**: `SurfaceEvent.openMarketRequested` (`Sources/SwiftSkyPlatform/SurfaceEvent.swift`) —
  a bare case, no payload, doc-commented as the seam this feature answers. Posted by the docked
  screen's Trade entry when `DockedScreen.offersTrade(kind:) == .station`
  (`Sources/SwiftSkyPlatform/Screens/DockedScreen.swift:111–113`, `184`). **T008 adds
  `closeMarketRequested` and `tradeRequested(TradeRequest)` beside it and does not redefine
  `openMarketRequested`** — one definition, one seam.
- **The interim no-op T009 replaces**: `FrameLoop.applyPendingEvents()`'s
  `case .openMarketRequested` (`FrameLoop.swift:433`) currently only notes `pendingMarketOpen` under
  `#if SWIFTSKY_INSTRUMENTATION`; `writePendingLogLines()` then calls
  `Instrumentation.recordMarketOpenRequested()` (`Sources/SwiftSkyPlatform/Instrumentation.swift:`
  `320–327`), which logs `market open requested` (subsystem `com.swiftsky.app`, category `frame`).
  The instrumented `pendingOrderLines` pattern the trade lines follow is `FrameLoop.swift:139` and
  `459–463`.

## (e) The launch path's systems-data load — the market loads beside it

- **Site**: `GameSurfaceView.buildSetup()` (`Sources/SwiftSkyPlatform/GameSurfaceView.swift:`
  `243–250`) — `launchSystem = try StarSystemList.load().systems.first`, deliberately **outside**
  the instrumentation conditional (every build draws bodies), with the failure precedent the market
  copies (market-data.md C3): one `Logger.error` line ("star system unavailable: …") and the game
  runs with `nil`. **T009 loads `market.json` once right beside this load** — in every build,
  passing the launch system's station ids (seam (a)) — and carries the loaded
  `StationMarketData?` on `Setup` (`GameSurfaceView.swift:90–108`, beside `launchSystem` and
  `screenModel`) into `FrameLoop.init` (`FrameLoop.swift:184–187`), which the drain's
  `applyPendingEvents` reads like `launchSystem` — a failure logs once and the game runs without a
  market. The instrumented-only commodity-names load at `GameSurfaceView.swift:274–278` is *not*
  the pattern for the market: the market is the mechanism, not a debug aid.
