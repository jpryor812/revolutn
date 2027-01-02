# Five Shores • Implementation playbook

[Build summary](README.md) · [Campaign design](DESIGN.md)

## How to use this playbook

**This is a sequence of independently reviewable builds.** Read the matching design sections first. Work on the selected phase only. Keep later work described here until a playtest gives a reason to start it. No proposed scene, test, mode switch or save format exists just because it has a name in this plan.

### Scope and order

Start with the current Five Shores company and builder systems. Bring exploration back around them using the earlier game's movement, world and conversation references. Keep one authoritative company balance, roster, clock, shipment record and save per campaign. Running two full games together would let both settle payroll or control the same player.

1. **Before editing**, record the current runnable checkpoint, game version, chosen test seed and failures already present. Write a one-sentence player outcome for the phase.
2. **Build the shortest path to that outcome.** A phase can span several small changes. Make each numbered step testable before moving on.
3. **Compare with the previous build.** Test the intended path, an interrupted path, save and restore, an AI company and an unrelated older control. Keep test data isolated and preserve the logs.
4. **Play the result.** Record what someone actually chose to do. Automated checks establish correctness. They cannot decide whether the trip felt tense.
5. **Stop at the exit criteria.** Save an isolated checkpoint, note what failed and what remains deliberately out of scope. If a checkpoint fails, fix that phase or return to the last playable one. Keep its evidence.

### Suggested prompt for the next work session

> Read the Five Shores campaign design and implementation playbook in docs/convoys. Implement Phase 00 only. Record the baseline and add an isolated campaign entry with separate test saves. Keep every existing mode playable. Run the checks, provide a launch command, report what changed and stop before Phase 01.

## 00 • Protect the playable versions

**Outcome.** Start a separately identifiable convoy prototype that still feels like the current game. No changes to movement, time or gameplay in this phase.

### Build in order

1. Inventory current launchers, scene roots, save slots, Godot version and shared autoloads. Check repository state. The reviewed folder has no local Git metadata. Verify an archive or a separate versioned checkout before modifying the game. Never assume a remote branch matches this working folder.
2. Run the baseline suites in Appendix B and record failures. Capture the first minute at the dock, B placement, a shot and reload, the Staff grid and the current Night screen. Use disposable saves for every test.
3. Add a proposed `scenes/convoys.tscn` with a thin campaign entry. Prefer a small factory for selecting services at startup over copying the entire island script. Keep the original entry and its default services intact. Give the prototype a clear title and its own explicit launcher.
4. Choose a distinct slot such as `user://saves/convoys_v1.bin`. Route save, load, slot detection, validation, temporary writes and restart through that selection. Reject another mode's data before changing live state. Never migrate the player's only copy.
5. Add a deterministic test start and diagnostics for mode, clock owner, five company IDs and seed. Record a screenshot identifying the prototype. Remove any automatic test startup from ordinary launches.

### Verify and stop

- [ ] Launch all three existing scenes and the prototype separately. The default command still starts Five Shores.
- [ ] F5 and F9 preserve the prototype's founder, lot and position. A missing or invalid prototype save leaves existing campaigns untouched.
- [ ] The same keyboard and camera inputs produce the reference movement, placement and gun behavior. Only one player and one economic update exist.

**Evidence.** Provide the four launch commands, baseline results, checkpoint location and a safe way to resume the previous build. Stop before replacing the clock.

## 01 • Continuous time and the third night

**Depends on 00.** Read D03, D04 and D11. Deliver a playable coast where a crop matures while the player walks and the first major assault arrives on Day 3.

### Build in order

1. Select a campaign clock in place of the turn controller. Use integer elapsed game minutes plus a fractional accumulator. Derive day, time and sunlight from it. Remove the opening reset to 00:00 for this mode. Keep character and weapon physics at their existing rates.
2. Split advancement at each event boundary. Call production, AI, market and settlement once. Replace rival preview spending with scheduled decisions. Map T to the next task or safe wait and Y to the schedule. Remove Night, End Day and paused-turn copy in this mode. Safe full menus pause all companies.
3. Enforce 16 home plots in placement validation, transactions and AI growth targets. Replace the percentage yield calculation in simulation, tree progress, HUD, Staff and forecast. Start with D04's trial curve. A single maturity function serves all five firms.
4. Replace nightly scheduling and the fifth-night condition with one garrison event per company on positive multiples of three. Keep the guarded roster and cover behavior. Remove the routine nightly trigger. Show the countdown without leaking the approach. Attach a unique attack ID.
5. Suppress automatic scout discovery and gifted village cargo in the prototype while keeping strain research. Use a temporary, clearly labeled coast-only test until fixed orders arrive in 02.

