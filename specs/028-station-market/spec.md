# Feature Specification: Station Market

**Feature Branch**: `sky-53-station-market` (spec number 028)

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "SKY-53 — Buy and sell commodities at a station market" (`.tickets/53.yaml`,
in-progress, parent SKY-48). Each station has fixed buy and sell prices per commodity, from data,
varying between stations so trade routes exist. The player has credits. Trade (from the docked
screen, SKY-51) lists commodities with price and amount held, and buys or sells amounts, changing
the credits and the hold (SKY-52). Prices become dynamic later (SKY-69). The market data follows the
pattern of SKY-49's systems data plus 022's `commodities.json`; stations come from spec 024. Credits
are a player-owned value in the logic layer (on the ship or a player/wallet entity in
`SimulationState` — pick the simplest that keeps the logic layer headless and testable). Buy and
sell are amounts, one commodity at a time; rejection cases (not enough credits, full hold, selling
more than held) MUST be tested per constitution principle II. The market screen is a SwiftUI
management screen over the surface (001 FR-007a) reached from the docked screen's Trade, using
SKY-92's channel (specs/025) for data to the screen and intents back. Price semantics: the station
sells at the buy-from-station price and buys at the sell-to-station price; a profitable route needs
the spread between stations. User-facing strings live in the String Catalog (SKY-15). Done when:
tests cover buy and sell maths, not enough credits and a full hold; a profitable buy-here
sell-there run works on iOS and macOS.

**Amended by SKY-130**: trades are in items, not tons. Prices are per item, and a buy needs amount × the
commodity's `size` in free cargo units. FR-008's zero trade is accepted except as a buy into a hold that is over
capacity, where every buy is rejected.

**Amended by SKY-131**: FR-013's rows also show the cargo space one item takes and the most items that can be
bought, limited by the wallet and the free cargo space, or the reason when that is 0. The hold's free space is
an element of its own, apart from used and capacity. Station stock does not limit the maximum yet (SKY-68).

## Overview

022 gave the ship a hold full of nothing and a list of commodities with base prices that nothing
uses. This feature turns the base prices into money: each station quotes two fixed prices per
commodity — a **buy price**, what the player pays the station per ton, and a **sell price**, what
the station pays the player per ton — loaded once from the bundled data, so buying cheap at one
station and selling dear at another is a designed property of the data, not luck. The player gains
**credits**, a single whole-credit wallet in the logic layer, and the trade rules that move credits
and cargo together: a buy of N tons at the buy price, a sell of N tons at the sell price, each
atomic — applied whole or rejected with a reason that changes nothing.

The prices are per station and vary between stations, because that is what makes a trade route
exist. Within one station they never overlap in the profitable direction: the buy price strictly
exceeds the sell price for the same commodity, so buying and selling back at the same station
always loses credits and only spread between stations pays. The prices are fixed for the whole
session; deriving them from supply and demand is SKY-69 (Phase 2) and changes nothing about the
trade rules specified here.

The player reaches all of this from the docked screen (027): its Trade entry opens the market
screen, a SwiftUI management screen over the surface (001 FR-007a) that lists every commodity with
both prices and the tons held, shows the wallet and the hold's used and free tons, and lets the
player execute one buy or sell at a time. Data reaches the screen through SKY-92's snapshot
channel (025) and buy/sell intents travel back through the same one-way pipe; the screen never
touches the simulation directly. A rejected trade is never silent: the screen names the reason in
a message from the String Catalog.

Out of scope: dynamic prices (SKY-69), jumping between systems (SKY-55 — the on-device trade run
stays within one star system), saving the wallet or the hold (SKY-57), the outfitter and mission
board, fractional tons or credits, trade while not docked, and any per-station stock level (a
station buys and sells without limit at its fixed prices; scarcity is SKY-69's).

### Relationship to earlier specs

- **Unchanged and still absolute**: every layer-boundary rule (001 FR-010, FR-013), no global
  mutable state (001 FR-015), no per-frame allocation (001 FR-020, FR-021f), and the whole of 022's
  hold: the market adds no new hold rule — it uses the hold's existing add and remove (022 FR-004,
  FR-005), which stay the last word on capacity, negative amounts and unknown commodities.
