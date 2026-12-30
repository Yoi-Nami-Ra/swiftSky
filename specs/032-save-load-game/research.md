# Research: Save and Load (032)

**R1 Shape in the logic layer.** Decision: a separate `Codable` `SavedGame`, mapped to and from the state.
Why: ids instead of indices, per-key defaults, rules in one place. Rejected: `Codable` on `SimulationState`
(inline arrays, indices, saves the path and fades).

**R2 Version first.** Decision: decode `{version}` alone, then the whole shape. Why: a newer file with another
shape must report `newerVersion`, not `malformed`. Rejected: one pass.

**R3 Numbers.** Decision: plain JSON doubles. Why: Swift writes the shortest text that reads back to the same
bits; a test covers `-0.0` too. Rejected: bit patterns as integers (unreadable).

**R4 Unknown keys.** Decision: ignored; a ticket adding a field keeps version 1 if the default is right.
Cost: an older build drops the new field on its next write; bump the version when that would matter.

**R5 Orders.** Decision: re-issue, do not save phase or path. A plain order goes through `setOrder(to:)`,
never hit-tested, so one inside a dock zone stays plain; a dock order is rebuilt from the body id and the
current system's data. Why: FR-006. Rejected: saving autopilot memory (ties the file to the law's tuning).
Cost: the phase is named afresh, so a flight saved mid-flip can differ slightly from the uninterrupted one.

**R6 Jumps.** Aligning: `setJumpOrder` with the saved `reduceMotion`; a refusal loads without a jump.
Transitioning: the arrival tick's own placement, extracted as `arrive(in:heading:)`, no fade.
Rejected: restoring the countdown (FR-006 says arrived).

**R7 Impossible combinations.** `docked` with an order or a jump, and an order with a jump, cannot occur in
play, so such a file is `invalidValue`. Rejected: picking one silently.

**R8 Where the undock copy is taken.** Every undock is an event (`Leave`, any order), so comparing `docked`
before and after each event catches all routes and keeps the trades. Rejected: a logic-layer callback;
copying the state every frame.

**R9 Docking.** It happens inside `advance`, so it is observed after step 4. Later ticks of the same
advance leave a docked ship still.

**R10 Background saving without frames.** Decision: a request served on a run-loop turn. Why: on iOS the
display link stops delivering but `isPaused` stays false, so neither a frame nor the paused branch can be
relied on; `run(mode:before:)` returns within 0.1 s. Rejected: keeping a copy of the state for the main
thread (7 KB every frame under a lock); writing from the main thread.

**R11 Writer.** Serial queue, so writes keep their order and the last state wins; a group gives the bounded
wait. Rejected: a `Task` or actor (no synchronous bounded wait at quit).

**R12 Atomic files.** `Data.write(options: .atomic)`. Renaming aside uses `moveItem`, which never
overwrites. Rejected: a database, `UserDefaults` (no rename-aside, no per-slot file).

**R13 Test fixture.** `verify.sh` runs tests with `swift test --build-system swiftbuild` only, so
`resources: [.copy("Fixtures")]` and `Bundle.module` are enough.
