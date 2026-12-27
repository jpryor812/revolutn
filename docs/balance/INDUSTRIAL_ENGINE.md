# Industrial campaign checks in Godot

Ten seeded league campaigns produced a median declaration on Day 32 and a first victory on Day 35. All three rivals won at least once. This is a small, accelerated test with an inactive founder. It measures how the league behaves without player bidding or interference. It cannot establish human playtime, difficulty against an active player, or long-run win probabilities.

## Comparison with Round 5

| Run | Median declaration | Median victory | Win by Day 30 | Win by Day 35 |
|---|---:|---:|---:|---:|
| [Round 5 reliable simulator](ROUND5.md) | 26 | 30 | 66.8% | 98.8% |
| First Godot sample, 10 seeds | 31 | 34 | 0/10 | 9/10 |
| Revised Godot sample, same seeds | 32 | 35 | 0/10 | 8/10 |

The simulator has four active strategies, daily decisions, modeled combat, probabilistic attempts and an abstract action budget. The game runs three daily rival businesses with individual cargo lots, dated orders, ship availability, shared markets and a 72-hour challenge window. This fixture advances the real company clock in two-hour increments and never opposes a challenger. All ten first attempts succeeded. No bailout money, preselected winner or forced orders were supplied. A separate full-scene victory regression exercises an intercepted attempt and cooldown.

## Why qualification takes longer

On Day 26 in the revised sample, 11 of the 30 rival observations had 20 qualifying marks. None had three military marks, only six had three economic marks and three had reached the valuation threshold. All 30 held less than $500,000 cash. Spending on cold storage, vehicles and liners ties up cash while the five-day profit average catches up. The lag includes production, staff and defense constraints.

The first sample produced eight Paradise wins, two Imperial wins and no El Dorado wins. A two-person hiring decision had cost the same as hiring one. Researchers and guards could also count toward field staffing, and a firm's index determined which days its guards could start an expedition. Revised hiring pays per worker, assigns distinct labor to sales, driving, protection, research and fields, and lets a prepared patrol leave with a two-day regrouping interval. Profitable firms can expand staffing earlier. El Dorado assigns up to six botanists while it has research left. Financing multiple American segments now requires a stronger sales day. The revised fixture settles rival operations at 10 am after midnight specialist and village decisions. The first sample settled both at midnight. These changes preserve the financial and achievement gates. Because the timing and staffing changes were tested together, their individual effects remain uncertain.

| Revised strategy | Wins | Median first liner | Median cash on Day 26 | Median five-day operating profit per day at finish | Missed competitive agreements, total |
|---|---:|---:|---:|---:|---:|
| Imperial Fruit, military expansion | 3 | 26.5 | $93,192 | $56,458 | 6 |
| El Dorado, premium exports | 3 | 23 | $147,324 | $57,604 | 2 |
| Paradise Produce, workforce growth | 4 | 25.5 | $144,185 | $75,663 | 5 |

All ten campaigns ended with four financed American links. The fifth did not open automatically. The shared order book also matters before the inland network opens. A previous single-variety strategy filled storage with fruit for saturated customers. The current approach plants dedicated varieties separately, checks remaining market capacity for general plots and rotates which rival acts first. The saturation counter counts route checks with exhausted quotas. Multiple vessels may inspect the same customer, so this counter cannot measure distinct lost sales.

## Winning companies by seed

Liner, value and marks are the first sampled days with a liner, a $5M valuation and full achievement eligibility respectively. Cash is measured at victory, after the $500k stake and subsequent operations. Waste counts units removed from rival storage after losing export eligibility. Misses are failed signed tenders.

| Seed | Winner | Declared | Won | Liner | Value | Marks | Cash | Allies | Misses | Waste |
|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1910 | Imperial | 32 | 35 | 27 | 31 | 29 | $302,639 | 6 | 0 | 5,106 |
| 1923 | Imperial | 32 | 35 | 26 | 31 | 31 | $202,575 | 7 | 0 | 5,984 |
| 1946 | El Dorado | 32 | 35 | 23 | 32 | 32 | $200,741 | 6 | 0 | 5,859 |
| 1959 | El Dorado | 32 | 35 | 22 | 27 | 32 | $344,750 | 7 | 0 | 7,087 |
| 1975 | El Dorado | 33 | 36 | 23 | 32 | 32 | $203,979 | 6 | 0 | 7,510 |
| 1881 | Paradise | 32 | 35 | 24 | 31 | 32 | $300,953 | 7 | 0 | 7,868 |
| 1894 | Paradise | 32 | 35 | 23 | 29 | 32 | $330,565 | 7 | 1 | 6,944 |
| 1906 | Paradise | 33 | 36 | 26 | 33 | 32 | $231,135 | 6 | 1 | 9,856 |
| 1938 | Imperial | 30 | 33 | 26 | 29 | 28 | $261,938 | 6 | 0 | 2,570 |
| 1968 | Paradise | 32 | 35 | 26 | 26 | 32 | $647,622 | 7 | 0 | 5,288 |

## Headless cargo timings

Single-run samples on Godot 4.7.2 with a prepacked pier, six liners, one same-port order and no rendering. Timing covers a synchronous operation in milliseconds. JSON roundtrip includes serialization and loading. Static memory is the engine's static allocation monitor for the process.

| Crates | Forecast | Dispatch tick | JSON roundtrip | Receipt and repeat tick | Static MiB |
|---:|---:|---:|---:|---:|---:|
| 900 | 2.3 | 3.6 | 19.6 | 4.5 | 61.5 |
| 3,000 | 8.3 | 12.7 | 65.2 | 15.9 | 68.2 |
| 6,000 | 17.9 | 27.4 | 129.3 | 36.4 | 75.7 |

Earlier 6,000-crate planning and departure took about 154 and 188 ms. Caching the freshness window per variety, sorting only when needed and compacting selected cargo in a single pass reduced this work. A 600-unit train unloaded in 2.3 ms with an empty warehouse and 2.5 ms with 2,000 units already stored. Saving, loading and large receipt ticks can still exceed 33.3 ms. Rendered frame rates and simultaneous combat are outside these measurements.

## Reproduction

Run in an isolated project copy with a separate Godot user directory. These tests use the main scene or town rules directly. The league test seeds the world with 1910, restores a clean company and town between business seeds and reuses terrain. Different world layouts or engine versions can shift costs and race outcomes. It prints each company's milestones, final books, misses, markets and village count. The ten-seed run took about 15 seconds of machine time here.

```sh
godot --headless --fixed-fps 30 -s res://tests/test_industrial_engine.gd
godot --headless --fixed-fps 30 -s res://tests/test_industrial_rivals.gd
godot --headless --fixed-fps 30 -s res://tests/test_industrial_load.gd
```