### Verify and stop

- [ ] A single large time step and many tiny steps reach identical crop, payroll and raid results. A menu open for one minute changes none of them.
- [ ] Observe 64 and 128 crates in isolated mature, uncapped tests. Refuse a seventeenth plot after buying land. AI keeps building other facilities at the limit.
- [ ] Simulate through Day 10. Each firm gets assaults on 3, 6 and 9 only. Save before the warning and reload. Start Day 3's fight in third person and finish it across midnight.

**Hold back.** Do not enlarge the island or tune the entire arms catalog yet.

## 02 • One order, one fixed payment

**Depends on 01.** Read D12 and D15. Deliver a simple way to sell the opening harvest, pass an offer and explain an unavailable ship.

### Build in order

1. Give each offer a stable ID, price in cents, quantity, ship requirement, deadline and voyage duration. Freeze price and terms on signing or auction win. Separate quoted direct costs from shared overhead. Remove emergency generation, price ranges, weather-driven pricing, stochastic voyage extensions and news predictions in this campaign.
2. Make Pass move the same offer ID into one public auction, available to rivals and the player. Validate sale time before posting. Leave future dates intact and rebase only expired or impractical departures. Document the new cutoff on the card. Show unreviewed offers expiring separately from deliberate passes.
3. Reuse booking checks on sign, bid, close and dispatch. Reserve a compatible vessel for the whole voyage. Re-evaluate later wins against earlier awards. A losing bid frees its hold. Record one winner and one reason for rejection. Preserve auction history.
4. At sailing consume only eligible, staged inventory once. On return release the ship and credit once. Show the next free time if a ship is away. Remove obsolete delay-related upgrades and price-copy from menus, alerts and AI priorities.
5. Put the inventory ledger above offers. Forecast signed orders on a detached snapshot. Invalidate after changes to lots, crew, roads, purchases, reservations and vessel damage. Keep the financial ledger and original banana tree view.

### Verify and stop

- [ ] Sail 12 crates on Day 1. Receive the stated amount on Day 3, even after a skill change, rival delivery and reload. Test a blocked road and a ship due back one day too late.
- [ ] Pass each opening offer from a fresh game. Each makes exactly one lot for all firms. Two wins cannot double-book a schooner. A pass just after auction close gets a viable deadline.
- [ ] Inspect the ledger, controls and rival summaries for old ranges or emergency labels. Confirm that a crate purchase updates availability without a priority click.

**Hold back.** No new contract classes, market report purchases or mainland expansion.

## 03 • Walk to one village

**Depends on 02.** Read D02 and D05. Deliver a real walk from one coastal port to an inland council and back, with a cart route the player can recognize.

### Build in order

1. Create a small authored valley with a depot, river, bridge, ridge and home receiving point. Give each landmark a stable ID and a valid world position. Reserve the route through the home boundary without consuming the player's preferred warehouse position.
2. Extend campaign-specific ground queries, collisions, safe bounds and saved position checks together. The current island accepts only the coastal footprint. Replace the fixed low-height rescue check where it would snap a walking player out of the valley. Keep the old controller's climb, jump and combat behavior.
3. Use the original exploration village geometry and council presentation as references. Restore discovery through proximity and conversation. Let E open the council with an explicit exit and way back. Meeting a specialist requires physical contact. Never auto-sign one.
4. Bake a test route along the ground for an empty cart. Measure distance, slope, turning radius, clearance, speed and time to walk ahead. Show the same path in the map. Use temporary waypoints or an authored spline, with no player road editor.
5. Persist discovery, map visibility, visit status and last safe position. Keep company labels and the palace readable. Test walking around a blocked bridge and returning from a failed jump.

### Verify and stop

- [ ] Reach the council directly, take a different path back, and return after reload. The new area contains no invisible coastal barrier or sudden camera switch.
- [ ] Reach the ridge before the test cart crosses the bridge. Check that the cart stays grounded through the bend and that the footpath cannot be used as a cart shortcut.
- [ ] A scout alone never unlocks the council. The council shows the planned job, location and requirements. Leave it with Esc even when an action is unavailable.

