# Banana Company · Five Shores

Five founders have landed on the same island. See who can reach **$1 million in company value and $100,000 cash** first. Standings are checked when you end the day. Four computer opponents build, hire, compete for orders and defend their own ports.

Your $2,500 cash plus the $700 schooner gives you $3,200 in starting company value. The standings include purchased land, ships, carts, buildings in their current condition, and crates in storage or at sea. Unpaid wages reduce company value.

Double-click **Play Banana Company.command** on Mac or run

```sh
cd ~/Downloads/revolutn && zsh "Play Banana Company.command"
```

The launcher looks for Godot 4.7.2 in Downloads or Applications. The default scene is `scenes/island.tscn`. Each company starts with $2,500, an empty 16 × 16 terrace, two random employees, a dock and a schooner. Choose two level 2 founder skills and one level 2 specialty per employee. Founders also contribute level 1 to all other jobs. Assign at least one employee to farming to run a cart.

### Your first cargo

1. **T** suggests a next step. **B** opens the third-person builder. Use the arrow keys to switch rows and browse. Aim at the ground, rotate with **Q / E** and click the green preview. Hold Option to use the pointer. Press **B** again to leave.
2. In **Settlement → Shelter**, place a 2 × 2 timber floor ($30). Turn the doorway with **Q / E** and click to place it. Add three walls and a roof. Each side costs $15 and the roof costs $30. This gives you four beds for $120. Add a well and chicken coop. Leave room for the road at the two gold markers by the dock.
3. Under **Shipping → Production**, lay twelve dirt plots and plant a tree on each. Healthy trees can produce four crates per day apiece. Each farmer level adds 1% yield and partial bonuses carry over. Build a small warehouse for 80 spaces. Its shelves start empty and fill as crates arrive.
4. Lay a continuous line of road tiles from the warehouse edge to either gold marker. No diagonals. Buy a $100 donkey cart. It parks at the warehouse. Farmers automatically haul crates and keep their yield bonuses. Crates at the dock occupy storage space until the ship sails.
5. Press **O** to check the seven-day inventory ledger above the offers. Sign for 12 crates to Havana or 24 to New Orleans. Opening orders sail on Day 1 if ready and pay at Day 3 close. Each voyage needs a free ship. Pass an offer to open bidding. The financial ledger in **L** projects signed orders at midpoint prices. Actual proceeds depend on competing deliveries.
6. In **J**, click a job cell to reassign a worker or a scout's name to change their search. Build a generator and recruiting beacon to hire. Check **M** for partners and specialists. Build a lab and press **U** to research banana varieties and choose which to grow.
7. Press **Y** and choose **Start night**. The game runs production and dispatch, then launches a government attack at every port. Six soldiers attack on your first night. Every fifth night brings a larger offensive. Protect your warehouses, roads, defenses and generator.
8. Collect supplies after the fight and check **L** for repairs. Press **Y** to launch an optional raid or choose **End day** to settle accounts and start tomorrow.

With four road tiles, this opening costs **$809** and leaves **$1,691** before wages and defenses. Hold the mouse button and drag to lay a row of plots, plant a row of seedlings or extend a road. Once the route is ready, **T** can move past an offer without signing or declining it.

### Housing, needs and shops

Hold **Shift** to place adjoining timber floors. Aligned sections share an open passage. Enclose the outside walls, then place a roof or stack an **Upper floor**. Build up to four stories and press **E** in a room with a ladder to change levels. Each finished section provides four beds per story.

Check the top strip for beds, food, water, happiness and the deadline to fix a shortage. After a grace day, each day with unmet needs or unpaid wages sends one employee to the happier of your two immediate neighbors. They take their skills with them.

Under **Settlement → Utilities**, build a banana stand, rum stand, bakery, chips shop, leaf canoe workshop or Banana Repeaters. Local sales use surplus stock after contract reserves. Check **L** for the proceeds.

### Alliances and attacks

During planning, **Y** lets you pay $100 for a pact with one neighbor. Trade spare crates in lots of ten, buying for $60 or selling for $40. Your ally can provide covering fire and lets you raid the next port beyond theirs.

After defending, you can launch one offensive per night. Shoot a warehouse to disable it until repaired. Press **E** by a warehouse to steal crates, at a pier to sink a docked ship, or beside a downed employee to take them home. You can sink one ship and take one employee per raid. Use **Y** to retreat early. Expect retaliation after a future government attack.

### The land between companies

Follow the colored stakes around your lot. In **Settlement → Land**, aim at a neighboring 4 × 4 parcel to see the price and available timber. After you buy, exit Build and press **E** beside a tree for four wood. Loggers clear trees during the daily production pass. Clear the specific tiles you want to build on and keep the rest of the grove if you like. The stakes move with the boundary. A rival can claim disputed land first.

**F2** shows trees waiting for warehouse space. **O** shows competitors on each public lot. Check **M** for the last delivery from each partner. The defense preview marks nominal range and the mortar's inner blind spot. Towers require an active guard. Open **L** after a raid to see outstanding repair costs and jump into repair mode.

### Controls

