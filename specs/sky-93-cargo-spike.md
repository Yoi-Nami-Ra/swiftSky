# SKY-93 — Spike: how similar games handle cargo units

**Status:** draft after review (recommendation accepted, the 8 original review
comments on PR #50 addressed). Waiting for the reviewers' approval;
the spike's result is to land as Findings in ticket SKY-93, together with follow-up
tickets. This is not an implementation specification yet.

**The spike's question:** which cargo unit model should swiftSky adopt so that
trading is easy to read, gives meaningful economic decisions and does not cost
disproportionately much in logic and UI?

**swiftSky context:** a 2D space opera game in Swift/Metal/SwiftUI; `main`
already has a cargo hold, a commodity list from JSON data, docking, a station market,
a wallet and an atomic trade rule. SKY-99 (spec 030, on `main`) provides a persistent
`ShipID` and a lookup of a ship together with its cargo, so the hold belongs to
a specific ship and is not a global player counter. The current `CargoHold`
(spec 022, SKY-52) keeps amounts in inline storage
(`InlineArray<16, Int>`, at most 16 commodities, starting capacity 20) and does not know
the commodity list — the recommendation below is a delta against that code, not
a design from scratch.

## Short recommendation

Adopt **one abstract cargo hold unit (cargo unit, CU)** and
**an integer commodity size in CU** as a field of the commodity data:

- most commodities have `size = 1 CU`;
- a few bulk/bulky commodities have `size = 2–5 CU`;
- a ship has one capacity, `cargoCapacity`, in CU;
- commodities of the same type stack with no limit on the number of stacks;
- buying/selling stays atomic: a transaction goes through whole or
  not at all, after checking money and free space (station stock does not
  exist yet — spec 028 leaves it to SKY-68/SKY-69, see "Trade rules");
- the UI shows just `37 / 60 cargo`; the abbreviation CU stays in the documentation,
  not in the interface. Next to a commodity the player sees the size of one item and
  the maximum number of items they can buy;
- at this stage do **not** introduce separate container/solid/liquid holds,
  a separate cargo mass, or overloading with penalties;
- keep passengers and ammunition outside cargo;
- split fuel: fuel in the tank (SKY-116) is a separate ship resource,
  but fuel carried as a commodity takes up hold space like any
  other commodity (SKY-67/SKY-68 require commodity data and station stock
  to be able to represent fuel);
- cargo adds no mass to flight — this is a deliberate decision, not an oversight
  (see "Cargo mass and SKY-74").

This model is close to Endless Sky and Star Traders: Frontiers, with one cheap
extension known from EVE/X4 — commodities can take up different amounts of space.
It provides the "value per unit of hold space" decision without the cost of a full
simulation of volume, hold types and mass.

## Game comparison

| Game | Unit and capacity | Stacking and limits | Market / UI | Simulation depth | Implementation cost |
|---|---|---|---|---|---|
| **Endless Sky** (spiritual successor to Escape Velocity) | Ship capacity in tons of cargo; a typical trade commodity takes 1 t. Separate limits: fuel, crew/passenger berths (`bunks`), outfit space. Outfits can increase cargo at the expense of outfit space. Cargo tons add to ship mass, so a full hold accelerates and turns slower. | Stacks of commodities; the limit is the sum of tons. Cargo and passenger missions compete for separate resources. | Very readable: price, amount, free tons. The player quickly works out profit per ton and per route. | Low–medium. Depth comes from regional prices, missions, risk and the choice of ship/outfits, not from cargo physics. | **Low.** One capacity number, one usage number, simple validation. |
| **Starsector** | Abstract cargo units summed over the whole fleet. Separate fuel and crew capacities. Supplies, fuel as a commodity, heavy machinery, crew and other logistics resources take up their respective pools. | Stacks of resources and commodities. Exceeding capacity is possible but brings logistics penalties, including extra supplies consumption. | The UI shows several fleet logistics bars; the decision is not only about trade but also range, upkeep and combat readiness. | High. Cargo is part of the expedition economy: supplies, fuel, crew, repairs and loot compete with each other. | **Medium–high.** The counter itself is simple, but penalties, consumption over time and fleet aggregation add rules and UI. |
| **Elite Dangerous** | Tons. Capacity comes from the installed cargo racks; rack sizes grow exponentially (e.g. size 5 = 32 t, size 6 = 64 t). A commodity is usually a 1-ton canister. | Stacks of commodities; limpets take up cargo too. Special corrosive-resistant racks for dangerous cargo. Cargo mass affects performance/jump. | A readable commodity market, but the trade decision is tied to outfitting, mass, range and piracy risk. | Medium. Depth mainly from outfitting, mass, routes and the station economy. | **Medium.** Racks and mass are simple arithmetic, but need an outfitting UI and performance recalculation. |
| **EVE Online** | Volume in m³. Every item has a volume; ships additionally have a packaged volume. Besides the main hold there are specialised holds, e.g. mining/ore, fuel, fleet hangar and ship maintenance bay. | Stacks of identical items; the limit is the sum of volumes. Specialised holds accept only certain categories. | A very rich market and UI; the player compares value per m³, availability and logistics. For a new game this can easily overwhelm. | Very high. Production, transport, packaged/unpackaged, special holds and the player economy form a logistics game of their own. | **High.** Needs a volume for every item, hold categories, exceptions and an extensive sorting/filtering UI. |
| **X4: Foundations** | Volume in m³, with clearly different commodity sizes, e.g. Energy Cells 1 m³, Ore 10 m³, Advanced Composites 32 m³. Cargo has types: container, solid, liquid and condensate. | Stacks of commodities; a ship or station storage accepts only the cargo types it supports. Production and trade are linked by supply chains. | The economy UI shows volume, stock, production and demand. Decisions are strategic, not just "buy low, sell high". | Very high. Cargo is the lifeblood of the simulation of factories, mines, stations and NPC fleets. | **High.** Cargo types multiply validation, ship/commodity data, market UI and edge-case tests. |
| **Star Traders: Frontiers** | Abstract cargo units. Capacity is built from ship components that take up slots; some holds also add fuel or armour. Fuel and crew/passengers are separate resources. | Stacks of commodities. The limit is the sum of units; trade permits, commodity legality and rare trade goods add weight to the decision. | Readable cargo numbers, but the market requires knowledge of world type, permits, factions and risk. | Medium–high. Depth comes from ship components, permits, legality, contacts and regional economies. | **Medium.** The unit is simple; cost grows only with the component system and market rules. |

### Sources for the table

- Endless Sky — example ship cargo capacities and the distinction between cargo,
  bunks, fuel and outfit space (game wiki):
  <https://endless-sky.fandom.com/wiki/Ibis>
- Endless Sky — the `cargo space` outfit attribute:
  <https://raw.githubusercontent.com/tibetiroka/endless-sky-wiki/5d46d1b34224f88285cd29f62ba18bbd4ffb5fa4/wiki/CreatingOutfits.md>
- Starsector — cargo/fuel capacity of logistics ships and the hullmod
  that increases cargo capacity (game wiki):
  <https://starsector.fandom.com/wiki/Expanded_Cargo_Holds>
- Starsector — penalties for exceeding crew/cargo/fuel capacity:
  <https://starsector.gamewikihub.com/beginner-guides/beginner-survival-guide/>
- Elite Dangerous — cargo racks, their sizes and capacities in tons
  (game wiki):
  <https://elite-dangerous.fandom.com/wiki/Cargo_Rack>
- EVE Online — specialised holds separate from general cargo and their
  capacities in m³ (EVE University Wiki):
  <https://wiki.eveuniversity.org/index.php?title=Haulers&direction=prev&oldid=217840&mobileaction=toggle_view_mobile>
- X4: Foundations — container/liquid/solid/condensate storage types:
  <https://x4-foundations-wiki.fandom.com/wiki/Modules>
- X4: Foundations — volumes and types of individual wares:
  <https://www.qsna.eu/x4/wares>
- Star Traders: Frontiers — Cargo Hold 7 as a component with a capacity of
  70 cargo units (official update announcement):
  <https://steamcommunity.com/games/335620/announcements/detail/3846698443463678825>

## Criteria analysis

### 1. Readability for the player

The most readable models have **one pool of space** and small numbers:
Endless Sky, Star Traders and — once fleet logistics are mastered — Starsector.
The player sees one decision: "how much space do I have left, and how much will I earn
per unit of space?".

EVE and X4 are readable for experienced players, but require understanding
the volume of every item, hold categories and exceptions. In swiftSky, where
the market is only being developed, that cognitive cost does not yet buy
a proportional amount of fun.

Conclusion for swiftSky's UI:

- one bar/counter `37 / 60 cargo` (without the CU abbreviation in the UI);
- next to a commodity: price, amount owned, size of one item (e.g. `size: 3`);
- when buying: the maximum amount given by money and free space
  (the station stock limit comes only with SKY-68's stock);
- after a transaction, immediate feedback on the new cargo and wallet state;
- market sorting/filtering only once the number of commodities really
  requires it.

### 2. Simulation depth

A cargo unit alone creates no depth. Depth comes from **what cargo
competes with** and **how prices change**:

- Endless Sky: competition with outfits, missions and the choice of ship.
- Starsector: competition with supplies, fuel, crew and fleet upkeep.
- Elite: competition with internal modules and ship mass.
- EVE/X4: production chains, specialised ships and logistics at scale.
- Star Traders: permits, legality, factions and ship components.

For swiftSky the cheapest sources of depth are:

1. different prices and stock between stations/systems;
2. commodities with different value per CU (`size` greater than 1 for bulk
   cargo);
3. cargo missions competing with trade for the same hold;
4. ships with clearly different capacities;
5. optionally later: commodities that are illegal/risky, perishable, or need
   cooling or a separate permit — as commodity flags, not separate holds.

It is not worth starting with container/solid/liquid types. That decision
immediately splits ships and commodities into compatibility classes, and its value
appears only with mining, production and specialised fleets.

### 3. Implementation cost in logic

The cheapest model consistent with the existing code: the current `CargoHold` with
inline storage of indexed slots (`InlineArray<16, Int>`), capacity in CU
and a stored `used` whose invariant is `used = Σ quantity × size` over those
slots (maintained incrementally; recomputed only on restore, see below). A dictionary
`[CommodityID: Int]` is ruled out: the simulation state is copied every frame
and mutated after copying, so a dictionary's copy-on-write could allocate
inside the frame loop (`ShipTable.swift` explicitly rules out `Dictionary` for that
reason).

Costs grow in this order:

1. **One pool, size 1 for everything** — the simplest, but all
   commodities are logistically identical.
2. **One pool, integer commodity `size`** — still simple arithmetic,
   better economic decisions. **Recommended.**
3. **Separate resources** (passengers, fuel, ammunition) — moderate cost,
   sensible because these resources follow different rules than trade.
4. **Cargo mass affecting flight** — requires tying the economy to physics,
   the autopilot and ship balance.
5. **Cargo types and specialised holds** — multiply validation and edge
   cases in trade, missions, loot, saves and UI.
6. **Overloading with penalties** — requires time-based rules, messages and decisions
   about what happens when capacity is lost; Starsector shows that this works
   well only as part of a larger logistics simulation.

### 4. Implementation cost in UI

One CU pool lets us use the existing market screen and add only:

- the existing hold usage counter (today "Hold: x / y tons") after changing
  the unit to cargo;
- the commodity's size;
- limiting the purchase stepper to the real maximum;
- a message giving the reason when a purchase is impossible: not enough money or not enough
  space (out of stock comes with SKY-68's stock).

Cargo types would additionally require category icons/labels, separate capacity
bars, filtering of commodities incompatible with the ship, and explaining
why a ship with free space cannot take a commodity. That is a large
readability cost at the current stage.

## Recommended model for swiftSky

### Data

A delta against the existing code (specs 022/028/030), not a new model:

```swift
struct Commodity {
    let id: String
    let name: String
    let basePrice: Int
    let size: Int          // CU per item, >= 1; missing in JSON = 1
}

struct CargoHold {
    let capacity: Int               // CU
    let commodityCount: Int         // 0...16, as today
    private var amounts: InlineArray<16, Int>   // amounts per slot, as today
    private(set) var used: Int      // CU, maintained incrementally

    var free: Int { capacity - used }   // can be negative, see below

    mutating func add(_ quantity: Int, of index: Int, size: Int) -> CargoRejection?
    mutating func remove(_ quantity: Int, of index: Int, size: Int) -> CargoRejection?
}
```

Notes:

- `size` is an integer; fractions of a CU complicate the UI and tests. A missing `size`
  in the JSON data defaults to `1`, so the current commodity format stays
  compatible. `size < 1` is rejected when the commodity data is loaded; a negative
  transaction amount is rejected at runtime (`negativeAmount`, as today).
- The hold still does not know the commodity list (as today): the item size is passed by
  the caller — the trade/market code, which has the `CommodityList` — as the
  `size` parameter of `add`/`remove`. The alternative (an inline table of sizes in the hold)
  would duplicate commodity data in the ship's state and complicate saves, so
  I do not recommend it. The cost of this decision: the `add`/`remove` signatures and their
  call sites change by one parameter; this is counted in the implementation
  tickets below.
- `used` is stored and maintained incrementally (`+= quantity × size` on an
  accepted transaction), so reading `used`/`free` needs neither sizes nor the
  commodity list and does not allocate. Hold equality includes `used`. The
  invariant is `used = Σ quantity × size` over the slots; the one place it is
  recomputed from amounts is the restore path: loading a save (SKY-57) builds
  the hold from the saved amounts and the *current* commodity sizes through a
  restore initializer that does not check capacity, so a `size` increase in
  the data yields an overfilled hold instead of silently dropping cargo (see
  "A hold that is already over capacity"). Restore is part of ticket 2.
- Cargo belongs to the ship identified by a `ShipID` (spec 030); there is no
  single global player cargo.

### Trade rules

- Buying `n` items requires both:
  - `n × price <= wallet`;
  - `n × size <= cargo.free`.
  Both multiplications are overflow-checked, matching the existing trade
  behaviour (`multipliedReportingOverflow` in `Trade.swift`): the space check
  is evaluated as `free >= 0 && n <= free / size`, so no product is formed,
  and an overflowing or over-capacity amount is rejected as `overCapacity`
  without changing the hold. Ticket 2 tests an amount near `Int.max`.
- Selling `n` items requires `n <= cargo.amounts[commodity]`.
- A transaction is atomic; partial fulfilment happens only when the player
  chose a smaller amount in the UI. The atomic trade that checks credits and space
  already exists (spec 028) — only the space accounting changes, from tons
  to `n × size` CU.
- The maximum in the UI is the minimum of the money and space limits.
- **Station stock is not a limit today.** Spec 028 explicitly leaves
  per-station stock out of scope: a station buys and sells without limit at
  fixed prices. Stock is introduced by SKY-68 (station stock and production),
  and supply/demand prices by SKY-69. Only then does `n <= stationStock` join
  the rules and the UI maximum, and only then can an "out of stock" test be written.
  This spike assumes no stock in any rule that applies immediately.
- The price is per item of the commodity, not per CU; the UI can additionally show
  value per CU if playtests show that players need it.

### A hold that is already over capacity

The hard limit applies when adding, but the state `used > capacity` can
arise without a purchase: a save loaded after a commodity's `size` changed in the data
(SKY-57) — the restore path recomputes `used` from the saved amounts and the
current sizes and deliberately does not check capacity — or an outfit that
lowers capacity (SKY-74). Example: 20 items
of ore saved in a 20 CU hold, after ore is given `size = 3`, make
60 / 20 cargo and `free = -40`.

The rule: **cargo stays, we delete nothing automatically.** As long as
`free < 0`, adding anything is rejected (`overCapacity`),
while selling and removing work normally, so the player gets back under
the limit themselves. The UI shows the overfill directly (e.g. `60 / 20 cargo`), without
negative "free space". The case is to be covered by ticket 2's tests.

### Cargo mass and SKY-74

CU is neither mass nor volume, so cargo mass cannot be derived from
CU. SKY-74 plans a ship mass (hull + outfits) that feeds flight, combat
and jumps. **Decision: cargo adds no mass to flight.** SKY-74's mass comes
only from the hull and outfits; a full and an empty hold fly the same.
This is a deliberate choice for readability alone, not a gap to be patched
in SKY-74. Note the comparison games do not all agree: in Endless Sky cargo
tons add to ship mass and a full hold accelerates and turns slower, so that
model does not support massless cargo — readability is the whole argument. Should cargo mass
ever be added, it becomes a separate commodity mass field in the data — the CU model
and the space accounting do not change because of it.

### Scale of numbers

The scale starts from the current 20 (the hold's starting capacity from spec 022,
after changing the unit from tons to CU). Balance direction:

- small ship: 20–40 CU;
- general-purpose ship: 60–120 CU;
- freighter: 200–500 CU;
- most commodities: `size = 1`;
- bulk commodities: `size = 2–5`;
- luxury/rare commodities: usually `size = 1`, high price and low stock.

Small numbers are easier to grasp than the thousands of m³ in EVE/X4 and fit
the current scale of swiftSky's market better. The exact capacities of existing
ships need a separate balance review.

### What to deliberately leave out for now

- separate container/solid/liquid holds;
- packaged/unpackaged volume;
- cargo mass affecting acceleration, the autopilot or jump cost
  (decision in the section "Cargo mass and SKY-74");
- hold overloading with time-based penalties (a hard limit when adding;
  the overfilled state after a data/outfit change is handled by a separate rule);
- a limit on the number of different stacks (the limit of 16 commodities in the data from
  spec 022 stays; it is not a stack limit);
- cargo as space for passengers and ammunition. Fuel in the tank (SKY-116)
  is separate, but fuel as a commodity takes up CU (SKY-67/SKY-68).

Each of these can be added later as a separate ticket, once a mechanic that
justifies it appears: mining, production, smuggling, passengers,
freighter escort or a player fleet.

## Design alignment

Ticket SKY-93 requires the recommendation to support hidden compartments, sealed
cargo, passengers, charts as non-commodities, cargo damage depending on
how full the hold is, and component weights for SKY-121, as well as SKY-85 (contraband
and scans). The one-pool CU model supports them as follows:

- **Hidden compartment:** a separate, small CU pool with a
  `hidden` flag, next to the main hold — the same `quantity × size` accounting,
  a different capacity and different visibility to scans (SKY-85). SKY-74 already plans
  "hidden cargo capacity" as a stat derived from outfits, so the hidden pool's
  capacity comes from outfits, not from the hull. A commodity in the hidden pool
  does not show in the market's `37 / 60 cargo` counter.
- **Sealed cargo:** an entry with a fixed size in CU that takes up space
  in the main (or hidden) pool but cannot be sold on the market — the market does not
  list it, and a sale is rejected with a named reason. The recommended hold
  above does not cover it yet: amounts per commodity index have nowhere to
  store a sealed entry or its flag. Ticket 6 therefore includes the storage:
  a small inline array of sealed entries (fixed CU size plus the owning
  mission/contraband reference) beside the amounts, counted into `used` on
  add/remove/restore, still not a separate hold type. SKY-85 lists sealed
  cargo as contraband, so a scan sees it like ordinary cargo unless it is in
  the hidden pool.
- **Passengers:** outside cargo, a separate passenger capacity (like bunks
  in Endless Sky). They do not compete with trade for CU.
- **Charts (maps/licences):** non-commodities. A chart is a licence/fragment
  in the player's inventory, not a hold entry — it takes up no CU and is not sold
  on the commodity market. SKY-67 requires the data to be able to represent chart
  licences/fragments, and SKY-85 treats unlicensed charts as
  contraband; both work on the licence flag, not on CU.
- **Cargo damage depending on how full the hold is (SKY-121):** the chance
  of cargo damage is computed from `used / capacity` in CU, clamped to
  the range 0…1 (a hold overfilled after a data change = 1; capacity 0 is
  defined as 0 when empty and 1 when anything is held). An empty
  hold has nothing to damage; a full one maximises the chance. The CU model
  gives this ratio directly, with no extra data.
- **Component weights (SKY-121):** the size/weight of an internal component is
  a separate piece of the component's (outfit's) data, not the commodity's and not CU. The draw of
  the damaged component weights components by their own sizes; cargo
  enters that calculation only through the cargo damage chance above.
  Mixing component weights with CU would break both mechanics.
- **SKY-85 support:** contraband is a flag on a commodity/entry (illegal
  in a faction's space, sealed, unlicensed chart), and a scan looks at
  the contents of the pools — the main one always, the hidden one only when the compartment
  is detected. One CU pool needs neither hold types nor separate space rules for this.

## Proposed implementation tickets

What already exists on `main` and does **not** need to be done again: a hold
per ship with capacity, `used` and `free` (SKY-52 / spec 022, done),
the atomic trade that checks credits and space, and the hold counter on
the market screen (SKY-53 / spec 028, done), cargo assigned to a `ShipID`
(spec 030). The change against SKY-52/SKY-53 is: the unit from tons to CU,
the commodity's item size in the space accounting, and the purchase maximum in the UI. The
follow-up tickets are only that delta:

1. **Commodity size in cargo units**
   - Add `size` (CU/item, default 1) to the commodity model and data.
   - Data validation: `size >= 1`, unique IDs (as today).
   - Decoding and validation tests, including missing `size` = 1.

2. **Cargo hold accounting in CU**
   - `add`/`remove` take the item's `size`; `used` is stored and maintained
     in CU on the existing indexed slots, without a dictionary and without
     allocations; the invariant is `used = Σ quantity × size`.
   - The restore path for saves (SKY-57): rebuild from saved amounts and
     current sizes, recomputing `used` without a capacity check.
   - Overflow: the space check as `n <= free / size`, rejection
     `overCapacity`, matching the existing overflow-checked trade arithmetic.
   - The rule for a hold already over capacity: cargo stays, adding is rejected
     until it is back under the limit, selling works.
   - Change of unit from tons to CU in code and UI strings ("Hold: x / y
     tons" → `x / y cargo`); the tons strings live in `UserFacingText.swift`,
     `MarketScreen.swift`, `Localizable.xcstrings` and `DebugOverlay.swift`,
     with `tons` identifiers across the simulation and platform layers.
   - Tests: a commodity with size > 1, an exactly full hold, 1 CU
     too many, a hold overfilled after a `size` change (via restore),
     an amount near `Int.max`, removing the last stack.

3. **Market UI: size and buy maximum**
   - The item size next to a commodity and the maximum purchase amount from money
     and free space; a readable reason when blocked.
   - The station stock limit is **not** in this ticket — it comes with
     SKY-68's stock (prices in SKY-69), together with the "out of stock" test.
   - VoiceOver: capacity, free space and commodity size as separate,
     understandable pieces of information.

4. **Balance pass: ship capacities and commodity sizes**
   - Assign capacities to the current ships (starting from the current 20 CU,
     direction 20–500) and sizes to the current commodities (a few bulk ones 2–5,
     the rest 1).
   - Check 3–5 trade routes on paper: profit per CU, travel time,
     risk and fuel/jump cost, if such costs exist.
   - Result: a balance table in the specification or an ADR, not just numbers in JSON.

5. **Cargo missions use the same hold** *(once cargo missions exist)*
   - A mission reserves a specific number of CU in the same hold as trade.
   - The UI shows trade and mission cargo separately, but the limit is shared.
   - Tests of accepting a mission with an almost full hold.

6. **Optional later: special cargo flags**
   - Sealed-cargo storage (inline sealed entries counted into `used`),
     which the recommended hold does not cover yet.
   - Flags such as illegal, sealed, hidden, perishable, fragile,
     requires permit — in line with the section "Design alignment".
   - No separate holds (apart from the small hidden pool); risk/time/
     inspection rules as a separate design decision (SKY-85).

The spike's result: Findings in ticket SKY-93 (the ticket's done-when) plus the follow-up
tickets above; this document in a PR is the vehicle for the review.

## Decisions after review

The recommendation was accepted in review, with answers to the draft's nine decisions:

1. **Unit name in the UI:** just `37 / 60 cargo`; CU only in the documentation,
   not `t`.
2. **Different sizes right away:** yes — a few bulk commodities `size = 2–5`,
   the rest `size = 1`.
3. **Passengers:** outside cargo, a separate capacity.
4. **Fuel and ammunition:** ammunition outside cargo; fuel in the tank (SKY-116)
   separate, fuel as a commodity takes up CU (SKY-67/SKY-68).
5. **Cargo mass and flight:** not now and not through CU — cargo is massless
   for flight, SKY-74's mass comes from the hull and outfits.
6. **Overloading:** no; a hard limit when adding, with a rule for
   a hold already over capacity after a data/outfit change.
7. **Cargo types in the future:** at most a descriptive category in the commodity
   data, without enforcing hold compatibility.
8. **Capacity scale:** from the current 20 CU, balance direction 20–500 CU.
9. **Format of the spike's result:** Findings in ticket SKY-93 plus follow-up
   tickets; the PR as the vehicle for the review.

This version of the document is left for the reviewers to approve; the design
decisions above are settled in review, and the project owners have the final say.

## Summary

swiftSky does not need the EVE or X4 model now. The best ratio
of readability, depth and cost comes from **one pool of abstract cargo units
with an integer commodity size**. It keeps the simplicity of Endless Sky/Star
Traders, adds the economic decision "value per unit of hold space" and leaves
the door open to later special flags, cargo missions and — only
once mining or production appears — hold types.
