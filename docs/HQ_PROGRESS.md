# Settlement campaign
Checkpoint on origin/main 434f21f. Branch settlement-campaign. Existing scenes/main.tscn and all legacy saves stay independent. New default scene scenes/hq.tscn. Nothing in settlement-defender changes.

## Playable settlement pass

GitHub main was verified at `434f21f87a77f3eb3b0f19ba0407a4f3f10d9cc8` before the new build. All work below belongs to the local settlement-campaign branch. Launch instructions and controls are in [README](../README.md). The previous scene, campaign saves and the separate Settlement Defender project are unchanged.

Five implementation assignments and five independent review assignments ran in waves of up to three subagents. The primary integrated the game scene, journal, clock, progression, rival simulation and tests. We divided ownership by system so that work could overlap. The sections below describe milestones in the delivered build.

| Phase | Implemented | Verification |
|---|---|---|
| 1. Headquarters | New launch scene, weekly clock, decision pauses, independent manual and midnight save slots, five journal groups | hq_campaign, hq_controls |
| 2. Estate | 800 × 800 m home territory, coastal dock, river, material patches, rolling hills, changing light, overhead and on-foot views | hq_land, hq_view |
| 3. Building | 63 catalog entries including office, level unlocks, building previews, road and wall strokes, visible work sites, builder queue, land clearing, ruins, repair and refunds | hq_build, hq_land |
| 4. Residents | Job pools and training, automated shop staffing, shortages and departures, petitions, radio applicants, research, milestone celebrations | hq_citizens |
| 5. Production | Four starting ten-tree blocks, capacity limits, expiry, reserves, storage, next-day forecast, export efficiency and current bottleneck | hq_economy |
| 6. Trade | Signed demand, order projection, ship dispatch and payment, upkeep, four classes of ship, road surfaces, bridges, farm drivers, wagons, trucks, freight trains and Captain Hale | hq_economy, hq_pacing |
| 7. Diplomacy | 21 possible partners across six district types, scouting requirements, island chart, third-person council and defense, 3% gross per partner, loyalty, local defenses, pickup routes and convoy interception | hq_council, hq_campaign |
| 8. Defense | Varying threat directions and forces, scouting and radio warnings, cover, traps, mounted weapons, automatic defenses, shared ammo, 25-second rescue window, prisoner exchange | hq_combat, hq_controls |
| 9. Competition | Builder and eight other specialist roles, salary and one-time pitches, three rival company models, milestone standings and palace challenges | hq_race, hq_pacing |
| 10. Revolution | Three milestones per group and 20 overall, $500,000 stake, available residents join the assault, flanking waves, failure cooldown, post-victory play | hq_race, hq_campaign, hq_combat |

### World art and motion

The estate now has distinct office, housing, civic, agricultural, construction, harbor and defense details. Workers use job-specific paths and gestures. The dock ramp and walking surface share the same heights. The fleet uses the painted schooner and coaster models. Terrain wear follows changes in building footprints. The new terrain beyond the border is scenery only. Village visits use the selected district, with separate sets for the convoy and palace.

Run `tests/test_hq_scenery.gd` as a windowed Godot script in a disposable project copy at 1280 × 800 for 15 HUD-free views. The script holds the world clock for each shot. Use `tests/test_hq_view.gd` for live frame samples. After this pass the starter, 25-soldier raid, large estate and opening of the 100-soldier raid averaged 30.40, 30.39, 30.39 and 30.31 FPS respectively. The slowest 95th-percentile frame time was 34.1 ms. These short samples do not measure sustained thermal load.

### Builder visibility and arrivals

The survey camera compensates for fog, uses a longer shadow range, marks the estate limits and outlines the building footprint. Valid single-building plans render the actual model before purchase. Knockouts give XP without loot. Convoy cargo stays a mission reward.

### The village agreement

Choose **Land at the dock** to start the guided opening. Follow the road into the plaza and talk to Doña Remedios by the office with E. The village begins without banana groves or a warehouse. The land costs $1,000. A single $440 and 32 wood placement creates four regular ten-tree plots. Two of the original twelve residents arrive by skiff. Welcome them individually, assign both jobs in Hiring, then confirm. Their wages and skills apply immediately. Later radio arrivals also open the full roster on acceptance.

Walk up the pier road to the workbench on the front porch of the yellow office. Press E to craft the revolver for two wood and two metal. Place a warehouse and a pair of barricades. The neighbors finish these three opening projects immediately. Choose your own sites within the indicated areas or use the gold flags. P returns to the current step. The clock waits for preparation. Saves restore the current stage and any hires, purchases and placements already made. Management quick start retains the established estate and skips the tutorial.

### Business Journal and founder controls

The estate uses the existing Business Journal panel, hiring cells, comparison popup, ledger tables and founder skill board. L opens the books. The journal takes the left half, with the overhead estate on the right. Esc returns to the prior camera. The original campaign’s menus read the old world directly, so the estate supplies its own workers, sites, forecasts, competition and mission data. The board uses the original 38 skills, prerequisites, spending budget and confirmation. See `scripts/hq/estate_skills.gd` for estate-specific effects. Unlearned skills do not change the estate economy.

