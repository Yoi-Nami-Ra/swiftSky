# Data model: Save and Load (032)

## Version-1 file

```json
{
  "version": 1,
  "system": "haven",
  "tickCount": 5400,
  "credits": 940,
  "playerShipID": 1,
  "nextShipID": 2,
  "randomSeed": 1234567890,
  "randomDraws": 12,
  "ship": {
    "position": { "x": 120.5, "y": -40 },
    "velocity": { "x": 0, "y": 0 },
    "heading": 1.5,
    "turnRate": 0,
    "cargoCapacity": 20,
    "hold": { "ore": 3 },
    "hull": 100,
    "shields": 100,
    "shieldDelayTicks": 0,
    "shieldClass": "continuous",
    "shieldOfflineTicks": 0,
    "shieldResetTicks": 0,
    "shieldCooldownTicks": 0,
    "batteryCharge": 100,
    "jumpFuel": 120,
    "armour": 100,
    "internalDamage": { "engine": 7.5 }
  },
  "docked": "station"
}
```

At most one of `docked`, `order`, `jump`:
`"order": { "destination": { "x": 0, "y": 0 } }` or `"order": { "dockBody": "station" }`;
`"jump": { "destination": "vesper", "phase": "aligning", "reduceMotion": false, "emergency": false }`.

## Keys

| Key | Type | Default | Rule (broken → rejection) |
|---|---|---|---|
| `version` | int | essential | `> 1` → `newerVersion`; `< 1` → `invalidValue` |
| `system` | string | essential | system id in the galaxy, else `unknownID` |
| `ship.position` | `{x, y}` | essential (so is `ship`) | finite |
| `tickCount` | uint64 | 0 | `≤ Int64.max` (the counter must have room to advance) |
| `credits` | int | 1000 | `≥ 0` |
| `playerShipID` | uint64 | 1 | `≠ 0` and `< nextShipID` |
| `nextShipID` | uint64 | 2 | above `playerShipID` |
| `ship.velocity` | `{x, y}` | 0, 0 | finite |
| `ship.heading` | double, rad | 0 | finite, in (−π, π] (never wrapped silently) |
| `ship.turnRate` | double, rad/s | 0 | finite |
| `ship.cargoCapacity` | int, cargo units | 20 | `≥ 0` |
| `ship.hold` | `{commodity id: items}` | `{}` | known id (`unknownID`), items `≥ 0`, the load fits an `Int`; the capacity is not checked (SKY-130) |
| `ship.hull` | double | 100 | finite, `0...100` |
| `ship.shields` | double | 100 | finite, `0...100` |
| `ship.shieldDelayTicks` | int | 0 | `≥ 0` |
| `ship.shieldClass` | `"continuous"` / `"reset"` / `"on-demand"` | `"continuous"` | one of the three (SKY-120) |
| `ship.shieldOfflineTicks` | int | 0 (online) | `≥ 0` (SKY-120) |
| `ship.shieldResetTicks` | int | 0 | `≥ 0` (SKY-120) |
| `ship.shieldCooldownTicks` | int | 0 | `≥ 0` (SKY-120) |
| `ship.batteryCharge` | double | 100 (full) | finite, `≥ 0`; above the battery's capacity it loads as full (SKY-119) |
| `ship.jumpFuel` | int | 120 (full) | `≥ 0`; above the tank's capacity it loads as full (SKY-116) |
| `ship.armour` | double | 100 (full) | finite, `≥ 0`; above the ship's full armour it loads as full (SKY-121) |
| `ship.internalDamage` | `{component id: points}` | `{}` | known id (`unknownID`), finite, `≥ 0`; above the component's maximum it loads as the maximum (SKY-121) |
| `randomSeed` | uint64 | a fresh random one | any (SKY-121) |
| `randomDraws` | uint64 | 0 | any; ignored without `randomSeed` (SKY-121) |
| `docked` | body id | absent | a dockable body of `system`, else `unknownID` |
| `order.destination` | `{x, y}` | absent | finite |
| `order.dockBody` | body id | absent | as `docked` |
| `jump.destination` | system id | required in `jump` | known system, else `unknownID` |
| `jump.phase` | `"aligning"` / `"transitioning"` | required in `jump` | one of the two |
| `jump.reduceMotion` | bool | false | |
| `jump.emergency` | bool | false | the emergency jump home (SKY-116) |

`order` holds exactly one of its two keys. Two of `docked`, `order`, `jump` together → `invalidValue`.
Wrong JSON type, unreadable JSON or a missing essential key → `malformed`. Numbers JSON cannot hold
fail in the decoder as `malformed`; the finite checks cover values built in code. Held commodities with
0 items are not written. Extra keys are ignored.

Not saved: planned path, autopilot phase, market screen, trade receipt, arrival fade, `screenOpen`,
ship limits, maximum hull, shields and armour, battery capacity and generator output (the code's defaults), other
ships, shots in flight and the gun's trigger and time to the next shot (SKY-60).

## State after a load

| Saved | Loaded state |
|---|---|
| nothing extra | ship as saved, no order |
| `ship.hold` | the saved amounts at the commodities' current sizes; may be over capacity (SKY-130) |
| `docked` | `docked` rebuilt from the body; market closed |
| `order.destination` | order re-issued (never hit-tested), phase and path new |
| `order.dockBody` | dock order to the body's current position |
| `jump` aligning | `setJumpOrder`; refused (lane gone, inside radius) → no jump |
| `jump` transitioning | arrived: destination system, edge, at rest, facing inward, no fade |

## Slots

| File | Written | Holds |
|---|---|---|
| `resume.json` | dock, undock, quit, background, inactive | latest state |
| `checkpoint.json` | dock, undock | always a docked state |
| `<slot>-rejected-N.json` | a rejected or orphaned file | the original bytes |
