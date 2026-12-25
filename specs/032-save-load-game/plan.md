# Implementation Plan: Save and Load the Game (032, SKY-57)

**Branch**: `032-save-load-game` | **Spec**: [spec.md](spec.md)
**Docs**: [research.md](research.md), [data-model.md](data-model.md), [quickstart.md](quickstart.md)

## Summary

The logic layer gets `SavedGame`, the version-1 JSON shape with its rules. The platform layer gets a
two-slot file store, the trigger rule and a writer queue. The frame loop starts from the loaded state
and hands copies of the state to the writer outside the counted stretch.

## Technical Context

Swift 6, iOS 26 / macOS 26. Foundation `JSONEncoder`/`JSONDecoder` and `FileManager`; no new
dependency. Storage: `Application Support/<bundle identifier>/` (the app is not sandboxed on macOS).
Tests: Swift Testing through `swift test` (`verify.sh`), headless, temporary directories only.

## Constitution Check (v1.1.0)

| Principle | Result |
|---|---|
| I. Architecture | PASS: shape and rules in Simulation; files, triggers and threads in Platform; rendering untouched |
| II. Tests | PASS: codec, store, triggers and arguments are tested; lifecycle wiring is checked by hand (quickstart) |
| III. Performance | PASS if measured: no new work on a frame without input; SC-004 `allocs=0` |
| IV. Accessibility | PASS: no new UI |
| V. Simplicity | PASS: two files, one version, no migration code, no dependency |

Re-checked after design: unchanged.

## Design and signatures

Logic, new `SavedGame.swift` (a Foundation file):

```swift
public struct SavedGame: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public init(_ state: SimulationState, galaxy: GalaxyMap, commodities: CommodityList) throws(SaveRejection)
    public func encoded() throws -> Data                                    // sorted keys
    public static func decode(_ data: Data) throws(SaveRejection) -> SavedGame   // version first
    public func state(galaxy: GalaxyMap, commodities: CommodityList) throws(SaveRejection) -> SimulationState
}
public enum SaveRejection: Error, Equatable, Sendable {
    case malformed(reason: String), newerVersion(Int), unknownID(String), invalidValue(key: String)
}
```

Small logic edits:
- `SimulationState`: factor the tail of both `setOrder`s into module-internal `fly(_ order: MoveOrder)`
  (undock, cancel aligning jump, give the order, predict); restoring a dock order calls it.
- `Jump.swift`: extract module-internal `arrive(in destinationIndex: Int, heading: Double)` from
  `advanceJump` (system, position, velocity, heading, turn rate, `jump = nil`); the fade stays in
  `advanceJump`, so a load arms none.
- `ShipHealth`: module-internal `init(hull:shields:rechargeDelayRemaining:)`. `ShipID` and
  `ShipTable(playerID:ship:)` already have the internal initialisers a restore needs.

Restore order: new state; tick count, system, credits, ship, IDs; then exactly one of docked, order or
jump (tick count before the order, the path records it).

Platform:

```swift
struct SaveStore {                      // SaveStore.swift
    enum Slot { case resume, checkpoint }
    enum Outcome { case loaded(SimulationState), newGame(savingEnabled: Bool) }
    init(directory: URL)
    func load(galaxy: GalaxyMap, commodities: CommodityList) -> Outcome          // FR-014, FR-015
    func readCheckpoint(galaxy: GalaxyMap, commodities: CommodityList) -> SimulationState?
    func write(_ data: Data, to slot: Slot) throws                               // atomic
    func reset() throws
}
struct SaveTriggers {                   // SaveTriggers.swift, pure: which state goes to which slot
    struct Pending { var checkpoint: SimulationState?; var resume: SimulationState? }
    init(docked: Bool)                  // from the loaded state, so a launch writes nothing
    mutating func eventApplied(before: SimulationState, after: SimulationState)  // undock: before → checkpoint, after → resume
    mutating func advanced(to state: SimulationState)                            // dock: state → both slots
    mutating func takePending() -> Pending?                                      // nil when nothing to write
}
final class SaveWriter: Sendable {      // SaveWriter.swift, serial DispatchQueue + DispatchGroup
    func write(_ state: SimulationState, to slot: SaveStore.Slot)   // async encode and write
    func waitUntilDone(by deadline: DispatchTime) -> Bool
}
```

