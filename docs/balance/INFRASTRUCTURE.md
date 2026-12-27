# Round 3 • Village freight and American rail

A design experiment in the standalone simulator. Run from Terminal with the Mac command line tools installed.

```sh
cd ~/Downloads/settlement-defender-game/banana-company/docs/balance
set -o pipefail
python3 roads.py > roads.h
clang++ -std=c++17 -O3 -Wall campaign.cpp -o /tmp/bcsim3
/tmp/bcsim3 1000 round3 | python3 round3.py
```

The four CSV files report race timing, transport, US markets and policy outcomes. Every case reuses the same 1,000 worlds of four firms for 45 days. A possible victory is the first qualification plus three days assuming success. Companies continue operating after eligibility. The same $5M valuation, $500k stake, 75× earnings, achievement checks and staff40 rules apply throughout.

## Collection

The existing dirt cart benchmark is six hours less 15 minutes per farmer level. For testing I set a standard one-way road length of 600 m. Divide that cycle by vehicle speed and multiply by one-way distance / 600. Level 8 carts complete four-hour round trips on that route. Values below use a level 4 driver.

| Vehicle | Cost | Daily upkeep before wages | Load | Relative speed | Complete cycle |
|---|---:|---:|---:|---:|---:|
| Pack donkey | $50 | $1 | 4 | 0.75 | 6 h 40 min |
| Small cart | $150 | $1 | 12 | 1 | 5 h |
| Large cart | $500 | $3 | 24 | 1 | 5 h |
| Truck | $3,000 | $8 | 60 | 2.5 | 2 h |
| Train | $25k + $5k per car + $12/m | $20 + $3 per car | 150 per car, 1–4 cars | 10 | 30 min |

Each vehicle or train takes one farmer from the workforce and pays their wage once. The 16 contested sites use shortest connected distances on the republic map, scaled to 1,200 m. The opening fishing partner uses 160 m. These are schematic road distances. Time accrues in whole round trips with fractional progress carried between days. Vehicles of one type on a route are synchronized. Four harvests inform car sizing. A new rail line replaces road vehicles on the route. Retired equipment gets no resale. Firms buy with cash, keep an operating buffer, and may invest based on expected losses, demand and their saving policy.

Each loaded trip risks losing its load to government ambush. Base chance is 6% at 600 m before guard adjustments, multiplied by 0.65 for trucks or 0.08 for trains. A loss reduces loyalty. The simulator models no manual rescue. Freight shares use total potential remote output as denominator. Waiting means uncollected by transport. Stolen means loaded but lost. Successful arrivals are counted before headquarters storage and fleet limits. The model batches daily fruit, with no local aging queue or physical pathfinding. Checks cover route quantities, available labor, inventory, holds, market limits, ownership and toll transfers.

## American markets

| New link | Standard cost | Additional shared daily demand |
|---|---:|---:|
| New Orleans → Memphis | $50k | 550 |
| Memphis → St. Louis | $100k | 800 |
| St. Louis → Chicago | $250k | 1,500 |
| New York → Philadelphia | $75k | 650 |
| Philadelphia → Pittsburgh | $100k | 800 |

A segment opens the day after payment. Each upstream segment must be open first. Any company can extend a shared route. Each user pays the owner $2 per crate per foreign segment on delivery. Prices are fixed in each scenario. Owners cannot collect from themselves. The private case disallows use of another firm's tracks. Standard inland deliveries take an extra day and occupy a dedicated sailing. Handoff cases combine orders by gateway, release the ship at port, then pay for inland cargo one day later. The boat's delivery and achievement counters still record port arrival. Inland orders, payments and fees are tracked separately. Inland demand is never automatic. Domestic lines are dedicated to individual plantations.

## Reading the cases

The standard case tests the proposed costs. Carts disables trucks and rail. Road removes island rail. NoUS removes the US network. Safe removes ambushes. Slow cuts train speed to 3×. SlowTrucks tests 1.5×. CheapUS and cheapRail halve respective construction costs including rolling stock for domestic rail. Premium raises inland prices 50%. Package combines both half costs and premium rates. Handoff tests port consolidation alone. Hub combines package and handoff. NoUS and NoTrain suffixes isolate each network, and hubPrice removes the price premium.

HubToll raises tolls to $8 per foreign segment. HubGrant adds a 75% US construction subsidy relative to the original prices instead of 50%. HubGrowth also raises the coastal market scaling parameter from 15,000 to 20,000. Actual coastal demand is this parameter times 5,750 / 10,900. Inland and distributor volumes remain separate.

