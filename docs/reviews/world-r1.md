# World review, round 1

**Verdict: not there yet. 5 / 10.** The base is sound: real turquoise bay, thick jungle, charming huts, 120 fps. But it is a
tidy, empty set on a bright lawn. Next to the references it has no landmark, nobody lives in it, everything is equally
loud, and the overhead view reads as a golf course with five sheds. Performance is far under budget, so there is room to spend.

All positions are hilltop-local x/z (-z north). Pictures are in
`S = /private/tmp/claude-501/s/823864030017/scratchpad/shots/review_world1/`. My scripts are there too:
- `S/run.sh shots.gd LIST.txt` takes pictures. A line is `name hour x y z tx ty tz [fov]`; write a height as `g1.7` for 1.7 m above ground.
- `S/run.sh walk.gd LIST.txt` walks the real player with real collision and the real camera.
- `S/run.sh probe.gd none --headless` tests what the guard posts can see.
- `S/run.sh grass.gd none --headless` counts grass per cell and finds floating boulders.
- `S/run.sh perf2.gd none` times a walk from the dock to the bridge.

## Scores

| Area | /10 | Evidence |
|---|---|---|
| Arrival (first 30 seconds) | 5 | Title shot is lovely, but at `PIER_END` the camera sits inside the ship's railing: `S/w_main_00.jpg` |
| Composition and landmarks | 3.5 | Nothing in the village rises above the palms except a barn gable: `S/w_main_01.jpg`, `S/oh70_noon_s.jpg` |
| Life and story | 3 | Not one animal, garden, washing line, boat or cooking fire: `S/m_b.jpg`, `S/oh25_noon_s.jpg` |
| Buildings and props | 6 | Huts, ship and stalls have character. Barn and house are still the Western ranch, repainted: `S/b_a.jpg`, `S/e_1.jpg` |
| Foliage | 5.5 | Rich at the creek (`S/g_under_trees.jpg`). Lumpy crowns and leaf shards from above, flat pale banana leaves: `S/i_1.jpg`, `S/p_1.jpg` |
| Ground, roads, field | 4.5 | Sprayed-on road edges, one lawn texture, and two grass-less strips caused by a bug: `S/g_funnel_wide.jpg` |
| Water and beach | 6 | Shallows are excellent. Hard-edged blue slab out at sea, creeks that stop dead: `S/g_7_shore.jpg`, `S/g_bridge_side.jpg` |
| Light and sky | 5.5 | 7am is the best hour. Noon is flat and over-saturated, 5pm goes beige with haze: `S/s_b.jpg`, `S/s_c.jpg` |
| Night | 3 | All five huts are dark, and the plaza lamps switch off as the camera rises: `S/f_night_huts_oh.jpg`, `S/oh70_night.jpg` |
| Overhead readability | 4.5 | The plan is clear, but the jungle is confetti and the village centre is the emptiest part: `S/oh45_noon_horizon.jpg` |
| Raid ground | 4 | No guard post can see the bridge (demand 3) |
| Solidity (collision, floating) | 8 | No invisible walls or traps on 19 walked routes (only the hitching rail and bunting masts get in the way); no floating boulders in the play area |
| Performance | 9.5 | 120 fps (display cap), p95 about 10 ms walking, 111-120 fps overhead at 25-70 m |

## Demands, in order of how much the player would notice

