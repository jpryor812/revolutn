# Banana Company campaign simulation

This standalone design test runs four automated firms for 45 days. No Godot project or saves are loaded. Reproduce from Terminal on a Mac with the command line tools installed.

```sh
cd ~/Downloads/settlement-defender-game/banana-company/docs/balance
clang++ -std=c++17 -O3 -Wall campaign.cpp -o /tmp/bcsim
set -o pipefail
/tmp/bcsim 1000 | python3 report.py
```

For one readable sample use `/tmp/bcsim 1 mixedSave > /tmp/one-world.csv`. The full report overwrites the three summary CSVs. Each scenario uses the same 1,000 seeded worlds with different rules. Each policy appears 400 times per scenario. Random draws are keyed to world, day, firm and event. These are matched comparisons, not independent playtests across scenarios.

## How to read the results

- **races.csv** shows the percentage of worlds where at least one company could finish by each day. The first eligible firm needs 20 permanent achievements with at least three per category, enough cash to fund the attempt, and enough value on the same day. Add three days for the revolution assuming success. The median includes unfinished worlds. Individual30 is the share of all companies qualifying by Day 27, even if beaten.
- **strategies.csv** measures how often a policy finishes first by Day 45 when present. Ties split credit. A neutral benchmark is 25% when every race finishes. Eligibility, achievement readiness and financial medians are Day 27 snapshots or cumulative eligibility through that day.
- **day27.csv** shows medians across firms, separate percentages passing each gate, and cumulative production losses. Blocked includes both transport and full storage as a share of potential output. Expired is a share of harvested output. Negative cash denotes at least one end-of-day shortfall.
- Valuation equals cash plus recorded investment plus the multiple times average daily operating profit over the window. Zero multiple tests a simplified asset-only rule. The stake is included once in cash. Loot adds to cash but never to operating income. All paths run to Day 45 without deducting the stake, so different gates can be scored against identical histories. No failed revolutions, capital recovery or palace combat are simulated.

## Assumptions under test

Each firm starts with $100, six people, four home trees, one fishing partner and a free schooner. Sixteen more sites are contested. Each partner earns 3% of gross shipments. A farm starts with one crate per tree per six hours, with trial upgrades to 2, 3, 5 and 10. Home farmers count as level three. A route has a dedicated farmer, a 24-crate vehicle and a six-hour cycle reduced by 15 minutes per driver level. Storage starts at 16 crates and two days. Cooling extends shelf life to four and six days. Incoming harvest can fill departing boats first. Goods use oldest eligible stock. Assertions check conservation, order size, fleet, hold, demand and storage limits.

Ships cost $350, $1,500, $25,000 and $200,000 with daily fees of $3, $20, $200 and $1,000. Capacity is 50, 250, 1,000 and 3,000. Cities share demand across firms on arrival day. Coastal demand starts at 5,750/10,900 of the scenario total. Inland access opens on Day 18. Tier shares are 40/30/15/9/4/2 percent. Prices range from $8–15, $15–25, $30–50, $60–100, $125–200 and $250–400. The last two tiers cap each order at 500. Each available ship picks the best gross per voyage day in randomized daily company order. A mixed load can take one order per tier to the same port.

### Scenario keys

Base uses 15,000 crates of global daily demand after inland expansion and one order per sailing. Low and high use 10,900 and 20,000. Coast omits inland routes. Pooled permits mixed cargo. PoolHigh combines pooling and higher demand. Ships50 halves prices and fees. Farm50 halves yield upgrade costs. Loss removes one partner on Day 20. Tax takes an extra 20% on Days 20–24. Spoil destroys about 30% of stored inventory on Day 20. NoLoot removes cash finds. Rookie and expert adjust combat and partnership probabilities.

Save stops fleet purchases once capacity reaches 4,000 with at least a freighter. MixedSave adds pooling. EarlySave and earlyPool stop at 2,000. OldFleet uses mixedSave with the earlier expensive ship schedule. Bulk25 and bulk50 add 25% or 50% for either staple in loads of at least 100 of that tier, on top of mixedSave. Delay increases research requirements after three unlocks by 50%. Both combines delay and bulk25.

### Limits

