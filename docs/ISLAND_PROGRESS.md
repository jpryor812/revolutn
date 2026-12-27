# Banana Company • 2,400 m island

Scope agreed for this pass. Keep the original tutorial distances and the other game untouched. Build seven regions, accessible mountainside mine, navigable roads and water, distributed sites, streamed scenery and a 30 FPS Balanced target. Keep the full farm and radio stories for later.

## Baseline

The previous 1,200 m square had 1.22 km² of dry land, about 0.40 km² under 15 degrees in a 5 m sample. Godot 4.7.2 on M3 Pro, Balanced at 1280 × 800. Existing town samples averaged 29.8–30 FPS. Test in isolated copies with separate save directories.

## Assignments

- [x] 1A terrain, regions, river basin and story anchors
- [x] 1B independent geography and slope review
- [x] 1C independent navigation, transitions and grading review
- [x] 2A vegetation and streaming
- [x] 2B independent scenery and environmental composition review
- [x] 2C independent visual and repetition review
- [x] 3A placement, mission integration and mine entrance
- [x] 3B independent playability and save review
- [x] 3C independent final quality and performance review

The implementation leads can work in separate files concurrently. Each pair of reviewers works in succession. The lead session coordinates bounds, terrain streaming, routes and bridges, maps, testing, screenshots and integration. Region bounds are x −1200 to 1200 and z −1900 to 500.

## Integrated build

- The full square is 5.76 km² including water. The player starts at the original cove. Rival towns occupy the southeast, northwest and northeast. New campaigns get 20 council villages, 10 specialist stops and 28 camps (20 bandit, 8 government). Bahía Bonita remains close to home.
- The tropical coast, farm belt, rainforest, dry foothills, river valley, Cordillera and highland forest share one heightfield. The river drops 17 m through the main cascade. Five planked crossings connect the east and west roads. Thirteen interactive signs give bearings for all councils without marking them as discovered.
- Four possible terraces per story location. Mines use a rock face cut into the terrain. The ridge and farm are ready for future story missions. New saves retain drawn sites. Existing placements and the old specialist assignment stride survive loading, so start fresh to see the full layout. Existing saves may have a mine on old ground.
- Far ground uses grouped lower detail meshes. Physics stays available for distant terrain. Foliage, village details and camps use distance or visibility culling. The map uses 4 m relief samples, paths and river shading.
- Fixed negative-coordinate clearing seams, road slope spikes, riverbed slowdown on bridge decks and false tracks at tile boundaries. Reviewed the regional vegetation, distant horizon, rock shading and water foam in rendered views.

## Verification

Isolated Godot 4.7.2 runs passed for trails, missing_shift, rival_villages, competition, industrial_councils, revolution, bahia, first_steps, frontier and island_travel. The last trails rerun includes directions to all 20 councils. Some headless exits logged dummy renderer or ObjectDB cleanup warnings.

Across 20 seeded layouts, all 12 story terraces appeared. The smallest measured flag separation was 151 m. Steepest sampled interaction approach was 17.7% grade. The bridge movement test exercised both directions on foot and with riding enabled at 5.2 and 12 m/s. It excludes the donkey rig. A wading control still slowed the player in the river.

## Render check

Balanced, Metal on M3 Pro at 1280 × 800, capped at 30. Windowed tests/test_island_capture.gd with --industry --measure. Terrain generation took 18.1 s in this run. The camera samples are 90 frames each, with no active soldiers. A full campaign and large battle stress test remain unmeasured.

| View | Average FPS | 95th percentile frame time |
| --- | ---: | ---: |
| [Bridge](playtest/island/sample_bridge.jpg) | 29.90 | 34.3 ms |
| [Rainforest](playtest/island/sample_rain.jpg) | 29.60 | 39.3 ms |
| [Mine after canopy support retest](playtest/island/sample_mine.jpg) | 30.00 | 34.4 ms |
| [Highlands](playtest/island/sample_ridge.jpg) | 29.85 | 35.5 ms |
| Starter village at dusk | 29.99 | 34.4 ms |

Further views include the [cascade](playtest/island/sample_falls.jpg), [foothills](playtest/island/sample_dry.jpg), [northern rival harbor](playtest/island/sample_plaza.jpg) and [night plaza](playtest/island/sample_night.jpg).

## Second island pass • complete

Seven independent pairs, sequential within each pair. Preserve saved sites, compatible council mission progress and the fishing tutorial.

| Focus | First agent | Second agent |
| --- | --- | --- |
| Seven regions | regions_a | regions_b |
| Landforms and hills | relief_a | relief_b |
| River, falls and five bridges | water_a | water_b |
| Piedra Alta dungeon | mine_a | mine_b |
| Distribution of 20 councils, 10 posts and 28 camps | distribution_a | distribution_b |
| Rival settlements | ports_a | ports_b |
| Signs and directions | paths_a | paths_b |

Integration covers the survey map, positional sound, isolated saves, test runs and windowed captures. The original project and live campaign files remain outside the test workflow.

### What to play

Start a new company, complete Bahía and build the first cottage. Follow the north road to post 03, choose Piedra Alta, then use the cyan bearing to find Marisol. The [extended mine guide](playtest/piedra/README.md) includes spoilers. An existing saved mine keeps its old route.

The mine now has two new wings with a pressure gate, an enemy patrol and a pay ledger clue. Find the locker key, blast the seam and bring all six workers up. The new cave walls, light, localized creaks and individual bell sounds help identify the spaces. A scripted route is not a measure of a first-time player's completion time.

Councils have several cottage arrangements, open plazas and clotheslines. Look for changes in vegetation, elevation, bridge details and company loading yards. Map bearings are straight-line estimates. Thirteen signposts now physically point toward all 20 councils. Player discovery is still required. Company cargo reflects the simulation. The starting towns keep the same underlying plan.

### Second pass checks

- Fresh paired passes completed across all seven rows, including review of captures from the first agents.
- 76 scripted checks in test_missing_shift. Separate test_pit_walk walked through both branches and back using movement input, with patrols disabled. A direct line through the pay desk blocked the first test path as expected. The route now walks around the desk.
- test_rival_villages passed 20 standard layouts plus an isolated 100-seed run (1100–1199). Two of the 100 initially placed a bandit camp outside its intended quadrant. Increasing the local search before fallback resolved both. Across the two samples the smallest gap between flags was 195.4 m. Nearest camp to a flag was 100.1 m. Preserve the regional fallback in case a seed runs out of safe local positions.
- test_trails checks the 20 painted names and all sign menus. test_island_travel passed five bridges both ways, walking and mounted. An isolated audit of 48,875 streamed plant placements found zero road or exclusion conflicts before mesh batching.
- Windowed captures using test_island_capture and test_mine_capture. On M3 Pro at 1280 × 800 Balanced, 90-frame samples rounded to 30.0 FPS at the bridge, rainforest, mine entrance, ridge, dusk plaza, cistern, ore wagon and bell chamber. The slowest 95th-percentile frame among those samples was 34.41 ms. These short views exclude startup, streaming transitions and full garrisons. Headless runs reported a macOS certificate lookup warning.

The final test_crossroads_capture run shows [post 01](playtest/island/sample_sign0.jpg), [an eastern approach](playtest/island/sample_sign10.jpg), [dispatch](playtest/island/sample_yard1.jpg), [rail survey](playtest/island/sample_yard2.jpg) and [the nursery](playtest/island/sample_yard3.jpg).