### 1. Give the village a heart you can see from everywhere
**Wrong:** the plaza is a 17 m paved disc with two benches and a pole (`S/oh25_noon_s.jpg`, `S/e_5_plaza.jpg`). No building faces
it. From the pier, the bridge and 70 m up there is no silhouette to steer by. Both references are built around one
(obelisk, dome, towers); ours has none.
**Where:** plaza (0, 32); free lawn west of the cart yard, about (-25, 36).
**Excellent:** two original landmarks. (a) A small whitewashed chapel with a pastel bell tower 14-16 m high, tiled cap, a bell that
swings, bougainvillea up one side. (b) In the plaza centre, instead of the pole in a flower bed, a stepped fountain with moving
water carrying a comic half-finished statue of General Bombardón (boots and lower half only, scaffold, "FUNDS PENDING").
Around the paving: a low wall with seats, a pergola or bandstand, and clipped planting, so it feels like a room.
Keep `ELDER`, `CART_YARD`, `STOREHOUSE` and all paths clear; move the three nearby palms if needed.
**Check:** the tower's top half stands clear of the treetops in the real player camera from (1,129), (1,100) and (0,-96), and is the
first thing seen in a 70 m overhead thumbnail 300 px wide. Build grid: no more than 120 m² of hilltop lost.

### 2. Make it lived in
**Wrong:** it is an unopened theme park. The gate promises "Pop. 12, and a donkey (retired)" and there is no donkey.
The huts differ only in paint. Nothing moves but flags, leaves and smoke.
**Where:** huts (-25..-14, -4..24), plaza, beach either side of the pier, road shoulders.
**Excellent:** every hut says who lives there: a fisherman (nets, upturned boat), a seamstress (cloth drying on a line), a cook
(clay oven, smoke, chillies), a musician, a kitchen gardener. Fenced plots with maize, beans, squash and papaya;
hens scratching, a dog asleep, parrots in the flame tree, the donkey under a shade roof, pelicans on pier posts,
gulls round the ship. Two or three dugout boats and drying racks on the sand. Warm, never shabby-as-a-joke.
Villagers themselves belong to the characters lane: leave clear standing spots beside these scenes.
**Check:** ten named vignettes, at least two per hut; at least 25 independently moving things at noon; stand anywhere in the
plaza or hut lane, turn round, and no 60-degree view lacks a sign of someone's life. Use MultiMesh and vertex-shader motion.

