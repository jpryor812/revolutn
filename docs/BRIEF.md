# Banana Company: shared brief (read all of it first)

A copy of an alien-western settlement shooter (Godot 4.7.2, GDScript) is becoming a bright, funny banana-republic
game. You are an American entrepreneur with an enormous moustache who steps off a ship from Boston in 1910 with $100,
in the made-up Republic of Platanera. You buy land from villagers, employ them, grow and ship bananas, and fight off
the comic-opera army of General Bombardón every noon with guns that fire bananas. Nobody dies: people get knocked out.
Two views of the SAME live town: third person for doing (existing camera, untouched feel), overhead for planning.

This milestone: only the ranch area (becomes the village) and only Day 1. Original look only; never copy another
game's art, UI layout, icons or names. Villagers are people with dignity and opinions, drawn as warmly as the player;
the joke is always on the company and the army, never on them.

## Tone and look
Reference art: `docs/ref/player.jpg`, `docs/ref/soldier.jpg` (the two characters), `docs/ref/tropico_a.png` and
`tropico_b.png` (the user's reference for how lush, sunny and readable the place and the overhead view should be).
Stylised, saturated, sunlit: turquoise water, deep layered greens, pastel plaster, red clay tiles, magenta
bougainvillea, bunting. No dry Texas browns left in the ranch area.

## Day 1 (the spine every lane serves)
| Time | Beat |
|---|---|
| 6:30 | You step off the ship onto the pier with $100. Walk up the road to the plaza. |
| ~7 | Doña Remedios (village elder) sells you the plot: $50. Six villagers are ready to be hired. |
| morning | Assign jobs (farmer, shipper, guard). Plant banana plants in the field. Scrap wrecks for wood and metal. |
| before noon | Craft the Banana Revolver at the workbench. Build the horse cart. Optional barricades and towers. |
| 12:00 | Raid from the north over the land bridge: 6 soldiers, existing combat mechanics. |
| afternoon | Harvest, crates go to the storehouse, load the cart, send it down the road to the dock, sell. |
| 18:00 | Ship sails. Payday and a ledger: what you earned, spent, kept. Sleep; Day 2 teaser. |
1 game hour = 2 real minutes. The clock must never let a slow player miss the tutorial: hold it at 11:00 until the gun is crafted.

## Economy starting point (the gameplay lane owns and tunes it; must be proven by simulation, no dead ends)
Start $100 · plot $50 · sucker $2 each, 10 to start · horse $15 (cart: 12 wood + 4 metal) · wages $1 a head per day,
paid at 18:00 · a crate sells for $4 · one farmer tends about 4 plants · the cart carries 12 crates per trip ·
6 neglected banana plants already stand in the field and bear on Day 1; newly planted ones bear the same afternoon.
Bananas are also ammunition: 1 crate = 20 shots. Every shot is fruit you can't sell. Wood 1/$1 at the dock, metal $2.
Intended choices: spend on growth or protection; crates sold or fired; hands in the field or on guard.

## Lanes and who owns which files
- **world**: `scripts/world/*` (except village_layout.gd: positions may move at most 3 m, keep names), `scripts/landscape.gd`, `shaders/`, `assets/shaders`, `assets/textures`, `assets/models/nature|ranch|village`, the lighting. Delivers the jungle, beach/lagoon, pier, ship, road, plaza, huts, field soil, and banana plant stages.
- **play**: `scripts/core/*`, `scripts/main.gd`, `scripts/combat/*`, `scripts/build/*`, `scripts/loot/*`, `scripts/ui/*`, `scripts/town/*` (new), `data/*`, and gameplay parts of `player.gd`.
- **characters**: `scripts/anim/*`, `assets/models/characters/*`, `assets/models/weapons|props`, visual parts of `player.gd` / `alien.gd` (which body is instantiated), `scripts/combat/weapon_models.gd`.
- **overhead** (later): `scripts/overhead/*` plus small hooks.
Need something in another lane's file? Make the smallest possible edit and list it in your report.

## Drop-in art paths (play uses a simple placeholder if the file is missing; nobody waits)
Origin at ground centre, metres, facing +Z.
`assets/models/village/banana_plant_{0,1,2,3}.glb|.res` sucker, growing, flowering, ripe bunch (world) ·
`assets/models/village/{banana_crate,hut_a,hut_b,pier,steamship}.glb` (world) ·
`assets/models/characters/villager_{a,b,c,d}.scn` same skeleton contract as `frontier/rider.scn` (characters) ·
`assets/models/characters/elder.scn` (characters) · `assets/models/props/{horse_cart,horse}.glb` (characters) ·
`assets/models/weapons/{banana_revolver,banana_rifle,banana_shot,banana_peel}.glb` (characters) ·
player replaces the body from `frontier/rider.scn`, soldier replaces `frontier/scout.scn`.

## Working rules (strict)
- Work ONLY inside the lane folder you are given. Never touch `/Users/justinpryor/Downloads/settlement-defender-game/settlement-defender` (the original game, being edited by someone else) or anything else in Downloads.
- Godot: `/Users/justinpryor/Downloads/Godot.app/Contents/MacOS/Godot`. The user has their own Godot editor open (pid 33864). Kill only processes you started, by PID; never pkill/killall.
- Blender: run headless only, `/Applications/Blender.app/Contents/MacOS/Blender -b --python x.py`. Never use the `mcp__blender__*` tools: that is the user's live session.
- Disk is nearly full (about 5 GB free). Keep generated files small, textures at most 1K, delete intermediates. No downloads, no paid services, no network.
- No git commits. Don't spawn agents.
- Performance: M3 Pro, 1440x900, at least 60 fps in normal play (existing game's baseline). Use MultiMesh, LODs, visibility ranges.
- Verify by LOOKING: take screenshots by running the game windowed with a script like `tests/` ones (`-s res://tools_dev/x.gd`), save them to your scratch folder, and view them with Read. Headless runs render nothing. Never claim something looks right without having viewed it.
- After adding assets run `Godot --headless --path . --import`. Tests: `--headless --path . -s res://tests/test_X.gd`. Keep the suite passing; change a test only when the design changed on purpose, and say so.
- Comments and text in plain English. Report honestly, including what is missing or untested.