- **Consumes**: 022's commodity list and cargo hold (`Commodity.swift`, `CargoHold.swift`,
  `Resources/commodities.json`), 024's stations (the market prices are per station, keyed by the
  station identity 024's data establishes), 026's docked state (trades apply only while the ship is
  docked, at the docked station), 027's docked screen (its Trade entry opens the market; its
  run-or-pause decision carries to the market unchanged), and 025's channel (the snapshot to the
  screen, the intents back, its publish rate and its allocation rule).
- **Follows**: 001 FR-007a (management screens are SwiftUI views over the surface with their
  source in `Sources/SwiftSkyPlatform/Screens/`), SKY-15's string rules (`UserFacingText.swift` +
  `Localizable.xcstrings`, the rendering layer holds no user-facing wording), 011's check 25 (the
  market must not cost the frame loop anything), and 022's data-loading pattern (a bundled file in
  the logic layer's resources, validated on load, failing with an error that names the problem and
  no partial data).

## Clarifications

### Session 2026-12-14

- Q: Where do the credits live — on the ship, or a player/wallet entity in the simulation state? →
  A: A wallet on the simulation state: one plain whole-credit value beside the ship and its
  autopilot, not a property of the ship. _(assumed — the ticket asks for the simplest headless-testable
  choice; credits are the player's, not the ship's (the hold is on the ship because cargo physically
  rides in it), and a wallet field changes no ship rule or ship lookup (022 FR-013's spirit); SKY-48
  names fleets as later work, and a player-level wallet survives a second ship without moving)_
- Q: How many credits does the player start with? → A: 1,000. _(assumed — a named launch constant in
  the logic layer, not data; enough to fill the 20 t launch hold several times over with the cheapest
  bundled commodity (water at 10 credits/t: a full load costs 200), small enough that the first trade
  run has to be chosen, not shrugged at; the number is tuned with the data and is the only balance
  constant this feature owns)_
- Q: Must every station trade every commodity? → A: Yes — every station quotes both prices for every
  commodity in 022's list; a station refusing a commodity, or quoting no price, is a data error that
  fails loading. _(assumed — the ticket says "each station has fixed buy and sell prices per
  commodity"; per-station availability and stock are SKY-69's supply-and-demand work)_
- Q: Can a same-station round trip make money? → A: No — at every station the buy price strictly
  exceeds the sell price for the same commodity, the data file MUST NOT load if any station breaks
  it, and buying back what was just sold at one station always loses credits. _(assumed — the
  ticket's profitable route runs between stations; a station that buys at or above its asking price
  is an infinite money machine, and Endless Sky's same-port spread sets the precedent)_
- Q: Does the market data live in its own file or inside 024's system data? → A: The spec pins only
  that it ships as logic-layer bundled data, keyed by station and validated against the commodity
  list, loaded once; the file split is the plan's to make. _(assumed — the ticket names the pattern
  (SKY-49's systems data + 022's commodities.json), not the file; either split keeps loading
  headless and validation identical)_
- Q: What happens if the player leaves while the market screen is open? → A: Undocking closes the
  market screen with the docked screen, and a trade intent that arrives no longer docked changes
  nothing. _(assumed — trading requires docking; the market is reached only through the docked
  screen (027), which closes on Leave, and a screen that outlived its docking would quote prices
  with no station to honour them)_
- Q: Does the market exist at planets too, given that SKY-50 docks at planets as well as stations? →
  A: No — the market is a station's: prices exist only for stations, so a ship docked at a planet is
  not docked at a station for trading and its trade intents are rejected as not docked; whether the
  docked screen even offers Trade at a planet is 027's plan decision. _(assumed — SKY-53's own text
  ("Each station has fixed buy and sell prices per commodity") gives prices to stations only, and no
  data exists from which a planet could quote one)_
- Q: Do the debug overlay or the debug log gain market lines (credits, trades)? → A: No overlay
  line — the market screen itself shows the wallet and the hold, and the overlay's cargo lines (022)
  already show the hold. But each applied market intent (open, close, buy, sell) writes one log line
  in Debug and instrumented Release builds: 025 FR-010 already requires one line for *every* applied
  screen intent, so the market's cases inherit it. _(assumed, corrected 2026-12-14 against specs/025
  FR-010 when the planning pass read the sibling spec's final text — the first answer, made from the
  tickets alone, said no log lines; constitution Principle V still rules out an overlay credits
  line, and SKY-29's overlay covers ship state, not the player's purse)_
