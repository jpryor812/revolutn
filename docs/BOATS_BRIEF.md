# Boats brief for Astra: four types, up to six boats

## Playtest implementation

The first two classes are playable. The other two have icons and route previews. See [Orders and shipping](INTERACTION_GUIDE.md#orders-and-shipping) for the current rules. New companies start with a schooner. Saved steamships convert to coasters and retain signed orders, including longer routes. Captain Hale has a separate launch.

Run python3 tools/boats.py from the game folder to regenerate the models. The original design discussion below records earlier proposals.

## Future idea — boat colors

Let players customize their boats’ color schemes. Consider hull, trim, sail and pennant colors, with matching icons in Shipping and on the sea chart. Deferred until after this playtest.

## What Justin wants

- Own up to **6 boats**, made up of **4 types**.
- Some trips will **require** a certain type of boat.
- Boat type affects your standing with specialists. The "Shipping boats" recruiting topic may become
  **Fleet prestige**, which combines how many boats you have and how good they are.

## The four boats

| Tier | Type | What you should see |
|---|---|---|
| 1 | Wooden cargo schooner | Low, dark wooden hull. Rigging and canvas sails only, no smokestack. 2 or 3 masts. |
| 2 | Small coastal steamer | Sleek, narrow hull. Stacked white wooden cabin. One thin smokestack. Looks fast. |
| 3 | Steel tramp freighter | Boxy steel hull, black or dark oxide red. Raised bridge and funnel in the middle. Open hatches fore and aft. Tall derrick cranes beside the masts. |
| 4 | Great White liner | All-white hull. Clean, streamlined upper decks. Two tall masts. One buff, red and black funnel. |

The schooner photo Justin found is the six-masted *Wyoming* (1909). Use its silhouette only, scaled
down. The liner is inspired by the white banana ships of the period. Keep names, flags and
markings our own.

Each type should be easy to tell apart from the shore and from the overhead view.

## What to make (art)

- One model per type, in the style of the current ship (`assets/models/village/steamship.glb`).
- Suggested files in `assets/models/village/`: `boat_schooner.glb`, `boat_coaster.glb`,
  `boat_freighter.glb`, `boat_liner.glb`.
- Match the current ship: bow along **-Z**, waterline at **y = 0**, real metres. It is about 28 m long and
  7 m wide, with a bow that points east when moored. *Draft lengths:* schooner 22 m, coaster 24 m,
  freighter 34 m, liner 42 m.
- Up to six are on screen at once, so keep each one to about the size of the current file (1 MB).
- A small side-view icon of each for the Shipping page and the sea chart.

## Rules to agree with Justin

*Draft* numbers, to react to:

| Type | Price | Crates a sailing | Speed | Prestige | Trips it opens |
|---|---|---|---|---|---|
| Schooner | First one free | 15 | Slow | 1 | Havana, Miami |
| Coaster | $150 | 20 | Fast | 2 | Adds New Orleans, Houston |
| Freighter | $350 | 45 | Normal | 3 | Adds New York, Boston |
| Liner | $700 | 35 | Fast, and fruit stays fresh longer | 5 | Adds Liverpool |

*Draft fleet prestige:* add up the prestige of every boat. Six liners would be 30. A grade of C could be
about 5, B about 10 and A about 17.

Questions for Justin:

1. Does a better boat also cover the shorter trips? (*Draft:* yes.)
2. Can you sell or trade in an old boat to make room? (*Draft:* yes, for half its price.)
3. Does each boat still add two contract slots? Six boats would make 12.
4. What do the steamships in existing saves become? (*Draft:* coasters, so nobody loses anything.)
5. Do ports still unlock by shipper level as well as by boat? (*Yes: salesperson level, since salespeople replaced shippers.*)

## Where the code is today

| What | Where |
|---|---|
| Boat count, prices, slots | `scripts/town/trade.gd`: `boats()`, `boat_price()`, `buy_boat()`, `slots()`. Prices are `boat_prices` in `data/trade.json`. |
| Saved count | `town.civic.boats`. Older saves use `second_boat`. |
| Who sails with what | `trade.gd`: `_sail()` and `_depart()`. Every order gets one boat, then spare boats go round again. |
| Shipping forecast | `trade.gd`: `capacity_plan()`. It must always match `_sail()`. `tests/test_fleet.gd` checks that. |
| Room aboard | `trade.gd`: `hold_size()`, the same for every boat now. It will have to ask which boat. |
| Voyage time and freshness | `voyage_minutes()`, `sea_ageing()` |
| Ships in the harbor | `scripts/town/town_world.gd`: `_moor()` and `ANCHORAGE` (three spots now, five needed) |
| First ship and its solid shape | `scripts/world/village.gd`: `_dock()` |
| Buy button | `scripts/overhead/business_panel.gd`: `dashboard()` |
| Ships on the chart | `scripts/ui/sea_chart.gd` |
| Recruiting grade | `scripts/town/recruiting.gd`: the "Shipping boats" topic |

To support types, the save needs a **list of boats** (for example `["schooner", "coaster"]`) in place of
a number. Upgrades such as Ice Hold and Second Hold currently apply to every boat.

## Suggested order

1. Astra makes the four models and icons.
2. Justin settles the numbers and questions above.
3. The rules, the forecast and old saves change together, in one go.
4. The harbor, the chart and the Shipping page show the right boats.
5. "Shipping boats" becomes "Fleet prestige" in recruiting.
