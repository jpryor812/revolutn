# Banana Company • Exploration campaign

## Play the first shipment

Launch **Play Banana Company.command** with Godot 4.7.2 installed. The first run prepares the imported assets. Choose **Step Ashore**. Accept Remedios’s $100 field, make the revolver, defend the farm with Lupe and Beto. Plant Chencho’s two bunches and follow the coast to Bahía Bonita. Rescue the crew, build the cottage and welcome the volunteers. Keep both guards on duty for the first export.

In **L → Operations → Production**, buy any missing materials and place a small warehouse. In **Logistics**, buy a $300 donkey cart and assign one farmer to **Warehouse → Dock**. Keep another farmer in the field. In **Commerce → Shipping**, sign the 20-crate Havana order. The schooner returns after 16 game hours. Payment is $125 gross at the next 11:59 pm close.

| Control | Use |
|---|---|
| E, B | Interact or build on foot |
| Tab, L | Switch perspective or open the business journal |
| Space while overhead | Pause or resume |
| M, K | Open the map or review specialists |
| T | Advance toward the next safe event |
| F5, F9 | Save or load the manual slot |

See the [complete controls and walkthrough](INTERACTION_GUIDE.md).

## A trip worth making

After the cottage, look for a traveling company representative on the map. Follow the envoy to a council. A company may reach an uncharted village first. The wire announces its new alliance while the village name stays private until discovery. Check the council’s entry route, loyalty and protection period. Public works and a better share can give you a chance in the three-day vote. Existing investments stay with the site. A vehicle already loaded can finish the return journey. A rival can still own a station after losing the village.

Use **Operations → Logistics** to connect the village. Assign a driver, check the road or rail route, and leave enough workers on the farm. At a rival harbor, check which berths are actually occupied. **Republic → Trade** lets you negotiate materials, workers and credit. **Commerce → Competitive bids** lists business passed by the other companies. Offers close at 11:59 pm. The results appear in your morning report.

## What changed

The project opens in `res://scenes/main.tscn`. Movement, aiming, gunplay, soldier behavior and the modular building controls are unchanged. Focus recharges at one third the former rate. Near a turret, R transfers six spare bananas if you are carrying no crate. Press E to man the gun. The opening keeps the original 20 bananas for the revolver and healing.

The charter starts with $1,000, five wood, five stone, five metal, four cloth and one schooner. Use Hale for missing building materials. A game hour lasts 40 seconds at normal speed. Daily accounts and auction deadlines use 11:59 pm. New offers arrive at midnight. See the [daily economy notes](DAILY_ECONOMY.md).

| Responsibility | Main scripts under `scripts/` |
|---|---|
| Game time, world tick, rollover | `core/game_clock.gd`, `core/day_cycle.gd`, `town/town_world.gd` |
| Crate identities, maturity, packing, inventory, payroll and cash | `town/town.gd`, `core/inventory.gd` |
| Driver, route, timed collection and partner stock | `town/freight.gd`, `town/freight_map.gd`, `town/freight_district.gd` |
| Booking, demand, departures and receipts | `town/markets.gd`, `town/trade.gd`, `town/charter_fleet.gd`, `town/us_network.gd` |
| Projections on copied state | `town/charter_forecast.gd`, `overhead/supply_book.gd` |
| Private buyers and binding awards | `town/auction_house.gd`, `overhead/auction_book.gd` |
| Upgrades and visible office frontage | `town/charter_office.gd`, `town/office_front.gd` |
| Work experience, shops, research and services | `town/job_training.gd`, `town/shops.gd`, `town/lab_tree.gd`, `town/community.gd` |
| Specialist promises, signing and salary | `town/competition.gd`, `town/recruiting.gd` |
| Competitor accounts, exchange and installments | `town/rival_ledger.gd`, `town/company_trade.gd` |
| Pacts, voting, visible envoys and harbors | `town/councils.gd`, `town/council_missions.gd`, `town/envoy_scene.gd`, `town/company_posts.gd` |
| Morning report and campaign victory | `ui/daily_updates.gd`, `town/revolution.gd` |