The original Split Second controller, focus marks, health, stamina and energy displays use the estate camera and combatants. Q slows time, E or middle click marks, left click fires and Q cancels. Right click aims. R reloads. C toggles crouch, Ctrl holds it and X takes cover. The campaign still uses the sampled estate terrain, shared banana stock and its own raid system.

### Movement and first collection

Space jumps on foot and pauses overhead. Esc pauses on foot. Shift while moving forward sprints. The stamina meter turns red on exhaustion and sprinting resumes at 25%. Motion uses the previous founder's jump velocity, air steering, fall acceleration and 120 ms grace and buffer windows on the estate height field.

After the barricades, the six-soldier patrol gives one game hour of warning. The player can join immediately or plan with the clock paused. The patrol uses regular combat and counts once toward the raid schedule. The debrief links to shipping, repairs and crew recovery. The landing test covers the opening, save and load, walking the pier road, the countdown, healing, live defense, shipping and a forced loss.

### North road

The village sits 2.35 metres above the low stretch of road. The main spur is 28 metres north of the office. The terrain, wheel tracks and two marching files share the curve in `north_pass.gd`. North patrols and the northern arm of a pincer follow it until close contact. Guards hold position as the column rounds the bend. Direct fire checks the ridge even from a tower. Mortars can fire over it.

The seeded first collection test at 30 FPS recorded the first visible soldier at 5.5 seconds and all six by 7.5 seconds from the default camera. Run `tests/test_hq_pass.gd` in a window to save the approach and overhead views. The build checks use flat plots away from the pass and verify the spur rejects a grove.

### Timing and test evidence

- One week takes 12 minutes at normal overhead speed. 52 weeks take 10.4 hours before speed controls, slowed play and pauses. Walking uses ¼ campaign speed and battle uses 10% speed with real-time controls. The application pauses and caps rendering at 10 FPS while unfocused.
- Run `zsh tools/check_hq.zsh` on macOS. All twelve isolated Godot suites passed, recording 313 individual PASS lines plus the year simulation. Sandboxed macOS logged a system certificate lookup error at headless startup. No test uses the network. A teardown warning was traced to WAV playback cut short by a forced battle result. The integration harness now mutes effects during accelerated tests. Windowed play still has sound.
- The controls test drives Godot buttons and keys through a real viewport. It signs a contract, enters placement, handles the warning and plays out the first battle with automated aim. Other integration checks explicitly force battle results to test transitions.
- The shipping-only 364-day script ended with 780 paid orders and $515,854. A separate 52-week headquarters scenario reached the stake on day 181. El Dorado challenged on day 263 and won uncontested. That scenario pays staff, tracks services, runs the rivals and buys fleet upgrades. It supplies some buildings and staff for free, dismisses prompts, skips attacks and signs simple orders. Neither run validates a human win time or the optimal strategy.
- Windowed `tests/test_hq_view.gd` on Apple M3 Pro at 1280 × 800 with Metal Forward+ uses five-second samples. The 30 FPS cap applies to both views. The moving camera averaged 30.39 FPS. Overhead and survey views averaged 30.39 and 30.05 FPS. A 25-soldier raid averaged 30.16 FPS. The late estate with 40 residents and 240 trees averaged 29.99 FPS and a 100-troop attack averaged 29.70 FPS with a 39.46 ms 95th percentile. These runs do not measure sustained thermal load.

### Next playtest

- Check the real time to first sale, first defense, first partnership and first radio hire. Test high-speed raids and the late game over a long session. Tune the 55–112 hour attack interval, rival palace timing and partner support costs against real player feedback.
- Headquarters is a new ruleset. Custom founder setup, scripted fishing and mine stories and inland international market expansion remain in the archived game. The new level system unlocks buildings. Council visits share a defense scenario. Competitors use aggregate accounts and milestone estimates. They do not simulate individual workers or compete for each export offer.
- Each vehicle has one destination. Home roads use weighted paths. The external leg to a partner uses distance and an optional rail spur. The chart is schematic. Carts illustrate traffic while home production uses a continuous rate. Vehicles and crates do not individually navigate every obstruction. A future pass could extend those routes.
- Celebrations use prewritten choices. Microphone speeches remain deferred. No microphone data is collected.

## Integration notes

`scenes/hq.tscn` instantiates `scripts/hq/game.gd`. The root creates land, build, economy, combat, citizens, council, race and journal in that order. Save persistent state under `g.s`. Rebuild transient graphics and UI references in each module's restore method. Keep scene and resource references out of saves. Headquarters uses Godot binary Variant data without objects in `user://estate-v1.save` and `user://estate-auto.save`. Never point these files at the old campaign.

The root advances in quarter-hour increments. Shorter render frames accumulate separately. Combat runs in real seconds. Time at the council chair stops until the player pledges or returns. Modal decisions use the root queue and pause simulation. `game.step` runs payroll and rival accounts at the day boundary, then construction, land, citizens, council, economy, milestones and combat. Production forecasts run on copied stocks and vessels. Keep partner supply, loading and expiry in sync with the live step.

Coordinates use X and Z in metres. The estate spans X from −400 to 400 and Z from −680 to 120, with the sea on the south edge. Terrain sampling, cursor hit points, actor placement and road geometry share the same height field. Away scenarios temporarily hide the home terrain and restore it when the encounter ends.
