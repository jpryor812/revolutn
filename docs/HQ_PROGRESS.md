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

The survey camera compensates for fog, uses a longer shadow range, marks the estate limits and outlines the building footprint. Valid single-building plans render the actual model before purchase. The new landing uses two people from the original 12. Speak to Hale and welcome each by choosing a job. The clock waits for introductions. Radio applicants use the same interviews. The game saves passenger data and the meeting stage and rebuilds the boat on load. Quick start and existing saves bypass the new opening. Knockouts give XP without loot. Convoy cargo stays a mission reward.

After the builder changes, five-second frame samples on M3 Pro at 1280 × 800 averaged 30.39 FPS overhead, 30.38 at maximum zoom, 30.39 in the first raid, 30.39 on the large estate and 30.30 during the pincer attack. The slowest 95th-percentile frame time was 34.75 ms. The landing test also passed in a window, including resuming between job assignments.

### First collection

The dock introduction now continues into the first six-soldier patrol after both hires. The player can join the guards immediately or plan with the clock paused. The one-hour warning survives saves. The patrol uses regular combat and counts once toward the raid schedule. The debrief links to shipping, repairs and crew recovery. Management quick start retains the old schedule. The landing suite covers the countdown, healing, return to shipping and a forced loss. A windowed test confirmed the view down the north road and the transition into trade.

### North road

The village sits 2.35 metres above the low stretch of road. The main spur is 28 metres north of the office. The terrain, wheel tracks and two marching files share the curve in `north_pass.gd`. North patrols and the northern arm of a pincer follow it until close contact. Guards hold position as the column rounds the bend. Direct fire checks the ridge even from a tower. Mortars can fire over it.

The seeded first collection test at 30 FPS recorded the first visible soldier at 5.5 seconds and all six by 7.5 seconds from the default camera. Run `tests/test_hq_pass.gd` in a window to save the approach and overhead views. The build checks use flat plots away from the pass and verify the spur rejects a grove.

### Timing and test evidence

- One week takes 12 minutes at normal overhead speed. 52 weeks take 10.4 hours before speed controls, slowed play and pauses. Walking uses ¼ campaign speed and battle uses 10% speed with real-time controls. The application pauses and caps rendering at 10 FPS while unfocused.
- Run `zsh tools/check_hq.zsh` on macOS. All twelve isolated Godot suites passed, recording 269 individual PASS lines plus the year simulation. Sandboxed macOS logged a system certificate lookup error at headless startup. No test uses the network. A teardown warning was traced to WAV playback cut short by a forced battle result. The integration harness now mutes effects during accelerated tests. Windowed play still has sound.
- The controls test drives Godot buttons and keys through a real viewport. It signs a contract, enters placement, handles the warning and plays out the first battle with automated aim. Other integration checks explicitly force battle results to test transitions.
- The shipping-only 364-day script ended with 780 paid orders and $515,854. A separate 52-week headquarters scenario reached the stake on day 181. El Dorado challenged on day 263 and won uncontested. That scenario pays staff, tracks services, runs the rivals and buys fleet upgrades. It supplies some buildings and staff for free, dismisses prompts, skips attacks and signs simple orders. Neither run validates a human win time or the optimal strategy.
- Windowed `tests/test_hq_view.gd` on Apple M3 Pro, Metal Forward+, 1280 × 800, used five-second samples. Approximately 30 FPS for the starter estate, 25-soldier patrol, larger estate with 40 citizens, 240 trees and six boats, and opening of a 100-soldier assault arriving in waves. The north road pass averaged 30.3–30.4 FPS across all five samples, with 95th percentile frame times at or below 33.8 ms. This is a short stress check.

### Next playtest

- Check the real time to first sale, first defense, first partnership and first radio hire. Test high-speed raids and the late game over a long session. Tune the 55–112 hour attack interval, rival palace timing and partner support costs against real player feedback.
- Headquarters is a new ruleset. The full legacy founder skill tree, custom founder setup, scripted fishing and mine stories and inland international market expansion remain in the archived game. The new level system unlocks buildings. Council visits share a defense scenario. Competitors use aggregate accounts and milestone estimates. They do not simulate individual workers or compete for each export offer.
- Each vehicle has one destination. Home roads use weighted paths. The external leg to a partner uses distance and an optional rail spur. The chart is schematic. Carts illustrate traffic while home production uses a continuous rate. Vehicles and crates do not individually navigate every obstruction. A future pass could extend those routes.
- Celebrations use prewritten choices. Microphone speeches remain deferred. No microphone data is collected.

## Integration notes

`scenes/hq.tscn` instantiates `scripts/hq/game.gd`. The root creates land, build, economy, combat, citizens, council, race and journal in that order. Save persistent state under `g.s`. Rebuild transient graphics and UI references in each module's restore method. Keep scene and resource references out of saves. Headquarters uses Godot binary Variant data without objects in `user://estate-v1.save` and `user://estate-auto.save`. Never point these files at the old campaign.

The root advances in quarter-hour increments. Shorter render frames accumulate separately. Combat runs in real seconds. Time at the council chair stops until the player pledges or returns. Modal decisions use the root queue and pause simulation. `game.step` runs payroll and rival accounts at the day boundary, then construction, land, citizens, council, economy, milestones and combat. Production forecasts run on copied stocks and vessels. Keep partner supply, loading and expiry in sync with the live step.

Coordinates use X and Z in metres. The estate spans X from −400 to 400 and Z from −680 to 120, with the sea on the south edge. Terrain sampling, cursor hit points, actor placement and road geometry share the same height field. Away scenarios temporarily hide the home terrain and restore it when the encounter ends.