**Evidence.** Capture the walk time, the view from the bridge and the empty run time. Shorten long uneventful sections before adding more land.

## 04 • Fight for the first cart

**Depends on 03.** Read D05, D09 and Appendix F. This is the first decisive playtest. Make a single escort work from conversation to cargo handoff before any land auction.

### Build in order

1. Author a repeatable 16-crate council job. Reserve a local operator, borrowed cart and receiver. Record the job, trip, stock, selected escorts, route and one scheduled government response. Keep a direct exit or build shortcut for every blocked action.
2. Move one real cart through the valley. Use a single route progress value to position it and calculate ETA. Choose to lead or delegate to guards. Assigning the only guard must reduce available home defense. Each encounter needs at least one way to protect the cart by moving ahead.
3. Send a small government group from visible cover at the crossing. Give it a cargo objective, a retreat and a reason to break off. A damaged cart slows or stops. Bind the wreck transaction to the vehicle ID and a one-time state change.
4. Add counted cargo stacks, capacity-limited pickup, enemy recovery, delivery and a failure/retry path. A cart reaching a full warehouse waits for space or an alternate receiving action. Show who owns the crates and how many are missing.
5. Pay the escort fee once and unlock the invitation at the delivery threshold. For this phase use one explicitly temporary, company-owned sample load to test warehouse receipt, last-mile haul and sale. Remove that fixture in 05.

### Verify and stop

- [ ] Play as escort, delegate and deliberately wreck the cart. Repeat with recovery and without recovery. Failure never erases the village. Test a blocked handoff, player knockout and a reload from a supported safe point.
- [ ] Count every crate. A council handoff never pays a second time through the export ledger. A lost vehicle leaves a visible recovery objective.
- [ ] Ask a player what they chose, what they could have done differently and whether they wanted a second run. Record time spent waiting versus making decisions.

**Decision.** If guarding means following a slow target or delegation feels arbitrary, rework the encounter and replay 04 before starting 05.

## 05 • Harvest rights and the daily schedule

**Depends on an accepted 04.** Read D04–D06 and D08. Deliver a seven-day private lease with a working daily convoy. Use one supplier and one company until the next phase.

### Build in order

1. Replace the sample load with a real village, plots, blocks, lease, depot lots and a daily slot. Show price, exact term, available transport and collection capacity. Charge once. Use an introductory block small enough for the player to test the route.
2. Give each leased healthy plot a six-hour growth interval independent of the home farmer curve. Accumulate aged lots under the tenant's ID. A ripe harvest at the exact last pickup belongs to the expiring term. Remove old midnight partner gifts and update the ledger by physical handoff.
3. Create tomorrow's pickup from a fixed daily anchor. Store departure, staging, return, recovery and next eligible time. Schedule an early travel warning and a one-hour notice. Let the player set the standing escort choice and override it for one run.
4. Reserve individual vehicles, crew and receiving capacity. Distinguish the purchased home cart from an inland cart. Check the empty journey. One farmer can boost home growth while driving but cannot operate two simultaneous trips. Restore assignment on return or recovery.
5. Unload into a real warehouse and trigger normal hauling. Preserve variety, harvested timestamp and ownership. Show stock left at the depot, shortages and skipped reasons. Provide a recovery path for owned expired-lease stock.

### Verify and stop

- [ ] At 15 and 60 plots get 60 and 240 crates in a full day. A 20-plot lease produces 560 over seven full harvest days. Test sufficient space and vehicles separately from an undersupplied route.
- [ ] A full cart never starts a second trip. Reload one minute before departure. Exactly one manifest launches. Skip a day and return on the original schedule.
- [ ] Test the D08 two-cart case, a late vehicle, an injured farmer, spoilage and warehouse damage after departure. Compare ledger projection with actual results.

**Hold back.** Keep the tenant exclusive for the test. No bidding or autonomous takeover until the stock ledger reconciles.


## 06 • Share a plantation and survive losing it

**Depends on 05.** Read D06–D07. Two or more actual companies should grow fruit at the same site with distinct leases, loading areas and inventories.

### Build in order

