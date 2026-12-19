# Plan: days, raids, villages and side income

Agreed with Justin over chat, December 2026. Nothing here is built yet. Build in the order below:
each phase is playable and tested on its own before the next starts. Notes for whoever builds it
are at the end.

The game we're aiming for is closer to Dave the Diver than Tropico: a banana company to run and a
jungle to explore by day, with a big fight for home every third night. Between those fights,
combat is your choice: camps to clear and villagers to rescue out in the jungle. You make the
decisions; your townsfolk do the labor.

---

## Phase 1: the shape of a day

**Clock at half speed.** A game minute takes 1 real second instead of 0.5
(`REAL_SECONDS_PER_GAME_MINUTE` in `scripts/core/game_clock.gd`). The waking day, 6 am to 11 pm, lasts
about 17 real minutes.

**The day:**

| Time | What happens |
|---|---|
| 6 am – 8 pm | Daylight: explore, manage, village quests |
| 8 pm | Sunset (`DUSK` moves from 7:36 pm to 8:00 pm in `ranch_evening.gd` and `game_clock.gd`) |
| 8 – 11 pm | Dusk: get home, get ready |
| 11 pm | Garrison nights only: the garrison charges |
| Night | Sleep (1 am – 6 am is typical). Once a week a river rush may come instead (Phase 4) |

**Lighting.** Night fights must be easy to read.
- Torches on your walls and on every village, lit at sunset.
- Soldiers fire flares that land on the ground before they arrive. The flares light the fight and
  show where they're coming from.
- Soldiers carry lanterns while they march.

**Done when:** a full day plays in about 17 minutes, sunset is at 8 pm, and a night raid is
readable on screen without squinting.

## Phase 2: sleep

**The sleep picker.** Press Z at a bed or the plaza and choose 3–10 hours. The card shows the
wake-up time ("Sleep 5 hours: wake at 6:00 am"). The game skips ahead, and workers keep working.

**Penalties for short sleep, lasting until you next sleep:**
- Under 5 hours: sprint stamina is shorter.
- Under 3 hours: aim wobbles.

The HUD shows a small "Tired" or "Exhausted" tag while a penalty is on.

**Done when:** each sleep length gives the right wake time and the right penalty.

## Phase 3: townsfolk do all the labor

**The rule.** The player never has to harvest or carry a crate.
- Pickers harvest.
- Farmers carry crates to the storehouse and the dock.
- Shippers load the boat for the contract it's sailing for.

**What's left for you.** You can still open a crate for ammo (O).

**Work to do:**
- Remove any step a player must do by hand, including the first-day tutorial steps that ask
  you to carry fruit. Keep the parts Justin already trimmed.
- The daily summary flags it when crates pile up because no one is assigned to a job.

**Done when:** a test runs five days without the player touching a crate, and contracts still
get filled.

## Phase 4: raids and camps

This replaces the current daily raid plan (`front.gd` `plan()` / `strength()`, `general.gd`
`total()`, and the nightly raid in `raid.gd`). There are no more small raids every day.

### Garrisons: every 3 days

- **When:** at 11 pm every third night: nights 3, 6, 9, 12…
- **Size:** 25 troops for the first, then 20% bigger each time, rounded: 25, 30, 36, 43, 52, 62…
- **The countdown:** always on the HUD: "Garrison in 2 days 7 hours", turning red on garrison day.
- **The envoy, first garrison only.** On the morning of day 2, a soldier under a white flag walks
  to your plaza, delivers the General's warning (surrender, or a garrison comes), and leaves. He
  can't be shot: bullets pass harmlessly and the flag makes it obvious. This is a story moment.
  After it, the countdown does the warning.
- **What's in it:**
  - The soldier types we already have (assault, fast, heavy, sniper, breacher, two-lives, healer),
    each with a distinct look.
  - The first garrison is mostly assault troops. Each garrison after adds one new type, so each
    one brings a new threat.
  - It arrives in two or three waves, not all at once.
  - Some garrisons bring saboteurs who head for the generator, and thieves who grab crates and run.
- **Lighting:** flares land ahead of each wave (Phase 1).

### River rushes: about once a week

