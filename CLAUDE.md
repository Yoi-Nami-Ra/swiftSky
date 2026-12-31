# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repository is

This is a **GitHub Spec Kit** project (v0.14.1) initialized with the Claude integration and
Spec-Driven Development (SDD) workflow. The project is named `swiftSky`: a **cross-platform game for
iOS and macOS built in Swift with a Metal rendering pipeline** (SwiftUI shell). It is a git
repository (`main`) with `origin` set to `git@github.com:Yoi-Nami-Ra/swiftSky.git`. The repository is
**public** — `gh repo view Yoi-Nami-Ra/swiftSky` reports `visibility: public` with the description
"2D Space opera in swift". Machine-specific notes (SSH and `gh` sign-in) go in the
uncommitted `CLAUDE.local.md`, not here.

Built so far: `specs/001-metal-app-shell` (a Metal surface, black until SKY-35, on both platforms, three layers,
an off-main frame loop, instrumentation), `specs/002-metal-text-rendering` (Metal-drawn text from
a glyph atlas), `specs/003-debug-overlay` (live frame statistics drawn on screen in Debug and
instrumented Release builds), `specs/004-ship-newtonian-motion` (one ship with frictionless Newtonian motion
in the logic layer, driven by a per-tick control input; not drawn yet) and
`specs/005-game-space-camera` (one world unit = one point, an unbounded world, and a fixed camera
with the origin at the centre of the whole surface; nothing wired in yet) and
`specs/006-ship-autopilot` (a move order and the autopilot that flies it — turn, burn, flip, brake,
then keep station — in the logic layer; nothing issues orders yet) and
`specs/007-ship-sprite-rendering` (the ship drawn from `ship.png` at its position and heading, over the
black background and under the debug overlay) and
`specs/008-tap-to-order-ios` (a tap on the iOS surface orders the ship to the point under the finger)
and `specs/009-click-to-order-macos` (a primary click does the same on macOS, through the same order
request) and `specs/010-ship-path-prediction` (giving an order also predicts its planned path in the
logic layer; nothing draws it yet) and `specs/011-draw-allocation-counter` (001 FR-021d's draw-path
allocation counts in the frame summary; check 25, zero allocations per frame, PASS on iOS and, by SKY-4, on macOS) and `specs/012-main-thread-stall-probe` (the main thread's worst busy
stretch in the frame summary; check 29's continuous resize: no races, and since SKY-37's amendment of SC-016
the app's own code under 5% of the main thread's busy samples during a drag, whose stretches are AppKit's resize work) and
`specs/013-render-interpolation` (the ship drawn between its last two ticks, so it moves smoothly on
120 Hz displays) and `specs/014-order-overlay` (while an order is flown: a marker at the destination, a
ring around the ship and the remaining planned path, in every build) and
`specs/015-debug-overlay-ship-order` (the debug overlay's ship and order lines under its frame
statistics) and `specs/016-frame-budget-learner` (the frame budget learned only from adjacent agreeing
gaps, never below the display's fastest interval) and `specs/018-ci-verify-workflow` (CI: `verify.sh`
on pushes and pull requests; since SKY-102 on a GitHub-hosted runner, with CodeQL and dependency review) and
`specs/019-instrumented-build-script` (the Profiling configuration removed; `Scripts/build-instrumented.sh`
makes the optimised build with the instrumentation, and `verify.sh` checks it has it and Release has not) and
`specs/020-autopilot-rest-phase` (a ship at rest is never "against its motion" when the phase is named, so a
re-order after arrival starts `aligning` or `burning`, not `flipping` or `braking`) and
`specs/021-ios-gpu-frame-capture` (001's checks 4 and 5 closed on iOS, and by SKY-19 on macOS, by an lldb
probe instead of a GPU capture; no code changes) and
`specs/022-ship-cargo-hold` (the ship gets a cargo capacity and a hold of commodity amounts, the commodity list
from a bundled data file; the debug overlay shows the hold; nothing adds cargo yet) and
`specs/023-camera-follows-ship` (the camera gains a required world-space centre, hard-locked to the
ship's blended position, so the ship stays mid-screen while it flies; input converts through the
camera of the frame the player last saw; `--debug-world-grid` draws a faint world-fixed grid in
instrumented builds) and
`specs/024-star-system-model` (the logic layer gains a star system loaded from a bundled data file
— a star, two planets, a station, fixed or on tick-driven circular orbits — drawn through the
ship's sprite pipeline above the background and below the ship; `--no-bodies` in instrumented
builds) and
`specs/025-loop-main-screen-channel` (the loop-to-main snapshot channel: a `Sendable` snapshot of the
open screen's state and data — open state, ship speed, the hold — published from the frame loop after
the counted stretch, change-driven with data publishes at most 1 Hz and open-state changes prompt, into
a per-field `@MainActor` model; the leave intent as a bare `SurfaceEvent` case; the screen state
(`screenOpen`, `closeScreen()`) in the simulation state; the surface hidden from VoiceOver while a
screen is open; the instrumented-only verification screen in `Screens/` behind `--debug-docked` and
`--debug-docked-quiet` — retired by 027's docked screen) and
`specs/026-dock-order` (tap a dockable body for a dock order — the world point hit-tested in the
logic layer at order time, the docked condition checked at every tick boundary while a dock order is
active, and the undock placement just outside the zone at rest; the overlay's dock marker is corner
brackets, distinct by shape, surviving `arrived` and clearing at docking) and
`specs/027-docked-screen` (the docked screen: a SwiftUI management screen over the surface, visible
exactly when the published docked flag says docked — no button closes it directly, only a published
snapshot does; Leave composed with 026's undock (Escape activates it on macOS), Trade — offered only
at a station — posting `openMarketRequested`, a no-op apply until specs/028; and `--debug-docked`
starting the simulation docked at the nearest dockable body in instrumented builds, re-pointed from
025's retired verification screen) and
`specs/029-jump-between-star-systems` (jumping: outside the 6,000-unit jump radius, align to the destination's map direction, 60-tick transition — 15 and fade-only under Reduce Motion — arrive at the destination edge facing inward; `currentSystemIndex` on the state, galaxy loaded once, `j` flies the route plotted on 035's map) and `specs/028-station-market` (each station quotes fixed per-commodity buy and sell prices loaded once
from a bundled `market.json` — the launch system's data gains its second station; the player's wallet
on the simulation state, 1,000 credits at launch; the atomic trade rule — docked at a station, whole
items, overflow-checked — applied through the hold's own add/remove or rejected with a named reason
that changes nothing but the receipt; the market screen, a SwiftUI management screen over the
still-open docked screen reached from its Trade entry, its data through 025's snapshot channel and
its trade intents back through the same event queue) and `specs/030-ship-data-lookup` (SKY-99: ships reached by a persistent,
never-reused `ShipID` through a 32-slot fixed-capacity table in `SimulationState`; `playerShipID` names the flown ship,
`nextShipID` is saved by 032; every stored ship is stepped and drawn from SKY-63) and
`specs/031-engine-thrusters` (SKY-41: procedural Metal shader flames — main plume and
rotation-thruster pair from the last tick's recorded `EngineActivity`, drawn with the
ship from its blended pose, steady under Reduce Motion; no art) and
`specs/032-save-load-game` (SKY-57: the game saved on dock, undock, background or inactive and quit, and loaded at launch),
`specs/033-active-pause` (SKY-94: Space, the iOS pause button or VoiceOver's Pause / Resume action stop the
ticks while frames keep being drawn; orders given while paused are flown on resume; refused while docked,
not saved) and `specs/034-central-planet-arrow` (SKY-40: a Metal arrow on the screen edge pointing
back to the current system's star while its disc is entirely off screen — 024
FR-015 superseded the ticket's original landmark planet, so the star is the
landmark; no distance label) and `specs/035-galaxy-map-screen` (SKY-56: the galaxy map, a SwiftUI screen
over the surface and over the docked screen: select a system to plot the route over known lanes, confirm to fly all
of it, one lane at a time; the game holds while it is open in flight).
SKY-35 replaced the black background with `design/backgrounds/space.jpg`, scaled to cover the surface and
fixed to the screen (`BackgroundPlacement.swift`, `BackgroundSprite.swift`; the rendering layer ships a
byte-identical copy, which `verify.sh` checks). It supersedes 001 FR-002 for normal launches;
`--no-background` (instrumented builds) draws plain black again.
The iOS app icon (SKY-13) is `Apps/iOS/AppIcon.icon`, a layered Icon Composer file whose two layers are
byte-identical copies of `design/icons/app-icon-ios-{background,foreground}.png` (`verify.sh` checks), wired
to the iOS target only with `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`; the launch screen stays black.
SKY-14 gave the macOS app its icon: `Apps/macOS/AppIcon.icon`, an Icon Composer file with
`design/icons/app-icon-macos.png` as its one layer, in the macOS target's Resources with
`ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`; `verify.sh` fails when the layer differs from the design file.
001 was amended by SKY-90 (FR-007a): management screens (docked, market, galaxy map, outfitter) may be
SwiftUI views shown over the surface, with their source in `Sources/SwiftSkyPlatform/Screens/` only, so
001 check 41's audit can tell them apart; the HUD and everything drawn in the game world stay in Metal.
Layer libraries and tests live in the root `Package.swift`, and the two app targets live in
`swiftSky.xcodeproj`, which has two build configurations, Debug and Release.
`./Scripts/verify.sh` is the single checked-in verification command.

**The instrumented build** (019): `./Scripts/build-instrumented.sh [ios|macos|both]` builds Release with
`SWIFTSKY_INSTRUMENTATION` added for Swift and C on the `xcodebuild` command line, which reaches every
package target, into `.build/instrumented/`, and prints each app's path (the iOS one for the simulator).
It is optimised and carries the frame summaries, the allocation counter, the debug overlay and the debug
launch arguments: take every frame-time and allocation measurement with it. There is no Profiling build
any more: SwiftPM knows only debug and release, so an Xcode configuration of that name reached the app
module only and carried none of the instrumentation (011 R1). Plain Release carries none of it either;
`verify.sh` checks both (`dropped=` in the instrumented macOS executable, none of 001 check 27's strings in
Release). Both builds pass `CLANG_MODULES_PRUNE_AFTER=0`: otherwise Xcode prunes a warm folder's
explicit-module `.pcm` files after four days unread (an unchanged checkout never reads them), and every
later Release build gets dsymutil's `….pcm: No such file or directory` warnings (019 research R10).

The project constitution (`.specify/memory/constitution.md`, v1.1.0) is ratified and enforces
five principles: **Architecture Discipline** (logic / Metal rendering / platform-UI layers kept
separate, unidirectional data flow), **Test Coverage Discipline** (tests required for non-trivial
logic; test-first recommended but not mandated; visual/render code exempt; tests must be runnable by
a single checked-in command, wired into CI that gates merges), **Performance &
Resource Efficiency** (frame budget, no hot-path allocations, memory budgets), **Accessibility &
Platform UX** (Dynamic Type/VoiceOver/HIG, reduced-motion), and **Simplicity & YAGNI**.

Before writing any feature code, expect to go through the SDD cycle below. The first real work is
likely to fill in the constitution and create the first spec.

## Language (IMPORTANT)

Everything written for this project is in **English**, whatever language the conversation is in:
documents, specs and tickets, code comments and log messages, branch names, commit messages, and pull
request titles, descriptions, reviews and comments. Translate anything found in another language.
Exceptions: translations in localization files (such as `Localizable.xcstrings`), proper names, and
test data that needs non-English text.

## The Spec-Driven Development workflow

Work flows through ordered phases, each invoked as a skill (slash command). Run them in order;
`specify → plan → tasks` each gate on human review before the next:

1. `/speckit.constitution` — establish/update project principles in `.specify/memory/constitution.md`
   (currently **v1.1.0**; amendments must bump the version and add a Sync Impact Report. Note that
   amendments also invalidate version references in `plan.md`'s Constitution Check, this file, and
   feature checklists — grep for the old version after any bump).
2. `/speckit.specify` — create a feature spec. This creates `specs/NNN-short-name/spec.md` and its branch.
3. `/speckit.clarify` — (optional) ask targeted questions to de-risk the spec before planning.
4. `/speckit.plan` — generate design artifacts (`plan.md`, and supporting docs) for the feature.
5. `/speckit.tasks` — generate `tasks.md`, a dependency-ordered actionable task list.
6. `/speckit.analyze` — (optional) cross-check spec.md ↔ plan.md ↔ tasks.md for consistency.
7. `/speckit.implement` — execute tasks.md.

Supporting commands: `/speckit.checklist` (custom quality checklist), `/speckit.converge` (assess
codebase vs. spec and append remaining work to tasks.md), `/speckit.taskstoissues` (export tasks to
GitHub issues). The bundled `speckit` workflow (`.specify/workflows/speckit/workflow.yml`) runs
specify → plan → tasks → implement end-to-end with review gates.

## Feature numbering (IMPORTANT)

When creating a new spec, feature directories/branches are numbered sequentially (`001-`, `002-`, …).
The user's global instruction requires: **always check remote branches first** to determine the
latest spec number so numbers don't collide across machines/branches —
`git fetch --prune && git branch -r | grep -E 'spec|[0-9]{3}-'` — do **not** rely only on the local
`specs/` directory. (`main` is pushed to `origin`; spec branches are merged and deleted locally, so
check the remote list too.)

## Scripts

Spec Kit shell scripts live in `.specify/scripts/bash/` (this project uses `sh` scripts, invoke
separator `-`). They are normally called by the skills, not by hand, but for reference:

- `create-new-feature.sh` — computes the next feature number, branch name, and scaffolds
  `specs/NNN-*/spec.md`. Flags: `--json`, `--dry-run`, `--short-name <name>`, `--number N`,
  `--timestamp`, `--allow-existing-branch`.
- `setup-plan.sh`, `setup-tasks.sh` — scaffold plan/tasks artifacts for the current feature.
- `check-prerequisites.sh` — validates that required prior artifacts exist before a phase runs.
- `common.sh` — shared helpers (repo-root resolution prioritizes `.specify/`, feature-state
  persistence to `.specify/feature.json`, template resolution).

Feature state is tracked via `.specify/feature.json` and the `SPECIFY_FEATURE` /
`SPECIFY_FEATURE_DIRECTORY` env vars, so downstream phases know which feature is active.

## Templates

Phase artifacts are generated from `.specify/templates/` (`spec-template.md`, `plan-template.md`,
`tasks-template.md`, `checklist-template.md`, `constitution-template.md`). When editing generated
artifacts, keep them consistent with these templates.

## Key locations

- `.specify/memory/constitution.md` — project constitution (fill this before serious feature work).
- `.specify/templates/` — source templates for all generated artifacts.
- `.specify/scripts/bash/` — workflow scripts.
- `.specify/workflows/` — workflow definitions and registry.
- `specs/NNN-*/` — per-feature spec/plan/tasks and quickstart validation evidence.
- `Sources/SwiftSky{Simulation,Rendering,Platform}/` — the three layers. Text rendering is in
  `Sources/SwiftSkyRendering/Text/`, and the test pattern and debug overlay (Debug and instrumented Release only)
  are in `Sources/SwiftSkyRendering/Debug/`. The overlay's measurement (one-second frame-time
  window, 4 Hz refresh) sits beside `Instrumentation.swift` in the platform layer.
- `Sources/SwiftSkySimulation/ShipTable.swift` (030, SKY-99) — `ShipID` (persistent, never
  reused; the launch ship is 1, `UInt64.max` reserved), `ShipTable` (32 slots in one array buffer, which copies of the state share until one is mutated:
  the frame loop advances in place with `Simulation.advance(&state, …)` and calls `unshareStorage()` after a
  save, so no frame allocates, SKY-127; lookup by
  scan, the player slot mutated in place through an internal `_modify` subscript), and on
  `SimulationState`: `ships`, `playerShipID`, `nextShipID`, the cached player slot, `playerShip`
  (computed get/set), `insertShip`/`removeShip`/`selectPlayerShip` with named rejections. Only
  the player's ship is traded with; every active ship is stepped and drawn, and shots hit them
  (SKY-60, SKY-63).
- `Sources/SwiftSkySimulation/StartingShip.swift` (SKY-122) — the starting ship as data:
  `StartingShip.lisiaLapa` is the one place her numbers are written (name, hold 40, tank 120 at
  0.2 per map unit, limits, generator 10/s, battery 100, continuous shields 100, hull 100, armour
  100, the light cannon), the old per-mechanic defaults read from it, and `SimulationState` builds
  the player's ship with `makeShip()` into the ship table. Derived stats (jump range, battery
  recharge, weapon range/rate/damage/energy per second) are computed there and pinned by
  `StartingShipTests`; a balance change is a data edit plus a test update.
- Save and load (032, SKY-57): `Sources/SwiftSkySimulation/SavedGame.swift` (the version-1 JSON shape and its
  rejections; a new state field that must survive a restart goes here) and, in `Sources/SwiftSkyPlatform/`,
  `SaveStore.swift` (`resume.json` and `checkpoint.json` in Application Support/bundle id; a rejected file is
  renamed aside), `SaveTriggers.swift` (which state goes to which slot) and `SaveWriter.swift` (a serial
  queue). `FrameLoop.saveNow()` and the quit path work without a frame, within 1 s. The
  checkpoint is read when the player's ship is destroyed (SKY-64, `Loot.swift`), and a destroyed ship is never saved.
- `Sources/SwiftSkySimulation/Ship.swift` and `ShipMotion.swift` — the ship, its limits, the control
  input and the per-tick rule. `ShipMotion.swift` imports
  `Darwin` for `cos`/`sin`; `Commodity.swift`, `StationMarketData.swift`, `StarSystemList.swift` and `SavedGame.swift` import `Foundation`. Angles are radians in code; tests compare states bit for bit with
  `Tests/SwiftSkySimulationTests/StateBits.swift`.
- `Sources/SwiftSkySimulation/ShipHealth.swift` (SKY-59) — `Ship.health`: hull and shields, 100 each;
  shields absorb first, the overflow goes to the armour (`ShipArmour.swift`) and the hull, and shields come back by the rule of their class
  (`ShieldClass.swift`), on every tick, docked too. All damage goes through `SimulationState.damage(_:)` or, for a hit on
  any ship, `damage(_:slot:)`; both do nothing to a docked player. Hull zero is `isDestroyed`, handled in the same tick by `processDestruction()` (`Loot.swift`, SKY-64). The overlay writes
  `hull` and `shields` lines after the order. Projectile hits deal damage (SKY-60).
- `Sources/SwiftSkySimulation/ShipArmour.swift` and `SimulationRandom.swift` (SKY-121) — what happens behind the
  shields, in one place: `Ship.takeHit(_:random:)`. A hit penetrates with the chance (full − current) / full of
  `Ship.armour` (100 points); if not, the armour wears by it and only what is more than its points reaches the
  hull. A penetration goes into the hull whole, has a 70% chance to damage one `ShipComponent` (a fixed table of
  sizes and resistance until SKY-74; `Ship.internalDamage`, recorded only, with no effect yet) and, by how full the
  hold is, destroys one item of cargo. `DamageOutcome` tells where a hit went and is in `ProjectileHit.outcome`.
  Nothing repairs armour or components, and the overlay does not show them. Chance comes only from
  `SimulationState.random`, a seed and a draw count: saved, random for a new game (`SimulationState(seed:)`), 0 in
  tests and debug launches. Draw no number in a prediction or a renderer: it would change what follows.
- `Sources/SwiftSkySimulation/ShieldClass.swift` (SKY-120) — the shield generator's class, fixed for the
  generator's life, and its placeholder values: `continuous` (SKY-59's 10 points per second 3 s after the last
  damage; the starting ship), `reset` (full again 5 s after full depletion, never from partly drained; a hit
  during the wait does not restart it) and `on-demand` (`SimulationState.regenerateShields()`: 50 points for 50
  energy, then a 10 s cooldown, refused with a `ShieldRegenerationRejection`; no player control yet). `undock()`
  takes the shields of every class offline for 2 s: they keep their points but absorb nothing, and no other
  shield timer runs. The class and its timers are saved; the shields line shows `offline`, `wait` or `cooldown`
  with the seconds left.