- Q: Is a market data file without a single profitable route a load error? → A: No — loading validates
  per-entry shape only (FR-002); the profitable-route guarantee (FR-003) is a property of the data as
  shipped, enforced by the tests against it, so crafted test tables with one station, or with no
  route, still load. _(assumed — 022 FR-008's pattern validates shape, never game balance; the
  stories' crafted price tables could not exist otherwise, and the balance is this ticket's data, not
  a loader rule)_
- Q: Is the market snapshot published while the market screen is closed? → A: Not in the steady
  closed state — the market's data fields are built and published only while the market screen is
  open, and once closed nothing is published for it. The open and close transitions themselves
  publish their flag change on the applying frame, exactly as 025 FR-005 settles for every
  open-state change — that closing publish is how the screen disappears. _(assumed — SKY-92's
  channel publishes "what an open screen shows"; a snapshot with no consumer is work for nothing,
  and 025 FR-005 is the settled contract for the transition frames)_
- Q: When several trade intents arrive together, in what order do they apply? → A: In the order posted
  through the one event queue — first posted, first applied, each against the state the previous trade
  left. _(assumed — 025's intents ride the frame loop's single event queue, the same one-way pipe as
  the move order request; FR-010's apply-time validation then makes the order the only rule needed)_

## User Scenarios & Testing *(mandatory)*

The users of this feature are the players, who gain the game's money loop (buy, fly, sell, repeat),
and the developers building the tickets that need credits and trade (SKY-54's galaxy map economy,
SKY-57's save and load, SKY-69's dynamic prices).

### User Story 1 - Buy cargo at a station (Priority: P1)

A player docked at a station opens Trade from the docked screen, sees every commodity with the
station's buy price and the tons held, and buys a whole number of tons of one commodity. The trade
is atomic: on success the wallet decreases by exactly tons × buy price and the hold gains exactly
those tons; on any rejection (not enough credits, not enough hold space, negative amount, unknown
commodity) nothing changes at all and the reason is named.

**Why this priority**: The core of the feature — credits become cargo. Every other story, and
SKY-48's whole loop, is built on the buy being exact and unbreakable.

**Independent Test**: Run the project's single test command: headless tests on a docked ship with a
crafted station price table cover the buy maths (exact wallet and hold deltas), the boundary cases
(buying with exactly enough credits, buying exactly the free space) and every rejection case, each
leaving the wallet and hold bit-for-bit unchanged when rejected.

**Acceptance Scenarios**:

1. **Given** the ship docked at a station whose buy price for a commodity is 10 credits/t, a wallet
   of 1,000 credits and 20 t free, **When** 5 t are bought, **Then** the wallet is 950 credits and
   the hold contains exactly 5 t of that commodity (FR-004, FR-006).
2. **Given** a wallet of exactly 40 credits and a buy price of 10 credits/t, **When** 4 t are
   bought, **Then** the trade succeeds and the wallet is 0 credits — 0 is a valid wallet, not a
   rejection (FR-006).
3. **Given** a wallet of 40 credits and a buy price of 10 credits/t, **When** 5 t are bought,
   **Then** the trade is rejected as not enough credits and neither wallet nor hold changes
   (FR-006).
4. **Given** a hold with 2 t free, **When** 3 t are bought, **Then** the trade is rejected as not
   enough hold space and the hold is unchanged — no partial load (FR-006).
5. **Given** any docked ship, **When** a buy of 0 t or of a negative amount is made, or a buy names a
   commodity not in the list, **Then** the 0 t buy changes nothing, and the negative or unknown
   trade is rejected with a reason and changes nothing (FR-006, FR-008).
6. **Given** a crafted price whose product with the tons asked overflows whole-credit arithmetic,
   **When** the buy is applied, **Then** it is rejected rather than wrapped, and nothing changes
   (FR-009).

---

### User Story 2 - Sell cargo at a station (Priority: P1)

The same player, hold now full, sells a whole number of tons of one commodity at the station's sell
price. The wallet increases by exactly tons × sell price and the hold loses exactly those tons; the
mirror rejections (selling more than held, negative amount, unknown commodity) change nothing.

**Why this priority**: The other half of the maths, required by the ticket's done-when alongside the
buy; without an exact sell the route in story 3 cannot be scored.

**Independent Test**: Run the single test command: headless tests cover the sell maths, selling
exactly the amount held (to zero), selling one ton more than held, and the same negative and
unknown rejections, with rejected sells leaving wallet and hold bit-for-bit unchanged.

**Acceptance Scenarios**:

1. **Given** a docked ship holding 5 t of a commodity at a station whose sell price is 8 credits/t,
   **When** 2 t are sold, **Then** the wallet gains exactly 16 credits and the hold contains 3 t
   (FR-007).
2. **Given** a hold with 3 t of a commodity, **When** 4 t are sold, **Then** the trade is rejected as
   not enough cargo held and nothing changes (FR-007).
3. **Given** a hold with 3 t of a commodity, **When** exactly 3 t are sold, **Then** the hold
   contains 0 t of it and the wallet gained 3 × the sell price (FR-007).
4. **Given** any docked ship, **When** a sell of 0 t is made, **Then** it succeeds and changes
   nothing (FR-008).
5. **Given** a wallet of 0 credits, **When** cargo is sold, **Then** the wallet grows — a wallet of 0
   can still sell; only buying is gated by credits (FR-004, FR-007).

---

### User Story 3 - A profitable run between two stations (Priority: P2)

The bundled data varies prices between stations, so a route exists by design: the player buys a
commodity at station A, undocks, flies to station B (026's docking, 006's autopilot), docks, and
sells for strictly more than the cargo cost. At a single station no round trip can profit — the
buy price strictly exceeds the sell price there — so only spread between stations pays.

**Why this priority**: The feature's reason to exist (SKY-48's loop) and the ticket's on-device
done-when; it needs the buy and sell of stories 1 and 2 first, and the data guarantee is what makes
it a designed outcome rather than a lucky seed.