1. Split the village into labeled five-plot blocks. Store the owner village, active tenant, lease interval, next award and depot owner independently. Display the current tenant's colors in the fields and at the depot. A council visit shows all occupied, protected and available plots.
2. Apply exclusivity only to the first successful escort. Advertise the renewal before the final harvest. Keep current rights until that harvest is assigned. Schedule the incoming tenant at the next boundary. An unleased block produces no company stock.
3. Implement price per block, maximum count, reserved budget and optional auto-renew ceiling. Batch equivalent blocks into one decision. Publish the settlement order and a seeded tie rule. The highest valid payer wins land. Export bidding remains a separate lowest-price auction.
4. Give one rival a budget using its own cash, payroll, observed prices, storage and fleet. Have it compete for part of the lease. Reuse one purchase transaction for AI and player. Do not credit rent to the shipping ledger.
5. On expiry, return unused reservations and cancel only future trips without cargo. Allow one final collection opportunity for old stock, respecting the daily slot. Preserve current trips, salvaged lots, village trust, discovered specialists and owned vehicles.

### Verify and stop

- [ ] Sell 40 plots in shares of 20, 10 and 5 with 5 free. No invisible plot overlap or shared fruit. Produce the correct amount for each firm.
- [ ] An overbid cannot displace a tenant early. Two simultaneous wins never spend the same money. A tie resolves the same way after reload.
- [ ] Lose every block while a cart is on the road. Deliver the old load, keep access to the council and regain a lease later. Test partial renewal and stale auto-bids.

**Playtest question.** Can the player choose to let a bad lease go and explain why? If every renewal is a mandatory click, fix batch bidding or pricing.

## 07 • Turn intelligence into a rival encounter

**Depends on 06.** Read D09–D10. Run two real convoys on the same day. Give the player a meaningful conflict between defending one and intercepting the other.

### Build in order

1. Move the scout job to a named watch assignment. Create observer-specific reports containing target trip, observation time, known fields, confidence and last known position. Replace the remaining discovery buttons, assignment hints and AI preferences. Keep the old timers off.
2. Generate reports from actual staging, scheduled traffic or sightings. A skilled scout narrows uncertainty. Owners see exact facts. Rivals see only their own reports or directly observed entities. Audit the map, survey camera, ledger and notifications for hidden-information leaks.
3. Let the player mark a reported crossing and travel there. A rival must also receive intelligence, own a suitable party and arrive in time. No global teleport to a hostile convoy. Verify an encounter can start by chance without a report.
4. Resolve a government interception and rival attack against the same manifest without spawning extra cargo. Require capacity for escape. A visible aggressor takes a documented diplomatic penalty. Keep retaliation distinct from the fixed garrison schedule.
5. Simulate delegated escort and interception outcomes with actual guard availability, vehicle health, route position and surviving stock. On approach, instantiate the same actors at that state. Freeze distant resolution while the live fight owns it.

### Verify and stop

- [ ] Change a rival's route after observation. Its stale report cannot track the new path. A scout assigned all week never automatically discovers a specialist or opens a council.
- [ ] A stolen lot becomes usable by the thief only after physical recovery. A witnessed ambush changes relations once. A partial escape leaves a salvageable wreck.
- [ ] Compare guarding, ambushing and ignoring both routes from one seed. A credible defense succeeds sometimes without the player. Weak escorts can lose real inventory.

**Optional follow-up.** Add mercenary contracts in their own small build after direct attribution works. Test sponsor privacy, cost, exposure and consequences before keeping them.

## 08 • Let all five companies compete

**Depends on 07.** Read D02, D10 and D16. Grow from a working valley to a campaign in measured steps. Add a third competing shore first, then two more, then extra destinations only if needed.

### Build in order

1. Lay out five coastal starts, a walkable central valley, palace landmark, near suppliers and contested suppliers. Record path time and reachable productive acreage per start. Give each region at least one distinctive landmark, route decision or danger.
2. Teach companies to explore, meet councils, afford escort jobs, lease, reserve crews and buy enough vehicles. Test each action on its own before changing personality weights. Keep budgets, travel times, fog of war and loss recovery symmetric.
3. Separate distant travel records from expensive local representation. Advance distant parties on route segments. Persist remaining distance, health, occupants, ammunition, seed and cargo. A camera change or fast wait never restarts a trip or rolls an encounter twice.
4. Run government pressure and garrison defense at each port. Let news report observable outcomes. Show both neighbors building and moving in third person. Keep hidden convoy details private even if rival buildings are visible.
5. Profile menus, views across the valley, at least two simultaneous fights and a busy depot. Limit visual stacks, physics bodies, nameplates and path updates to relevant areas. Invalidate local routes when terrain changes, never on every harvest.