- `Sources/SwiftSkySimulation/ShipEnergy.swift` (SKY-119) — `Ship.energy`: a battery (100 points, full at launch)
  and a generator (10 per second), both from the starting ship's data (SKY-122). A consumer calls `draw(_:)` on
  `ships[playerShipSlot].energy` once per tick it runs, before `Ship.tickSystems()` at the end of the tick, which
  recharges shields and battery: the draw is taken whole or refused with an `EnergyRejection`, first come first
  served, and overflow at capacity is lost. It charges while docked and during a jump, not while paused or
  destroyed, and only for the player's ship. The save holds `ship.batteryCharge` only. On-demand shields
  (SKY-120) draw between ticks when asked; inside the tick the booster (SKY-126) draws first, on every tick it
  fires, then the gun (SKY-60), once per shot.
- `Sources/SwiftSkySimulation/Booster.swift` (SKY-126) — `SimulationState.booster`, switched by `toggleBoost()` (the
  `b` key, the iOS boost button, the surface's accessibility action). Placeholders written there only: up to 2× thrust
  for 60 energy per second, no cooldown. It fires only on `.burning` ticks whose law wants more than full thrust;
  the braking profile always assumes normal thrust, so a boosted order arrives like any other. An empty battery
  turns it off (`BoostStatus.depleted`) until the player starts it again. Every start and stop predicts
  `plannedPath` again, and the prediction flies the battery too. Refused without an order in flight, docked, jumping
  or destroyed; accepted while paused; kept by a new order; not saved. Explicit-input ticks never boost.
- `Sources/SwiftSkySimulation/Weapon.swift` and `Projectiles.swift` (SKY-60) — `Weapon` (a gun's data, with energy
  cost and `DamageType`; the starting ship's `lightCannon` is her data's weapon, SKY-122), `Ship.gun` and
  `SimulationState.projectiles`: 256 shots and the latest 32 hits in array buffers, which `unshareStorage()` covers
  too. `SimulationState.setFiring(_:)` is the trigger; the player's tap control is SKY-61 (below).
  `finishTick()` ends every tick of both `Simulation.advance` loops, after the
  motion: shots move and hit (a swept test against `Ship.hitRadius`, meeting every ship where it
  moved this tick), then every ship's gun fires and its `tickSystems()` runs (SKY-63). A shot hits any ship except its shooter, a docked
  player and a destroyed ship. A reader finds new hits by remembering `hitCount` (`hit(_:)`). Docking and a jump's
  transition stop the gun, shots fly on through both, and arrival clears them; a pause holds everything; neither
  shots nor the gun's state are saved.
- `Sources/SwiftSkySimulation/Loot.swift` (SKY-64) — destruction and loot, run by `finishTick()` after the shots
  have moved. A destroyed ship other than the player's leaves the ship table and drops canisters that keep its
  velocity: one of credits (150 for a hostile, 50 for any other ship; placeholders) and one for each commodity left in
  its hold. `SimulationState.loot` holds up to 64 in an array buffer, which `unshareStorage()` covers; a drop into a
  full field evicts the oldest, and each lasts 3 minutes. The player picks one up by flying over it, whole or
  not at all, never while docked. Shots pass through canisters, a jump's arrival clears them, and they are not saved.
  The player's own destruction drops nothing: it sets `playerDestroyed`, which refuses orders and fire, and
  `FrameLoop.restoreDestroyedPlayerIfNeeded()` puts the whole state back to the docked checkpoint, or starts a new game
  without one; `SaveWriter.restoreAfterDestruction(_:)` waits for queued writes before it reads. Every destroyed ship is
  also recorded in `SimulationState.explosions` (the latest 32, read by number like the hits). `ProjectilePlacement`
  draws explosions (0.6 s, in ticks, dimmer under Reduce Motion) and canisters in the shots' instanced draw, from byte-identical
  copies of `design/sprites/{explosion,canister}.png`, which `verify.sh` checks.
- `Sources/SwiftSkySimulation/CombatTarget.swift` (SKY-61) — `SimulationState.tapCombatTarget(at:radius:)`:
  a tap or click hit-tests the active ships (nearest within the radius, ties to the earlier
  slot, destroyed ships skipped) before any move or dock order, so a ship hit wins over both. Tap
  another ship to select it (firing stops), tap the target again to order fire or cease fire through
  `setFiring(_:)`, tap the player's own ship to clear; a tap on empty space is the caller's move or
  dock order and keeps the target, so the ship can manoeuvre while firing. The radius is the ship's
  hit circle plus a 10 pt finger tolerance converted through the drawn frame's zoom
  (`combatTapTolerance`, SKY-45), so the tolerance on screen is zoom-invariant. The gun fires along
  the heading (SKY-60): turning to face the target is out of scope, noted in the ticket. The
  selection (`combatTargetID`) is not saved and clears itself when the target is removed or
  destroyed, on a player-ship switch, and on jump arrival. `Sources/SwiftSkyRendering/TargetOverlay.swift`
  draws the red ring with shield, armour and hull bars under the target (an empty bar draws no fill;
  sizes in world units, zooming with the ship), and the SKY-40 arrow placement in target red while
  the target is off screen; other ships themselves are drawn from SKY-63 (below).
- `Sources/SwiftSkySimulation/HostileAI.swift` (SKY-63) — the lone raider: `Ship.hostile`
  holds a `HostilePilot` (patrol, approach, attack, flee; detection 1,200, lose at 1,600,
  firing distance 450, named constants there), spawned by `SimulationState.spawnHostile(at:)`
  through the ship table and not saved, so a loaded game has none. Travel flies the pilot's
  own autopilot; attack steers directly, holding firing distance and facing the player to
  fire. Flee needs shields down plus hull, armour or internal damage past its threshold;
  a fleeing hostile burns away and leaves the table beyond 3,000 units, never re-engaging.
  A docked player is neither targeted nor attacked (the hostile patrols; SKY-96 may override).
  Every non-player ship is stepped in both advance loops before `finishTick()`, and jump
  arrival leaves other ships in the old system. Other ships draw under the player's from
  `SimulationState.otherShips`; a hostile uses SKY-87's `npc-ship.png` from the rendering
  resources, a byte-identical copy `verify.sh` checks. `--debug-hostile` spawns one 900
  units ahead in a new game; no encounter spawns one in normal play yet (SKY-65).
- `Sources/SwiftSkyRendering/ProjectilePlacement.swift` and `ProjectileSprites.swift` (SKY-62) — the shots and hit
  flashes, one instanced draw over the ships and none when there are none. The placement is tested and stateless:
  a flash's age is the drawn tick minus the hit's, so a pause holds it. `HitFlashKind` tells a hit the shields took
  whole (blue ring) from one the armour stopped (white half burst off a plate, facing the shooter) and a penetration
  (whole amber burst); each is drawn in `swiftsky_projectile_fragment`. Shots sit at the ship pose's moment through `render`'s `tickFraction`. A full
  pool's instances are exactly the 4 KB `setVertexBytes` takes, so a larger pool or instance needs a buffer. Reduce
  Motion keeps flashes one size and dimmer. The images are byte-identical copies of
  `design/sprites/{projectile,hit}.png`, which `verify.sh` checks.
- `specs/sky-132-balance.md` (SKY-132) — the balance table: hold capacity (40 cargo units for the starting ship),
  commodity sizes, station prices, trade routes and jump fuel; `BalanceTests.swift` pins its figures to the data.
- `Sources/SwiftSkySimulation/Commodity.swift`, `CargoHold.swift` and `Resources/commodities.json` (022, SKY-52) —
  the commodity list (id, name, base price, and since SKY-129 `size`: cargo units per item, at least 1, 1 when
  missing) loaded once from the bundled JSON with `Bundle.module`, so it
  imports `Foundation`, and `Ship.hold`: a capacity in cargo units (CU) and an amount of items per commodity, with
  add and remove that reject a negative amount, an unknown commodity and a total over capacity, leaving the
  hold unchanged. Since SKY-130 both take the item's `size`, and `used` is stored: the sum of amount × size.
  A load rebuilds the hold from the saved amounts and the current sizes without a capacity check, so a hold can
  be over capacity (`free` below 0): its cargo stays, every add is rejected and selling works. The player
  reads "cargo", never "CU". `Package.swift` declares the resource; the logic layer still has no package dependencies.
  The overlay's cargo lines are `DebugOverlayShip.Cargo` (taken with the other ship fields in `FrameLoop`
  step 3a) and `DebugOverlay(commodityNames:)`: `hold    0 / 40 cargo  free 40`, then one line per commodity held.
  Names are written with `TextBuffer.write(asciiBytes:limit:)`, which copies bytes without allocating.