| Key | Action |
| --- | --- |
| WASD, Space, Shift | Move, jump, sprint |
| Left / right mouse, R, E | Shoot, aim, reload, interact. Use E at your dock for ammunition or near fallen attackers for supplies. |
| B then R | Aim at a damaged building to see the repair price. Materials cover up to half of the bill. |
| B, T, Tab | Build, suggested task, island survey |
| ← / → outside Build | Watch Crown & Cane on the left or Imperial Fruit on the right. Press again to cycle the other rivals. |
| While watching | Click a crew member to follow them or the ground to reset. Scroll to zoom. Space shows the map, 1–5 select a company and Tab returns to your character. |
| F1 / F2 / F3 | Toggle cash, production and contract panels |
| J / L / O / F | Staff and founder skills, ledger, orders, fleet |
| U / M / N | Research, scout reports, company standings |
| Y or P | Night orders, alliances, raids and End day |
| Esc | Leave a panel or open help and save options |
| F5 / F9 | Save outside combat or reload the latest island save |

Planning is untimed. **T** guides you through building, contracts, staffing, scouts, a final settlement check and night orders. Revisit any decision before starting the night. Rivals visibly spend their daily actions as you plan. Battles run live and the day stays open for loot until you choose **End day**. Use **fn** on Macs where the function row controls media.

Island saves are separate from all earlier campaigns. Run `zsh tools/check_island.zsh` for the island regression suites in an isolated copy. The [five-company playtest](tests/shores_trials/README.md) includes separate controllers and an option for live combat. For a longer test of rival finances and fleet progression, run `ISLAND_RACE_DAYS=140 zsh tools/check_charter.zsh island_race`. That test uses a broken road and an injured farmer to simulate a setback. It omits live battles and player competition.

---

## Earlier game · Village Defense

Run the company from Puerto Platanera. Manage the farm, build the village and defend the plaza every night. Scouts find specialists and partner villages. Click a scout report to visit a village directly. [Future systems and playtest notes](docs/VILLAGE_DEFENSE_ROADMAP.md) are tracked separately.

## Play on Mac

```sh
cd ~/Downloads/revolutn && zsh "Play Village Defense.command"
```

You can also double-click **Play Village Defense.command** in Finder. Both launchers look for Godot 4.7.2 in Downloads or Applications. In the editor, run scenes/standalone.tscn for Village Defense.

Choose your founder, company and difficulty. **Step Ashore** starts you in third person with $1,000. Walk to Doña Remedios and press **E** to buy the village for $100. Loading an established company keeps its existing progress.

Village Defense records local playtest data automatically and keeps separate checkpoints every five days. See [Playtest recording and reports](docs/PLAYTEST.md) for the offline charts, replay instructions and opt-out.

## Taking a turn

Planning is untimed. **T** opens the next decision. Press it again to move on, leaving undecided offers available until their deadlines. **B** opens the builder over your village. **Tab** opens the overhead survey.

1. Follow the compass to hire Lupe and Beto with **E**, then build the Banana Revolver at the workbench. Defend the plaza against six soldiers. This counts as the first night's defense. Left click fires, **R** reloads, **X** takes cover and **H** eats a banana to heal.
2. Meet the arrivals at the dock. Collect their building supplies and two seedlings, build a cottage with **B** and hire the new residents as scouts. Click either scout’s name in **Settlement → Hiring** to switch targets. With both searches active from Day 1, expect a specialist on Day 2 and a village on Day 3.
3. Plant the seedlings in **Shipping → Production**. The introduction selects your first small warehouse for placement. Later, use **B → Shipping → Storage** for additional warehouses. New trees start producing the next day. Warehouses add 80, 160 or 320 spaces each.
4. Buy a $300 donkey cart in **B → Shipping → Vehicles**. Any available farmer can drive it and keep their yield bonus. Select a contract on the right to review and sign it. The seven-day forecast shows the sailing and payment dates. Opening offers sail on Day 1 and pay at the close of Day 3. A ship is booked until its return day, so two simultaneous departures require two ships.
5. **Operations → Production** tracks trees, storage, dock transport and ships. Each mature tree yields four crates per day. Each farmer level adds 1% to the daily harvest. With eight farmer levels, 14 mature trees yield 60 whole crates on the first day and the remaining fraction carries over. Warehouse space limits how much you can store.
6. On subsequent days, **Start Raid** begins a live defense. Loot the field, repair damaged buildings with **E** or **Settlement → Defense**, and make any last purchases. **End Day** settles the business once. Review cash flow, achievement progress and tasks, then open the **Banana Land Gazette**. Closing it returns you to the village in third person with tasks on the right.

## Building from the village

Use **↑ ↓** to move between the three rows, **← →** to browse and **Enter** to select. Walk and aim while browsing. Hold **Option** on Mac or **Alt** to click the tabs, item tiles and side panels. **Settlement** includes defenses, housing and services. **Shipping** includes ships, vehicles, warehouses, plantation expansion and upgrades. **Supplies** buys the materials missing for the selected building. Place it on the ground with a left click, rotate with **Q / E** and finish with **B**.

| Key | During planning |
| --- | --- |
| **F1**, **F2**, **F3** | Toggle Finances, Production and Contracts independently. Choose a separate set while walking. Use **fn** with these keys on Macs with media keys. |
| **P** in the builder | Track one purchase. The Finances panel shows the skill or cash needed, or the first morning you could afford it based on the seven-day ledger. The estimate includes missing materials. Click the plan to return to that item. Planning reserves no money. |
| **K**, **I**, **M** | Open Specialists, Villages or Scouts while walking. In Build, **M** changes construction material. |
| **L**, **U** | Open the full ledger or founder skills. |

Side panels show today and the next four days. Finances tracks cash and profit, Production reconciles crates from opening to closing stock, and Contracts lists sailings and estimated payments. Offers and pending bids stay separate from signed totals. In **Build**, scroll for details or select a heading to open the full seven-day journal. On foot, extra contracts collapse to a summary.

