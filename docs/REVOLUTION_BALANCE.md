# Revolution playtest notes

## Who wins when the player sits out?

The previous test produced 24 El Dorado wins in 24 unattended runs. After the changes, 60 starting seeds (5100–5159) each ran twice. The second run simulates an export and a convoy interception 24 hours into the first rival campaign. All 60 pairs matched through the first declaration.

| Scenario | Imperial Fruit | El Dorado | Paradise Produce | Median end | Range |
|---|---:|---:|---:|---:|---:|
| No intervention | 19 | 27 | 14 | Day 29 | 27–34 |
| Block the first revolution | 23 | 15 | 22 | Day 33 | 30–37 |

Each race started the league on Day 1. All three rivals quoted the Day 3 lot by 5 pm in every run. The median first partnership was Day 8 and the median first declaration was Day 26. At that declaration the median partner count was five for each company. Median varieties known including Gros Michel were five, nine and five respectively. El Dorado still has a meaningful lead in research. The results support trying a game before reducing research again.

The harness runs the league, bidding, scouting and rival budgets on an hourly clock. It reuses one loaded terrain. Rivals simulate combat and production in aggregate. The player does not buy up villages, contest bids, fight or declare in these runs. The results measure pressure from rivals, not the odds of a human victory.

## How tight is the opening?

The separate eight-seed farm test uses the town and shipping simulation, with an automated staffing plan, six-crate training fixture, daily spending and no raids or loot. It averaged $117 in sales and $47 in wages across Days 1–5. Average cash fell to $8 on Day 3. Day 10 sales to date varied from $524 to $1,186. Buying another boat when dock stock builds up looks important.

A separate legacy five-day test uses modeled noon raids and older staffing and salvage rules. It failed three expectations. The steady farm trailed the no-contract farm on Day 3 ($45 versus $56 with fair aim) and led by Day 5 ($224 versus $75). Both recovery runs paid their debts but had eight trees against the old target of twelve. The older jobs test also calls the retired carry_capacity method. Use test_levels and test_shift_and_prices for current roles and shift timing.

## Next playtest

- Check cash before the first payout and whether the 15-minute correction window is long enough.
- See how many unclaimed councils remain when you pursue a third partner. Competitors can permanently close off the path to three.
- Compare the first rare order with the best ordinary offer for the same sailing. Record the margin after shares and the number of days tied up.
- Track how often you can stop a declaration without disrupting your own next shipment.

## Reproduce

Run from the Banana Company directory in Terminal. The league simulation prints one JSON record per run.

```zsh
for scenario in sim_balance test_balance test_shift_and_prices test_revolution
do
  ~/Downloads/Godot.app/Contents/MacOS/Godot --headless --fixed-fps 30 --quit-after 800 -s "res://tests/${scenario}.gd"
done
```