**Independent Test**: Run the single test command against the data as shipped: every station quotes
every commodity, same-station round trips always lose credits, and at least one profitable
two-station route exists. On device: dock at A, buy, undock, fly to B, dock, sell, and watch the
wallet grow by more than the cargo cost.

**Acceptance Scenarios**:

1. **Given** the bundled data, **When** it is loaded, **Then** every station quotes both prices for
   every commodity in the list, and a station whose buy price does not strictly exceed its sell
   price for some commodity fails loading (FR-002).
2. **Given** the bundled data, **When** the profitable-route check runs, **Then** at least one
   commodity's sell price at one station strictly exceeds its buy price at another (FR-003).
3. **Given** any station and any commodity, **When** 1 t is bought and immediately sold back at the
   same station, **Then** the wallet strictly decreases (FR-002, FR-006, FR-007).
4. **Given** the bundled route from scenario 2, **When** the player buys at A, flies to B and sells,
   **Then** the wallet after the sale strictly exceeds the wallet before the purchase (SC-004).

---

### User Story 4 - The Trade screen over the docked screen (Priority: P2)

A player opens Trade from the docked screen and gets the market: one row per commodity — name, the
station's buy price, the station's sell price, tons held — plus the wallet and the hold's used and
free tons, and a way to pick a whole-ton amount and execute one buy or one sell per action. A
rejected trade shows a message naming the reason, never a silent nothing. The screen works with
VoiceOver and Dynamic Type on both platforms, and closing it returns to the docked screen.

**Why this priority**: The rules are invisible without it — this is the only player-facing surface
of the feature, and its accessibility and string rules are constitutional (Principles IV and
SKY-15), not garnish.

**Independent Test**: Run the single test command for the pure parts (the snapshot's contents, the
intent shapes); on device, open the market on iOS and macOS, trade with VoiceOver on and Dynamic
Type at its largest size, provoke each rejection message, and use the back control.

**Acceptance Scenarios**:

1. **Given** the ship docked and the docked screen open, **When** Trade is chosen, **Then** the
   market screen opens over the surface and lists every commodity with both prices and the tons
   held, and shows the wallet and the hold's used and free tons (FR-013).
2. **Given** the market screen open, **When** the player selects a whole number of tons for one
   commodity and executes a buy or a sell, **Then** exactly one trade is applied and the screen
   reflects the new wallet and hold within the channel's next publish (FR-014, FR-015).
3. **Given** a trade that will be rejected (not enough credits, not enough hold space, not enough
   cargo held), **When** the player executes it, **Then** a message names the reason, taken from the
   String Catalog, and the shown numbers do not change (FR-015).
4. **Given** the market screen open, **When** the player uses its back control, **Then** it closes
   and returns to the docked screen; **When** the ship undocks (Leave), **Then** the market screen
   closes with the docked screen (FR-012).