The **Tomorrow** line highlights incoming payments, returning ships, scout reports and bids. Compare your achievements with your closest rival on the right. **Race** opens the campaign standings. Auction results, prices and damage can change the outlook.

The first three level gains take 12, 20 and 30 XP. Spend your skill points when the village is safe. New building cards show their benefits, health, price and materials. Under **Staff**, select a resident's name to see their contribution and promotion progress. Scout names switch search targets.

## Trading by city

In **Commerce → Contracts**, an ordinary contract is one full shipment on the next day. Stage crates at the pier in advance. A ship can return before the customer pays. Havana and New Orleans pay two days after sailing, Miami and Houston three, New York and Boston four, and Liverpool five. Rail adds a day up to the five-day limit. Missing the sailing incurs a penalty.

- **Price.** The two prices on an order are the minimum and maximum per crate. One supplier earns the maximum and four earn the minimum. For a $6–$9 order, two suppliers earn $8 per crate and three earn $7. The calculation counts distinct companies delivering to that city on the payment day, including your own. Two ships from one company count once. Unshipped promises do not count.
- **Competitive bids.** Pass a private order to open bidding for the other companies. When bidding on someone else’s pass, offer one discount per crate. A $0.50 discount shifts a $6–$9 offer to $5.50–$8.50. The biggest discount wins at close and commits your shipment. Check the seven-day shipping and payment rows before bidding.
- **Emergency orders.** Two per week offer a fixed $12.50 per crate for ten spare crates to Havana. Sign with inventory already on hand, then ship and collect the next day if the port is open. Declined emergencies expire.
- **Markets.** Select a city to compare recent prices, arriving crates, delivery history, orders and port warnings. A $35 report covers seven days in that city and uses rival commitments to estimate the odds of each payout. The likely range covers at least 80% of modeled outcomes. Neither forecasts nor competing bids rewrite a signed agreement.
- **City news.** Hover or focus the (i) button for dated stories. **Company → Newspaper** includes the morning report, rival activity and warnings. Demand shocks affect new quotes. Disruption risks can raise an offer, discourage rivals and postpone payment until the port reopens. A delayed cargo competes on its new payment date. Use **Research lab → Meteorology** for earlier warnings and more precise odds. With Universal Language at Politician II, hire a private crew before a strike for $45.
- **Banking.** Compare the cash forecast in **Company → Banking** before borrowing. A five-day loan costs 20% total interest, ten days cost 30% and fifteen days cost 40%. Payments start tomorrow. Unpaid installments compound by 10% each late day, rounded up to whole dollars. Try negotiating with another company under **Commerce → Trade**. Outstanding debt reduces your business value.

## Defending Platanera

Open **Settlement → Defense** in the journal to review damage, repairs, guards and past attacks. Yellow repair labels appear above damaged buildings. Guards and fortifications contribute to defense. The settlement needs one defense point per six residents, rounded up. **Start Raid** shows how many warehouses are in turret range. Check ammunition, staffing and sight lines yourself. The approach is revealed when combat begins.

From Night 4, the government sends one extra soldier for each business value threshold reached that morning ($10,000, $50,000, $150,000, $400,000 and $800,000). The morning report tracks damaged buildings, storage lost and turret performance.

| Night | What to prepare for |
| --- | --- |
| 1–3 | Six soldiers in the introduction, then twelve. Fast infantry join the third raid. |
| 4–5 | Thieves and snipers arrive. Night 5 opens a second front. |
| 6–10 | Heavy infantry, captors, saboteurs, medics and rocket launchers arrive in that order. Night 10 and later fifth nights hit all three fronts. |
| 11–15 | Torch bearers appear on Night 11. Expect field artillery on Night 12, second chances for some soldiers on Night 13, and a battleship on Night 15. |
| 16 onward | Armored carts appear on Night 16, officers on Night 18 and elites on Night 20. Field guns return on nights ending in 2 or 7 and every tenth night from Night 20. Battleships return every ten nights after Night 15. |

About a quarter of the soldiers provide covering fire, half attack the defenders, and a quarter go after crates, downed residents and buildings. Stop a saboteur during the four-second fuse to disarm the charge. Knock out a fleeing captor to release a resident. Officers improve nearby troops' speed and accuracy.

**Every fifth night**, keep yourself or a conscious guard within 15 m of the flag. If the government controls it for 25 uninterrupted seconds, the garrison withdraws after uprooting up to four trees. The last tree survives for seed. On other nights, an overrun burns fruit on up to two trees, which recover.

**Bombardment.** Leave a marked circle before its four-second timer runs down. The impact point stays fixed. Disable a field gun or knock out both crew. At sea, sink the hull or silence both turrets. Each surviving gun has five rounds. The last volley can still land after the battery is disabled.

**Counterfire.** Place a Gatling or mortar in Build → Defense. Load it with **R** from personal ammunition or bring a crate. Use **E** to take the gun or let a guard crew it. Mortars use five bananas per shell, with a 12–80 m normal range and up to 220 m against marked batteries. Aim near a battery to see the firing arc. Manned Gatlings reach 145 m against batteries. In **Research lab**, a working bench and a botanist allow one defense upgrade per day, alongside crop research.

| Project | Price | Effect |
| --- | --- | --- |
| Reinforced structures | $250 + 4 metal | 25% less blast damage to buildings |
| Coastal cannon | $450 + 6 metal | Adds a 220 m heavy barrel to manned Gatlings. Heavy shots cost three bananas. |
| Armor-piercing fruit | $300 + 4 metal | 50% more damage to enemy guns, turrets and hulls |