### 3. The guards must be able to see the raid
**Wrong:** the brow of the hill hides the whole bridge. A ray test (eye 1.65 m, soldier's chest 1.3 m) gives the farthest visible point:
post (-6,-62) sees to z=-98, (6,-62) to z=-92, (0,-50) to z=-98. The bridge and crossing at z=-104 to -125 score zero from all
three. Soldiers appear about 30-48 m away already inside the funnel. Only someone at (0,-84) sees the bridge.
**Where:** `S/g_guard.jpg`, `S/e_guard2.jpg`; `village_layout.gd` `GUARD_POSTS`; hill profile in `ranch_layout.gd`.
**Excellent:** the posts stand on a low earthwork of stone, logs and banana-crate sandbags (by my sums about 2-2.5 m above the present
ground at the front pair and 1 m at the rear one), like a village's home-made battlement. You watch six hats come round the bend, cross the bridge and climb.
**Check:** `probe.gd` shows 3 of 3 rays from every post for all z from -80 to -116, and at least 2 of 3 at -122. Guards and player reach the posts by a walkable
ramp; test_ranch and test_combat still pass.

### 4. A real bridge and a real northern gateway
**Wrong:** the "land bridge" is a strip of lawn. On each side the creek stops in a rounded turquoise slab, as if cut with scissors
(`S/g_bridge_side.jpg`, bottom left of `S/s_e.jpg`). The warning sign shows the village a blank board (`S/f_5_bridge.jpg`), and the big smooth
green lump at about (-3,-38) looks like unfinished terrain (`S/e_mound.jpg`).
**Excellent:** a broad old stone causeway, still 12 m wide, with low broken parapets and arches or culverts; the creek visibly flows under
it, with ripples, stones and reeds. Beyond it, rock gateposts with General Bombardón's faded banner and a pompous striped
sentry box. Turn the lump into something: a ruined lookout, a terraced knoll, a boulder crown with a big ceiba at the side.
**Check:** from (20,-116) and from 45 m up, water is unbroken from one side to the other; soldiers still path across;
nothing solid above 1.1 m within 5 m of the lane's centre between z=-84 and -122.

### 5. From above: land, not lawn
**Wrong:** the hilltop is one green texture cut by straight orange strips with blurred edges (`S/oh45_noon_n.jpg`, `S/oh25_noon_e.jpg`).
Paths meet huts at right angles. Half the claim has nothing to read.
**Excellent:** the place is stitched together: paths that bend, widen at doors and wear thin at the edges; wheel ruts and
footprints; trodden yards under huts; stone edging, drains and low fences; lighter dry grass on the crown, darker damp grass by the trees,
leaf litter under them, clover and wildflower drifts. Road edges break up into pebbles, tufts and tongues of soil.
Between paths: fenced gardens, a small orchard, stacked wood. Keep the buildable lawn open but not blank.
**Check:** at 45 m no grass area larger than 12 x 12 m is free of a second ground tone or object, except the build
and firing zone north of z=-20, which still needs three ground tones. At 25 m no road edge is a smooth blur.

### 6. Fix the strips where no grass grows (a bug)
**Wrong:** grass blades stop along ruler-straight lines that run the whole length of the village (`S/g_funnel_wide.jpg`, `S/h_barestrip.jpg`).
**Where:** `scripts/world/ranch_terrain.gd:283`. `(local - hut).abs() < Vector2(...)` compares vectors by x first, so y is ignored and
every hut blanks an 8.8 m wide strip at all z: x -29.4 to -20.6 and x -18.4 to -9.6. The same test also makes rocks skip those strips in `ranch_pass.gd:109`.
**Excellent:** lush blades right up to the hut plinths, thinning naturally at paths.
**Check:** test x and y separately, then `grass.gd`: cells `-2` for local z -106 to -8 now hold 33-90 blades against 160-350 for
neighbours; they should match within 30%. No straight grass edge from (-10,-8) looking at (4,-70).

### 7. Jungle with depth instead of confetti
**Wrong:** every plant shouts. Average colour saturation of noon overheads is 38-46 against 13-20 in the references (ffmpeg `signalstats`, SATAVG).
Crowns are the same few lumps with lime patches scattered at random, so at 45-70 m the eye finds no shapes (`S/oh45_noon_horizon.jpg`).
Close up, crowns are bundles of hard shards with black undersides (`S/w_jungle_03.jpg`, `S/g_jungle_floor.jpg`).
**Excellent:** three clear layers: deep blue-green canopy masses, mid-green palms and understorey, bright accents only at edges, water and
village. Crowns built of 5-9 rounded leaf clusters with sunny tops and cool, still-readable bellies; spreading rain trees
and tall ceibas making a ragged skyline; species in groves instead of salt-and-pepper; vines, buttress roots and fallen logs at eye
level. Flowering trees rarer and bigger. The village's roofs and walls become the strongest colour in the picture.
**Check:** SATAVG at or under 30 for `oh45_noon_s` and `oh70_noon_s` with YLOW 75-90 (now 88 and 101); blur a 70 m shot heavily and you
still see forest masses, light edges, river and village as separate shapes.

### 8. Make the banana plant the hero
**Wrong:** the crop the game is about is its weakest plant: celery-yellow flat plates with square notches, no midrib, sheen or
texture, a pipe for a stem cut flat at the bottom (`S/p_close.jpg`, `S/p_row.jpg`, `S/w_creekcross_02.jpg`). Without plants the field is a brown
rectangle with rounded corners (`S/oh25_noon_field.jpg`).
**Where:** `assets/models/village/banana_plant_0..3.glb`, the wild banana in `assets/models/nature/plants`, `village.gd _field()`.
**Excellent:** big arching leaves, dark glossy green on top, paler below, with a bright midrib, fine ribs, curled split edges and sun glowing through;
layered purple-brown stem; suckers at the foot; dry skirt leaves on old plants; a generous bunch with a purple flower, funny
and delicious. Each stage differs in silhouette and colour from above. The field gets irrigation furrows, mulch, stakes, a low fence
with a gate, and a shed or scarecrow at its edge. Planting spots and size unchanged.
**Check:** `plants.gd` pictures: the four stages are told apart at 45 m without labels; ripe ones show yellow from above; at 2 m no
leaf looks like a flat untextured card. 72 plants cost under 1 ms.

### 9. The first ten seconds
**Wrong:** standing where the player steps off (1,138), the camera goes through the ship's bulwark; railings and a plank fill a third of the screen and a post
covers the hero (`S/w_main_00.jpg`). Then the pier, road and gate line up dead straight, and the view is a symmetrical corridor with the barn's back wall at its end.
**Where:** ship collision in `village.gd _dock()`; `PIER_END` and `SHIP` (each may move up to 3 m).
**Excellent:** a clean over-the-shoulder arrival: hero, bustling pier (crates, rope, nets, a porter's trolley, gulls, the company flag),
turquoise water both sides, the village tiered on its hill with the bell tower above it. A dune, boats or leaning palms break the symmetry.
The dock road gets an easy bend or a shrine halfway, still two carts wide.
**Check:** `walk.gd` from 1,138 to 1,122 with the camera turned a full circle at the start: no ship part between camera and player.

### 10. Storehouse and office: out of Texas
**Wrong:** the storehouse is an American gambrel barn with hay bales, horse stalls and a loft (`S/w_store_04.jpg`, `S/w_store_06.jpg`). The office has
opaque grey windows from inside, a southwestern diamond rug, a calendar reading September 1900 when the game says 1910, and a bunting that hides its own
"OFICINA" sign (`S/e_1.jpg`, `S/w_housein_end.jpg`). The hitching rail at about (-12,50) bars the straight walk to the door.
**Excellent:** a tropical fruit warehouse: slatted vents, loading platform, scales, banana bunches on hooks, crate stacks, stencils, a
painted tally board and a green-and-white awning. The office: a desk, ledger, safe, map of Platanera, portrait of the hero, ceiling
fan, hat stand, and windows you can look through. Keep every salvageable piece, its tags, the workbench spot and the roof holes.
**Check:** nothing in either room would suit a cowboy film; from (-12,57.5) the plaza or jungle is visible through at least two windows;
walking (-12,48) to (-12,60) works without stopping; scavenging and ranch tests pass.

### 11. Water that belongs to one sea
**Wrong:** beyond the lagoon a dark blue slab with a straight edge and a corner sits on the turquoise (`S/g_7_shore.jpg`, `S/g_shore.jpg`,
`S/w_offpier_01.jpg`). Foam lines float 10-20 m offshore as torn ribbons that follow nothing (`S/oh45_noon_dock.jpg`). Creeks are the same pool-blue as the sea, though a jungle stream enters here.
**Where:** `village_water.gd _open_sea()`: at the join its vertices are set to full depth while the lagoon's are sampled; foam in `village_water.gdshader`.
**Excellent:** a smooth run from glass to turquoise to deep blue with darker weed and coral patches; a pale reef line where waves really
break; two or three parallel foam lines rolling in along the shore; wet, darker sand behind each wave; creeks clear green-brown over
pebbles, with a soft plume where they meet the bay; sun glitter.
**Check:** no straight colour edge in `g_7_shore`, `g_shore`, `h_seam_oh` (from 60 m up) or `oh70_noon_horizon`; foam follows the waterline within 8 m of it.

### 12. Night and dusk that invite you in
**Wrong:** at 22:00 all hut windows are black and one lamp serves the whole lane (`S/e_night_huts.jpg`, `S/f_night_huts_oh.jpg`; mean brightness 20-24 of 255). At 70 m the plaza
lamps are off because lights fade from 60 m (`S/oh70_night.jpg`; `village.gd _light()`).
**Excellent:** warm window glow in every hut and spilling on its porch, paper lanterns along the bunting, a cooking fire, fireflies by the creek,
lit portholes and masthead lamps on the ship, the moon's path on the water. Moonlight blue enough to read paths and roofs. From above, the
village is a necklace of gold in blue jungle.
**Check:** at 22:00 from 25, 45 and 70 m every hut, the plaza, gate, pier and ship show a warm light; mean brightness 35-50 with nothing
in the play area pure black. Use emissive glass and small glow cards; no more than 12 real lights near the camera.

### 13. Sunlight with a point of view
**Wrong:** noon is even green light with mint haze in front of the hills; 5pm turns the whole sky and forest beige (`S/g_5_shore.jpg`, `S/oh70_5pm.jpg`). Shadows end
110 m away, so the overhead forest at 70 m is flat and pasted on (`S/oh70_noon_horizon.jpg`). The sky is the same streaky sheet at every hour.
**Where:** `ranch_evening.gd` table; shadow distance in `world.gd configure_presentation()`.
**Excellent:** warm sun, cool blue shade and visible shape on every roof and crown at all hours; puffy trade-wind cumulus with blue gaps, and their slow shadows
crossing the hills; blue distance rather than mint; gold only where the sun lands at 5pm, with violet shadows; sunbeams through the canopy near the creek.
**Check:** at noon and 5pm, the sunny and shaded sides of the same roof differ by at least 35% in brightness; trees at the top of
`oh70_noon_horizon` show a dark side or a cast shade; at 5pm shaded foliage measures bluer than sunlit foliage.

### 14. Leaves must not swallow the camera
**Wrong:** on the slopes and beside the creek, one step fills the screen with leaves (`S/w_jungle_05.jpg`) or hides the hero (`S/w_shoulderE_02.jpg`).
Waist-high plants on the hilltop edge do it too. This would also hide soldiers.
**Excellent:** leaves between camera and player dissolve softly (dithered), tall grass bends away from feet, and the jungle still feels thick.
**Where:** `village_foliage.gdshader`, with the player's position passed in once a frame.
**Check:** `walk.gd` along 22,10 > 66,14 and 5,108 > 20,74: the hero's head and back show in every saved frame, and no single leaf covers more than 15% of the
screen. Frame time rises by less than 0.5 ms.

## Already good: do not lose these
- The ship *Profit Margin*, its silhouette, rust and bunting, and the title view from the sea.
- Clear shallows, sand ripples and the white edge of the beach; wading in and out is safe everywhere I tried.
- The jokes on the signs ("Bananas: do not tease", "Not the captain"). Their voice is exactly right.
- Hut shapes: thatch on stilts, clay tiles, shutters, flower boxes, hammocks.
- Plaza paving, stalls and bunting at eye level; potted flowers and lamp baskets match the character art.
- Creekside planting at eye level (`S/g_under_trees.jpg`): heliconia, elephant ears, lilies.
- Morning light at 7am.
- Wooded hills closing off every horizon, with no visible edge of the world.
- Smooth level-of-detail changes: I compared the same view in both states and could not see the swap.
- Clean collision, and about 8.5 ms per frame at the display's 120 fps cap.

## How I measured, and what I did not
- Speed: M3 Pro, 1440x900, vsync off; macOS still caps at 120 fps, so true headroom is unknown and GPU timers returned zero. One picture run fell to 44-99 fps
  and one walk had a p95 of 19 ms while other agents' programs loaded the machine; the same walk repeated twice in calmer conditions gave medians of 8.3-8.8 ms and p95 of 9-10.4 ms.
- Not tested: speed during a raid with soldiers and villagers, a loaded cart on the road, and the loft ladder.
- A few pictures I aimed badly are under the ground (`e_under*`, `e_guard.jpg`, `e_north_in.jpg`, `e_bridgeside.jpg`, `h_float*`). They are my mistakes, not faults.
- The hero's poncho and hat are the old body, owned by the characters lane, and were not scored.