- `Sources/SwiftSkySimulation/Pause.swift` (033, SKY-94) — `SimulationState.togglePause()`, the only way to
  change `paused`. Both `Simulation.advance` overloads return early while it is set, and `FrameLoop` does not
  feed the `TimeAccumulator`, so the drawn pose holds exactly and no paused time is caught up. The loop
  publishes the flag to `ScreenModel` apart from `ScreenChannel`, which publishes only around docking:
  `PausePublisher` does so on a loop's first frame and on every change.
- `Sources/SwiftSkyPlatform/KeyBindings.swift` (033) — the keys the game answers to: Space pauses, `b` boosts (SKY-126),
  `m` opens the galaxy map and `j` flies the plotted route (SKY-56), and `e` orders the emergency jump (SKY-116), besides the debug keys.
- `Sources/SwiftSkyRendering/PauseHUDPlacement.swift`, `PauseHUD.swift` and
  `Sources/SwiftSkyPlatform/PauseHUDBitmaps.swift` (033) — the "Paused" label and the iOS pause button, quads in
  the ship's sprite pipeline in every build. The platform layer draws the pictures (it owns the wording and
  the fonts) and rebuilds them when the Dynamic Type size changes; the button's rectangle is also its hit area,
  tested in the loop and only while the button is drawn (`Renderer.showsPauseButton`). The boost button (SKY-126,
  bottom right) works the same way; macOS draws its picture only as an indicator, while on or stopped by an empty battery.
  The iOS map button (SKY-56), left of the pause button, is drawn exactly when that one is.
  The fuel plate leaves its corner free and the radar's indicators keep clear of it.
  `--no-pause-hud` (instrumented builds) draws none of them, nor the jump fuel plate (SKY-116).