**Repair or rebuild.** Eligible player-built structures run at full output above 75% health, 75% output above 50%, half output above 25%, and shut down at 25% or less. At zero they become rebuildable ruins. Scenery and roads stay intact. Stored cargo survives a capacity drop, but intake is capped until space reopens. In **Settlement → Defense**, review the cost for each structure, repair individually or repair all. Partial repairs use half the damaged share of construction materials. Rebuilding needs 75% of the original material quantities, rounded up.

## Village visits and trade roads

A visit takes you straight to the council flag during planning. Check the illustrated briefing for the task, attack strength, export share and benefit. Use **E** at the flag or **Tab** to reopen the council. Donate fresh crates from storage or the dock, plant fruit, or use the yellow work site for construction. Donated crates leave your export inventory. **B** opens local defenses. Choose **Defend** when ready. The first partnership needs a win against eight soldiers. Each additional partnership adds two. Rival villages require a successful challenge before they offer their mission.

**Return to Platanera** resumes the same day. Retreat preserves completed work and the remaining opposition. You still need to defend your home that night. A save made during a peaceful visit resumes at home with village work preserved. Finish or retreat from a village fight before saving.

Use **Republic → Villages** or **Operations → Vehicles** to build a road, then send a cart. Road construction costs $50 plus $25 per started 100 m of the freight route. Export shares are reserved at settlement. The cart delivers the money to the partner and brings crates home. Keep the dock cart working so your exports can still sail.

## Company progress

Build a research bench and assign a botanist to develop new varieties. The lab can buy an extra day of research for $100 once per day. Track independence through **Path to the palace** in the journal footer. Earn 20 of 25 marks, at least three in each category, reach $1,000,000 in business value and reserve $100,000 in free cash. After declaring, cover payroll, complete an export and hold the plaza on the final night.

**F5** saves, **F9** loads and **F8** restores the daily checkpoint. Village Defense uses `user://saves/village_defense.json` and `user://saves/village_defense_morning.json`. Exploration uses separate files in the same Godot data directory. Graphics settings are shared.

Run the standalone checks in a disposable copy with `zsh tools/check_charter.zsh field_desk village_daily village_opening charter_exchange charter_market_events charter_contract_rates charter_rival_markets charter_morning_news village_finance village_tactics village_damage village_siege village_offensive village_orders village_defense village_supply village_progress village_calendar village_yard village_journal village_scouts village_visits village_visit_sites village_roads village_flanks charter_calendars`. The progression check stages a late-game company and resolves combat programmatically.

## Play the exploration campaign

```sh
cd ~/Downloads/revolutn && zsh "Play Exploration.command"
```

Start with $1,000, fourteen surviving trees and a schooner in the Republic of Platanera, 1910. Defend the grove, build a settlement and follow competing companies into the jungle. A rival can already be at the negotiating table when you reach a new village.

Read the [exploration and company notes](docs/CHARTER.md) for the changes, save policy, verification and known limitations.

See the [current player interaction guide](docs/INTERACTION_GUIDE.md) for controls, quests, trade, partnerships and combat.

Enter your founder and company names, pick a difficulty and choose **Step Ashore** or press Enter for a fresh start. **Resume Saved Game** appears after your first manual save. Esc opens the pause menu on foot. The manual save uses a single slot under `user://saves/banana_company.json` in the separate **Banana Company - Exploration** user data directory. Start fresh here. Leave any earlier campaign or weekly saves in their own folders. Use F5 to save and F9 to load during play. On Macs with media keys, use fn with the function keys.

Choose **Graphics** on the title screen or press **Esc** on foot. Balanced targets 30 FPS with reduced shadows and 85% 3D resolution (70% in crowded raids). Low power caps at 24 FPS with 70% resolution and no directional shadows. High restores full resolution, longer shadows and a 60 FPS cap. Menus and text stay at native resolution. The preference is saved separately from your company. Unfocused windows are limited to 10 FPS. Time still runs in the background unless you pause.

For a short recruiting tryout, double-click **Preview Recruiting.command**. This starts a separate staged scenario with $180 and a final-round decision in 20 game minutes (20 seconds of unpaused play). Make a few pitches and promises, close the menu and check **K** when the decision comes through. Preview saves are temporary and separate from the campaign.

## Exploration campaign walkthrough

1. Press E to accept Remedios’s $100 offer. You have $900 left and 12 employees. Make the revolver. Lupe and Beto already guard the road. You start with five wood, five metal and five stone. A full game day lasts 16 minutes at normal speed.
2. Meet Chencho and plant two more trees to reach 16. He and Tomás already work on the farm. Head down the beach to Bahía Bonita. Defend its dock against two launches carrying 15 soldiers each, choose two volunteers and build their cottage.
3. In **L → Operations → Production**, buy any missing materials and place a small warehouse. In **Logistics**, buy a $300 donkey cart and assign one farmer to **Warehouse → Dock**. Keep another farmer in the field. In **Commerce → Shipping**, sign the 20-crate Havana order. The schooner returns after 16 game hours. Payment is $125 gross at the next 11:59 pm close.
4. Use **M** to check discovered councils, territory, roads and rail. Expand production through partnerships, use **Markets** to open inland destinations, and check **Revolution** for progress. Visit rival harbors or open **L → Republic → Trade**. Check **Competitive bids** before 11:59 pm. **Company → Office** lists the next expansion requirements.

After the tutorial, defend the road and dock at 11 pm every third night from Day 4. Watch for one or two smaller raids each week. To secure a village, complete its task and choose when to start the one-hour countdown. Expect eight soldiers at your first outside village, then two more for each additional partnership. Press **E** to man a Peel turret. When carrying no crate, press **R** at the gun to load six spare bananas.