- **What:** a small surprise attack by boat up the river entrance, on a night with no garrison.
  About one a week, on a random night, at a random time between 9 pm and 4 am.
- **The warning:** only 30 game minutes. A bugle and "Boats on the river!". It wakes you if you're
  asleep. It's a quick rush to the river side of the village.
- **Size:** 6 for the first, then 8, 10, 12, 14, 16, 18, 20, then +2 each rush after that.

### If the garrison wins

- They burn some banana trees and a house or two.
- They take one or two villagers to a camp.
- **Rescue mission:**
  - A big yellow circle on the map marks roughly where the camp is. It should take some searching.
  - The camp holding them is a real camp (below).
  - Clear it and walk them home, or they follow you to the nearest fast-travel point.

### Camps: combat you choose, between garrisons

Camps work like barbarian camps in Civ V.

- **At the start:** the map starts with plenty of them, spread around the jungle and hills: around
  12 to start (tune in playtests).
- **When you clear one, it's gone for good.** A cleared spot never gets a camp again.
- **New ones appear over time:**
  - Roughly one new camp every 2 days, up to about 10 active at once.
  - Each new camp appears somewhere the player can't see at that moment, at least 150 m from your
    town and any partner village, and never on a cleared spot.
- **Kinds:**
  - Bandit camps, which raid village banana stores.
  - Soldier outposts, which sometimes hold captured villagers or a village's stolen goods.
  - Village quests in Phase 6 point at a specific camp.
- **Size:** grows with the day count, so later camps are tougher. A starting camp has 4–6 fighters.
- **On the map:** a camp shows on the map once you've seen it, or once a quest or rumor points to
  it.
- **Loot.** This is why camps matter: they're where your parts come from.
  - Watches (→ gears) and necklaces (→ crystals) for generators.
  - Guns.
  - Money.
  - Sometimes a specialist to recruit.

**Done when:**
- Garrisons fire at 11 pm on nights 3, 6 and 9 at sizes 25, 30 and 36.
- The HUD countdown is always correct, including after save and load.
- A river rush gives exactly 30 minutes' warning.
- A cleared camp never comes back to its spot, and new camps appear out of sight.
- A lost garrison fight burns trees and houses, takes villagers, and puts the rescue circle on the
  map.

## Phase 5: discovering a village

**The postcard.** Walking into a new village slides in a tropical postcard: the village name in
big type over a small painted picture of it, with a short sound. It stays about 3 seconds, then
slides away. It's our own style, not copied from another game.

**Discovery XP:**
- Villages you're the first to find: 10, then 15, 20, 25 XP.
- A village a rival company already found: a flat 5 XP. It doesn't move the growing count on.

**Done when:** the postcard plays once per village and the XP comes out to 10, 15, 20, with 5
for a village a rival found first.

## Phase 6: befriending a village

This replaces the current favor race: the job offers, protection payments and repair rows on the
village card all go. Rival companies still try to win villages and can get there first.

### The intro quests

Each village gives you two quests, drawn at random from the pool. You can do each one, or pay
instead. The first village costs $50 per skipped quest, and each village after costs half as much
again ($75, $113…).

**The quest pool:**
- Clear the bandit camp that steals their bananas.
- Build them beds, or a turret.
- Free a villager held at an army checkpoint.
- Hunt the jaguar that's taking their goats.
- Feed them through a blight: bring 3 crates.
- Smuggle medicine past an army patrol.
- Supply a wedding with bananas.
- Fix their water pump (needs metal).
- Rebuild the church bell tower.
- Find the mayor's mule in the jungle.
- Recover the saint's statue from a soldier outpost.
- Hire two of their unemployed at your ranch.
- Win the shooting contest at their fiesta.

### The final quest: defend them

Every village ends this way, and you can't pay to skip it. Click "We're ready" whenever you like,
at any time of day. The troops come an hour later. Win and the village becomes your partner.

The pay-and-defend code built last session is the starting point for this.

### What a partner village gives you

- **Citizens.** They move to your town: 3 from the first village, then 4, 5, 6. One of each group
  is a specialist.
