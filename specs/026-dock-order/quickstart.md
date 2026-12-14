# Quickstart: Dock at a Planet or Station (SKY-50)

How to prove [spec.md](./spec.md) end to end. The headless half is the project's single command; the
on-device half needs the **instrumented Release build** (`./Scripts/build-instrumented.sh both`,
019) on macOS and the iOS simulator, with 024's launch system drawn (the fixed station at world
(400, 0) is the system's one dockable body; its docking radius is 100). Read log lines with
`/usr/bin/log stream --predicate 'subsystem == "com.swiftsky.app"'` on macOS and
`xcrun simctl spawn <udid> log stream …` in the simulator (008's conventions).

The checks cite the contracts: [docking.md](./contracts/docking.md) C1–C12,
[frame-docking.md](./contracts/frame-docking.md) C13–C21, and the data rules in
[data-model.md](./data-model.md).

## Headless (no GPU, no running app)

1. **The single command passes**: `./Scripts/verify.sh` from the repo root — the new logic tests run
   with the rest. PASS when it exits 0.
2. **The docked condition at its exact bounds** (C2, C6, C12): tests fly dock orders from rest and
   from speed and dock at distance exactly the radius and speed exactly `dockSpeed`; just outside
   either bound does not dock at that tick; the states are compared bit for bit. PASS when the
   suite's condition tests are green.
3. **The hit-test** (C3): a world point at the exact radius hits; just outside does not; the nearest
   centre wins overlapping zones; a tie at equal distance resolves to the earlier body; the star and
   a body without a radius never hit; a non-finite point hits nothing. PASS when the hit-test tests
   are green.
4. **Undocking** (C8): from a docked state, the placement is on the docked ray at radius + 1, velocity
   exactly zero, heading unchanged; from the centre, the heading gives the ray; undocking undocked
   changes nothing; a plain move order that ends inside a zone never docks (C9); a new order while
   docked undocks first (C4). PASS when the undock tests are green.
5. **The frozen ship and the clock** (C7, C10): explicit-input ticks while docked move the ship not
   at all and advance the tick count. PASS when the advance tests are green.
6. **The data rules** (C11): a radius below the floor, non-finite, smaller than the body, on a star,
   or on an orbiting body fails the whole load; the shipped file loads with the station's radius 100.
   PASS when the validation tests are green.

## On device — macOS (instrumented build, `open -n <app>`)

7. **The dock order is distinct** (C14, C18): launch, click the station. The overlay's marker at the
   station is corner brackets, visibly different from a plain click's circle; the planned path runs to
   it. Record what the two markers look like side by side.
8. **Docking completes** (C7, C16, C17): watch the flight. The ship brakes, and inside the zone it
   stops dead — the overlay clears at the docking moment, not at arrival (if it keeps station first,
   the marker visibly outlives `arrived`). The debug overlay's order line reads `docked` with the
   station's name; the log shows the dock order line and one `docked` line. Record both lines.
9. **Undocking** (C8): click anywhere else. The ship reappears just outside the station's zone, at
   rest, and flies the new order. Click the station again: it re-docks. Record the undock start
   position against the station's drawn edge.
10. **A non-dockable body** (C3): click the star. The order is a plain move order — circular marker —
    and the ship flies over the star. Record the marker.

## On device — iOS simulator (instrumented build)

11. **The same flow by tap** (C14): launch in the simulator, tap the station, watch the flight and
    docking, tap elsewhere and watch the undock. Record the `docked` line via `simctl spawn`. PASS
    when both platforms show checks 7–10's behaviour.

## Performance (both platforms, same build, same method, before and after)

12. **The hot path does not pay** (C21, SC-004): with the instrumented build, on the same machine and
    build mode, measure before this feature's change and after. Docking cannot exist on the
    before-build, so the before-figures run the closest workload it can fly — launch, one move
    order, idle — and the after-figures repeat that workload and add the docking half (one dock
    order flown to docking, one undock-and-fly): the move-order and idle frames compare like for
    like, and the dock frames report the feature's own cost. Read 011's check-25 summary and frame
    times ("The Method", specs/011-draw-allocation-counter/quickstart.md). PASS when `allocs=0` on
    frames without input and event frames report under `eventallocs=`, with frame times within
    budget and not worse than the before-figures on the comparable frames; record the numbers, the
    conditions and any uncertainty in the Evidence table.

## Recording

Write each check's outcome into the Evidence table below as it is run — the machine, the build and
the date with every row; a check not yet run has no row, never a PASS (constitution: unrun checks
are reported as unverified, never as passing).

| Check | Platform / build | Date | Outcome |
|-------|------------------|------|---------|
| —     | —                | —    | (filled in as checks are run) |
