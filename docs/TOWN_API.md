# The town API

For whoever builds a view on top of the town (the overhead view first). Two objects:

- **`town`** = `main.town_world.town` (`scripts/town/town.gd`): the rules. No scene needed; the economy test runs it alone. Everything that changes the town goes through its methods, and every price and number is in `data/town.json`.
- **`world`** = `main.town_world` (`scripts/town/town_world.gd`): draws the rules and feeds them time. Holds the bodies, cart, plants and crates you see.

Rule of thumb: **read the data freely, change it only through methods, listen to signals to redraw.**

## Coordinates

Everything in `town` is **hilltop-local** `Vector2(x, z)` in metres: -z is north (soldiers), +z is south (the sea).

| From | To | Call |
|---|---|---|
| local | world `Vector3` | `VL.at(local, terrain.ground_height)`; `VL.at(local)` alone gives the hilltop height, 6 m |
| world | local | `Vector2(p.x, p.z) - RL.CENTER` |
| | floor under a world x, z (porches, pier) | `world.ground_at(x, z)` |

`VL` is `scripts/world/village_layout.gd` (named places: `DOCK`, `CART_YARD`, `STOREHOUSE`, `FIELD`, `HUTS`, `GUARD_POSTS`, `CART_ROAD`...). Use its names, never the numbers: the world art may move a place by a few metres. `RL` is `ranch_layout.gd`.

## Time

1 game hour = 2 real minutes. `town.tick(dt, clock_minutes)` is called by `town_world` each frame while `world.live or world.overhead` and the tree isn't paused; don't call it yourself. `town.day`, `town.minute` (minutes since midnight; 720 = noon). The clock itself is `main.day.clock` (`.minute`, `.label()`, `.held()`); `main.story.hold_reason()` says in words why it's waiting, or "".

**For the overhead view:** set `world.overhead = true` while it's up and back to false when leaving. The village keeps running when the third-person player isn't being driven. (`main.gd` also stops the clock when `exploring` is false, so either leave `exploring` on with `survivor.active = false`, or set `main.day.clock.running` yourself.)

## Reading

### People: `town.people`, an Array of Dictionary
`present()` (in the village today), `hired()`, `with_job(job)`, `person(id)`.

| Key | Meaning |
|---|---|
| `id`, `name` | "chencho", "Don Chencho Robles" |
| `talent` | "farmer", "shipper" or "guard": the job they're better at |
| `about`, `line`, `thanks` | a sentence about them, what they say before and after being hired |
| `tint` | cloth colour, html text |
| `arrives` | first day they're in the village |
| `hired`, `job` | bool; "idle", "farmer", "shipper", "guard", "logger" (`Town.JOB_NAMES` for display) |
| `post` | key in `town.towers`, -1 for patrol or other jobs |
| `pos`, `facing` | local `Vector2`, updated every tick; `home`: their hut door |
| `state` | idle, walking, tending, planting, harvesting, lifting, loading, stowing, driving, guarding, chopping, hiding, bonked, resting |
| `moving`, `path` | walking now; the corners still ahead (local) |
| `carrying` | crate ids in their arms |
| `bonked` | seconds until they're up again (0 = fine) |
| `worked` | owed a dollar tonight |

The body: `world.bodies[id]` (CharacterBody3D, `global_position`). While walking it can trail `pos` by a few centimetres, so pick people by the body and draw paths from `pos`.

### Plots: `town.plots`, 48 Dictionaries, 6 across by 8 down
`{i, pos, planted, old, growth 0..1, stage, care 0..1, bore, minder}`. `stage`: -1 bare mound, 0 sucker, 1 growing, 2 flowering, 3 ripe (`Town.STAGE_NAMES`). `bore`: the day it last gave a bunch (historical only, the next bunch takes 240 minutes). `minder`: id of the farmer who looks after it, "" if nobody does. `plants()` = planted ones, `plants_minded()` = how many have a minder, `minds(person)` = how many that person can mind, `next_free_plot()` = index or -1.

### Crates: `town.crates`, Dictionaries
`{id, at, pos, by, day}`. `at`: "loose" (on the ground at `pos`), "hands" (`by` = person id or "you"), "store", "cart", "soldier", and the ends of the story: "sold", "fired", "stolen". `crates_at(at)`, `count(at)`, `crate(id)`.

### Cart: `town.cart`
`{built, state, s, driver, wait, asked}`. `state`: "none", "parked", "out", "unloading", "home". `s`: metres along the road from the yard. `cart_pos()`, `cart_heading()` (local), `cart_room()` (12), `road_length()`, `road_at(s)`. `asked`: told to leave, waiting for a driver. The node is `world.cart_node`.

### Money
`money`, `owed`, `wages_due()`, `sold_today`, `can_pay(n)`, `Town.price(key)` (`plot`, `cloth`, `horse`, `wage`, `wood`, `scrap_metal`, `hat`), `Town.crate_price(sold_today)` = what the next crate fetches.
`ledger`: `[{day, minute, kind, label, amount}]`. `summary(day)`: `{sales, wages, suckers, materials, mishap, plot, horse, plan, earned, running, invested, trading, net, cash, crates_sold, crates_fired, crates_stolen}`; costs are positive numbers, `trading` = what the day's work made, `net` = after things bought to keep.