### Verify and stop

- [ ] Run five rotated starts across several seeds. Every firm can reach its first village, ship, recover from a lost vehicle and participate in an auction under the same rules.
- [ ] Save during safe transit. Cross the near/far boundary repeatedly. Verify cargo, people, vehicles and persistent damage in both views.
- [ ] Record delivered share, shortages, leased area, treasury, opening timings and outlier frame times. Reproduce and investigate the first stall or runaway winner.

**Decision.** If extra land adds empty walking, shorten the region or add a genuine route choice. Do not compensate by turning every trip into a forced ambush.

## 09 • Riders, motor escorts and equipment

**Depends on 08.** Read D11 and D13. Deliver three small builds. Test each against the cart encounter before moving on. Preserve the original on-foot controls throughout.

### 09A • The first mounted escort

Use existing horse and driver art as references. Implement mounting, movement, camera, aim, rider hitboxes, damage, safe dismount, rider knockout and return to normal controls. Add one mounted guard and one government pursuer. Test slopes, bridge clearance, a halted cart and a knocked-out rider.

### 09B • A motor convoy

Introduce a truck, then an escort car. Separate driver, passenger, gunner and cargo slots. Each references an actual worker or player. Give moving units braking space, obstacle recovery and a fallback when a vehicle is disabled. Upgrade government and rival pursuit under the same movement constraints. Test delegated driving before letting the player take over.

### 09C • Counterplay and upgrades

Introduce one weapon and its counter together. Test grenades with readable landing warnings, launchers with visible travel and vehicle armor with clear damage feedback. Keep mounted gun ammunition finite. Offer mods and guard equipment through purchases. Show before-and-after values and trade-offs. Keep U reserved for banana strains.

### Verify and stop

- [ ] A shot at an escort does not damage a protected occupant through intact armor unless the tested weapon permits it. E releases the operator and restores aiming, reload and camera. No guard is duplicated at home.
- [ ] Stage the late-game convoy with six mounted guards, two crewed cars and a 500-crate truck. Document how the stock was accumulated. Lose the truck and account for every crate. Test a blocked bridge, disabled lead car and one disconnected support vehicle.
- [ ] Play the same encounter on foot with ordinary arms. The player must still have a useful way to intervene. Compare frame times against 08.

**Hold back.** Add more weapons only if these change positioning, target selection or load protection. The armored train has its own phase.

## 10 • Man the train

**Depends on 09.** Read D14. Build the moving firing position before a rail economy. A train that looks convincing from the shore can still feel terrible to ride.

### 10A • Prove the ride

Make an authored test line with a straight, curve, grade and stop. Place one railcar and one manually operated banana turret on it. Keep the player and turret in the car's moving coordinate frame. Solve camera, aiming, hit detection, boarding and safe exit while moving. Compare reticle drift, recoil and visibility at the project's frame cap and under load.

### 10B • Crew the defense

Add two separate guard turrets. Reserve two real guards. Give each station a firing arc, cover check, ammunition, damage state and operator. A guard leaving a destroyed station must reappear at a valid location. Add a pursuit on a curve and a stop under attack. Test player takeover of a vacant station without duplicating the gunner.

### 10C • Make the train pay for itself

Connect a shared inland yard to the home terminal. Transfer identified lots from incoming village manifests to yard stock, then allocate each to one car. Respect remaining freshness, receiving space and arrival deadlines. Transfer to the home warehouse before pier haul. Record partial loss by car. Permit repair or recovery when stopped.

### Verify and stop

- [ ] Fire the player turret while both guards independently engage moving targets. Ride through the bend and come to a stop. No falling, aim jumps or friendly shots through the train.
- [ ] Load 600 actual crates from a documented multi-supplier yard. Try one full warehouse, then sufficient free space. Destroy one car, recover part of its stock and reconcile every location.
- [ ] Compare the same day's deliveries by truck and rail. A company without rail can still compete at smaller scale. Record whether the upgrade solves an observed capacity limit.