- **Bananas.**
  - Crates arrive in your storehouse each day.
  - The first village starts at 8 a day and grows by 2 every 2 days.
  - Later villages start higher: 12, then 16.
  - You can't set their yield.
- **Contracts.** One more contract slot per partner.
- **Customers.** Their people visit your stand and buy boats.

### What it costs you

- **The dividend.** Each partner takes 5% of a contract's revenue, taken when the contract is
  completed. Four partners take 20%.
- **Troubles.** You don't build up or defend partner villages day to day, but each one has two or
  three troubles over time:
  - A raid burns their trees: pay to replant.
  - They want a turret.
  - Their pump breaks.
- **If you ignore a trouble:** their crates stop at once. After 3 days their citizens go home.

**Done when:** a test can run the whole sequence: find, two quests (or pay), defend, citizens
arrive, crates arrive and grow, a dividend is taken from a contract, and a trouble stops the
crates and sends citizens home if ignored.

## Phase 7: boats and contract slots

**The boat rule:**
- One boat to start. It carries 2 contracts, as long as they're due on different days.
- Buying a second boat ($150) lets you sign 2 more. Two boats can carry two contracts due the same day.
- Each partner village adds 1 slot on top. Partner slots ignore the different-days rule: their
  contracts can be due any day.

**What actually changes:**
- Both boats actually sail at the 6 pm sailing.
- The Telegraph Line stops adding a slot and only adds a morning offer.
- The cards, the shipping tab and the "What to do next" list explain why a contract can't be
  signed ("Both boats already carry a contract due Thursday").

**Done when:** the signing rules hold in tests, and two contracts due the same day ship on two
boats.

## Phase 8: side income

Small, steady money on top of the big contracts. Each one unlocks later and earns more than the one
before. Each needs both a player level and a Builder skill rank.

| Order | Business | Player level | Builder rank | What it sells | Notes |
|---|---|---|---|---|---|
| 1 | "NOT a Banana Stand" | 2 | 1 | Single bananas at $0.50, then banana bread and banana chips | Bread and chips use crates about to rot |
| 2 | Banana rum stand | 4 | 1 | Platanera Rum by the glass to sailors and villagers | Illegal: now and then a tax collector fines you or takes a barrel |
| 3 | Banana boats | 6 | 2 | Canoes made from banana leaves, sold to river villages | |
| 4 | Banana gun sales | 8 | 3 | Banana Repeaters, sold through the black market | The most money. Raises the General's anger, so raids get bigger |

**How they run:**
- Each business needs a worker and crates.
- Customers walk in along the path or arrive by canoe, and you can watch them come and go. That's
  the fun of it.
- Customers per day grow with your level and with each partner village.
- A good day at the stand might make $8–12, never close to what a contract pays.

**Done when:** a stand with a worker and a crate makes money each day, you can see customers
visiting it, and each business stays locked until its level.

---

## Play-test changes, December 18 (built)

These replace the older rules on the same subjects above.

- **Salespeople replace shippers.** Job id is still `shipper`. `town.sales_bonus()` raises new contracts by
  8% at level 1 and 4% a level, 50% at most. Level 3 adds a day to deadlines. The specialist role is "Negotiator".
- **Everything sails at noon** and lands at noon (`trade.json` `sail_hour`, whole-day `voyage_minutes`).
- **Signing is blocked** when the boats can't carry an order in time (`trade.sign_problem`, `hold_room`).
- **Days 1–5** bring only Havana and Miami. Every morning has an order a schooner can carry in time.
- **Trees** take 6 hours, 10 minutes less per farmer level, never under 2 (`town.grow_minutes`).
- **Recruiting days** turn over at midnight. The day you find someone is day 1 of 4. They answer at 7 am.
- **Salary is a floor:** $0.50 more for every level gained after signing. Village defense grades: D 5, C 10, B 20, A 30.
- **Guards** can be posted on the front path, the dock, a tower or a turret from their talk card (`campaign.posts`).
- **Every beaten soldier** leaves one bag. One in three has a watch or a necklace.
- **Captives** are gone once the soldiers carrying them reach the stone bridge (`raid.gd` `ON_BRIDGE`).
- **Banana stand** (December 19): nothing sells without a vendor. The vendor uses the salesperson skill:
  10–15 customers a day at level 1, five more per level, two bananas each at $0.50 (`shops.gd` `crowd`).