- `Sources/SwiftSkySimulation/Trade.swift`, `StationMarketData.swift` and `Resources/market.json` (028, SKY-53) —
  the market: `market.json` (declared in `Package.swift` beside `commodities.json`) carries a price table for
  every station of the launch system — Cradle and 028's second station, Forge — each pricing all six shipped
  commodities in whole credits with `buy > sell`, and tuned so ore, food and electronics route profitably to Forge and metals and machinery back to
  Cradle. It is loaded once on the launch path into `StationMarketData` (a
  `Foundation` file, `Bundle.module` + `JSONDecoder`): a file breaking any rule — a
  missing or orphan table, a missing or duplicated price, a non-positive price, `sell ≥ buy`, malformed
  JSON, more than 128 tables — fails whole with a `MarketDataError` naming the rule, and a failed load runs
  the game without a market (Trade opens nothing, every trade reports `notDockedAtStation`). Each table also
  carries the item sizes of the list it was validated against, which the trade rule passes to the hold (SKY-130).
  `Trade.swift` holds the wallet (`SimulationState.credits`, 1,000 at launch), `marketOpen`, the
  `TradeReceipt` (its `seq` advancing on every applied trade, accepted or rejected, is what makes a repeated
  identical rejection a publishable change) and the one trade rule, `SimulationState.trade(_:commodity:amount:
  market:system:)`: a fixed check order — docked at a station with a loaded table (resolved through the
  launch system, the docked screen's planet edge case included) → negative → unknown → overflow
  (`multipliedReportingOverflow`, never wrapped) → hold space then credits on a buy, stock then the grown
  wallet on a sell — applied through `CargoHold.add`/`remove` so 022's rules stay the last word, or rejected
  with a `TradeRejection` that leaves wallet and hold bit-for-bit unchanged. `openMarket(markets:system:)`
  opens only while docked at a station with a table; `closeMarket()` and 026's `undock()` clear the flag.
  `BuyLimit` (SKY-131) is the display's buy maximum from credits, price, size and free space, with the rejection
  a buy of 1 would report when it is 0; change it together with `trade`'s buy checks (a test compares them).
- `Sources/SwiftSkySimulation/Autopilot.swift` and `AutopilotLaw.swift` — the move order, phases,
  arrival tolerances and the autopilot value held in `SimulationState`, and the per-tick law.
  `Simulation.advance(_:ticks:)` is flown by the autopilot when there is an order;
  `advance(_:ticks:input:)` takes an explicit input and leaves the order alone. `AutopilotLaw.swift` is
  the logic layer's second file with a `Darwin` import. Its tuning history is research R11. When naming
  the phase, a speed of at most `settleSpeed` is rest (020, SKY-46); the hold rule's direction test does
  not use that rule, so autopilot-flown inputs are unchanged, but after explicit-input ticks a phase named
  from rest can change a later input through the hold rule.
- `Sources/SwiftSkySimulation/PlannedPath.swift` — the current order's planned path, held in
  `SimulationState.plannedPath` and written by `setOrder(to:)` and when a boost starts or stops (SKY-126): up to 256 positions in an
  `InlineArray` (no heap, so the state is ~4.2 KB), the tick of every point (`startTick`, `spacing`,
  `endTick`), thinned by halving when full, capped at 3,600 ticks. The prediction flies copies of the ship
  and autopilot with `Simulation.tick`, the one tick `advance(_:ticks:)` also uses, and stops on the first
  state that reports arrived. Debug and instrumented Release builds add `predicted=… ticks=… points=… arrives=…` to
  the order log line; the arrival line, written once per frame, can come a tick or two later on
  multi-tick frames.
- `Sources/SwiftSkySimulation/ShipPose.swift` (013) — position and heading, and the blend between two
  poses (linear position, short-arc heading in (−π, π], bit-exact at fraction 0 and for equal inputs).
  `TimeAccumulator.tickFraction` is the blend factor; `Simulation.advance(…, previousPose:)` records the
  pose before a frame's last tick, which `FrameLoop` keeps. The loop passes the drawn pose to
  `Renderer.render(state:shipPose:…)`: anything drawn from the ship's pose (SKY-30, SKY-42) uses that
  argument, never `state.ship`, so it never drifts from the sprite. `--no-interpolation` draws the tick
  pose instead; like every debug argument it needs `SWIFTSKY_INSTRUMENTATION` in the package, so Debug
  or the instrumented Release build (`Scripts/build-instrumented.sh`).
- `Sources/SwiftSkyRendering/OrderOverlay.swift` and `OrderOverlayPipelines.swift` (014) — the order
  overlay. `OrderOverlay` is the tested placement (like `ShipSpritePlacement`): `nil` with no order, when
  `arrived`, or with no camera; otherwise up to 258 line points in pixels (drawn ship, the planned-path
  points after `poseTick`, the destination), the marker centre and the highlight centre (the sprite's
  whole-pixel centre). `poseTick` is a `render` argument from `FrameLoop`: `tickCount − 1` when
  interpolating, `tickCount` under `--no-interpolation`; `PlannedPath.tick(ofPoint:)` gives each point's
  tick. Two pipelines share one distance-field fragment shader and blend with `max`, which matches "over" only
  on black: over the space background a line shows where it is brighter than the image. Sizes and colour are `OrderOverlayStyle` (no design yet). Drawn between the
  background and the ship.
- The debug overlay's ship and order lines (015), in `DebugOverlay.swift`: `pos`, `vel`, `speed`,
  `heading`, `turn`, then `order   none` or the phase with `dest` and `dist`. `DebugOverlayShip` is taken
  in `FrameLoop` step 3a, at the 4 Hz refresh, from `state` before that frame's advance — the latest tick,
  never the drawn pose. Numbers use `TextBuffer.writeSignedHundredths` (nine columns, no `-0.00`); heading
  and turn are in degrees, and a heading rounding to −180.00 is written `180.00`. The Release strings
  check looks for the labels and units, not the phase names: `AutopilotPhase`'s case names stay in
  reflection metadata in every build.
- `Sources/SwiftSkyRendering/Camera.swift` and `GameSpace.swift` — the camera (world → view points,
  view points → world, world → clip; `init?(surface:centre:)` takes a required world-space centre —
  the world point at the centre of the whole surface — and is `nil` for a zero-area surface, an
  unusable backing scale or a non-finite centre in either coordinate; since 023 the frame loop
  hard-locks that centre to the ship's blended position, so the ship stays mid-screen while it
  flies) and
  `GameSpace.shipLength` (40 units), with the sprite-orientation note for SKY-27. The rendering tests
  also depend on the logic layer, to name `Vector2`.
- Zoom (SKY-45): `Camera.zoom` is view points per world unit (default 1), and every world, view and clip
  conversion and every world-sized drawing (ship, flames, bodies, order and target overlays, grid) uses it; the
  background, HUD and text do not. `CameraZoom.swift` (rendering) holds the clamped target (0.5…2) and the
  smoothed value, instant under Reduce Motion; `FrameLoop` owns one, not saved. It takes a factor
  (`SurfaceEvent.zoomRequested`), so iOS pinch can post the same; only macOS scrolling does so far
  (`ScrollZoom.swift`).
- `Sources/SwiftSkyRendering/ShipSpritePlacement.swift` (the pure corner maths: camera, whole-pixel
  centre, rotation by heading − π/2, 40 pt square), `ShipImageBitmap.swift` (CPU decode to premultiplied
  sRGB) and `ShipSprite.swift` (pipeline and mipmapped texture, built once). The image is
  `Sources/SwiftSkyRendering/Resources/ship.png`, a byte-identical copy of `design/sprites/ship.png`,
  which is the source of truth: `verify.sh` fails if they differ, so copy the design file over it.
  A missing or unusable image is `RendererError.shipImageUnavailable` (`ship_image_unavailable`).
- `Sources/SwiftSkyRendering/EngineFlamePlacement.swift` and `EngineFlames.swift` (031,
  SKY-41) — the engine flames: pure placement (nozzle fractions of `GameSpace.shipLength`,
  pair by angular-acceleration sign, whole-pixel centre shared with the sprite) and one
  instanced pipeline of at most three procedural plumes, blended "over" with extra coverage at
  the edge so they show in front of the star (research R5), drawn just before the
  sprite in `Renderer.encodeShip` from `SimulationState.lastEngineActivity`; flicker is a
  shader function of the frame timestamp, zeroed by `Renderer.reduceMotion`, which the
  platform layer sets through `SurfaceEvent.reduceMotionChanged`.
- `Sources/SwiftSkyRendering/OffScreenArrowPlacement.swift`, `RadarPlacement.swift` and
  `OffScreenArrow.swift` (034, SKY-40; SKY-44) — the radar layer: an edge indicator for every body of the
  current system with nothing of it on screen (star: large triangle, planet: small triangle, station:
  diamond; one colour), at most 16, nearest winning, slid along the edge clear of each other, the pause
  button, the jump fuel plate (SKY-116) and the boost button (SKY-126). A body counts as on screen once its drawn pixels reach the surface (`solidFraction` of its size
  circle per kind; re-measure it when a body sprite changes).
- `Sources/SwiftSkySimulation/StarSystem.swift`, `StarSystemList.swift` and `Resources/star-systems.json` (024, SKY-49) —
  the star system as data: value types only (`BodyKind`, `Orbit`, `BodyPlacement`, `StarSystemBody`,
  `StarSystem`, `DrawnBody`), orbits evaluated at the tick reduced modulo the period first (an exact
  integer step) and fixed bodies bit-identical at every tick. `DrawnBodies` is `InlineArray<16, DrawnBody>`
  fixed-capacity stack storage filled in place by `StarSystem.drawnBodies(atTick:)`; `FrameLoop`
  stores the launch system (`systems.first`, loaded once from the bundled JSON with `Bundle.module`)
  and builds the frame's value in step 4d at the frame's last completed tick, `?? .empty` for the
  load-failed launch, so nothing draws. `StarSystem.swift` imports Darwin only, for `cos`/`sin`;
  `StarSystemList.swift` is a Foundation file,
  launch-time only, and a file breaking any rule fails to load whole with a `StarSystemListError`
  naming the rule — never a partial list. `Package.swift` declares the resource.
  Since 026 a body may carry `dockingRadius: Double?` (finite, at least `max(2, size·√2/2)`, never on
  a star or an orbiting body, each failure failing the whole load) — carrying one is what makes it
  dockable; the launch system's station "Cradle" (index 3) carries radius 100.
- `Sources/SwiftSkySimulation/Jump.swift` (029, SKY-55) — the jump rules: radius 6,000 (strict), named rejections, alignment by turn-only input, transition countdown, arrival at the edge facing the origin; `SimulationState.currentSystemIndex`/`jump`, run from `Simulation.advance`'s loop, never the shared tick.
- `Sources/SwiftSkySimulation/JumpRoute.swift` (035, SKY-56) — `SimulationState.route`, the plotted route with every
  leg's heading and fuel worked out in advance, since a tick has no galaxy: a chart changed in play must drop it.
  `mapOpen` and `mapPlot` are the map and its selection (not saved). `plotRoute(to:galaxy:)` also writes `route` unless one is
  being flown; `flyRoute(reduceMotion:)` starts it, and `continueRoute()`, once per tick, flies out past the jump radius
  and starts the next jump. Both public `setOrder`s end the flight and keep the route; `fly(_:)` does not. A leg the
  tank does not cover stops it with `route.stopReason`. Show `route.remaining`, never `jumps`: flown legs stay in it.
  `isHeld` (paused, or the map open in flight) is what stops ticks, not `paused`. Saved as the remaining system ids.
- `Sources/SwiftSkySimulation/Chart.swift` (SKY-117) — the player's chart: a `ChartState` (`unknown`,
  `known-unlicensed`, `licensed`, `story-hidden`) per system and per lane, by system id, in
  `SimulationState.chart`. `GalaxyChart` stores only what differs from the new game's all-licensed chart, and the
  save holds the same. `GalaxyMap.chartedRoute(from:to:chart:)` routes over known lanes and systems only, with
  each leg's legality; `setJumpOrder` refuses an uncharted lane or destination by name and flags an unlicensed
  one with `JumpOrder.isIllegal`.