This estimates economic pacing. It cannot establish real play hours or actual win rates. Policies bundle multiple choices. The bulk policy also researches slowly. Every firm has the same daily planning logic and perfect access to available orders. The model abstracts combat, loyalty, research, recruitment and staffing. Competitive wins are sampled tags on shipments, not a live auction. No salesperson gates, port financing costs, explicit rail journeys, round-trip sailing after delivery, local warehouse buffers, manual harvest travel or bankruptcy. Negative balances can recover. Asset values omit inventory and resale, and use an approximate haircut on partner loss. Farm output is divided by policy across unlocked tiers without replanting cost. Achievement counters use simplified proxies, including positive cash for happiness. See campaign.cpp for all constants. Validate with in-engine telemetry before committing to prices.

## First calibration run

23 scenarios × 1,000 seeds × four companies × 45 days. Each history was evaluated under 16 financial rules. All inventory and shipment assertions passed.

Using the $5M threshold, $500k stake and 90 times five-day average operating profit in addition to recorded assets and cash:

| Scenario | Median earliest possible finish | Worlds by Day 30 | Firms eligible by Day 27 |
|---|---:|---:|---:|
| Base | 37 | 0% | 0% |
| High demand alone | 33 | 6% | 1.52% |
| Mixed cargo | 31 | 31.6% | 8.2% |
| Mixed cargo and fleet restraint | 29 | 90.4% | 34.4% |
| Same plus 25% bulk bonus and 50% longer later research | 29 | 88.8% | 34.7% |
| Mixed cargo and high demand | 29 | 76.2% | 26% |

The most important risk is a hollow choice between saving and buying a liner. With mixed cargo and fleet restraint only 1.2% had bought one by Day 27. High demand and mixed cargo raised that to 88.22%, but the botany policy took first in 74.83% of appearances. A higher volume of staple orders specifically, with guaranteed recurring loads on long routes, is worth testing before expanding every market.

In mixedSave, an asset-only $5M gate never cleared by Day 45. Multiplying five-day profit by 60, 75 and 90 gave Day 30 finish rates of 78.6%, 89.2% and 90.4%. At 90 times, doubling both financial gates pushed the median finish to Day 39. The chosen multiple is a game pacing parameter. Any decision to count earnings changes the asset-only design.


## Second calibration run

Run from the same directory after compiling campaign.cpp as above.

```sh
set -o pipefail
/tmp/bcsim 1000 round2 | python3 round2.py
```

The second pass uses the same seeds, mixedSave baseline and $5M / $500k gates with a 75× five-day earnings multiple throughout. The two new files are round2.csv and round2_strategies.csv. The by30 column measures worlds, eligible27 measures firms, and first45 splits ties across competing policies. Liner ownership, contract activity, cash, spoilage and earnings are measured through Day 27. Express counts departures, including voyages still awaiting payment. First place uses the entire 45-day horizon.

- Bulk20/25/30 add one shared distributor starting Day 14. The ready firm holding the most staples with an idle freighter books five consecutive shipments of 900 crates each, paid the following day at the named dollar rate. A missed load costs 10% of that day's invoice. This adds 900 units of worldwide demand rather than reallocating port demand. It models guaranteed awards, not bids. High rates are intentional stress tests above spot prices.
- Labs grants full research credit on the first nine daily points, then one per three additional points rounded down. Combined adds bulk25. Buy200 and buy100 override the normal fleet spending cap to attempt a liner at $200k or $100k once the company has a freighter, 3,000 capacity and the funds from Day 17. Express adds $100k per Liverpool delivery of at least 1,000 crates. Price100/150 test prices alone with the normal purchase rule.
- Wholesale30/35/40 combine the indicated distributor price, nine-point threshold, $100k liner and $100k Liverpool fee. Natural200 raises the price to $200k and natural125 instead raises the fee to $125k. Solo200, solo100 and solo125 change just the first seat's buying behavior relative to natural200, wholesale35 and natural125 respectively. Compare seat0First within those matched pairs. Other firms can still buy normally. Purchases follow capacity rules, not profit optimization.
- Staff reduces the recruiter policy's daily population growth chance from 96% to 85% and specialist contest multiplier from 1.6 to 1.25, relative to wholesale35. Lab10/11 move the staff threshold to ten or eleven. Staff40 uses $40 with the nine-point threshold. These are policy advantages in the simulator, not existing character stats.

## Third calibration run

See [Infrastructure simulation](INFRASTRUCTURE.md) for vehicle timings, ambushes, railroad financing, US market access and matched results.

## Fifth calibration run

See [Campaign pressure and revolution outcomes](ROUND5.md) for setup, results, assumptions and remaining design gaps.