- **Contracts** (December 19): schooner 18 crates, coaster 25. At least two offers a morning fit what your
  boats have free (`trade.gd` `_fit`), one of them for the next free sailing. `tests/test_balance.gd` plays
  ten days with no looting: days 1–5 bring in about $120 against $62 of wages (it was $53).
- Test: `tests/test_playtest.gd`.

---

## Not doing

- Building up or defending partner villages day to day.
- A shipping or contract minigame. Maybe later: serving customers at the stand yourself for tips.

## Decided

- **Unlock levels:** stand at player level 2, rum at 4, boats at 6, guns at 8. The stand and rum
  also need Builder rank 1, boats rank 2, guns rank 3.
- **Second boat:** $150.
- **Raid rhythm:** no daily raids. A garrison every 3 days at 11 pm, starting at 25 and growing
  20% each time. About one river rush a week (6, 8, 10 … 20, then +2 each). The garrison countdown
  is always on the HUD; the envoy appears only before the first garrison.
- **Camps:** like Civ V barbarian camps. Many at the start, gone for good once cleared, new ones
  appear out of sight. They're the main source of loot and the combat between garrisons.
- **Partner villages:** their extra contract slots ignore the different-days rule.
- **Dividend:** 5% per partner, taken when each contract is completed.


---

## Round 2: changes after the first playtest (18 December)

Justin's list after playing Astra's build. These override anything above that disagrees.

**Batch 1 is done (Claude).** The other batches are planned, not built.

### Batch 1: quick fixes (done)

- **Gun:**
  - It reloads itself when the magazine is empty.
  - The click that places a piece in build mode no longer fires the gun.
- **Hold F:** time runs 4× while held. Not during a fight, a warning, a menu or build mode. F no
  longer hides the HUD.
- **Sleep:** 6 hours of sleep fully heals. Shorter sleep heals a share.
- **Selling to Captain Hale:** one piece at a time, whenever you like. Wood $1, metal $2, stone $3.
- **Villagers:**
  - They level at half the previous pace (`level()` divides by 16).
  - A day's wage is $1 plus $0.50 per level past the first. Totals round up to the dollar
    (`Town.wage_at`, `wage_exact`, `daily_wages`).
- **Player XP for specialists:**
  - Finding one yourself: +5 XP, then +3 more for each one after (+8, +11…).
  - Winning one by bidding: 15 XP.
  - Buying one outright: 25 XP.
- **Hero dossier:** each trait's rate is printed under it, with no hover needed.
- **Bugs fixed:**
  - Camps could vanish because of a throwaway list in the `expedition.gd` getter.
  - Two out-of-date tests corrected.

### Batch 2: the opening days (built by Claude, not yet tested)

Where it went in the code:
- **Attack calendar:** `day_cycle.gd` (`SECOND_DAY`, `FIRST_GARRISON`, `second_pending`, `intel`).
- **Garrison sizes:** `general.gd` (`garrison_day`).
- **Army orders:** dropped by one soldier in each opening attack (`campaign.gd` `drop`,
  `read_orders`). Saved as `civic.intel`.
- **The envoy:** moved to the morning of day 4. It also reveals the countdown.
- **Starter contracts:** `trade.gd` (`STARTERS`, `size_range`, `set_ship_by`, `pay_day`,
  `terms`). Starters don't count toward the contract-size growth.
- **The explore nudge:** `story.gd` `_on_trade_news`. Signing a first contract also opens the road
  (`company.unlocked`).
- **Off-road places:** two posts and the two small villages moved off the north road
  (`competition.gd` `OFF_ROAD`, `off_road`), with their spots saved in the game.

The plan as agreed:

- **Attack timeline:**
  - Day 1: the tutorial scout attack.
  - The scouts drop a note: "Attack the new village. If unsuccessful, attack again with 8 troops
    at 11 pm tomorrow."
  - Day 2, 11 pm: 8 troops.
  - Their note: "If unsuccessful, send a garrison (25 soldiers) to retake the village in three
    days at 11 pm."
  - Day 5, 11 pm: the first garrison. Then a garrison every 3 days (days 8, 11…).
  - The garrison countdown appears on the HUD only after you loot that second note.
  - River rushes start only after the first garrison.