5. **Given** the market screen with VoiceOver running or Dynamic Type at its largest setting,
   **When** it is read, **Then** every row and control is labelled, the two prices are told apart by
   wording and not by colour, and the layout fits (FR-013, FR-016).

---

### User Story 5 - The frame loop does not pay for the market (Priority: P3)

A developer profiling the game with the market open sees the same frame discipline as before:
trades are applied when intents arrive, never per tick; the simulation tick does not touch the
market; the snapshot publishes under 025's allocation rule; and 011's check 25 still reports zero
allocations per frame on both platforms.

**Why this priority**: A gate rather than a feature (Principle III): nothing in the market is
per-frame work, and the spec must keep it that way rather than assume it.

**Independent Test**: Run the instrumented build on both platforms with the market open and read
011's check-25 report and frame times against the same build with the market closed (SC-005).

**Acceptance Scenarios**:

1. **Given** the market screen open on either platform, **When** 011's check 25 runs, **Then** it
   reports zero allocations per frame, with the publish following 025's rule (outside the counted
   stretch or allocation-free, whichever 025 chose) (FR-018, SC-005).
2. **Given** any number of trades applied, **When** the simulation ticks, **Then** the tick's work
   and results are identical to a state where the same trades had never happened — trade logic runs
   on intents, not per tick (FR-018).

### Edge Cases

- **Exactly enough credits and exactly enough space**: a buy costing the whole wallet succeeds and
  leaves 0 credits; a buy of exactly the free tons succeeds and leaves the hold full. One credit or
  one ton short is rejected. Both boundaries are tested (Principle II).
- **Overflow**: whole-credit arithmetic MUST reject a trade whose cost or proceeds overflow rather
  than wrap (FR-009). The shipped data's prices cannot reach it with a 20 t hold; the rule is
  proved with a crafted price table, per the constitution's numeric-extremes clause.
- **A stale screen**: two buys posted quickly against one published snapshot are both validated
  against the wallet and hold as they stand when each intent is applied — the second that no
  longer fits is rejected; the screen cannot overdraw the wallet or overload the hold no matter how
  fast it taps (FR-010). Intents apply in the order posted: first posted, first applied.
- **Undock racing an intent**: a trade intent that arrives after the ship has undocked changes
  nothing, with a not-docked reason (FR-011); the market screen has closed with the docked screen
  anyway (FR-012).
- **Docked at a planet**: planets carry no prices in the data, so no market exists there — the ship
  is not docked at a station, a trade intent is rejected as not docked (FR-011), and whether the
  docked screen even offers Trade at a planet is 027's plan decision.
- **Two stations with identical prices for a commodity**: allowed — that route simply is not
  profitable; the data as a whole must still contain at least one profitable route (FR-003).
- **A station missing a price, or a price of zero or less**: a data error — loading fails with an
  error naming the problem and no partial market is used, exactly like 022 FR-008 (FR-002).
- **The wallet at 0**: buying anything with a positive price is rejected as not enough credits;
  selling still works and refills the wallet (FR-004, FR-006, FR-007).
- **A commodity sold to zero tons**: the hold records 0 t and the market row shows 0 t held, the
  same convention as 022's overlay lines.

## Requirements *(mandatory)*

### Functional Requirements

**The market's data**

- **FR-001**: Every station MUST have a fixed buy price and a fixed sell price, in whole credits,
  for every commodity in 022's commodity list. The buy price is what the player pays the station
  per ton; the sell price is what the station pays the player per ton. Both MUST be data — read
  once at load from a file bundled in the logic layer's resources, following the pattern of 022's
  `commodities.json` and keyed by the station identity 024's data establishes — so retuning prices
  needs no code change. They MUST be fixed for the whole session; dynamic prices are SKY-69 and
  change nothing here.