Use seat0first to compare changes to just one company's investment rules. Save or hold avoids both networks as an owner. Rail or rush prioritizes both. Train prioritizes island rail only and US prioritizes American construction only. Three rivals retain their usual policies. Other comparisons change the rules for everyone. First45 is the percentage of appearances winning by Day 45 with split tie credit. CSV percentages for markets refer to worlds. Transport percentages for owners, users and liners refer to companies. Costs and prices are hypotheses, not game changes.

## Results • 41 matched scenarios

| Case | Median possible victory | By Day 30 | Island rail builders by Day 30 | Chicago open by Day 30 |
|---|---:|---:|---:|---:|
| Standard | 37 | 1.7% | 15.2% | 0% |
| Hub | 33 | 1.4% | 39.6% | 59.0% |
| HubGrant | 32 | 20.9% | 40.3% | 99.8% |
| HubGrowth | 30 | 60.7% | 48.9% | 100% |

HubGrowth restores pacing but removes uncertainty about US expansion. It also leaves only 5.5% of firms buying liners by Day 30. With only seat zero changing plans in that environment, US investment won 28.35%, saving won 26.87%, aggressive investment in both networks won 20.80%, and island rail alone won 20.47%. The 1.48-point difference between American construction and saving is small over 1,000 appearances each. These figures describe the modeled policies, not a guarantee that a purchase increases win probability.

The standard 3× and 10× train cases gave identical aggregate race outcomes. Four daily harvests and plentiful truck capacity limit the usefulness of speed. Test consolidating several villages onto one train before increasing capacity. A longer train can carry 600 per trip versus a cart's 24, but needs enough waiting fruit to fill those cars. To retain meaningful choices, next compare partial US construction support, less automatic route purchases and stronger liner opportunities. No economic settings have been applied to the playable project.

## Round 4 • Liner decisions and collection circuits

From the same directory, run roads.py and recompile as above, then use the following command.

```sh
/tmp/bcsim3 1000 round4 | python3 round4.py
```

The original case reproduces hubGrowth. The other cases enable multi-stop pickups. These runs use the same 1,000 seeds per case. The first company changes its purchase policy only in the seek and avoid cases. All companies face the listed ship price, speed and hold for that case. Compare matched seek and avoid policies at identical ship specs. A possible finish still assumes three days after eligibility without defeat.

The first results file, round4.csv, gives company percentages through Day 30. Seek and avoid rows report only the focal company. SeatFirst45 is its share of first finishes by Day 45, with ties split. By30 and medianFinish refer to the earliest potential victory across the four competitors. CashButStopped measures nonbuyers who had enough cash plus reserve, production potential of 1,000 or more, and the fleet capacity stop at least once. It does not guarantee a berth was free that day. Average loads include all routes and all departures, even if still at sea. PaidLiverpool counts companies completing at least one Liverpool voyage.

- Multi retains the 4,000-crate investment cutoff. Price changes only price. Hold raises capacity to 4,500. Fast changes liner voyage duration from 70% to 50% of base rounded to days, making Liverpool four days instead of six. Five uses 62.5%. Numbers in labels denote price in thousands of dollars, default $100k.
- Seek prioritizes a first liner from Day 17 with funds, sufficient production potential and a replaceable berth. Avoid bans that purchase. Offer allows an exception to the fleet cutoff for 1,000 stored crates with cooling on Days 17–25. Fresh instead requires 65% of a hold in stored fruit meeting the four-day freshness threshold, five days of current upkeep remaining, and time to arrive by Day 27. These are extra buying opportunities. Ordinary purchases remain available. A buyer has no advance guarantee of winning Liverpool demand.
- In round4_routes.csv each vehicle's trips count only multi-stop journeys. Crates at extra stops count before robbery. Farthest routes dispatch first within each class, starting with trains. A vehicle picks up at its assigned farm and uses spare room at other connected partner stops if time allows. It takes the smallest added distance first. Roads use shortest paths. Trains use shared trunks of the company's HQ-to-site track paths, skipping unconnected stops. Routes returning through HQ start a new trip. The fishing partner is a standalone spur. Each collection debits the common queue exactly once. Travel time and risk include detours. Partial travel budgets carry across days.
- Purchases remain per site, including a locomotive per rail investment. This tests stop sharing with spare capacity, not savings from replacing several dedicated vehicles with one scheduled circuit. Daily batches rarely leave room on a four-crate donkey. A two-stop test checks that all five vehicle types can collect two crates per stop and that trains skip unconnected villages.