- `load`: resume good → loaded. Resume rejected → both slots renamed aside. Resume absent → a
  checkpoint is renamed aside. Any rename failure → `savingEnabled: false`. Names:
  `resume.json`, `checkpoint.json`, aside `<slot>-rejected-N.json`, first free N. `readCheckpoint`
  renames a rejected checkpoint aside too. One `Logger` line (`com.swiftsky.app`, `save`) per failure,
  every build.
- Trigger writes: dock → the docked state to both slots. Undock → checkpoint = the state copied
  before the event that undocked, resume = the state after. Quit, background, inactive → resume.
- `FrameLoop`: both inits take `initialState` and `writer: SaveWriter?`; `previousPose` comes from
  the initial state (FR-008), and `dockedLogged` starts `true` when it is docked.
  `applyPendingEvents` copies the state before an event only while docked and notes an undock.
  Docking is observed after step 4's advance. `SaveTriggers` keeps the noted copies inline (no heap), handed to the
  writer beside `publishScreenSnapshot()` and in the paused-link branch of `runLoopMain`.
- `saveNow()` (main thread): puts a semaphore in a `Mutex`; the loop thread serves it on its next
  run-loop turn (≤0.1 s), frame or no frame: apply pending events, hand off dock saves, then the
  state to resume, signal. Main waits for that and the writer, 1 s in total. No loop thread → no-op.
- Quit: after the loop ends, `runLoopMain` applies pending events and hands over the final state
  before `drained`; `stopAndDrain` then gives the writer what is left of its 1 s.
- `LoopHost`: observers `UIApplication.didEnterBackgroundNotification` (iOS) and
  `NSApplication.didResignActiveNotification` (macOS) call `saveNow()`; removed in `stopAndDrain`.
- `buildSetup` builds the store after galaxy and commodities load; either missing → no store at all.
  `LoopHost.start` does the reset and the load, so a surface that reappears in one process starts from
  the newest save, never from the one read at launch.
- `DebugSaveOption` (instrumented, in `GameSurfaceView.swift`): `--no-save` wins over `--reset-save`;
  `--debug-docked`, `--debug-docked-quiet`, `--debug-ship-spin` imply `--no-save`. A failed reset
  gives a new game with saving off.

Scripts: add `no-save|reset-save` to `verify.sh`'s Release strings check; both 021 probes pass `--no-save`.

## Files

```text
Sources/SwiftSkySimulation/  SavedGame.swift (new); SimulationState, Jump, ShipHealth (edits)
Sources/SwiftSkyPlatform/    SaveStore, SaveTriggers, SaveWriter (new); FrameLoop, GameSurfaceView
Tests/SwiftSkySimulationTests/  SavedGameTests.swift, Fixtures/save-v1-essential.json
Tests/SwiftSkyPlatformTests/    SaveStoreTests, SaveTriggersTests, DebugSaveOptionTests
Package.swift (.copy("Fixtures") on the simulation test target), Scripts/verify.sh, 021 probes, CLAUDE.md
```

## Memory and performance

Saves are under 1 KB. A state copy is about 7 KB, inline. Frames without input: one mutex check per
run-loop turn and one docked comparison per frame; no allocation. Writer allocations are on its own
thread or after the counted stretch. A frame with input may copy the state once per event, no heap.

## Complexity Tracking

| Addition | Why needed | Simpler alternative rejected |
|---|---|---|
| Writer queue | FR-013: no disk work on the loop thread | Writing on the loop thread stalls frames |
| `saveNow` request with a bounded wait | A backgrounded app may get no frame and `isPaused` stays false | A `SurfaceEvent` would wait for a frame that never comes |