- `Sources/SwiftSkySimulation/JumpFuel.swift` (SKY-116) — `Ship.fuel` and every value of jump fuel: a tank of 120
  units and 0.2 units per map unit, each jump rounded up. `setJumpOrder` refuses with `insufficientFuel`; the fuel
  is taken when alignment ends and the transition starts, so a cancelled jump uses none and a save past that point
  is already charged. `SimulationState.refuel()` fills the tank free of charge while docked.
  `setEmergencyJumpOrder` takes a ship that cannot reach Haven (`GalaxyMap.homeIndex`) on its fuel straight there,
  whatever the lanes and chart say, for 250 credits, never taking the wallet below 100 and never refused for
  lack of credits. A jump uses no battery energy and leaves the shields up.
- `Sources/SwiftSkyPlatform/JumpStatus.swift` and `Sources/SwiftSkyRendering/JumpHUD.swift` (SKY-116) — the fuel
  plate at the bottom left: fuel, the next jump and its cost, the emergency jump when on offer, and for 5 s why the last
  jump was refused. `FrameLoop` publishes a `JumpStatus` to `ScreenModel` on change, apart from
  `ScreenChannel`; the main thread draws the plate with `PauseHUDBitmaps.jumpPlate` and posts the texture back.
  The docked screen reads the same status for its fuel line and Refuel button, and the surface's accessibility
  value says it.
