# Round 5 • Can the company survive the revolution?

This is a standalone daily economic model. It applies no changes to the playable game. Each scenario replays the same 1,000 seeds with four companies per world, 400 appearances per strategy and a 45-day cutoff. Random draws are keyed to events. A scenario comparison is paired, not a new set of independent players.

## Reproduce

```sh
cd ~/Downloads/settlement-defender-game/banana-company/docs/balance
set -o pipefail
clang++ -std=c++17 -Wall -O3 campaign.cpp -o /tmp/bc5
/tmp/bc5 1000 round5 | python3 round5.py
```

To inspect one scenario without replacing the summaries, run `/tmp/bc5 1 round5 growth`. The executable emits per-company snapshots on Days 30 and 45.

- **round5_races.csv** shows the first declaration and first successful overthrow per world. By30, by35 and by45 are cumulative percentages of worlds with a winner. All firms continue independently through Day 45 for retry analysis. Pending attempts have not yet resolved. Failure rates use completed attempts, including attempts after another company wins.
- **round5_gates.csv** shows percentages of companies ever encountering each event through the snapshot date. The columns marks27, money27 and category gaps always refer to Day 27. Money27 includes companies that already committed the stake. A gap means fewer than three achievements in that category. Total offers, competitive offers, expirations and penalties are counts, not percentages. Median income is the five-day operating profit average.
- **round5_strategies.csv** reports first place as a percentage of appearances, splitting ties. Policies bundle several choices and share the same planner. Differences of a few points merit caution.

## What changed from Round 4

The baseline uses hubGrowth with a $100k, 3,000-crate liner, four days to Liverpool and the fresh-cargo buying rule. The prior model's possible finish assumed automatic success. This model requires a successful simulated attempt.

1. **Sales.** A separate distributor board starts with one tender on Day 3 and rises to four on Day 20. Offers expire that evening. Firms bid against one another using forecast staples, available boats and reputation. Lowest price wins with reputation breaking ties. A five-day buyer returns every fifth day starting Day 14. Missed loads cost 10% of invoice and reduce reputation. Only fully honored agreements count as competitive wins. Ordinary spot sales still use shared dated city demand and the port handoff algorithm, with a 10% chance of an unavailable city/tier on a delivery day after Day 6. Spot orders do not all have individual negotiated deadlines.
2. **Resources.** Companies start with 30 wood, 15 metal and 10 stone. Temporary logging and mining compete with farm labor. Material bundles cost $200. Housing, parks, towers, research, refrigeration, storage, selected vehicles and island tracks require resources. Costs are trial assumptions. No manual construction or terrain simulation.
3. **Transport.** A planner considers pairing two existing sites sharing a corridor if one vehicle can handle both outputs with up to 30% detour. The second crew can work elsewhere and their vehicles are parked. Spare-room pickups still operate. It does not globally optimize an entire network or sell redundant vehicles. The dedicated comparison disables planned pairing but retains opportunistic pickups.
4. **Solvency.** Payroll and maintenance debit cash. Negative balances reduce happiness and undermine loyalty. Three consecutive distressed days trigger insolvency and pause remote output. Recovery includes paid-in-time exploration and limited liquidation at a loss. This is recoverable insolvency, not permanent elimination. Housing and recreation affect retention and yields. The crisis test removes $5,000 on Day 8 from every company.
5. **Government.** Attention rises with partnerships, railway construction, knockouts and sales. It increases raid risk, erodes loyalty and affects the palace battle. A failed defense can destroy a tower, interrupt collections, damage production and cost inventory. Repairs require cash and materials. Companies can intervene to preserve alliances.
6. **Victory.** The basic test requires 20 of 25 achievements with three per category. The revised economic goals are 30 shipments, ten competitive agreements, $1M cumulative profit, a liner and a $100k day. Agriculture includes 25,000 crates. At $5M valuation and $500k cash the company commits its stake. Three days later a probability based on guards, towers, attention and happiness resolves the attempt. A loss consumes the stake, then the firm must wait three days and qualify again. Marks persist. First declaration is not victory.
7. **Rivals.** Each company responds to the revenue leader, failed orders, waste and military pressure by changing staffing goals, reserves, bids and crop mix. They use simple rules with public sales information. They do not learn across games.
8. **Time.** A 16-hour discretionary daily budget constrains exploration, combat, bidding, recruitment, construction and management. Routine operations are automated. Action costs model tradeoffs, not measured playtime. No movement, combat skill or actual play hours are simulated.

## Experiment key

Full is the revised baseline. Industry asks for 24/30 while keeping the original five category minimums. Mandatory also requires three industrial achievements. Industry metrics cover three trucks, cold storage for 1,000, moving freight by rail, four active rail sites and financing two US links. Credit, credit3 and credit4 allow up to two, three or four industrial marks toward 20. CreditCash additionally tests $400k. Eighteen lowers the total to 18. FreeMaterials, unlimited, noPressure, noWelfare, static, dedicated and noFailure remove or relax their named systems. Light gives 20 hours. Stress gives 12 with harder combat. Crisis is the forced cash loss.

Staples raises staple spot prices by 50% and the recurring ceiling from $40 to $50. Goals tests $750k cumulative and $75k best day. Income gives all spot prices a 20% lift. Growth combines two optional industrial credits, the lower profit marks, 35% higher staple prices and a $50 recurring ceiling. Growth15/25/35 multiply all those spot prices further by the named percentage. GrowthMoreBulk uses a 65% staple lift instead of 35%. GrowthIndustry requires 24 marks. GrowthCrisis adds the loss.

Reliable adds a minimum estimated daily staple yield of 85% of the recurring quota and up to four dollars of bid preference for dependable supply. Reliable2 raises the recurring ceiling to $65. Reliable3 sets the staple lift to 50%. Reliable4 raises the daily quota from 900 to 1,000. ReliableGoals keeps the original $1M and $100k marks. ReliableCrisis adds the Day 8 loss. These are independent variations of reliable.

## Findings from the 34 scenarios

| Rules | First declaration, median | First win, median | Win by Day 30 | Win by Day 35 |
|---|---:|---:|---:|---:|
| Full | 30 | 33 | 4.2% | 87.1% |
| Mandatory industrial minimum | 30 | 34 | 2.6% | 63.8% |
| Growth | 26 | 30 | 67.7% | 99.1% |
| Reliable | 26 | 30 | 66.8% | 98.8% |
| Reliable with $65 ceiling | 26 | 29 | 73.6% | 99.3% |
| Reliable with forced $5,000 loss | 27 | 30 | 59.4% | 98.5% |

Start playtesting with reliable. In 813 worlds another firm declared within two days of the first, including same-day announcements. In 241 worlds nobody in the first wave won on the first attempt. In 226 worlds a later declarer took the win without any first-wave co-winner. There were 169 tied first finishes. These are counts in close, openingLoss, upsets and ties, respectively. There is no single-winner tie rule or active interference with a rival's palace fight. Daily time steps can amplify ties.

Treat the following as open design issues. Saver won 38.85% of appearances while luxury won 12.38%. Almost all tenders attracted competition. Normal conditions produced little retention pressure. The forced loss raised the share losing workers by Day 30 from 0.12% to 17.62%, yet all companies reaching the three-day insolvency threshold had recorded a recovery by then. Recovery income follows a generous formula. In the matched full and dedicated runs average Day 30 drivers differed by only 0.11. Existing route pairing alone is weak evidence for the value of network optimization. No claim about real human playtime follows from these results.