Storage starts at zero. Build as many warehouses as you can fit with **B → Utilities** or from **Production**. Small ($50), medium ($100) and large ($150) warehouses add 80, 160 and 320 spaces respectively. Fruit on vehicles and at the dock still counts until departure. Racks and cold storage add 40 spaces each once you have a warehouse.

### Daily accounts

You and the three competitors each start with four farmers, two guards, two salespeople, two lumberjacks and two miners. These 12 level 2 employees cost $96 per day. With the active schooner, set aside $102, or $104 with the first cart. The first crew payment comes at 11:59 pm. **L → Settlement → Hiring** shows jobs and pay.

A mature tree produces one 30-banana crate every six game hours. Each active farmer level cuts ten minutes off the cycle, down to two hours. At base speed, 16 mature trees yield 64 crates a day with prompt picking and enough space. Build the church on the marked plaza site after the first defense. One eligible resident leaves every 24 hours that needs remain unmet.

Contracts, wages and final pitches settle at 11:59 pm. At midnight the calendar rolls over and new offers open. The Revolution requires $1,000,000 of business value and $100,000 in free cash alongside the existing achievements. See the [daily economy notes](docs/DAILY_ECONOMY.md) for the price comparison, campaign targets and save behavior.

## Campaign checks

See the [verification record](docs/CHARTER_VERIFICATION.md) for the 31 active suites and legacy comparison.

Run the checks in a temporary project with isolated saves. With no arguments `zsh tools/check_charter.zsh` runs the active suite. The older industrial runner also has historical scenarios with pre-charter rules. For a short smoke test use the selection below.

```sh
zsh tools/check_charter.zsh charter_opening charter_forecast charter_auctions charter_rollover
```

<details>
<summary>Historical playtest notes and tests for the previous campaign</summary>

The controls, timings, expansion and raid rules below describe the earlier version.

## On foot

| Control | Action |
|---|---|
| WASD, mouse | Walk and look around |
| Shift, Space | Sprint and jump |
| E | Talk or interact. Hold when a progress bar appears. |
| Tab | Open management where you stand |
| J | Hire and assign the local crew |
| K | Specialists |
| G | Ride or dismount Canela after buying her from Remedios for $24 |
| L | Open the production journal and management tabs |
| O | Cable Office: buyers' telegrams, your contracts, the pier and sea chart, improvements |
| H | Eat one banana to restore 10 health, up to 100 |
| P | Inventory and current objective |
| B | Construction |
| Z | Rest at the plaza or within 3 m of a bed |
| T | Sim to next event at 16× or return to normal speed |
| Esc | Close a card or open the pause menu |
| F | Hold to run at 4× while exploring |

## Earlier campaign notes

The following notes describe the pre-industrial prototypes. Their prices, charter, controls and schedules are historical. Use the current guide above for play.

### First morning

1. Follow the gold diamond up the road. Press **E** at Doña Remedios in the plaza. Accepting the $50 field and defense deal means soldiers reach the village **one game hour later** (30 real seconds). Menus pause the clock.
2. Go to the workbench in the old house. Use her reserved kit for the Banana Revolver. She gives you 20 bananas: six loaded and 14 spare.
3. Open **J**. Click Guard beside Lupe and Beto. Each worker is paid **$1 a day per skill level** in their job at 6 pm: Lupe is a level 2 guard, so she costs $2.
4. Defend the north road. Left click throws a banana, **R** reloads, **X** at the boulder takes cover, **H** eats a banana for 10 health. Knock down all six. The first group stays until all six are down. Near the farm boulder the marker tracks the nearest collector.

## Chapter 1 · A place to stay

1. Talk to Don Chencho after the raid. Harvest both trees with **E** and plant those two crates on empty mounds with **E**. Assign Chencho and Tomás to Farm in **J**. Captain Hale opens the dock.
2. Find Nico and Nena beside their bags in the square. They fled an occupied village. Visit Hale and buy the missing cottage supplies. He counts what you already own toward 8 wood, 2 metal, 2 cloth and 2 stone.
3. Press **B** near the green lot. The build menu selects **Village Cottage**. Aim at the plot and left-click the green preview to place a two-resident home. Return to the couple in person. They join as salespeople. The well works from the start and your bed is behind the chapel.

## Chapter 2 · The banana business

Press **L** for the live overhead journal. Choose **Open Shipping**. Compare the next 24 hours with the mature grove’s potential. Four mature trees picked promptly yield up to 24 crates per day. New trees take a full day to bear fruit.

Shipping lists signed orders first. Green offers fit alongside them, red offers show the shortfall or restriction. The forecast models one buyer per boat at each noon sailing, freshness, available workers and one trip per hour at each farmer’s carry limit. It assumes prompt harvesting and uninterrupted work. The captain loads only what's needed and moves to the next signed order. Incoming cash is an estimate until delivery. Daily profit is sales less all booked costs including purchases, excluding loot.

The first Havana order is four crates on the next 10 am ship. Six more for the ship after it wait on the board. Choose **Sign and load** on the Havana order. Signing turns on Dock delivery and clears manual reserves. Boats leave at 10 am. Time continues while you watch from above. Check **L → Shipping** for the number of fresh crates missing, the last sailing and the arrival time. A late order pays only a quarter. Six good crates earn $36 on arrival. Compare that payment with daily wages in **J**.