- **The first three contracts on offer:**
  - Two are fixed:
    - 4 crates by the end of day 1, paid $20 on day 2.
    - 8 crates by day 2, paid $32 on day 3.
  - After the starters, contracts read "X crates by day Y" (usually day 2 or 3 after signing), paid
    on day 4, 5 or 6 depending on size and distance.
- **Contract sizes:**
  - Random between 20 and 100 crates.
  - Each completed contract raises the bottom by 5 and the top by 15: 25–115, 30–130, 35–145…
  - This replaces the 1.5–3× rule.
- **Tutorial:** after you sign your first contracts, it says to go and explore, since other
  villages may want your company and protection. It says to buy the donkey first.
- **The road to the first village:**
  - Only one specialist on the way. Today there are three.
  - Remove the tiny town before San Plátano, so San Plátano is the first village on the path.

### Batch 3: jobs and money (built by Claude, test suites not yet run)

How it was built:

- Shippers shorten voyages: 8% at level 1, +4% a level, 50% at most for the crew (`town.fleet_cut`).
  Deadlines use the normal voyage time, so losing a shipper can't sink a signed order.
- Farmers carry 4 crates a trip, +1 a level. Fruit waits in the storehouse until the first contract.
- Miners send 5 stone and 5 metal on the lumberjack's schedule.
- `town.wage_ok(cost, what)` guards purchases: the first click warns, a second within 8 seconds buys.
  Call it before any new way to spend money.
- Missed payroll (`town._walk_out`) costs a worker only once the dock is open.
- Each tree stores `strain`. `town.chop(i)` is in the field panel on the overhead map.
- `town.lookout("road" | "dock")` finds the guard on watch. Tower guards stay in their towers.
- A partner in trouble loses its slot until helped. Partners no longer send crates.
- Old tests that mention haulers, carry capacity or partner crates need rewriting.

The rules:

- **Jobs:**
  - **Farmers:** cut the fruit and walk crates to the dock. There are no more haulers.
  - **Shippers:** make deliveries faster or open longer routes, which means better contracts.
  - **The rest:** guard, lumberjack, miner, botanist.
  - All jobs go in one hiring chart that scrolls sideways.
  - The ledger and map split becomes 50/50.
- **Payroll:**
  - It runs at 11:59 pm.
  - Missing it loses one random worker for good.
  - Warn before any purchase that would leave less cash than the day's wages.
- **Lumberjacks:** 10 wood every 48 hours. Each level after the first cuts that by 4 hours.
- **Trees:**
  - A tree gives a bunch every 6 game hours (4 a day).
  - A tree keeps its banana variety until it's chopped down. A new variety needs new trees.
- **Banana stand:** someone must be assigned or nothing sells.
- **Guard posts:**
  - Each guard watches the front path or the dock and gives warning of where soldiers are coming
    from.
  - Once soldiers arrive, every guard goes to that side.
- **Partner villages:** no export revenue. A partner gives one extra contract slot and takes 5% of
  each completed contract.

### Batch 4: villages (built 2026-12-18; scripted run only, not play-tested, test suites not run)

Where it lives: `competition.gd` (`BUILDS`, `job_site`, `job_placed`, `draw_works`, `volunteers`,
`pick`, `welcome`, `fallen`), `build_mode.gd` (`start_job`, `_job_target`), `expedition.gd` (`rings`),
`world_map.gd` (`_draw_jungle`), `minimap.gd`, `settlement_board.gd`. Finished village pieces are saved
in `v.works`; people waiting to be chosen are in `v.picks`. `tests/test_partners.gd` still checks the
old rules and needs rewriting.

- **Quests:**
  - **Camp quest:** puts a big yellow search circle on the map, like a treasure-map hint, so you
    know which direction to search.
  - **Repair and build quests:** done in build mode, near the thing itself. No "Complete" button.
    They cost 15–25 materials, mixing wood, metal, stone and cloth.
- **Defense fights for each village:** 8 troops for the first, then 12, 16, 20, +4 each. You can
  loot the downed soldiers.