**Keep separate.** The first island train can use a fixed line. Long-distance construction, tolls and payments for inland export destinations remain outside this build.

## 11 • Play the campaign before switching defaults

**Depends on 10.** Read D16–D17. Prove the entire campaign still works for a player starting from scratch. A mature save is useful for repeated rail tests and cannot establish how long it takes to get there.

### Playtest program

1. Preserve the last accepted build. Run legacy checks, every new focused test and a real launch using disposable saves. Test missing, truncated, incompatible and interrupted saves. Confirm the older launchers and the player's real data remain untouched.
2. Simulate 30 days for five rotating starting shores and at least three terrain or encounter seeds. Compare farm-first, leasing, trading, defensive and aggressive strategies under the same conditions. Include payroll, downtime, combat and vehicle losses. Investigate easy exploits or a strategy that never recovers.
3. Play the opening manually through the first garrison. Repeat one run through first renewal and record an entirely skipped convoy. Use later checkpoints to repeat the 500-crate escort and train defense. Run a separate natural campaign toward both victory thresholds.
4. Compare what the player saw with the event record. Inspect the first missed warning, shipment that felt unfair, opaque lease decision or fight that repeated without a new choice. Change one variable per comparison and replay the same seed.
5. Write a short release assessment with observed results, unresolved issues and the next test. Decide explicitly whether the new campaign should become the default. Retain the prior launchers regardless.

### Verify and stop

- [ ] No reproducible lost or duplicated stock, double payments, stuck inputs, overwritten legacy saves, silently missed garrisons or free rival resources.
- [ ] A human can describe tomorrow's stakes, a reason to explore, a reason to delegate and a recovery choice after losing a lease.
- [ ] Report measured time to unlock the train and how much of the competitive campaign remains. An automated economic race alone cannot certify pacing.

**Release rule.** Keep this as a separately playable prototype if the combined experience is weaker than the original exploration campaign. Preserve the best tested phase.


## A • Where to start in the code

**Inventory of the reviewed Godot project.** Paths in the table are existing references. The proposed campaign entry and new domain records still need implementation. Prefer adapters around narrow reusable functions. Keep older save assumptions and hard-coded day rules isolated.

| Existing source | Inspect before changing the new campaign |
| --- | --- |
| `scripts/island/game.gd` and `turns.gd` | Scene setup, default start reset, tick ownership, pause handling, input, book close and save validation. A new service must replace every turn-only caller in this mode. |
| `scripts/island/land.gd`, `builder.gd`, `ai.gd` | Local grid, rooms and placement. Some rival orchard targets currently exceed 16. Change the target and the validation path together. |
| `scripts/island/economy.gd`, `forecast.gd` | Tree period, old yield percent, cart duty, capacity and detached forecast. The forecast currently advances to a constant harvest period. |
| `scripts/island/market.gd`, `desk.gd` | Pass, discount bidding, reservations and settlement. Remove arrival repricing, old special offers and midpoint copy in the new mode. |
| `scripts/island/outreach.gd`, `varieties.gd` | Split search and midnight supplier gifts away from the banana tree. Preserve research and staff levels. |
| `scripts/island/combat.gd`, `crew.gd`, `hud.gd` | Roles, countdowns, agent identities and scene ownership. Both planning and live combat paths know about timing. |
| `scripts/island/island.gd` and `game.gd` | Allowed space, ground, rescue bounds and restoration checks all constrain inland travel. |

### Earlier systems worth opening

- `scripts/main.gd`, `scripts/player.gd`, `scripts/town/expedition.gd` and `scripts/world/village.gd` for movement, interaction and discoveries.
- `scripts/estate/village_council_card.gd` for the established council introduction. `scripts/town/raid_tactics.gd` and `scripts/anim/army_uniform.gd` for the existing squads.
- `scripts/town/freight.gd`, `freight_paths.gd`, `vehicle_art.gd`, `track.gd` and `peel_turrets.gd` for freight, rolling stock and turret references. Verify assumptions before reuse. Earlier prices and fixed-station logic differ.

## B • Repeatable checks and launch commands

**Use the project root.** The following commands refer to existing local launchers and test harnesses. They are instructions for a future implementation session. Writing this guide did not run a game campaign or implement new tests.

### Launch the existing references separately

```sh
cd ~/Downloads/revolutn
zsh "Play Banana Company.command"
zsh "Play Exploration.command"
zsh "Play Village Defense.command"
```