Reinvest by planting a fifth tree or expanding your field. A harvested crate costs you a possible sale. A banana crate from Hale costs $15 and goes straight into your hands. The field starts at eight plots including the two original trees. Each purchase adds four plots for $25, $50, $75 and so on. The two starting lanes grow longer before the next lane opens.

Exploration is optional during the lesson. A new village can bring workers and farmland. Buy Canela from Remedios for a quicker journey. Specialist bidding opens through discovery and is optional.

## Running the village

At normal speed, one hour takes 30 seconds and a full day takes 12 minutes. **L → Shipping** sets harvest priority. **Replant** queues stored crates for farmers until the field fills. **Dock** resumes sales. Both settings enable delivery and reset manual reserves. Crates already committed to planting stay queued.

Sell watches ($2) and necklaces ($3) to Hale after opening the dock. He sells materials in fours (wood or cloth $4, metal $8, stone $12) and buys them back at half price. Soldiers can also drop cash, bananas and at most one each of wood, metal and stone.

- **Replant two trees.** White timers show hours and minutes until harvest. A green check means ripe. Hold **E** at a ripe tree to cut and carry one crate of ten bananas. Hold **E** again at an empty field mound. After the raid, accept Don Chencho’s request. The dock opens once you have planted both trees and assigned Don Chencho and Tomás as farmers. Saplings take 24 game hours to produce their first bunch. Mature trees regrow a bunch in six hours, including after theft. Every farmer level takes 10 minutes off, down to two hours.
- **Hire in J.** Gold cells suggest assignments. Green cells show current jobs. Point at a job to preview the cost or click a name to see details and release someone. Farmers harvest, tend and plant. Pick up a highlighted crate with **E** or let a farmer carry it. Farmers hold the first two crates in storage for the grove. Use **Tab → Field** to plant from storage. You can also pick a crate up at the storehouse and plant by hand. The first two planting crates come from the harvest.
- **Sell surplus fruit.** Let Nico and Nena sell once they move in: each raises the price of new contracts by 2% per level, added together. Keep Chencho and Tomás farming and Lupe and Beto guarding. Farmers walk crates to the dock until you build a cart for a salesperson to drive, for 12 wood, four metal and $15. Change automatic delivery and reserves in **J → Sales & profit**. To try Sun Gold, hold back two crates and cross them with a level 3 farmer. It pays $4 more per crate.
- **Manage wages and sleep.** Pay the first day on hire, then $1 per job level at 6 pm. Idle staff cost $1 a day. Check **J → Payroll** for the cost of keeping the crew. The clock rolls past midnight with no planning screen. The dock trades around the clock. After 16 hours awake you lose sprinting. Use **Z** beside a bed or in the plaza to sleep for up to eight hours. Workers keep going and the warning bugle wakes you.
- **Improve happiness.** Use **L → Settlement → Public works & dividends** for public works, statues or a $1 dividend per citizen. A dividend lasts through the next day. Restoring the grove and welcoming the family improve village happiness.

## Contracts, rot and shipping

Four level 2 workers cost $8 a day. Four regular galley sales bring in exactly $8. To save for a donkey ($12) or field expansion ($30), compare export orders in **J → Sales & profit**. Check fresh crates at the pier and the last sailing before you sign. Keep cash for wages while the fruit travels. **Resume galley** pauses contract loading for new cash sales. The order deadline still applies.

- **Fruit rots.** A crate starts ageing when it's cut and turns brown after 4 game days (96 hours), wherever it is: field, storehouse, pier or ship. Brown crates are worth nothing.
- **L → Shipping → Boats** shows the fleet, prices and routes. You can own six boats. Every boat adds two contract slots. Partners add flexible slots. Each morning brings as many regular offers as the day number, plus one with Telegraph.
- **Sign contracts** with the required salesperson level and vessel. The free schooner carries 18 crates to Havana or Miami. Another costs $75. The $150 coaster carries 25 crates, takes 20% less time and also serves New Orleans and Houston. Boats leave and land at noon, and each vessel takes one order. Orders your boats can’t carry in time can’t be signed. The marked order loads first, and spare ships help with larger orders.
- **Meet it or lose most of it.** A contract met in full pays its price for every crate landed. Miss the deadline and the buyer pays a quarter, and your reputation drops two stars. With nothing loading, the galley buys four crates a day at $2.
- **Improvements** (Cable Office → Improvements): Paraffin Dip and Pick Them Green make fruit last longer, Ice Hold halves ageing at sea, the Twin-Screw Steamer cuts long voyages by 30%, in whole days, a Second Hold carries 20 more crates and the Telegraph Line adds a daily offer.

## The General’s campaign

**O** opens the Cable Office. Check the forecast before signing. Choose the source village for each new order. Only sound crates from that village can sail against it. A red warning marks a threatened source. The overhead ticker carries the forecast too.

**L → Settlement → Repairs, evacuations & captives** shows dispatches, depot condition and captives. Before a raid, you can evacuate San Plátano by road. Production pauses until the crew returns. Use Recall to send them home.

- **Normal** starts with 6, 8, 11, 15, 20, 26 and 35 collectors. Each later day multiplies the previous total by 1.33, rounded up. The General divides one noon force between owned villages. Stored fruit and recent knockouts influence the split. Normal gives day-ahead estimates. At strength 20 a second raid at 9 pm targets one village with 35% of the daytime strength, rounded up.
- **Easy** keeps the first six, then scales strength to 78%. It gives exact forecasts, protects the last three stored crates and lets a broke grower ask for a cutting. Captives return after two days.
- **Hard** keeps the first six, then scales to 120%. It only warns on the day of the raid. There are no prisoner exchanges. Captives who reach the road stay gone in this build.
- Day 1 starts when you agree to help Remedios. Expect the first group near the farm about one game hour later. Later raids give a three-hour warning. Up to 40 collectors are deployed at once. Reserves arrive as space opens. Retreat can send unused reserves home. A technical limit of 10,000 applies to the total order.