- **Winning a partner:**
  - You choose who moves to your town: 3 people from the first partner, then 4, 5, 6.
  - At least one has to be specialist quality (level 4 or higher in something).
  - Partners send no daily crates.
- **Settlement tab:**
  - It stays open while you place a piece picked from it.
  - Every item shows its cost in money and materials.

### Batch 5: combat (built 2026-12-18; scripted raids only, not play-tested)

The combat, movement and save test suites pass. The other suites were not run.

- `villager.gd` (`_find_spot`, `_use_spot`): guards look for cover up to 14 m away. It is stored in
  `person.shelter`, which `town.post_at` sends them to.
- `alien.gd` (`_wants_cover`, `busy`): support soldiers already used cover. Rushers below half health
  now do too, once each.
- `raid.gd` (`_watch_downed`, `_fetch`): 30 seconds down and the nearest free soldier comes. Warning
  at 18 seconds. Off in the first defense. Carriers walk at 0.6 pace. At most 3 people per
  raid (`can_take`), including anyone taken when the plaza falls.
- `peel_turrets.gd` (new) runs the Peel turret. `buildable.gd` holds its bananas and hits left,
  `save_game.gd` saves them, `build_mode.gd` repairs it (3 metal, 2 wood).
- On Hard there is no prisoner exchange, so people carried off go to a camp you can raid.

- **Cover:** guards and soldiers take cover when it makes sense.
- **Capture:** a guard or villager who stays down for 30 seconds is carried off by the soldiers
  and has to be rescued. The player still wakes at home after 10 seconds.
- **Peel turret:**
  - You or a guard man it and fire it by hand: twice the revolver's rate, similar damage. Auto
    turrets still fire by themselves.
  - Loaded by carrying a banana crate to it. It holds up to 120 bananas.
  - It breaks after 15 hits. Repair it in build mode.

### Batch 6: guns, boats, the workbench and specialist recruiting (built 2026-12-18, except the last four guns)

Build in this order, since two recruiting topics count guns and boats:

1. Guns, workbench and boats
2. Specialist recruiting

#### Guns

- **Guards no longer start with a gun.** Each citizen needs one you made and gave them.
- **First one from Captain Hale.** You buy a type of gun from him once. After that you craft as many
  more of that type as you like.
- **Crafting** takes wood, metal and gears, plus maybe crystals for automatic guns.
- **Supplying citizens:** hand guns out so they're ready when troops arrive.
- **Every gun counts:** 3 types of your own plus 10 citizens with one each is 13 guns.

| Gun | What it is |
|---|---|
| Banana Revolver | Already in the game |
| Banana Repeater | Already in the game |
| Banana bolt-action rifle | One shot knocks out a soldier |
| Tommy Banana | Submachine gun |
| Banana Cannon | Rocket launcher |
| Banana Mega Blaster 2000 | Handheld gatling gun |

Not designed yet: prices, recipes and stats for the last four guns. (The first two and unarmed guards are built: see Workbench.) Two things to look after:
the first defense and old saves both have guards who already use a gun, and the one-shot rifle needs
an answer for the heavy soldier, who has double health.

#### Boats

**BUILT 2026-12-18.** Test: `tests/test_fleet.gd`.

- Up to 4 boats. The second costs $150, the third $300 and the fourth $500 (`boat_prices` in
  `data/trade.json`). Buy them in L → Shipping. Each adds two contract slots, so four boats hold 8.
- Each signed order still gets one boat a night first. Spare boats then carry more of the orders that
  need it, so four boats can move 80 crates a night for one buyer (20 each before upgrades).
- The count is `town.civic.boats`; `trade.boats()` reads it. Saves with the old `second_boat` keep two.
- The ships you own lie at anchor off the pier (`_moor` in `town_world.gd`). They share the first
  ship's model and aren't solid.
- **Later (Justin, 2026-12-18):** up to 6 boats of 4 types (schooner, coastal steamer, tramp freighter,
  white liner). Some trips will need certain boats, and the recruiting topic may become fleet prestige
  (number and quality). Full brief for Astra: `docs/BOATS_BRIEF.md`.