Run one launcher at a time. Five Shores uses `scenes/island.tscn`. Exploration uses `scenes/main.tscn`. Village Defense uses `scenes/standalone.tscn`. The Mac launcher looks for Godot in Downloads or Applications. The project targets Godot 4.7 and the supplied launcher names 4.7.2.

### Record the baseline in a disposable project

```sh
zsh tools/check_island.zsh
zsh tools/check_charter.zsh movement combat village_visits village_tactics
zsh tools/check_charter.zsh island_turns island_resume island_opening
```

The first command collects island suites. The last command is a small rerun for fast iteration. The harness copies the project into a temporary folder, sets a unique application name and changes HOME. Use only disposable data for tests that overwrite saves.

### Future suites to add by phase

| Phase | Proposed test suffixes for the existing harness |
| --- | --- |
| 00–02 | convoy_entry, convoy_clock, convoy_home, convoy_garrison, convoy_orders |
| 03–05 | convoy_valley, convoy_trial, convoy_recovery, convoy_daily, convoy_capacity |
| 06–08 | convoy_leases, convoy_auction, convoy_intel, convoy_handoff, convoy_five |
| 09–11 | convoy_seats, convoy_pursuit, convoy_rail, convoy_continuity, convoy_race |

For each suffix create a corresponding file under `tests/` named `test_<suffix>.gd`. Pass the suffix to `tools/check_charter.zsh` only after that file exists. Keep the previous mode's turn tests intact. Add a convoy suite runner once several files exist. Include an actual frame and input check alongside accelerated event tests.

## C • State, ownership and event order

**Design contract for the implementation.** A record exists even when its mesh is out of sight. Never use a camera, a UI panel or a vehicle's visual fill as the source of truth for money or inventory.

| Persistent record | Minimum information |
| --- | --- |
| Clock and scheduled event | Absolute minute, saved fractional progress, event type, stable subject, due time, consumed ID and deterministic random state. |
| Village, block and lease | IDs, tenant, exclusive window, start and expiry, production progress, current and future award, escrow and handover slot. |
| Cargo lot | ID, parent split, count, variety, harvest time, legal owner, physical holder, location and reservations. |
| Crew and vehicle | Global identity, employer, location, current duty, health, equipment, seats, service window and return time. |
| Trip and encounter | Company, origin, slot, manifest, path segment, progress, state, attack groups, spill outcome, recovery and next warning. |
| Export and intelligence | Offer ID, cents, deadlines, reservation and payment event. Observer, trip, observation time and fields known for reports. |

### Trial event order at a shared timestamp

1. Advance movement and growth to the boundary. Resolve arrivals, physical pickups, returning ships and due receipts. Spoil expired fruit before it can be loaded.
2. Give the ending tenant its final harvest. Freeze the scheduled manifest and mark its slot used, even on a skipped departure. Activate incoming rights after that allocation.
3. Resolve due auction awards and release their holds. Dispatch eligible exports using staged cargo. A load still on the road never qualifies. Run garrison triggers independently.
4. At a day boundary close the preceding day's wages, sales, needs, transfers and race once. Log closure. Publish the new day's notices. Keep earlier journeys active.

### Invariants

Use a stable ID per action, including the company, village and scheduled pickup minute for trips. Reopening a menu cannot repeat an action. A split conserves counts. A reservation reduces availability without moving fruit. A dispatched sea lot is only at sea. Saving preserves facts and scheduled events. Restore first, then rebuild visuals and future notices. Check full-day simulation against many short updates.

## D • Acceptance cases to replay

**Use controlled fixtures with room for all fruit unless the test explicitly limits space.** Count inventory, time and money at the boundary, then test one minute before and after it. Run the same cases for a rival where applicable.

