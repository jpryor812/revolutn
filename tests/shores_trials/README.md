# Five Shores shared playtest

Run from the project root. Set GODOT_BIN to the Godot 4.7.2 executable if needed. These trials advance the underlying simulation on an accelerated clock. For the playable planning and battle phases, run `zsh tools/check_charter.zsh island_turns island_front`.

```sh
# Port 0 controller and the game's normal four rivals
SHORES_BASELINE=1 SHORES_DAYS=12 zsh tests/shores_trials/run.zsh
# Five controllers sharing an economy, an auction book and a clock
SHORES_DAYS=12 zsh tests/shores_trials/run.zsh
# Add the real terrain, collisions, crew, soldiers, weapons and defenses
SHORES_LIVE=1 SHORES_DAYS=5 zsh tests/shores_trials/run.zsh
```

The launcher uses a temporary home directory for each run and prints the log path. The seed defaults to 798. Set SHORES_SEED to compare other scenarios. Check the CONTROL lines for the policies actually loaded. A missing required controller fails the trial. With SHORES_BASELINE=1 the four rivals use the regular game AI.

| Port | Controller | Priority |
| --- | --- | --- |
| 0 | [Going Bananas](port_0.gd) | A working export route, then crossfire and recruitment |
| 1 | [Imperial Fruit](port_1.gd) | Storage and auction returns per ship-day |
| 2 | [Bluewater Line](port_2.gd) | Guard coverage, repairs and a buffer against theft |
| 3 | [Verde Estates](port_3.gd) | Planting early, added capacity and banana strain research |
| 4 | [Crown & Cane](port_4.gd) | Scouting, recruitment and village partnerships |

Each port_N.gd is a RefCounted controller. Its before(g,f) callback runs every eight game minutes on Day 1 and every 45 minutes thereafter. Return true to consume the decision or false to use the standard rival strategy. Port 0 manages itself. Optional compete(g,f) can similarly replace normal bidding, and observe(g,f) runs after the previous day's books close. Use game transactions for all actions.

The default economy run skips combat and terrain. The live run advances physics during battles and accelerates quiet periods. The home defender stays on the pier and uses the normal aim, fire, refill and recovery mechanics. The run continues through dawn and allows up to three extra game hours if a government landing is still unfinished. Daily comparisons use midnight figures. The final live totals include those extra hours. Randomness in combat can change outcomes even with the same starting seed.

DAY shows the top business value, gap to second and changes in leader across untied closes. PORT shows daily flows and closing balances. HOME records completed houses after checking individual assembly steps. RESULT includes payroll arrears, shortages, days with less than three payrolls in cash, all ships away at close, and completed raids including patrols and thefts. A negative firstSail, firstPaid or winner means the event hasn't occurred. FAILURES reports accounting, inventory, construction and landing checks. These simulations can reveal stalls and close races. They cannot measure how the controls feel or whether human players enjoy the pace.
