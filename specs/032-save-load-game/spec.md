# Feature Specification: Save and Load the Game

**Feature Branch**: `032-save-load-game` (spec number 032; 031 is SKY-41's)
**Created**: 2026-12-25
**Status**: Draft
**Input**: SKY-57. Save the player's game and load it at launch on iOS and macOS, so quitting and
relaunching keeps the state and an interrupted trip resumes.

## User Stories

### US1 — Quit and come back (P1)

The player quits, or iOS removes the app from memory, and the next launch continues where the
game was: same system, wallet, cargo, hull, docked or in flight.

**Why this priority**: this is the ticket; everything else protects it.
**Independent test**: round-trip states through the save in headless tests; quit and relaunch both apps.

1. **Given** a ship docked at a station with bought cargo, **When** the player quits and relaunches,
   **Then** the docked screen is open with the market closed, and wallet and hold are as they were.
2. **Given** a ship flying a move or dock order, **When** the player quits and relaunches,
   **Then** the ship is where it was, at the same velocity, and flies the same order on.
3. **Given** a jump still aligning, **When** relaunched, **Then** the jump is ordered again.
4. **Given** a jump in transition, **When** relaunched, **Then** the ship has arrived in the
   destination system.
5. **Given** iOS sends the app to the background, or the Mac app stops being active, **When** the
   process is then killed, **Then** the next launch resumes from that moment.

### US2 — A docked checkpoint (P2)

Besides the resume save the game keeps the last docked state, which SKY-64 will return the player
to after the ship is destroyed.

**Why this priority**: nothing in play reads it yet, but SKY-64 needs it to exist.
**Independent test**: tests drive docking, flight and undocking and read the checkpoint back.

1. **Given** a flying ship, **When** it docks, **Then** the checkpoint holds that docked state.
2. **Given** a docked ship that has traded, **When** it leaves by any route, **Then** the checkpoint
   holds the docked state just before leaving, trades included.
3. **Given** a ship in flight, **When** the app quits or is backgrounded, **Then** the checkpoint
   does not change.

### US3 — A bad save never costs the player the file (P2)

**Why this priority**: a save silently overwritten is unrecoverable.
**Independent test**: tests feed the store corrupt, unknown-id and newer-version files.

1. **Given** a resume save that is corrupt, names an unknown id or has a newer version, **When** the
   game launches, **Then** the file is renamed aside with one log line, a new game starts, and any
   checkpoint is renamed aside too.
2. **Given** a version-1 file with only the essential keys, **When** it is loaded, **Then** every
   other field takes its default.

### US4 — Repeatable debug launches (P3)

**Why this priority**: measurements and probes need a known starting state.
**Independent test**: tests of the parsed launch arguments.

1. **Given** `--no-save`, **When** the app runs, **Then** no save is read, written or removed.
2. **Given** `--reset-save`, **When** the app launches, **Then** both slots are removed, a new game
   starts and saving works as usual. With `--no-save` too, nothing is touched.

### Edge Cases

- No resume save but a checkpoint is present: it belongs to an earlier game, so it is renamed aside.
- A bad save cannot be renamed aside: nothing is saved in that session, so the file survives.
- The bundled systems or commodities failed to load: saves cannot be judged, so neither slot is
  read, written, renamed or removed, and a new game starts.
- A saved aligning jump the galaxy no longer allows (lane removed): the ship loads without a jump.
- An order whose ship had already arrived loads as an arrived order.
- A write fails (disk full): one log line; the previous file stays whole; the game goes on.
- The app quits before the first frame, or after a failed renderer start: nothing breaks.
- Several triggers in quick succession: writes happen in order and the last state wins.

## Clarifications

### Session 2026-12-25

- Q: What does the checkpoint hold when the ship leaves the dock? → A: The docked state just before
  leaving, so it includes the trades and always loads as docked. _(assumed — SKY-57 names it the
  docked checkpoint; SKY-64 returns the player to it)_
- Q: Is a saved limits value needed? → A: No; ship limits are the code's defaults until SKY-74.
  _(assumed — SKY-57 scope 1 lists the ship's fields without limits)_
- Q: Which keys are essential? → A: The version, the current system and the ship's position; without
  one of them the file is corrupt. _(assumed — SKY-57 "holding only the essential keys"; no sensible
  default exists for these)_
- Q: What is a value outside its rule (negative credits, cargo over capacity, a next ship ID not
  above the player's)? → A: Corrupt, never adjusted silently. _(assumed — the loaders' "never adjusted
  silently" rule, 024 FR-007, 028)_
- Q: Which Reduce Motion setting does a re-ordered jump use? → A: The one saved with it.
  _(assumed — it is part of the jump in progress, 029)_
- Q: What if the saved docked body is no longer dockable? → A: Treated as an unknown id.
  _(assumed — SKY-57 scope 5)_
- Q: How long may quit or background wait for a write? → A: At most one second, like the loop's
  drain. _(assumed — `FrameLoop.stopAndDrain`)_

## Functional Requirements

### The save

- **FR-001**: A save MUST carry a format version (1) and: tick count, current system, credits, the
  player's ship (position, velocity, heading, turn rate, cargo capacity, hold, hull, shields, shield
  recharge delay and, since SKY-119, battery charge and, since SKY-120, shield class with its offline,
  reset-wait and cooldown timers and, since SKY-121, armour and internal damage), the player's ship ID,
  the next ship ID, since SKY-121 the random numbers' seed and draw count, the
  docked body, the move or dock order, and the jump in progress. It MUST be JSON.
- **FR-002**: Systems, bodies and commodities MUST be stored by id, never by position in a list.
- **FR-003**: Every key except the essential ones (version, current system, ship position) MUST be
  optional with a safe default equal to the new game's value; a missing random seed gets a fresh one.
- **FR-004**: Only the player's ship is stored. The planned path, the market screen, the last trade
  receipt, the arrival fade and, since SKY-60, the shots in flight and the gun's state are not.
- **FR-005**: A save MUST be rejected whole, by a named reason, when it is not readable, lacks an
  essential key, holds a value outside its rule, names an unknown id, or has a newer version.

### Loading

- **FR-006**: Loading MUST restore every stored value exactly, and MUST issue a move or dock order
  again from the saved ship, order an aligning jump again, and load a transitioning jump as arrived:
  at the destination's edge, at rest, facing inward, with no fade. The exceptions to "exactly": a
  battery charge above the ship's current capacity loads as a full battery (SKY-119),
  and armour or internal damage above its maximum loads as the maximum (SKY-121).
- **FR-007**: A docked save MUST load docked, so the docked screen opens, with the market closed.
- **FR-008**: The first frame after a load MUST draw the ship at its loaded pose, not blended from
  the origin.

### Slots and triggers

- **FR-009**: There MUST be two slots, resume and checkpoint, in Application Support, each replaced
  atomically.
- **FR-010**: The resume slot MUST be written on docking, on leaving the dock, on quit, on iOS going
  to the background and on the macOS app ceasing to be active. Launch MUST load it.
- **FR-011**: The checkpoint slot MUST be written only on docking and on leaving the dock by any
  route, and always holds a docked state. A tested way to read it back MUST exist.
- **FR-012**: Quit and background MUST wait for their write to finish, for at most one second. The
  saved state MUST include input already given.
- **FR-013**: Encoding and writing MUST happen outside the frame's counted stretch and off the frame
  loop's thread, so frames without input stay at zero allocations.

### Bad files

- **FR-014**: A rejected file MUST be renamed aside under a name that overwrites nothing, with one
  log line naming the reason. When it is the resume save, a new game starts and an existing
  checkpoint is renamed aside too. A checkpoint without a resume save is renamed aside at launch.
- **FR-015**: If a file cannot be renamed aside, saving MUST be off for the session. If the bundled
  data failed to load, both slots MUST be left alone for the session.
- **FR-016**: A failed write MUST leave the previous file whole and log one line.

### Debug arguments

- **FR-017**: Instrumented builds only: `--no-save` neither loads, writes, renames nor removes;
  `--reset-save` removes both slots at launch and then saves as usual; `--no-save` wins.
  `--debug-docked`, `--debug-docked-quiet`, `--debug-ship-spin`, since SKY-120, `--debug-shields`
  and, since SKY-60, `--debug-gun` imply `--no-save`. The capture
  probe scripts pass `--no-save`. Plain Release has none of these arguments.

## Success Criteria

- **SC-001**: Headless tests round-trip the whole version-1 state for a free ship, a move order, a dock
  order, an aligning jump, a transitioning jump and a docked ship.
- **SC-002**: A checked-in version-1 file with only the essential keys loads with defaults.
- **SC-003**: Tests cover a corrupt file, an unknown id and a newer version (renamed aside, new game),
  and that the checkpoint changes only on docking and leaving the dock.
- **SC-004**: The instrumented build reports `allocs=0` on frames without input, as before.
- **SC-005**: On iOS and macOS, quitting and relaunching keeps the state, docked and mid-flight.
- **SC-006**: `./Scripts/verify.sh` passes.

## Out of Scope

A "New game" control; returning to the checkpoint on destruction (SKY-64); ships other than the
player's (SKY-63, SKY-78); cloud sync and named slots; fields of systems that do not exist yet, each
added by its own ticket.