### Saving people and territory

Snatchers carry downed residents away. Stop the carrier before the road exit to save the captive and preserve their job. From strength 8 look for torch carriers. From 12, watch for banana rockets targeting structures and depots. Sergeants at 16 can rally a fallen ally once. At 24, slow armoured carts absorb extra hits.

A village is in danger when its depot takes two hits, at least one crop has burned within 12 game hours and the local crew is down or absent. Collectors must hold the plaza for 30 seconds in San Plátano or 60 in Puerto Platanera. Get within 15 metres of the plaza, drive them off or repair the depot in the journal with four local wood and one metal. A standing resident can also stop the countdown.

If San Plátano falls, the General takes its surplus fruit and remaining nearby residents, halts production and adds two collectors to his force. Go to the flag, press **E**, clear the garrison and use **E** again. Fields take 12 game hours to recover. Captives stay on the list. Losing Puerto Platanera ends the run. Reload a manual save or return to the title.

On Normal and Easy, choose **Track mountain crossing** under Repairs, evacuations & captives. Follow the diamond to the south bank and pay $8 per captive. Reassign freed workers. If carried off yourself or knocked out far from a friendly settlement, choose a resident to lead. If nobody is available, Remedios calls a relief organizer. Once the founder is free, you can switch back from the journal.

Puerto Platanera and San Plátano share the defense system. The smaller villages run their own cooperatives.

## The competition

Open Chapter 2 in the journal to start competing with Imperial Fruit, El Dorado and Paradise Produce. **K** opens the Specialists sheet. Rival companies have simulated budgets, bidding preferences, scouts and research programs.

- **Recruit.** Ride north to gold flags and press **E**. Each post can reveal one visitor a day, and rivals scout too. Every company then has four days to pitch and make promises. The most points signs them, and they move to town.
- **Win them over.** Three pitches and two promises a day for each specialist. A pitch scores how much they care times your grade. Salary is worth two points a dollar. Promises cost half now and half when they sign. `scripts/town/recruiting.gd` holds every number.
- **Villages.** Discover the 20 councils on foot or by donkey, choose partners for their local benefit, satisfy their requests and defend their flags. Open **M → View** or **L → Missions**. Choose **Track** to show one yellow search area. Press **E** when the completion notice appears to reopen that council.
- **Exports.** From Day 3, check **L → Shipping** at noon. Competitive orders close at 6 pm. The lowest eligible price wins and signs automatically. Reputation breaks ties.
- **Lab.** Assign botanists, choose a research target and collect the seed from the office. Grow rare fruit for specific buyers.
- **Freedom.** Earn 20 achievements with three in each category, keep three active partnerships and save $5,000 beyond wages. Open **L → Revolution** to declare or respond to a rival. See the [interaction guide](docs/INTERACTION_GUIDE.md) for all 25 achievements and the 72-hour campaign.

## Building

Press **B** on foot or overhead. **← →** change pieces, **↑ ↓** or the wheel change rows, and **M** cycles Standard, Wood, Metal and Stone. Rotate with **Q/E** on foot or **R** overhead. Click a green preview to build. On foot, **R** scraps the targeted piece.

- **Beds** are in the second row. On foot with Standard selected, press **9** then **→**. A standard bed costs 2 wood and 2 cloth. Captain Hale sells cloth. Aim at the floor to place a bed.
- **Homes** for the Alcázars need a cottage or two sheltered beds at the green plot. Lay floors, enclose all exterior edges with walls and a doorway, cover the space with roof tiles, then speak to the family in the plaza.
- **Stairs** use two cells. Leave both clear overhead. Select a floor and aim at the stairs to snap a landing beyond the top step.
- **Water pump** needs the brass seal across the north bridge. Choose the pump in row three and place it on dry ground within 8 m of the river. Try east of the field. The standard pump costs 4 wood and 4 metal.

## Settlement and growth

**L → Settlement** compares capacity and demand for the capital. Early on, four homes, the kitchen garden, the well and two guards cover four residents. A cottage houses two more. Once the grove is replanted, a shortage starts one shared 48-hour countdown, shown top right. Orders found on soldiers put the next attack there too. A chicken coop costs $30 and 4 wood, a dairy cow $40 and 6 wood. Fix every shortage before it ends or one resident leaves. A continuing shortage starts another countdown. A kitchen crate feeds three people for the rest of the day. The kitchen takes stored fruit before planting and sales.

Pick a building under Settlement, hover over known land and click a green preview. Click the chapel or a home outside build mode to inspect it. Paved paths are decorative. Farms and utilities add capacity when placed. Manual peel turrets need you nearby holding **T**. Turrets share ten shots per stored crate.

Build a radio tower and use **Hiring** to assign a recruiter. A settler applies every 72 hours, four hours sooner for every level of every recruiter on the air (12 hours at the soonest). A recruiter specialist takes off eight more. Raids pause broadcasting. Applicants show up in **Recruiting**. Choose the capital or a signed, unoccupied San Plátano. The placement is permanent. The first roster has twelve applicants.

Open **Skills** to spend one point per level. Level 2 costs 20 XP, then level 3 costs another 30 XP. Each enemy knockout grants 1 XP, a crate sold locally or delivered on time earns 0.5 XP, placing a new build earns 3 XP, and discovering a village earns 4 XP if you arrive first or 2 XP if a rival arrived first. Grove and welcome bonuses also count. Each skill has three ranks. **Leader** gives you a minute before soldiers carry off a downed citizen, then +1 from every building, then a level for everyone at no extra pay. Negotiation applies to newly generated offers.