## Files and saves

The supplied exploration project matched the archived revision `434f21f87a77f3eb3b0f19ba0407a4f3f10d9cc8`. The economic reference was the requested latest GitHub commit at retrieval, `79fd4822ff22d20efd50577cd37e367e62a0464e`, which starts at `res://scenes/hq.tscn`. The earlier written brief names a different reference. Both original source archives are kept separately from this project.

Start a new company. The hybrid uses the separate Godot application name **Banana Company - Exploration** and town save version 5. The standard manual slot is `user://saves/banana_company.json`. Existing weekly and exploration saves were left in place. Older town records have a compatibility path that leaves the charter flag off. A complete conversion from either older game is unverified. Keep using the source project for those campaigns.

## Verification and limits

See the [verification record](CHARTER_VERIFICATION.md) for tested cases, measured results and the older regression failures.

Run `zsh tools/check_charter.zsh` from the project directory for the active suites. It creates an isolated project and save directory. Use `zsh tools/check_charter.zsh charter_opening charter_rollover charter_forecast` for a short check. The no-argument industrial runner retains many tests of the original economic rules. Historical baselines were 39 of 47 passing on exploration and 47 of 47 on the latest management project.

* The opening test drives the settlement scene through the first skirmish, grove, cottage and journal, advances worker time, then compares a saved voyage with the live company. The separate Bahía test exercises the dock encounter. This is a set of scripted scenarios, with some staged travel and quest states.
* The storage tests reserve 160 out of 240, leaving 80 toward a 100-crate order. They also check a 320-crate convoy at 240 and 400 spaces, two absent ships, an exact-deadline receipt and a split ten-crate batch after reload.
* The interception test stages a day-two jungle convoy. It checks loot, two reloads and four crates left at the yard when no warehouse exists. The frontier test covers smaller raids, road and dock garrisons, and manning and reloading a village turret. The combat tests use scripted events and aiming.
* Windowed checks on an Apple M3 Pro used a staged council and a 1280 × 800 journal. Mouse and keyboard tests also exercised three journal sizes. The scripts `tests/capture_charter.gd`, `tests/simulate_charter.gd` and `tests/simulate_company_race.gd` are diagnostic entry points. Run them in disposable project copies.
* The projection models crew work in quarter hours and deliveries on staffed routes. It cannot predict a path obstruction, future player ammunition use or tactical losses. A complete six-day comparison of every interacting system is still outstanding.
* The original terrain and modular construction tools remain. Further map expansion, a new builder queue, a complete scout profession and a full visual redesign of every conversation remain future work. Rival wagons show recorded pickups. Rival trains and vessels at sea do not animate each whole journey.
* There has been no continuous manual campaign through the palace battle, full difficulty sweep or formal frame-time profile of portraits and idle animation. The reported race outcomes are simulated.

## Historical observations before the daily rebalance

In the controlled 21-day scenario, a four-tree farm with a warehouse packed 328 crates. A 50-crate minimum for repeat local orders led to one paid sale and five misses even with 72 hours of storage life. The home quote now scales to one base harvest capped by storage. The same farm completed 20 payments, missed none, lost no fruit and finished with $8,142. The 50-crate second opening offer remains an expansion option. The farm run includes selected crews, wages and warehouse investment. It excludes politics, combat, emergency spending and manual work.

Rivals used to buy separate trains to carry small village loads. In a sample of three unopposed campaigns they won around days 209–211. They now prefer wagons, share available train capacity across stops and reserve $9,000 before buying specialist gifts while operating a single hull. They can still compete with salaries, pitches and free promises. The league simulation samples every two game hours, holds one opening roster across three market seeds and tests uninterrupted company history through the last settlement. Initial rosters and results can vary across runs.