### Other
`suckers` (whole crates reserved for planting), `reserve` (crates shippers leave in the store; use `set_reserve(n)`), `auto_cart` (ship surplus by foot or cart by default), `alarm`, `crafted` (gun id -> true), `raid_size(day)` = soldiers expected.

## Changing things

All return false (or "") and change nothing if they can't be done.

| Call | Does |
|---|---|
| `buy_plot()`, `buy_material("wood"/"scrap_metal"/"cloth", n)` | spends money |
| `hire(id, job)`, `dismiss(id)` | a hired person costs today's dollar even if let go |
| `assign(id, job, post := -1)` | false while they're driving. `post` picks a guard post |
| `plant_at(i)`, `tend(i)`, `harvest(i, local_pos)` | by hand; harvest returns the new loose crate's id, or 0 |
| `take_crate(id, who)`, `put_crate(id, local_pos)` | put returns where it landed: "cart", "store", "dock" (sold) or "loose" |
| `fire_crate(who)` | turns a stored crate into `shots_per_crate()` (10) shots; the caller adds the ammunition |
| `cart_problem()`, `build_cart()` | "" = can be built, else the reason in words |
| `send_problem()`, `send_cart()`, `cancel_send()` | same pattern |
| `craft("38_revolver")` | pays the recipe. Use `main.story.craft(id)` to also hand over the gun |
| `bonk(id)`, `set_alarm(on)`, `lootable(crate)`, `steal_crate(id)`, `strip_plant(i)` | the raid uses these. Soldiers never take the last 3 crates in the storehouse (the goat) or anything off a moving cart |
| `payday()`, `next_day()` | automatic wages at 18:00 and rollover at midnight |
| `save_state()`, `load_state(d)` | call them through `world.save_state()` / `load_state()`. **Loading replaces the person, plot and crate dictionaries: look them up again, don't keep them** |

Use `town.earmark()` to consume one stored crate or `town.earmark(true)` with a level 3 farmer for two crates of crossbreeding stock. Use `town.plant_carried(i, id)` at a vacant mound. New trees have an absolute `due` minute, while `minutes_left(q)` returns game minutes to maturity. `town.offer(c)` includes the premium on Sun Gold.

`town.civic` saves the contract, founder, requests, wardrobe, loot and skills. `main.campaign` connects these to the build grid and the journal. `town.level(person, job)`, `happiness()`, `threshold(population)` and `dividend()` provide the values and commands used on the cards.

Farmers also plant `suckers` and shippers also move crates on their own; nobody has to be told twice.

## Signals

On `town`: `money_changed(money, change, reason)`, `person_changed(id)`, `plot_changed(index)`, `crate_changed(id)`, `cart_changed`, `ledger_changed`, and one for everything worth a sound or a message: **`happened(kind, info)`**.

| kind | info |
|---|---|
| plot_bought, cart_built, stored (count when carried by crew), all_clear, alarm, cart_home, load_sold, stolen | {} |
| level {who, job, level} · crafted {id} · hired {id} · bonked {id} · recovered {id} | |
| planted / tended / ripe {plot} · harvested {plot, crate} | |
| loaded {count} · cart_sent {crates} · cart_at_dock {crates} · sold {price} (one per crate) · crate_fired {by} | |
| payday {due, paid} · grove {} · timber {who, id} · morning {} | |

`cart_changed` fires on state changes, not while rolling: read `cart_pos()` each frame for that. People's `pos` likewise.

On `world.raid`: `sighted(count)`, `arrived`, `over(report)` with `{sent, knocked_out, ran, stolen, dropped}`. `active`, `standing()`, `soldiers: [{who, want, kind, phase, left, crates}]` (`who` is the body). On `main.day`: `bugle(count)`, `payday`, `morning(day)`, `next_event()` = `[minute, words]`, `start_waiting()` / `stop_waiting()`.

## Ready-made cards

`main.story` opens the same cards the third-person game uses (they pause): `open_crew()`, `talk_person(id)`, `talk_elder()`, `open_cart()`, `open_storehouse()`, `open_workbench()`, `open_dock()`. A custom one: `main.story.card.open(provider)` where `provider` returns `{title, who, corner, text, items, close, width}`; see the top of `scripts/ui/card.gd`.

`main.objectives.text()` is the current step in words and `main.objectives.steps()` the list.

## Paths

`world.nav.path(from, to)` (local points, `PackedVector2Array`), `world.nav.is_open(local)`, `world.nav.rescan()` after something solid moves. Build-mode pieces trigger it themselves.

## Art

`scripts/town/town_art.gd` looks for a finished model and otherwise builds a stand-in. Drop these in and they're used with no code change: `assets/models/village/` `banana_plant_0.glb`..`3`, `banana_crate.glb`, `steamship.glb`; `assets/models/props/` `horse_cart.glb`, `horse.glb`. World art can also put its own pier or ship in the groups "pier" / "steamship" and the stand-in stays away.
