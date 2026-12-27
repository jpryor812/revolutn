# Banana Company component art

## Runtime inventory

| Category | Source and coverage | Visual checks |
|---|---|---|
| Construction | `data/pieces.json`, `scripts/build/piece_catalog.gd`, `assets/models/pieces` and `pieces_meshy`. Walls, doors, windows, balconies, floors, stairs, roofs, barricades, tower, cottage, workbench, bed and pump. Modular fallback handled separately by the lead. | Keep openings clear and edges aligned when changing material or rotating pieces. |
| Storage and processing | `scripts/build/workshop_art.gd` and `service_art.gd`. Rack, industrial storage, warehouse and extension, depot, icehouse, ice hold, vents, compost and research bench. | Crate stacks and timber braces identify storage. Blue paint, fans and copper pipework mark cooling. Seed trays and glassware distinguish research. |
| Shops and farms | Workshop market stalls for fruit, rum, canoes, arms, bread and chips. Separate butcher shop with shuttered windows, cleaver sign and chimney. `farm_art.gd` supplies the reviewer’s dairy, coop and peeler. | Check silhouette and counter stock from across the street. Maintain a clear view of the front when placing. |
| Public services | `service_art.gd` and Workshop finishes for well, purifier, generator, park, pitch, road and radio post. | Distinguish water sources by their roof and equipment. Wheel, exhaust and manifold identify power generation. Check park canopy and ball at walking height. |
| Defenses | Hand and automatic peel turrets and mortar in the service kit. Motion and targeting live in `scripts/town/peel_turrets.gd` and `mortar.gd`. | Keep the muzzle open, rotor independently animated and base stationary. |
| Weapons and effects | `assets/models/weapons`, `scripts/combat/weapon_models.gd` and `scripts/fx/banana_fx.gd`. Banana revolver, rifle, shot and peel. | Runtime bore and enamel sight overlays retain the original muzzle markers. Inspect both first-person and pickup views. |
| Crops and harvest | `scripts/town/town_art.gd`, village banana plant meshes 0–3, foliage shader, crate and bunch. | Nursery stakes distinguish early growth. Chipped mulch defines plot edges. Preserve ripe fruit, purple bud, leaf movement and stage instancing. |
| Cast and animals | `assets/models/characters`, frontier variants, `scripts/anim`, TownArt, village animal kit and horse. Player, officer, soldiers, villagers, elder and frontier characters. | Check tools in hands, gait, hat clearance and readable team colors in motion. Cast review is a separate pass. |
| Ships and docks | Village pier, schooner and coaster assets, `scripts/world/industrial_ships.gd`, village and coastal art. Larger freighter and liner handled by the lead. | Compare hull class, deck equipment, waterline and mooring at the same scale. |
| Land transport | Horse and horse cart in `assets/models/props`. Pack, carts, trucks, trains and rail cars in `scripts/town/freight.gd` describe route capacity and movement. | See [working harbor and freight](playtest/living/README.md) for the pack donkey, both cart sizes, motor truck, locomotive and cargo car. |
| Hand props and resources | Banana bunch, banana crate, cane, hoe and sapling under `assets/models/props`. Rock piles in `scripts/build/rock_piles.gd`. Trail gear, fire and tent in `scripts/town/trail_art.gd`. | Keep pickup outlines and scale consistent with carried objects. |
| Settlement scenery | Village hut variants, building, plaza, office, landmark, works and things kits. Ranch buildings, settlement buildings, ranch dressing, understory, cacti, jungle, water and village backdrop under `assets/models` and `scripts/world`. | Existing scenery provides scale and palette references. Terrain, world placement and HUD are outside this pass. |

## Implementation and review

The first pass uses painted, low-poly assemblies. `scripts/build/component_mesh.gd` combines small details into cached geometry by structure and moving part. Placed and preview copies share geometry. Matte and metallic surfaces retain separate finishes. Imported source models remain intact.

Use `tests/test_component_studio.gd` to compare works, shops, services, crops, weapons, cast and ships. The runtime plant and weapon builders include overlays absent from the source files. A normalized studio view can hide size differences, so confirm crop progression and sight alignment in play.

The isolated component test covered 30 structures, four growth stages, the mulched plot and two guns. Industrial defense, industrial services and stone regression suites also passed. These checks do not measure frame rate or replace in-game camera review.

## Review gallery

These Godot renders use a fixed light rig and fit every specimen separately. Sizes across cells are not to scale. The gallery covers all build-menu entries and representative cast, equipment and props.

| Category | Contact sheets |
|---|---|
| Industry | [Works](playtest/components/studio_works.png) · [Shops and farms](playtest/components/studio_shops.png) · [Services and weapons](playtest/components/studio_services.png) |
| Construction | [Structures](playtest/components/studio_structures.png) · [Facilities](playtest/components/studio_facilities.png) · [Village](playtest/components/studio_village.png) |
| Material options | [Wood](playtest/components/studio_wood.png) · [Metal](playtest/components/studio_metal.png) · [Stone](playtest/components/studio_stone.png) |
| People and trade | [Cast](playtest/components/studio_cast.png) · [Fleet](playtest/components/studio_fleet.png) · [Props](playtest/components/studio_props.png) · [Crops and firearms](playtest/components/studio_crop.png) |

The second pass rebuilt the coop, dairy, and peeler. The third pass addressed furniture and timber finishes in the modular kit. Authored Meshy overrides still take priority. The imported scrap wall and barricade remain darker than the painted kit. Final material comparisons prompted separate roof seams and barricade braces.

Isolated Godot checks passed for 84 catalog entries with previews, component art, studio generation, stone, industrial building, services, defense, fleet, harbor and the ten-seed industrial engine simulation. Legacy test_combat still fails the two alien engagement checks and the fall damage check, matching the pre-art baseline. The gallery does not establish release readiness under all gameplay lighting, animation or performance conditions.