- `Sources/SwiftSkySimulation/GalaxyMap.swift` (SKY-54) — the galaxy: each system with a map position, two-way
  jump lanes, and `route(from:to:)` (fewest jumps by system index, `nil` when unconnected). Decoded in
  `StarSystemList.swift` from the same `star-systems.json` (`mapPosition` per system, top-level `lanes`); only
  Haven, the first system, has stations.
- `Sources/SwiftSkySimulation/Docking.swift` (026) — the docking rules: `DockTarget`
  (`bodyIndex`, `centre`, `dockingRadius` — three value fields, no heap storage) and `Docking`'s
  constants and pure functions — `dockSpeed = 0.1` u/s, `undockMargin = 1`, `minimumRadius = 2`;
  `dockTarget(under:in:)`, the order-time hit-test (nearest dockable body whose closed zone contains
  the point, ties to the earlier body in the data order, never the star or a body without a radius);
  `isDocked(ship:target:)` (inside the radius and at most `dockSpeed`, both inclusive, checked at
  every tick boundary only while a dock order is active — in `Simulation.advance(_:ticks:previousPose:)`,
  never in `tick`, so the prediction never docks); `undockPlacement(ship:target:)` (the docked ray at
  radius + margin, the heading's ray in the degenerate case). `MoveOrder` (Autopilot.swift) gains
  `dockTarget: DockTarget?` — non-`nil` is a dock order flown by the untouched `AutopilotLaw` to the
  body's centre — and `MoveOrderRequest.apply(to:camera:system:)` calls the dock-aware
  `SimulationState.setOrder(to:system:)`. `SimulationState.docked: DockTarget?` is the docked fact —
  beside 025's `screenOpen`, a separate fact until 027 unifies them at its Leave intent — and
  `SimulationState.undock()` is the FR-009 transition (ray placement, velocity and turn exactly zero,
  heading unchanged, no order); `setOrder` undocks first too, so any order while docked flies. While
  docked, explicit-input advances step no ship tick (`advance(_:ticks:input:)`). The overlay's dock
  marker is corner brackets (`OrderOverlayStyle.bracketHalfExtent`/`bracketArmLength`,
  `swiftsky_overlay_brackets_vertex`) that survive `arrived` and clear at docking; the order log line
  carries `dock=<bodyIndex>` and `docked body=<name>` once per dock order.
- `Sources/SwiftSkyRendering/BodySpritePlacement.swift` and `BodySprites.swift` (024) — the bodies'
  drawing: a second pure placement mirroring `ShipSpritePlacement`, axis-aligned with no heading and
  a `size` parameter; no camera, no placement. `BodySprites` builds the three kind textures
  (`star.png`, `planet.png`, `station.png` — SKY-87's 1,024-px sprites in the rendering layer's
  `Resources/`, byte-identical copies of `design/sprites/`'s, which `verify.sh` checks) once in
  `Renderer.init` through the texture helper shared with the ship, reusing the ship's `pipelineState`
  and trilinear sampler — no pipeline state, shader function or sampler of the bodies' own — and
  every image failure is `RendererError.bodyImageUnavailable`. Drawn above the background and the
  grid, below the order overlay and the ship.
- `Sources/SwiftSkyRendering/Debug/DebugWorldGrid.swift` (023) — the faint world-fixed grid,
  instrumented builds only (`--debug-world-grid`): lines every 100 world units with world (0, 0) on
  a crossing, its render pipeline built once by the renderer and drawn after the background and
  before the order overlay with no geometry and no buffers — one 16-byte `setFragmentBytes` per
  frame. Its `swiftsky_debug_grid_fragment` stays in the shared metallib for every build, dead code
  in non-instrumented ones, which have neither the pipeline nor the argument to reach it.
- `Sources/SwiftSkyPlatform/UserFacingText.swift` and `Resources/Localizable.xcstrings` (SKY-15) — every
  user-facing string, the app targets' too. A new one gets a catalog key and a member there, with no
  `defaultValue`, looked up with `bundle: .module`. The rendering layer holds no user-facing wording.
  English only; debug-overlay text stays out.
- `Sources/SwiftSkyPlatform/MoveOrderRequest.swift` — "order the ship to the world point under this
  view position": pure and platform-neutral, posted as `SurfaceEvent.moveOrderRequested` through the frame
  loop's one event queue, and converted in the loop through `lastDrawnCamera` — the camera of the most
  recent presented frame, the world the player last saw, not the surface as it stands after the drain
  (023; `nil` before the first presented frame drops the request as `.noCamera`).
  The iOS tap recogniser (one tap, one finger) and the VoiceOver `.allowsDirectInteraction` trait are in
  `MetalSurfaceView.swift`. Debug and instrumented Release builds log `order view=… world=…` and `arrived world=…`
  lines under subsystem `com.swiftsky.app` (category `frame`). Read them with `/usr/bin/log`: in zsh a
  bare `log` is a shell builtin.
- `Sources/SwiftSkyPlatform/TradeRequest.swift` and `TradeLogLine.swift` (028, SKY-53) — the market's
  posted value, the `MoveOrderRequest` precedent: "trade this many items of that commodity" — direction,
  commodity index, whole items, all validated at apply and never by the screen — posted as
  `SurfaceEvent.tradeRequested` (beside `openMarketRequested` and `closeMarketRequested` on the same one
  queue) and applied at the frame-boundary drain through `SimulationState.trade`, in queue order, so a
  stale-screen double-tap can neither overdraw the wallet nor overload the hold. In instrumented builds
  each applied market intent notes one `TradeLogLine`, written after the counted stretch like the order
  lines: `market open`, `market close`, `trade buy water 5 accepted` / `trade sell ore 3 rejected
  notEnoughCredits`; plain Release carries none of it.
- `Sources/SwiftSkyPlatform/ClickPosition.swift` — the Mac click's bottom-left → top-left flip,
  (x, h − y) against the view's `bounds.height`; pure and tested. The macOS click recogniser is in
  `MetalSurfaceView.swift`: primary button only, Control-click ignored (a secondary click by convention),
  and `acceptsFirstMouse` returns `false`, so the first click on an inactive window only activates it.
- `Sources/SwiftSkyPlatform/ScreenSnapshot.swift`, `ScreenChannel.swift` and `ScreenModel.swift` (025) —
  the loop-to-main snapshot channel: the snapshot (the screen's open state, the ship's speed, the
  hold — exact equality, no heap), the pure change-and-cadence decision (equal → never; a data
  change → at most 1.0 s apart; an open-state change → prompt; a suppressed channel → never), and the
  `@MainActor @Observable` model that applies each published snapshot per field in sequence order,
  created once in `GameSurfaceView.buildSetup()` — no singleton. `FrameLoop` runs the publish check
  once per frame after the counted stretch, feeding the frame's step-3 timestamp, and the screen
  state (`screenOpen`, `closeScreen()`) lives in `SimulationState`; the leave intent is the bare
  `SurfaceEvent.screenLeaveRequested` case, applied at the frame-boundary drain and logged as
  `screen leave applied` in instrumented builds. `MetalSurfaceRepresentable`'s pure
  `surfaceHidden(screenOpen:)` hides the surface from assistive technology while a screen is open.
- `Sources/SwiftSkyPlatform/Screens/` (025, 027, 028) — the directory 001 FR-007a names for SwiftUI
  management screens. Its first file was 025's instrumented-only proof screen, retired with the
  snapshot's speed/hold fields by 027; the directory now holds `DockedScreen.swift` (027) — the
  docked screen, shown by the host's single conditional exactly while the model's published docked
  flag is true. It reads the model only and posts its intents through the event queue: Leave posts
  `SurfaceEvent.screenLeaveRequested` (its apply composed with 026's `undock()`), Trade — offered
  only at a station, derived from the snapshot's body kind — posts `SurfaceEvent.openMarketRequested`
  (028's market screen answers it; Leave's Escape shortcut applies only while the published market
  flag says the market is closed, so the market's Back owns the key while it is up). Escape activates
  Leave on macOS, assistive focus moves to the title on appearance, and the layer's own hit-testing is
  the whole input isolation — the surface's recognizers receive nothing while it exists.
  `GalaxyMapScreen.swift` (035) — the galaxy map, on top while `mapOpen` is published: a drawing hidden from
  VoiceOver, a panel with the route's legs, Fly route and Close, and the same systems as a list. Chart states differ in symbol and
  words; unknown and story-hidden systems are not named. `GalaxyMapLayout.swift` places the drawing. While it is open the
  surface's key handlers ignore every key.
  `MarketScreen.swift` (028) — the market screen over the still-open docked screen, shown by the
  host's single conditional exactly while the model's published `marketOpen` flag is true (Back
  returns to the docked screen; the closing publish removes the layer). One row per commodity —
  name, the station's buy and sell prices told apart by wording never colour, the cargo space per item, items
  held, the most that can be bought or why nothing can (`BuyLimit`, SKY-131; it disables no control), an
  amount stepper, Buy and Sell — plus the wallet, the hold's used and total cargo space, and its free space as
  a separate element for VoiceOver, the rejected
  receipt rendered as the catalog message with assistive focus (never a silent no-op), and Back
  posting `closeMarketRequested` (Escape activates Back on macOS, never Leave). Fixed-width digits
  on every numeric text; no raw user-facing string literal — every wording through
  `UserFacingText`, rejection reasons crossing from the logic layer as values.
- `Sources/SwiftSkyAllocationCounter/` — a C target, Debug and instrumented Release only (its body is under
  `SWIFTSKY_INSTRUMENTATION`): a libmalloc `malloc_logger` hook that counts the frame-loop thread's heap
  allocations inside each frame, and calls one the graphics framework's when a return address between the
  hook and the frame callback lies in Metal, QuartzCore, IOGPU, IOSurface, MTLSimDriver or an AGX image
  (otherwise the app's — it fails safe). `FrameLoop` installs it, self-tests it (`allocation counter
  ready`) and brackets steps 1–5 of every frame; `FrameAllocationCounts.swift` holds the four summary
  fields `allocs= allocframes= eventallocs= gfxallocs=`. To find an allocation, attach lldb to a running
  app with a breakpoint on `sky_alloc_app_allocation`. Writing a log line allocates (~23 per `Logger`
  call), so lines found inside the stretch are noted and written after `sky_alloc_frame_end`: the order
  lines (`OrderLogLine`) and the arrival line (011 check 10). Measure with the **instrumented Release build**,
  `./Scripts/build-instrumented.sh` (optimised, with the counter; 011 R12, 019) — Debug allocates on every
  unspecialised `for`-loop iterator. In
  the simulator `log show` returns nothing; use `xcrun simctl spawn <udid> log stream`. Inside a counted
  stretch in tests, loop with `while`, not `for _ in 0..<n`. The procedure is "The method" in
  `specs/011-draw-allocation-counter/quickstart.md`.
- `Sources/SwiftSkyPlatform/DisplayIntervalLearner.swift` (016) — the frame budget: a pure value the loop
  feeds one gap per frame (`observe(gap:)`), which reports a new budget for `Instrumentation.updateBudget`.
  A shorter interval needs the very next plausible gap to agree (5%), and is never below the floor
  `1 / maximumFramesPerSecond` of the surface's screen, which `MetalSurfaceView` posts as
  `SurfaceEvent.displayRateChanged` before a geometry event when it changes. A backing-scale change, or a
  floor above the learned interval, forgets it (back to 1/60 s). Gaps are not always whole display
  intervals: a live resize and a display move both produce sustained runs of shorter ones.
- `Sources/SwiftSkyPlatform/MainThreadStallProbe.swift` and `MainThreadStallFigures.swift` (012) — two
  run-loop observers on the main run loop, in the common modes so live resize and menus count, measure each
  busy stretch between two waits; one packed `Atomic<UInt64>` hands the worst (µs) and the count over the
  frame interval to the loop, which logs `mainworst=…ms mainover=…` at the end of every summary. The frame
  figures cannot show this: they are measured on the loop thread. macOS logs `live resize began` / `live
  resize ended` around a drag; the summaries after the first, up to the first after the second, cover it.
  `--debug-main-stall` spins the main thread for 50 ms once, 5 s after launch. The drag procedure (by
  hand: Accessibility is not granted) is `specs/012-main-thread-stall-probe/quickstart.md`. Launch apps
  with `open -n <app>` so the window comes to the front; a covered window pauses the loop.
- The frame loop sets the layer's `drawableSize` when it applies a resize (012 R14); only the first size
  is set on the main thread. While the display link is paused, the loop thread applies queued events on
  each 0.1 s run-loop turn, so a hidden-then-shown window resumes (012 R13). In the allocation counter,
  `previousLogger` is atomic (012 R12).
- The text renderer's instance ring has no completion handler: a handler passed from Swift is re-bridged
  into a heap block on every call. Each slot remembers its last command buffer and is reused once that
  buffer's `status` is `.completed` or `.error` (011 R13).
- `Tests/SwiftSkySimulationTests/`, `Tests/SwiftSkyRenderingTests/`, `Tests/SwiftSkyPlatformTests/`
  — headless Swift Testing suites. The platform tests cover pure structs (measurement and the move
  order request) and the allocation counter through its C API (a `.serialized` suite: the hook is
  process-wide), and depend on the counter, the rendering and the logic layers to name `RenderSurface`, `Vector2` and
  `SimulationState`. They must never create a Metal device; `verify.sh` enforces this.
- Debug launch arguments (Debug and instrumented Release builds only): the live debug overlay is shown by default,
  and `--no-debug-overlay` hides it. `--no-debug-cargo` hides the overlay's cargo lines (022). `--no-ship` stops the ship being drawn,
  `--no-background` draws plain black instead of the space image (SKY-35) and
  `--no-bodies` stops the star system's bodies (024) and the radar layer (034, SKY-44); together with
  `--no-debug-overlay` and `--no-background` they leave the uniformly black surface that 001's and 002's visible-output checks
  expect; add `--no-pause-hud` (033, SKY-116). `--debug-ship-spin` turns the ship counter-clockwise in place at its top rate. `--no-interpolation`
  draws the ship at its latest tick instead of between ticks (013). `--debug-world-grid` draws the
  faint world-fixed grid (023). `--debug-main-stall`
  stalls the main thread once (012). `--debug-docked` starts the simulation docked at the dockable
  body nearest the ship, opening the docked screen at launch, and `--debug-docked-quiet` the same
  with the channel suppressed and the model created docked (025's arguments, re-pointed at 027's
  docked screen). `--debug-shields=continuous|reset|on-demand` starts a new game with that shield class and turns
  on two keys: `h` hits the ship for 40 points and `g` asks for an on-demand regeneration, each logging a
  `debug shields …` line (SKY-120). `--debug-gun` starts a new game with a ship at rest 190 units ahead; its
  key `f` starts and stops the gun with a `debug gun …` line, and every hit logs `projectile hit …` (SKY-60); `--debug-gun=rapid` keeps over 200 shots in flight (SKY-62).
  `--debug-chart=<id>:<state>,…` starts a new game with those chart states, a lane written `<id>|<id>` (035).
  `--debug-jump-fuel=N` starts a new game with N units of jump fuel, just outside the jump radius or, with `--debug-docked`,
  docked (SKY-116).
  `--no-save` neither reads nor writes a save and `--reset-save` removes both slots before
  loading (032); `--debug-docked`, `--debug-docked-quiet`, `--debug-ship-spin`, `--debug-shields`, `--debug-gun`, `--debug-hostile`, `--debug-chart` and `--debug-jump-fuel` imply `--no-save`, which wins.
  `--debug-text` draws the test string with live FPS, and
  `--debug-text-fill` fills the 1,024-character text capacity. Either one replaces the overlay.
- `.github/workflows/` and `.github/CI.md` (018, SKY-102) — CI, all on GitHub-hosted runners. `verify.yml`
  runs `./Scripts/verify.sh` on `xcode-27` (Xcode 27.2; it only makes sure the Metal toolchain is there
  first; 30-minute limit). `codeql.yml` scans `actions`, `c-cpp` and `swift`; the `c-cpp` and Swift jobs
  build the macOS app (not iOS, not the tests) on `macos-26` with Xcode 26.5 because CodeQL supports
  Swift up to 6.3, so macOS app code must compile with both Xcode 26.5 and Xcode 27.
  Both workflows run on pushes to `main`, pull requests against `main` and by hand, and CodeQL also weekly.
  A pull request whose changes are only in `.tickets/`, or were since its last fully green commit, skips the
  build and the macOS scans (`Scripts/ci-tickets-only.sh`). Tickets on `main` may only be `idea`, `refine`,
  `ready`, `dropped` or `done`: `verify` fails otherwise (`Scripts/check-ticket-statuses.sh`), so set a
  ticket to `done` in its pull request.
  `dependency-review.yml` runs on those pull requests, and `dependabot.yml` updates the actions weekly.
  **Merge rule**: merge a pull request only when its checks passed for its current head. The ruleset on
  `main` enforces it: a pull request for every change (ticket-only commits too), the required checks
  `verify`, `analyze (actions|c-cpp|swift)` and `dependency-review`, and CodeQL's code scanning results;
  it blocks force pushes and deletion (`CI.md`). **Never attach a self-hosted
  runner**: the repository is public and these workflows run on fork pull requests. Pushing and any
  GitHub setting need the developer's explicit go-ahead. `actionlint` checks the workflows locally.
  **Manual tests**: a pull request whose change needs testing by hand carries the GitHub label `manual-test`
  and has a **Manual tests** section in its description: a checklist of what to check, on which platform
  (macOS/iOS), and what counts as passed. The author adds the label, or a reviewer asks for it, and it stays
  on for good. The person testing ticks the checklist off and adds the label `manual-test-passed`. That
  sign-off holds for the tested head only: whoever pushes a later commit removes `manual-test-passed` and
  unticks what must be tested again. Never merge a pull request that has `manual-test` without
  `manual-test-passed`, even with green checks: GitHub does not enforce this rule.
- `specs/021-ios-gpu-frame-capture/probe.sh` (021) — builds the Debug iOS app, launches it in the first booted
  simulator with `--no-ship --no-debug-overlay --no-background --no-bodies --no-pause-hud --no-save`, attaches lldb, waits for the
  first frame and counts Metal calls over 10 s (presents,
  draws, pipeline bindings, `setViewport:`, pipeline-state and buffer creation), then samples the bound
  pipeline, vertex buffer and draw twice, 5 s apart, on the frame-loop thread of the process the counts
  checked. It exits 1, before the
  samples, when a count breaks 001 check 4 or 5, when a breakpoint resolves to no location, or when the app
  does not launch; the samples are read by hand against the spec's quickstart. iOS simulator only (arm64
  registers, the simulator's `MTLSerializerRenderCommandEncoder`); not part of `verify.sh` or CI. A covered
  simulator window stops the frames: during the counts that is a `no frame was presented` FAIL, during the
  samples the samples part waits. `specs/021-ios-gpu-frame-capture/probe-macos.sh` (SKY-19) is its
  macOS twin: scheme `swiftSky (macOS)`, launched with `open -n`, the same counts and pass/fail rules, and
  samples that match any encoder class (the GPU driver's, `AGXG13XFamilyRenderContext` on an M1 Pro); Apple
  silicon only, and a covered window stops its frames too. It finds, attaches to and stops only the app it
  built (by its executable's path), never another `swiftSky` process. It closed 001's checks 4 and 5 on
  macOS. The lldb runs and the checks both probes share are in `probe-common.sh`, which they source.
- `Scripts/app-version.sh` — the app version. `MARKETING_VERSION` in the Xcode project (four entries) is
  its only copy; both Info.plists read it as `$(MARKETING_VERSION)`, and `verify.sh` checks both. Each
  phase in `.tickets/project.yaml` names the version that opens it (Phase0 1.0.0, Phase1 1.1.0, …):
  `/tickets start Phase1` bumps it, and no ticket in a phase can start before the phase is open.
- `.claude/skills/speckit-*/` — the skill definitions backing each `/speckit.*` command, plus two
  project-authored variants that read the base skills at run time: `speckit-clarify-auto` (answers what the
  code, constitution and ticket settle, asks only the rest) and `speckit-implement-phased` (one `tasks.md`
  phase per subagent, committed after each). The ticket start flow in `.tickets/project.yaml` runs them.
