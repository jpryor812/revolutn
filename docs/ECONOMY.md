# Village economy

**Since the contracts update (Dec 14).** Crates are paid when they land, not at the dock. Sign contracts in the Cable Office. They pay $4 to $15 a crate depending on the port, but only once the full order has landed sound before the deadline. A missed contract pays a quarter. Without a contract the galley buys 4 crates a day at $2. Fruit turns after 96 hours. Rules: `scripts/town/trade.gd`, numbers: `data/trade.json`, tests: `tests/test_contracts.gd` and `tests/test_economy.gd`.

The test's simulated bosses sign the nearest ports (Havana and New Orleans) each morning, except "sleepy", which never signs. Fair shooting, cash after each day:

| Style | Day 1 | Day 2 | Day 3 | Day 4 | Day 5 |
|---|---|---|---|---|---|
| steady | 42 | 50 | 122 | 152 | 185 |
| careful | 42 | 56 | 132 | 169 | 213 |
| greedy | 39 | 33 | 77 | 96 | 118 |
| all guards | 47 | 52 | 62 | 107 | 148 |
| trigger-happy | 38 | 42 | 47 | 86 | 120 |
| sleepy | 65 | 76 | 88 | 98 | 106 |
| broke by noon | 10 | 15 | 80 | 102 | 136 |

These figures use the current daily strength curve and a simplified noon raid. They exclude the evening attack, territory loss and prisoner exchanges. The simulation measures shipping cash flow. It cannot predict how many villages a player will hold. The first New Orleans ship lands on Day 3.

The older results below describe previous builds. In particular, shrinking raids and automatic gifts no longer apply on Normal.

## Before the contracts update

# Village economy

The first field costs $50 of the founder’s $100. The two original trees start partway through a four-hour cycle. One bunch is one crate of ten bananas. Two crates restore the grove. Each new tree bears its first bunch after 24 hours and then needs four hours per harvest. The dock stays open, wages settle at 6 pm, and market prices reset at midnight. Cross two crates with a level 3 farmer to earn $4 extra per crate of Sun Gold.

The table shows results from tests/test_economy.gd. Each row averages two seeds at the middle skill setting. The model estimates theft and recovered cash and excludes optional civic works and dividends. It uses straight paths. Cash can accumulate quickly once the grove is established.

| Style | Skill | Day 1 sold | Fired | Stolen | Day 1 trading | Day 1 cash | Day 2 | Day 3 | Day 4 | Day 5 |
|---|---|---|---|---|---|---|---|---|---|---|
| steady | fair | 5.0 | 0.0 | 0.0 | +22 | 58 | 116 | 222 | 346 | 494 |
| careful | fair | 4.0 | 0.0 | 0.0 | +18 | 54 | 130 | 248 | 389 | 554 |
| greedy | fair | 6.0 | 0.0 | 0.0 | +28 | 63 | 113 | 207 | 321 | 454 |
| all guards | fair | 0.0 | 0.0 | 0.0 | +5 | 40 | 70 | 184 | 326 | 489 |
| trigger-happy | fair | 0.0 | 0.0 | 0.0 | +2 | 38 | 78 | 176 | 294 | 434 |
| sleepy | fair | 5.0 | 0.0 | 0.0 | +28 | 78 | 116 | 156 | 195 | 232 |
| broke by noon | fair | 5.0 | 0.0 | 0.0 | -26 | 24 | 66 | 170 | 294 | 444 |

## Previous prototype

The remaining notes and tables document the earlier six-tree economy for comparison.


All prices and rates are in `data/town.json`; the rules are `scripts/town/town.gd`. The numbers below come from two tests you can re-run after changing anything:

- `tests/test_economy.gd` (about 20 s): seven kinds of boss, three levels of shooting, four seeds each, five days. It plays the **real** town rules, with a small stand-in for the noon raid.
- `tests/test_raid_numbers.gd` (a few minutes): the **real** Day 1 raid in the real game. The stand-in's figures come from here.

## Prices

| | |
|---|---|
| Start | $100 |
| Field $50, sucker $2, horse $15 | cart also takes 12 wood + 4 metal |
| Wage | $1 a head, at 18:00. Short? What's missing carries over; nobody leaves |
| A crate | $4 for the first 16 of a day, $3 for the next 12, then $2 |
| A crate as ammunition | 20 shots |
| Banana Revolver / Rifle | 2 wood + 5 metal / 6 wood + 8 metal |
| Wood / metal at the dock | $1 / $2 |
| Knocked out | $3 for your own hat, once a day at most |
| Evening choice | 8 suckers $16 · two more hands $10 · timber for defence $14 · save it |

