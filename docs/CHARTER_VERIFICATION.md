# Verification record

## Defense and logistics update

The 31 active suites and the separate Missing Shift scenario ran headlessly with Godot 4.7.2 on macOS. Checks used isolated project and save copies. Selected suites were rerun as issues were corrected.

- The opening goes from $1,000 through the $100 settlement purchase to a built 80-crate warehouse, a staffed donkey cart and 20 crates shipped together. The voyage survives a reload and pays $125 gross once at the close.
- Sixteen trees produced 64 physical crates over four six-hour cycles. At eight active farmer levels the interval is 280 minutes. A quarter-hour projection crossing the bloom by five minutes leaves 275 minutes until the next harvest.
- Tests cover a full dock landing, a multi-wave road attack, one or two smaller incidents each week, the first two village waves, a rescued mine crew and a contested partnership. Some encounters use staged quest states and scripted knockouts.
- Three unopposed simulations with seeds 1906, 236690 and 24680 ended on Days 118, 113 and 104. El Dorado won all three. This sample warrants more playtesting of rival balance.
- Headless tests check controls, state and layout. They cannot judge the feel of a full campaign or the appearance of every building in live play.

## Previous verification before the daily rebalance

All **31 active suites passed** on Godot 4.7.2 for macOS. The final run used two isolated projects, followed by a separate run for the new inland test and the expanded farm test. The same farm suite counts once. No gameplay files changed between these runs. The Godot importer in isolated directories can log a missing snapshot folder. Headless startup can also log a macOS certificate lookup failure. No active test emitted a GDScript error.

## What was measured

* The opening test’s four crates sailed together and returned exactly 960 game minutes later. A save at sea produced the same $25 gross receipt and closing balance. The scripted payment occurred on Day 3 at 00:14.
* An order short 20 crates with 80 available stayed behind the earlier commitment. A 320-crate load needed the added storage and both ships to be present together. The Chicago test reserved one delivery, released the ship at New Orleans, and paid a single $160 foreign rail toll on receipt one day later.
* A specialist’s 1% share on a $2,000 multi-hull payment was $20. Sealed bids survived reload, including a tied draw and six binding wins with two orders outside the planning queue.
* A scripted jungle interception used six firearm hits. Its four crates were delivered exactly once after the hour of travel. Night and garrison checks exercise encounter timing with scripted outcomes.
* Controlled 21-day farms at 72 hours of freshness produced the following results. Both use the same simple order-selection rule.

| Trees | Packed | Paid orders | Misses | Spoiled | Gross | Lowest cash | Final cash |
|---|---:|---:|---:|---:|---:|---:|---:|
| 4 | 328 | 20 | 0 | 0 | $2,305 | $7,592 | $8,142 |
| 12 | 1,210 | 20 | 0 | 114 | $6,865 | $6,555 | $11,598 |

In the 12-tree comparison, shortening shelf life to 48 hours raised spoiled stock from 114 to 174 without increasing payments. That supported keeping 72 hours. The 150-day tests with politics excluded recorded 108–302 completed shipments per rival, with 5–13 misses each. These figures are simulation outputs.

The final unattended political runs shared a starting roster and sampled every two hours. A different initial roster gave wins on days 151–156 in a previous pass. Human play duration, raids and assistance to villages will change the result.

| Market seed | Challenge day | Victory day | Winner |
|---|---:|---:|---|
| 1906 | 151 | 158 | El Dorado |
| 236690 | 153 | 160 | Imperial Fruit |
| 24680 | 152 | 159 | Imperial Fruit |

## Active suites

- `bahia`
- `charter_auctions`
- `charter_briefing`
- `charter_envoys`
- `charter_farm`
- `charter_forecast`
- `charter_interception`
- `charter_opening`
- `charter_recruiting`
- `charter_revolution`
- `charter_rivals`
- `charter_rollover`
- `charter_trade`
- `charter_voyages`
- `charter_workforce`
- `combat`
- `frontier`
- `game_save`
- `gamepad`
- `hybrid_freight`
- `industrial_access`
- `industrial_build`
- `industrial_councils`
- `industrial_defense`
- `industrial_defense_routes`
- `industrial_design`
- `industrial_inland`
- `industrial_journal`
- `management`
- `movement`
- `worker_motion`

## Older regression suite

The original exploration baseline passed 39 of 47 suites. The management reference passed 47 of 47. A separate mid-integration run of the 47 historical exploration suites failed 36. Many assert superseded contracts, departure times, staff, prices or victory dates. Some fixtures access fields that are absent after a prerequisite fails. The active suite tests those features under the new rules. It does not establish compatibility with every original case.

The affected management, build, journal, station-access and inland suites passed in the final checks. The remaining older failures have not all been diagnosed or retested. The full historical runner was not repeated after the final corrections. Day, siege and coastal control checks outside the 47 also failed on the original and hybrid snapshots. Keep the archived projects for comparisons.

[Scope, save policy and remaining limits](CHARTER.md)