## From above

Press **L** for the live overhead map with the business journal on the left 40% of the screen. Press **L** again to hide or show the panel. **Tab** on foot opens the map alone. Both views start at normal speed. Detailed reports, auctions and dialogue pause while open. Move with WASD, turn with Q and E, and scroll to zoom. Home recenters on the entrepreneur. Walk through the world to uncover clouds. Moving the camera alone never surveys new land.

- Click a name to see what that person is doing, hire them or change jobs. **Crew** lists everyone. Click an assigned role again to leave someone idle.
- Click a field mound to inspect its growth or plant there. **Field** lets you reserve harvested crates. Farmers plant available stock and tend the field while time is running.
- **Warehouse** sets how much fruit stays in storage. **Cart** lets you buy the horse, dispatch a load or change automatic delivery. A salesperson must be available to drive. A parked cart earns nothing.
- **Books** estimates trading profit if the unreserved harvest reaches the ship. The estimate excludes land and equipment. Sales and costs update through the day.
- **Build** opens the piece selector. Use the arrows, hover over known village ground, and click to place a green preview. R rotates furniture. Right-click or Done exits construction.
- Space pauses and resumes at your last speed. Keys 0, 1, 2 and 3 select ½×, 1×, 2× and 4×. A raid alert returns accelerated time to normal speed. Tab returns to your character.

## Optional expansion · San Plátano

1. Open Chapter 2 and buy Canela from **Doña Remedios** in the plaza. Explore the northern road.
2. For a convenient first trip, use **K → Supplies → Keep 3**. Once there are three good harvested crates, stand at the capital warehouse and pack them in the relief row. Return the reserve to your preferred level. You can also earn trust through construction without donating fruit.
3. Press **G** with empty hands to ride Canela. Cross the north bridge, follow the winding dirt road through the pass and use **E** to meet specialists and councils. Bring 10 wood and 4 metal from the capital warehouse for both repairs. The rock crossing is passable on Canela before the cart bridge is repaired.
4. Meet **Doña Luz** by the flag. In **K → Supplies**, unload the wood, metal and cloth. **Council** lists four requests. Repairing the bridge, reopening the sawmill and donating the three crates earn 65 trust including the initial five. The alternative housing project needs two beds in fully enclosed, roofed rooms with floors and a doorway. Build with **B** or from explored ground in **Tab**. Each village uses its own supplies and housing.
5. At 60 trust, negotiate a permanent charter. Adjust the signing grant, daily wages, guaranteed jobs, share of red banana sales and optional clinic. The council requires 85 support. Sign in person with Luz. The company pays both villages from one treasury. Unpaid wages or very low trust or happiness can lead to a strike. Use **Council** to settle back pay and issue a dividend.
6. Open **K → Crew**. Choose a name to appoint a manager. Higher leadership shortens trips. Delegation fills guaranteed jobs and lets the manager buy metal at dawn within your daily budget. Use **K → Company → View** to inspect either village. Your character stays where you left them. Sleep with **Z** at the northern depot or near a bed.
7. Plant red bananas with **E** at a vacant mound. Luz supplies the first cutting with the charter, then each tree costs one local red crate. A new tree takes 24 game hours, with four hours between later harvests. A working mill raises local production to 15 wood per logger every four hours.
8. Keep a cart driver in San Plátano and farmers at the capital. The mountain cart automatically takes surplus wood and red fruit to the capital. By default it leaves 10 wood and one red crate, and brings back spare cloth and metal. Change those settings in **K → Freight**. Capital farmers handle the last leg to the dock. Each fresh red crate earns a $3 premium. The negotiated share applies to premiums and sales proceeds.
9. After signing, check the wire for the split between both villages. Assign guards in both crews. Local guards take available towers and otherwise patrol. Escaping collectors can cost you red fruit or timber.

The two villages stay separate. The original Settlement Defender and WIP projects remain independent.

## Local verification

From this folder, with Godot 4.7.2 installed in Downloads, run the following commands.

```sh
G="$HOME/Downloads/Godot.app/Contents/MacOS/Godot"
"$G" --headless --import
"$G" --headless -s res://tests/test_campaign.gd
"$G" --headless --fixed-fps 30 -s res://tests/test_first_steps.gd
"$G" --headless -s res://tests/test_company.gd
"$G" --headless --fixed-fps 30 -s res://tests/test_defense.gd
"$G" --headless --fixed-fps 30 -s res://tests/test_siege.gd
"$G" --headless --fixed-fps 30 -s res://tests/test_road.gd
"$G" --headless -s res://tests/test_management.gd
"$G" --headless -s res://tests/test_continuous.gd
"$G" --headless -s res://tests/test_trade.gd
"$G" --headless -s res://tests/test_day_one.gd
```

The defense test covers both raid times, reinforcement waves, interrupted carries, evacuation, occupation, recovery, succession and manual saves. The siege test leaves an evacuated San Plátano to a live 15-person raid with no scripted hits or flag progress.

The campaign test checks the contract, clock, guard posts, knockouts, planting, skills, housing, happiness, project rewards and save restoration. The management test uses a separate temporary save and checks the live mode switch, map discovery, assignment, planting, building, time controls and payday. Run it without `--headless` for windowed captures in /tmp. The Day 1 test walks the full route and uses a dedicated test save.

</details>
