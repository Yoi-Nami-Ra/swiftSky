# SKY-132: capacity, commodity sizes and trade routes

Starting numbers for the Phase1 ship. SKY-122 moved the ship's capacity into ship data unchanged.
`Tests/SwiftSkySimulationTests/BalanceTests.swift` computes the figures below from the shipped data
(except per-CU profit and the jump-route sums, which follow from them), so a data change that moves one
of them fails a test.

## Ship capacities

| Ship class | Capacity (CU) | Status |
|---|---|---|
| Light transport (the starting ship) | 40 (was 20) | `StartingShip.lisiaLapa.cargoCapacity` |
| General-purpose | 80 | not flyable yet |
| Freighter | 300 | not flyable yet |

## Commodity sizes (CU per item)

| Water | Food | Ore | Metals | Machinery | Electronics |
|---|---|---|---|---|---|
| 2 | 1 | 3 | 1 | 4 | 1 |

## Station prices (buy / sell, credits per item)

| Commodity | Cradle | Forge |
|---|---|---|
| Water | 12 / 7 | 15 / 9 |
| Food | 30 / 18 | 48 / 36 |
| Ore | 34 / 22 | 58 / 45 |
| Metals | 92 / 74 | 66 / 48 |
| Machinery | 170 / 140 | 105 / 80 |
| Electronics | 210 / 160 | 260 / 230 |

Cradle supplies food, ore and electronics; Forge supplies metals and machinery, so a round trip carries
cargo both ways. Water has no profitable route.

## Trade routes

"Full hold" is 40 CU of one commodity. "From 1,000 cr" is what the starting wallet can carry.

| Route | Profit per item | Profit per CU | Full hold: items, cost, profit | From 1,000 cr: profit | Leg time | Fuel / jumps |
|---|---|---|---|---|---|---|
| Ore, Cradle → Forge | 11 | 3.7 | 13, 442, 143 | 143 | 8.1 s | 0 |
| Food, Cradle → Forge | 6 | 6.0 | 40, 1,200, 240 | 198 | 8.1 s | 0 |
| Electronics, Cradle → Forge | 20 | 20.0 | 40, 8,400, 800 | 80 | 8.1 s | 0 |
| Metals, Forge → Cradle | 8 | 8.0 | 40, 2,640, 320 | 120 | 7.5 s | 0 |
| Machinery, Forge → Cradle | 35 | 8.75 | 10, 1,050, 350 | 315 | 7.5 s | 0 |

From the starting wallet, food earns the most out of Cradle and machinery on the way back; from 2,730 cr
(13 items, 260), electronics take over from food. A full hold of ore leaves 1 CU free, which a food item can fill.

**Risk.** Nothing in the game attacks or damages the ship yet (only debug keys do), and prices and stock are
fixed. The one risk is money tied up in cargo: selling it back where it was bought loses the station's spread
(from 12 to 42 %). Re-check this column when hostiles can hit the hold (SKY-121 already loses cargo on
a penetrating hit).

## Fuel and jump costs (SKY-116)

Flying inside a system uses no fuel, and only Haven has stations, so no trade route needs a jump.
For the routes that will: a jump costs its lane's map length × 0.2 units, rounded up.

| Jump | Fuel | Round trip |
|---|---|---|
| Haven ↔ Vesper | 26 | 52 |
| Haven ↔ Quill | 25 | 50 |
| Haven ↔ Anvil (through Vesper) | 26 + 27 | 106 |

The tank holds 120 units and refuelling at any dock is free, so fuel costs no credits. The emergency jump
home costs up to 250 cr, a little over half of an early round trip (ore out, machinery back: 143 + 315 cr).

## Assumptions

- Starting wallet 1,000 cr; whole items; one commodity per hold; no station stock limit (SKY-68, SKY-69).
- Leg time is the autopilot's flight from docked at one station to docked at the other (1,800 units apart,
  485 ticks out and 447 back at 60 per second). Time spent on the market screen is not counted.
- Cargo adds no mass, so a full hold flies as an empty one (SKY-93).
- At these times a rich player earns quickly (about 1,150 cr per 16 s round trip with electronics and
  machinery). Station stock and moving prices (SKY-68, SKY-69) are what should limit it, not these numbers.

## Older saves

A save keeps its own capacity, so a game started before this ticket stays at 20 CU. Its cargo is re-sized
with the new commodity sizes and may be over capacity: nothing is lost and selling works (SKY-130).