- **FR-002**: Loading the market data MUST validate, for every station: both prices present for
  every commodity in the list; every price a positive whole number of credits; and the buy price
  strictly greater than the sell price for the same commodity, so no same-station round trip can
  profit. A file that breaks any of these MUST fail to load with an error naming the problem, and
  no partial market data MAY be used (022 FR-008's pattern).
- **FR-003**: The bundled data MUST contain at least two stations whose prices make at least one
  profitable route possible — the sell price at one station strictly greater than the buy price at
  another for at least one commodity — so trade routes exist by design of the data. This is a
  property of the data as shipped, verified by the tests against it (SC-003), not a load-time rule:
  loading MUST NOT reject a well-formed data set merely because it contains no profitable route
  (FR-002 validates shape, never balance).

**Credits**

- **FR-004**: The player MUST have a wallet: a single whole-credit value in the logic layer, held in
  the simulation state beside the ship (not a property of the ship), with a launch value of 1,000
  credits. Credits MUST change only through trades (buying decreases, selling increases) and MUST
  never be negative. The wallet MUST be a plain value with no rendering, platform or Metal
  dependency, testable headlessly.

**Trading**

- **FR-005**: A trade MUST be one commodity, one direction and one whole-ton amount, applied
  atomically: either the whole amount is traded or nothing changes. There MUST be no partial fills
  and no multi-commodity baskets (Principle V).
- **FR-006**: A buy of N tons of a commodity MUST succeed only when the ship is docked at a
  station, N is not negative, the commodity is in the list, N does not exceed the hold's free
  tons, and N × the station's buy price does not exceed the wallet's credits and does not overflow
  whole-credit arithmetic. On success the wallet MUST decrease by exactly N × buy price and the
  hold MUST gain exactly N tons. Otherwise the trade MUST be rejected with a reason and change
  nothing.
- **FR-007**: A sell of N tons of a commodity MUST succeed only when the ship is docked at a
  station, N is not negative, the commodity is in the list, the hold contains at least N tons of
  it, and N × the station's sell price does not overflow. On success the wallet MUST increase by
  exactly N × sell price and the hold MUST lose exactly N tons. Otherwise the trade MUST be
  rejected with a reason and change nothing.
- **FR-008**: A trade of 0 tons MUST succeed and change nothing, matching 022 FR-006 for the hold.
- **FR-009**: After every accepted or rejected trade these invariants MUST hold: the wallet is
  never negative; no commodity amount is negative; used tons never exceed capacity; and no
  arithmetic has wrapped — an overflowing trade is rejected, never applied (022 FR-007's pattern).
- **FR-010**: A trade MUST be applied against the wallet, the hold and the docked station's prices
  as they stand when the intent is applied — never against a screen's stale copy of them — and the
  hold's own rules (022 FR-004, FR-005) MUST remain the last word. The market MUST add no new hold
  rule.
- **FR-011**: A trade intent that arrives while the ship is not docked at a station MUST be
  rejected with a not-docked reason and change nothing; the prices used are always those of the
  station the ship is docked at.

**The market screen**

- **FR-012**: The market MUST be a management screen over the surface (001 FR-007a), with its
  source in `Sources/SwiftSkyPlatform/Screens/`. It MUST be opened only by the docked screen's
  Trade entry (027), MUST close back to the docked screen with its own back control, and MUST
  close when the ship undocks. It MUST NOT exist as a Metal-drawn surface and MUST NOT be
  reachable while not docked.
- **FR-013**: The screen MUST show, for every commodity in the list: its name (022's data), the
  docked station's buy price, the docked station's sell price, and the tons held; and once for the
  whole screen: the wallet's credits and the hold's used and free tons. The two prices MUST be
  distinguishable without colour alone — their labels say which way the money flows.
- **FR-014**: The player MUST be able to choose a whole number of tons for a commodity row and
  execute exactly one buy or one sell of that one commodity per action.
- **FR-015**: Every rejected trade MUST be shown as a message naming its reason — not enough
  credits, not enough hold space, not enough cargo held, not docked — from the String Catalog
  (SKY-15); a rejection MUST never be a silent no-op. After every accepted trade the screen's
  numbers MUST refresh within the channel's next publish (025's rate).
- **FR-016**: The screen MUST meet the platform UI rules of Principle IV: Dynamic Type, VoiceOver
  labels, sufficient contrast, each platform's input conventions, and no colour-only state. Every
  user-facing string MUST live in the String Catalog (`UserFacingText.swift` +
  `Localizable.xcstrings`), and the rendering layer MUST hold no user-facing wording. Rejection
  reasons cross from the logic layer as values, never as display strings.

**Flow and performance**

- **FR-017**: Market data MUST reach the screen only through 025's channel — a snapshot of the
  wallet, the hold and the docked station's prices, published from the loop at 025's low rate: the
  market's data fields only while the market screen is open, and its open and close transitions
  published on the frame that applies them (025 FR-005 — the closing publish is what removes the
  screen; in the steady closed state nothing is published for the market) — and buy/sell intents
  MUST travel back only as screen intents through the same event queue. Data MUST flow one way (Principle I): the screen MUST
  never mutate the wallet, the hold or any simulation state directly.
- **FR-018**: Trade logic MUST run when an intent is applied, never per tick: the simulation tick
  MUST NOT touch the market, and the market MUST NOT touch the ship's motion, the autopilot or the
  planned path. The snapshot's publish MUST follow 025's allocation rule, and 011's check 25 MUST
  still report zero allocations per frame on both platforms with the market open, with frame
  times within budget (SC-005).

### Key Entities

- **Market prices**: per station, per commodity: a buy price and a sell price in whole credits,
  fixed for the session, loaded and validated once from the bundled data.
- **Player wallet**: the whole-credit value in the simulation state; 1,000 at launch; moved only by
  trades.
- **Trade**: one commodity, one direction (buy or sell), a whole-ton amount; applied atomically
  against the wallet, the hold and the docked station, or rejected with a reason.
- **Trade rejection**: the reason a trade changed nothing — not docked at a station, negative
  amount, unknown commodity, not enough credits, not enough hold space, not enough cargo held,
  and arithmetic that would overflow, rejected rather than wrapped (FR-009) — carried as a value
  across the layer boundary and worded only in the screen.
- **Market snapshot**: the published view of the wallet, the hold and the docked station's prices
  (025's snapshot for this screen).
- **Trade intents**: the buy and sell intents posted back through 025's channel.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The project's single test command passes, headlessly with no GPU and no running app:
  the buy and sell maths (exact wallet and hold changes), the boundary cases (a buy costing exactly
  the wallet, a buy of exactly the free space, a sell of exactly the amount held), every rejection
  case (not enough credits, full hold, more than held, negative, unknown, not docked, overflow),
  the 0-ton trade and the invariants over sequences of accepted and rejected trades.
- **SC-002**: After any sequence of trades, accepted and rejected, the wallet is never negative,
  the hold's 022 invariants hold, and every rejected trade left the wallet and hold bit-for-bit
  unchanged (checked by tests over generated sequences).
- **SC-003**: The bundled data loads with every station quoting both prices for every commodity,
  every same-station round trip loses credits, and at least one profitable two-station route
  exists — verified by tests against the data as shipped, so the done-when route cannot be broken
  by a data edit that fails to load.
- **SC-004**: On iOS and macOS, one full trade run works: dock at station A, buy cargo, undock, fly
  to station B, dock, sell for strictly more credits than the cargo cost; the market screen is
  operable with VoiceOver and at Dynamic Type's largest size, and every provoked rejection shows
  its named message.
- **SC-005**: 011's check 25 reports zero allocations per frame on both platforms with the market
  screen open, and frame times stay within budget, measured with the instrumented build under the
  same conditions as the market-free baseline.
- **SC-006**: The ship's motion, autopilot and planned-path tests pass unchanged, and the hold's
  022 tests pass unchanged: the market has added no rule to either.

## Assumptions

- Whole tons and whole credits only — no fractions of either (022's precedent; the launch hold is
  20 t and the launch wallet 1,000 credits).
- The wallet lives on the simulation state, not the ship; the hold stays on the ship (022), and the
  market adds no new hold rule — it calls the hold's existing add and remove.
- Every station trades every commodity at fixed prices; per-station availability, stock levels and
  dynamic prices are SKY-69's and later.
- The same-station spread (buy price strictly above sell price) and the profitable-route guarantee
  are properties of the bundled data, enforced at load; the actual price numbers are this feature's
  to tune and are data, not code.
- The market data ships in the logic layer's bundled resources; whether it is its own file or a
  section of 024's system data is a plan decision, and either way loading is headless and validated
  identically.
- The market screen closes with the docked screen on undock; a trade intent that outlives its
  docking is rejected as not docked and changes nothing.
- Whether the simulation keeps running or pauses with a screen open is 027's plan's decision and
  carries to the market unchanged; trades apply to intents whether or not ticks advance.
- No basket trades, no per-row max buttons, no price history or trend display — YAGNI; SKY-69 may
  want them and can add them then.
- The wallet and hold are not persisted by this feature; save and load is SKY-57.
- User-facing strings are English only at this stage (SKY-15), all in the String Catalog, none in
  the rendering layer.