A farmer minds 4 plants (5 if it's their talent); a plant nobody minds grows at a fifth of the speed. A plant gives one crate a day. Suckers planted before about 8 in the morning are ripe by mid-afternoon. The army sends 6, 8, 10, 12, 14 men, but never more than the field is worth (4 + one for every 3 plants, at least 5).

## Five days, seven bosses

Average of four runs. "Cash" is what's in the box after wages and after paying for the evening's choice. Poor / fair / good = 22 / 42 / 65 throws in 100 land.

| style | shooting | Day 1: sold | fired | stolen | Day 1 trading | cash after Day 1 | Day 2 | Day 3 | Day 4 | Day 5 |
|---|---|---|---|---|---|---|---|---|---|---|
| steady | poor | 10.8 | 2.0 | 0.2 | +17 | 42 | 63 | 105 | 132 | 188 |
| steady | fair | 11.0 | 2.0 | 0.0 | +18 | 43 | 73 | 124 | 162 | 226 |
| steady | good | 11.0 | 2.0 | 0.0 | +18 | 43 | 75 | 134 | 182 | 256 |
| careful | poor | 8.0 | 3.0 | 0.0 | +6 | 27 | 54 | 93 | 116 | 174 |
| careful | fair | 8.0 | 3.0 | 0.0 | +6 | 27 | 54 | 94 | 118 | 184 |
| careful | good | 8.0 | 3.0 | 0.0 | +6 | 27 | 55 | 94 | 118 | 186 |
| greedy | poor | 14.0 | 0.0 | 7.0 | +19 | 38 | 68 | 104 | 138 | 177 |
| greedy | fair | 15.5 | 0.0 | 5.5 | +25 | 44 | 76 | 113 | 146 | 186 |
| greedy | good | 18.0 | 0.0 | 3.0 | +34 | 53 | 89 | 128 | 166 | 209 |
| all guards | poor | 0.0 | 0.0 | 0.0 | -27 | 8 | 18 | 28 | 52 | 91 |
| all guards | fair | 0.0 | 0.0 | 0.0 | -27 | 8 | 18 | 30 | 54 | 106 |
| all guards | good | 0.0 | 0.0 | 0.0 | -26 | 9 | 19 | 30 | 54 | 110 |
| trigger-happy | poor | 6.8 | 2.0 | 4.2 | +0 | 35 | 36 | 48 | 36 | 58 |
| trigger-happy | fair | 9.5 | 2.0 | 1.5 | +12 | 47 | 56 | 77 | 78 | 108 |
| trigger-happy | good | 10.8 | 2.0 | 0.2 | +17 | 52 | 71 | 101 | 110 | 152 |
| sleepy | poor | 5.0 | 1.0 | 0.0 | +17 | 67 | 77 | 90 | 104 | 117 |
| sleepy | fair | 5.0 | 1.0 | 0.0 | +17 | 67 | 77 | 90 | 104 | 117 |
| sleepy | good | 5.0 | 1.0 | 0.0 | +18 | 68 | 80 | 94 | 109 | 125 |
| broke by noon | poor | 5.0 | 1.0 | 2.8 | -34 | 1 | 8 | 88 | 73 | 87 |
| broke by noon | fair | 6.0 | 1.0 | 0.0 | -30 | 5 | 30 | 116 | 106 | 131 |
| broke by noon | good | 6.0 | 1.0 | 0.0 | -30 | 5 | 33 | 128 | 124 | 161 |

- **steady**: 4 farmers, 1 shipper, 1 guard, 10 suckers, one crate of ammunition. The Day 1 the objectives lead you to.
- **careful**: 3 farmers, 2 guards, barricades first. Little left over early, hardly cares how well you throw.
- **greedy**: 5 farmers, no guard, no ammunition, 15 suckers, sells everything it can.
- **all guards**: nobody in the field on Day 1. A wasted day, then a slow climb.
- **trigger-happy**: every crate in reach goes into the gun, and nearly half the throws are wild.
- **sleepy**: hires two, buys no suckers, no cart, carries a few crates down by hand, never invests.
- **broke by noon**: 25 suckers before hiring anybody.

## What it shows

- **A normal Day 1** earns about $18 more than it costs to run (the field and the horse apart) and ends with about $43: enough for any one of the evening's choices, not for two big ones and a cushion.
- **No dead end.** Money never goes below zero, no style ends Day 5 both losing money and under $30. The worst morning we could invent (no money, wages owed, no crates, gun, cart or suckers) is back with a gun, a cart, 18 or more plants and cash by the fifth evening, even for a poor shot. What guarantees it: wages carry over, the wrecks are free metal, the goat guards the last 3 crates in the storehouse, the army shrinks with the field, and Doña Remedios leaves 4 suckers on the step of anyone with under $10 and under 14 plants.
- **No choice is always best.** Not investing looks richest for a night (sleepy, Day 1), being greedy leads on Day 2, and steady is ahead by Day 3 and stays there. Careful is the safest if you don't.
- **Every shot is fruit.** Trigger-happy is the steady boss with a lighter finger: it costs about half the Day 5 cash.

## The real Day 1 raid

Six soldiers, one guard (Lupe), six crates in the village, two runs each. The test's player stands in the open by the pass and never uses cover or slow motion, so a person should do better.

| who's throwing | knocked out | ran | crates stolen | seconds | thrown | landed | times bonked |
|---|---|---|---|---|---|---|---|
| nobody, no guard | 0.0 | 6.0 | 6.5 | 176 | 0 | 0 | 0.0 |
| nobody helps | 4.0 | 2.0 | 3.0 | 157 | 0 | 0 | 0.0 |
| poor | 3.5 | 2.5 | 0.0 | 140 | 42 | 12 | 1.0 |
| fair | 3.5 | 2.5 | 1.0 | 158 | 38 | 12 | 2.0 |
| good | 6.0 | 0.0 | 0.0 | 77 | 27 | 16 | 0.0 |

## Known limits

- The stand-in raid is calibrated on Day 1 only. How 8 to 14 soldiers really do on later days is a guess.
- Two runs per row in the raid table is few: expect a soldier or a crate either way.
- Nobody in the simulation changes plan half-way, as a person would. "Steady" winning Day 5 at every skill means the guided opening is solid advice; it also means later days need new choices to stay interesting.