| Case | Setup and expected outcome |
| --- | --- |
| Home cap | Attempt 17 dirt plots, expand land and try again. Exactly 16 allowed at either footprint. Demolish one and replace it. |
| Growth | Mature at zero progress for 1,440 minutes. Sixteen plots with 0, 5 and 10 farmers yield 64, 80 and 128 in that first interval. Five farmers carry one third of a cycle. |
| Mid-cycle | Halfway through six hours, switch to maximum staffing. Three hours already elapsed plus 90 more minutes ripens one crate. No instant crop. |
| Lease boundary | 20 plots, 7 days, 80 crates per pickup, 560 total. New tenant gets zero prior lots. Exercise a missed final pickup. |
| Overflow | Two 16-crate carts, 80 waiting, 24 free receiving spaces. Load 24, leave 56. Damage the receiver en route and preserve the excess on vehicles. |
| Recovery | 80 loaded, 64 home, 12 stolen, 4 outstanding. Simulate a second wreck callback, reload and recover four. Final total is 68 home and 12 stolen. |
| Ship conflict | Sole ship returns Day 4. A Day 3 departure is unavailable no matter how many crates exist. A booking after return can succeed. |
| Fixed price | 80 at $7, $40 direct cost. Gross $560 and contribution $520. No changes on rival arrival or skill change. Check cents and one payment. |
| Daily clocks | Jump 72 hours with test time and compare with minute steps. Three scheduled pickups per active route. No extra alert after a save. |
| Siege continuity | Same port on Days 3, 6 and 9. Begin a rival encounter before the deadline. Account for both events, even with player absent. |
| Late freight | A 600-crate train loses one 150-crate car. Deliver 450 from intact cars. Account for the other 150 separately. Test three gunners. |

## E • What to record after a build

**A phase is finished when its player outcome has been observed and its failure cases are understood.** Copy this page into the checkpoint notes. Leave evidence blank until it exists.

### Record one line per meaningful event

Use campaign and seed, absolute minute, company, event ID, route or lease, quantities before and after, actual cash change, outcome, reason and whether the encounter was live or delegated. Avoid personally identifying data. Keep diagnostics local. Compare firms using the same definitions.

| Question | Evidence worth keeping |
| --- | --- |
| Are players choosing where to spend time? | Warnings seen, time available to arrive, decisions to delegate, ignored events and late arrivals. |
| Is the route fun? | Minutes spent following, positioning, fighting and salvaging. Ask which moment they would replay. |
| Does the business make sense? | Grown, loaded, delivered, stolen, spoiled, waiting, shipped and paid. Show lease and escort costs. |
| Do rivals obey the rules? | Bids won, vehicles used, crew unavailable, unpaid wages, cargo losses and days to recover. |
| Can we run this on the player's laptop? | Same viewpoint and graphics settings at arrival, menus, bridge, garrison and train. Compare frame-time spikes with the 30 FPS baseline target. |

### Checkpoint note

- [ ] Phase number, one player outcome, build identifier, seed and launch command.
- [ ] Files changed and choices made about trial rules. Explain deviations from the design.
- [ ] Actual tests run, observed failures and evidence from a real play session. Label accelerated and staged scenarios.
- [ ] Before-and-after screenshot or short recording, ledger reconciliation and any unresolved risk.
- [ ] Previous playable checkpoint, restore procedure, next single experiment and explicit decision to continue, revise or stop.

### The question after every playtest

> What were you looking forward to doing tomorrow, and what did you risk today to make it possible?

If the answer is simply clearing the next notification, reduce interruptions. If the player can describe a village, a rival, a threatened load or a piece of equipment they fought to afford, preserve that moment in the next build.


## F • First crossing playtest card

**Trial layout for Phase 04.** The cart takes the lower route. The player can stay beside it or use a faster ridge path to see the bridge early. Measure these times with the original character controller.

### Target times in real seconds

| Position | Time after departure | What to observe |
| --- | --- | --- |
| Village | 0 | A farmer, a cart, 16 council crates and the choice of escort. |
| Ridge lookout | 25 | Can the player spot danger while the cart is still in the grove? |
| River bridge | 50 | A government patrol contests the load. Can the player intercept it before the cart arrives? |
| Warehouse | 120 unopposed | Receipt of surviving crates. One trial fee after 12 arrive. |

### Play from the same checkpoint

- [ ] Lead from beside the driver. Record the first moment you can read the threat.
- [ ] Run ahead. Record how much time the high path buys and what it costs to leave the cart.
- [ ] Stay home with a guard assigned to the cart. Check that the guard is absent at home.
- [ ] Wreck the cart. Recover 12 of 16 crates and explain the fate of the other four.

**Replay decision.** Keep the route if two approaches produce meaningfully different choices. Shorten empty travel before increasing enemy numbers. No grade depends on killing every soldier.