#### Specialist recruiting

**BUILT 2026-12-18.** Test: `tests/test_recruiting.gd`. Pictures: `docs/recruiting_sheet.jpg`,
`docs/recruiting_pitch.jpg`, `docs/recruiting_promises.jpg`.

- All the numbers (topics, grades, promises, stars, bonuses, rivals' growth) are in
  `scripts/town/recruiting.gd`. The race is in `competition.gd`, the screens in `competition_cards.gd`.
- **Someone you sign moves in.** They're a resident with real job levels and start in the job they want.
  They're paid their salary and no wage. They don't quit over shortages or unpaid wages. If captured,
  their salary and perk stop until they're home.
- **Claude's drafts, for Justin to change:** the least they'll take (half their market salary), brass band
  $10 for 14 points, favorite job 10, 2% of contracts 30, boat $90 for 65, five bonuses (Repeater,
  Revolver, $40, 15 wood and metal, a cousin).
- **Rivals** pitch like you, offer a salary and make one promise each. They make one more for the kinds of
  specialist they like, and one more after a fortnight. They improve a fifth of a grade a day.
- **Balance, 200 simulated races each** (you pitch everything, $4 over the least they'll take): early on,
  $35 of promises wins about 1 in 4 and $85 wins nearly always. After two weeks with a C-ish company that's
  weak on defense and population, $85 wins about 1 in 4 and $175 nearly always.
- **Not built:** the statue, house, band and boat are points only. Nothing appears in town yet.
- Races from older saves start over and the gifts are refunded. Specialists already signed move in.

Justin's design, from his notes, whiteboard sketches and an NCAA Football 13 recruiting screen. Use
that screen for structure only. The art, colours and names stay ours.

**Naming:** "hero" becomes "specialist" everywhere the player can read it (menus, map, HUD, skills,
news, ledger). Internal names such as `s.heroes` can stay so old saves load.

**Specialists screen (K):** a spreadsheet, one row per specialist.

| Column | Shows |
|---|---|
| Select | An Open button. Up/down arrows move the selection, Enter opens it. |
| Face | Portrait with a star rating (out of 5) under it |
| Name | |
| Interest | Where you rank with them: 1st, 2nd, 3rd or 4th |
| Change | Green up arrow, red down arrow or yellow flat line |
| Job levels | One column per job: botanist, guard and so on |

**One specialist's screen:** face, name, stars, job levels and bonus perk (for example "owns a
Banana Repeater") across the top. Below are three tabs: **Overview, Pitch, Promises**.

**Pitch tab**

- 12 topics in three columns: **Category**, **Interest** and **your company's name** (your
  grade in that topic).
- Interest reads "Unknown" until you pitch that topic. What they like is never shown beforehand,
  so today's visible traits go away.
- Unknown topics are sorted by your grade, best first.
- 3 pitches per specialist per day for 4 days, which covers all 12 topics. The race lasts 4 days.
- Every specialist has 2 topics at very high, 2 high, 4 average, 2 low and 2 very low.
- Pitching reveals their interest and scores **interest x grade**. Points are kept and add up from
  day to day.

| Interest | Very low | Low | Average | High | Very high |
|---|---|---|---|---|---|
| Worth | 1 | 2 | 3 | 4 | 5 |

| Grade | D- | D | D+ | C- | C | C+ | B- | B | B+ | A- | A | A+ |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Worth | 0.5 | 1 | 1.25 | 1.5 | 2 | 2.25 | 2.5 | 3 | 3.25 | 3.5 | 4 | 4.5 |

A middling company (C+ to B-) earns about 80 to 90 points from all 12. Pitching is meant to be the
biggest source of points.

Examples: average interest x C = 6 points. Very high x A = 20 points.

**Promises tab**

- Price and points are always shown. Nothing here is hidden.
- Two promises per day for each specialist.
- Promises are worth a bit more than today. Draft: statue 35 points (was 25), house 50 (was 35).
- **Salary:** 2 points per dollar a day ($10 a day = 20 points). No down payment. Once
  they sign, the salary can never change.
- **Free promise:** they only work in the job they want.
- **Paid promises:** a boat, a statue, a house, 2% of all contracts and so on. Letter, phone call
  and gift basket go away.
- **Paying:** half when you make the promise, half when they sign. If you can't pay the second half,
  that promise stops counting and its points come off. If that drops you out of first, the next
  company gets them, if it can pay its own promises.
- **Losing them:** if they sign with someone else, your down payment is gone.

**Other rules**

- Finding a specialist first is worth 10 points (was 7.5).
- The private deal (pay up front, skip the bidding) is removed.
- The Change arrow compares your rank with yesterday's.

**The 12 topics.** Justin chose the topics. The amounts are Claude's draft, except his examples: 100
soldiers is a C+, 6 banana varieties is an A and 13 guns is about a B+. Each cell is the amount needed
for that plain grade. Plus and minus grades fall in between.

| Topic | D | C | B | A |
|---|---|---|---|---|
| Soldiers defeated | 20 | 80 | 180 | 350 |
| Bandit camps cleared | 1 | 4 | 8 | 14 |
| Partner villages | 1 | 2 | 3 | 4 |
| Guns owned (yours and your citizens') | 2 | 6 | 11 | 17 |
| Village defense (share of need) | 50% | 100% | 150% | 200% |
| Banana varieties researched | 1 | 2 | 4 | 6 |
| Crates grown | 50 | 250 | 800 | 2,000 |
| Crates sold | 40 | 200 | 650 | 1,700 |
| Contracts completed | 1 | 5 | 12 | 25 |
| Shipping boats | 1 | 2 | 3 | 4 |
| Population | 6 | 12 | 20 | 30 |
| Happiness above what the village needs | 0 | 5 | 15 | 30 |

**Work this needs**

- Specialists have one role perk today and no job levels, stars or bonus perk. All three are new.
- Rivals need grades, pitches and promises under the same rules, or the rankings won't be fair.
- Some topics need new counters (crates grown, crates sold, bandit camps cleared, guns owned).
- Yesterday's rank must be saved to draw the Change arrow.

**Workbench: BUILT 2026-12-18, with the Revolver and Repeater.** Staged like Justin's Fallout 4 picture,
in our colours and lettering. Pictures: `docs/workbench_revolver.jpg`, `docs/workbench_give.jpg`.
Test: `tests/test_workbench.gd`.

- `scripts/ui/workbench_screen.gd` is the screen. `card.gd` shows it in place of its paper
  (`{screen, keys}`), so pausing, the mouse and Esc work as before. Benches you build yourself use it too.
- Keys: up/down pick a gun, E craft, G give to a citizen, B open a crate, X take apart loot, Esc leave.
- Gun rules are in `town.gd`: `craft_spare`, `give_gun`, `gun_of`, `guns_owned` (ready for the
  recruiting topic), `unarmed_guards`. Spares are saved in `civic.guns`, each person's gun in `gun`.
- You need your own first: Remedios's kit for the Revolver, Captain Hale ($20) for the Repeater.
  After that, spares cost 2 wood + 5 metal, or 6 wood + 8 metal.
- A new guard takes the best spare by themselves. With none, they keep their head down, add no defense,
  and can still work a turret. Daily updates point out guards with no gun.
- Lupe and Beto bring their own revolvers. Anybody else on guard in the first defense is lent one.
  Guards in older saves keep a revolver. People you let go hand their gun back.
- **Captured people drop their gun** (Justin's rule). It goes back on the shelf once they're truly taken,
  and the capture card says so. Somebody rescued on the road still has theirs. When they come home they
  need a gun again.
- Only the capital needs guns for guards. San Plátano and partner villages still arm their own.
- A citizen's Repeater does 2.1x the revolver's harm, waits 1.8x as long and throws straight to 45 m
  instead of 25 m (`GUNS` in `villager.gd`).
- **To add a gun:** give it a model in `weapon_models.gd`, stats in `weapons.json`, a recipe in
  `town.json`, a place in `GUN_ORDER` (`town.gd`), a name in `GUNS` (`story.gd`), citizen numbers in
  `GUNS` (`villager.gd`) and a way to buy the first from Hale. Its name is already on the bench's list.
- **Mods:** later, made by crafting. There's room for them in the right panel.
