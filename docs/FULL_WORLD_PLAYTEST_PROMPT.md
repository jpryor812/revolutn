# Banana Company · Full-world playtest

Prepare a playable campaign with Bahía Bonita, all 20 existing council villages, all 33 named specialists across the seven Hiring jobs, the player’s settlement and three competing companies. This is a proposed development brief. Follow the current systems where these notes do not specify a change. Keep the original Settlement Defender untouched and preserve existing saves. Do not reset this working tree.

Bahía Bonita is the shared prologue. Only three additional story missions are planned, playable in any order. Piedra Alta is playable. Agua Clara and Monte Verde have interim council jobs. All three have randomized sites and two partner benefits in fresh campaigns. The remaining 17 villages use shorter agreements. Keep any future local flavor within those agreements. See [the playtest notes](playtest/piedra/README.md).

## Start here

Audit the playable map, interaction prompts, company state and recruiting code before adding content. Generate a roster report against a fresh campaign and a restored one. Check positions by walking or navigating to the actual interaction points. Every location needs a usable approach, a clear landmark, a named contact, one understandable route to an agreement and a working economic consequence. Verify that ordinary starter gear can reach the first opportunities. Do not unlock undiscovered sites on the map to make them easier to count.

The current council list in `scripts/town/competition.gd` contains 20 records alongside the separate Bahía prologue. Generic locations share huts, flags and random tasks. Entry methods and gifts currently vary. The Republic diagram in `scripts/ui/world_map.gd` has eight outpost positions but the competition registers six specialist posts. Give the real map, diagram, scouts and recruiting one consistent roster. Keep separate coordinates for a schematic diagram and a physical location.

## Priority order

1. **Reachability and roster.** Keep every existing place, working interaction, signed contract, mission, ownership record and fog boundary. Have an automated test visit all 20 council chairs, including Doña Luz, before more art goes in. Keep Bahía protected during the introductory mission. Ensure the world opens after the cottage without waiting for a sale.
2. **Three new headline missions.** Build Piedra Alta first using `docs/MINING_VILLAGE_PROMPT.md`, then Agua Clara and Monte Verde. All three must be discoverable without having to finish each other. Give the player leads for the mine, waterworks and radio tower. Show the kind of problem and likely benefit before they travel. Make leads approximate until discovery.
3. **Make the rest playable in the same pass.** Use the following proposed hooks. Use modular scenery, a local named speaker and a physical action or decision. Group development by common mechanics. Keep the other villages to one short interaction or investment, with a modest defense only for military agreements. Do not pile two random errands and a raid onto an authored route.
4. **Specialists and competition.** Make each named candidate available for discovery in the full-roster campaign. Give all three rivals a visible presence and distinct, testable behavior. Run a complete seeded soak with all sites active and check for hidden blockers.

## Village roster

The table uses the existing save IDs. The names and IDs are current. The roles, missions and rewards below are proposed. Adapt locations to the real terrain. A name like El Faro does not justify moving a saved inland town to the sea. In new campaigns match each theme to a compatible economic benefit. Keep the randomized distribution within appropriate groups where possible. Preserve old gifts and ensure the preview, actual payout and freight rules agree.

| ID | Village | Standout feature and path to partnership |
|---|---|---|
| bay | Bahía Bonita | Preserve the fishing prologue, boathouse stealth, Gatling defense, two hires and cottage. |
| v0 | Santa Esperanza | A clinic under canvas. Reopen the dispensary by supplying a clearly priced medicine order or recovering confiscated supplies. |
| v1 | Las Brisas | Windmill ridge. Choose between buying sails and recovering the seized pump drive. Watch the sails turn and water reach the terraces. |
| v2 | San Plátano | A crowded market square. Doña Luz offers a collective purchase of government debt or a payroll recovery from the tax office. Reopen the market. |
| v3 | Tres Palmas | Government toll gate. Sneak through the gatehouse to lift the barrier or buy the road concession. Verify the first cart can pass. |
| v4 | Piedra Alta | **The Missing Shift.** Rescue six miners using moving cover, a banana grenade and a working lift. Start an ore route. |
| v5 | La Ceiba | Logging town around a giant tree. Mark the protected grove and divert a commandeered sawmill shipment back to the community. |
| v6 | Valle de Oro | Railway siding. Set the points to retrieve a confiscated freight wagon. Use the mine’s switch and cart systems for this short version. |
| v7 | Agua Clara | **The Last Drop.** Restore an irrigation network by financing a pump or providing materials. Split the flow between homes and fields, then secure the first harvest pickup. |
| v8 | Monte Verde | **Dead Air.** Reach the ridge transmitter, isolate its alarm and send an uncensored broadcast. A stealth route can avoid every soldier. |
| v9 | El Mango | A packing shed full of ripening fruit. Find a viable slot on the existing shipping schedule or divert the fruit to a staffed shop. |
| v10 | Los Cocos | Livestock pens. Recover a confiscated draft team and bring it through a patrol gap or negotiate its release. |
| v11 | Río Dulce | A crossing with a broken winch. Fund the ferry repair or recover its missing part, then test the reopened route with a loaded cart. |
| v12 | San Racimo | A cooperative with a difficult first order. Reserve capacity for the growers or finance local cold storage before their crop ripens. |
| v13 | Las Hojas | A forest nursery. Recover the growers’ research journal from an occupied field lab. Give a lead to an available botanist when possible. |
| v14 | Puerto Sol | A customs depot. Find a duplicate cargo manifest and use it to get the town’s impounded goods released. |
| v15 | El Tallo | A tool foundry. Deliver a metal lot or free the blacksmith. The first finished tools leave the forge visibly. |
| v16 | Miraflores | A bandstand and a canceled festival. Back a community celebration with local produce or recover the instruments. |
| v17 | El Faro | A signal tower. Restore the beacon and relay a safe passage signal to a waiting convoy. |
| v18 | La Isla | An isolated hamlet. Reopen a washed-out approach and bring in the first supplies. Use a causeway or a cut-off road appropriate to the terrain. |
| v19 | Santa Rosa | A company town on strike. Help workers recover their wage ledger, then negotiate a share the company can afford. |

## Two routes to build after the mine

**Agua Clara · 6–9 minutes.** The player sees a working fountain at the government estate and dry channels at the houses. A pump operator explains the exploitation. Give a preview of the cash and material alternatives, including the player’s committed payroll. Let them operate two visible sluice gates, follow the water downhill and set the first pickup. Make the family supply a real condition of signing. Once their cistern fills, send its overflow through the long-idle waterwheel. Let the player ride the harvest cart alongside the first surge as it brings the valley back to life. Offer short-term hired hauling at an explicit price if they own no vehicle. A prompt to collect cargo must work before partnership. No forced battle, compulsory overnight wait or free permanent truck. The player learns how a plantation, a vehicle and a buyer fit together.

**Monte Verde · 8–12 minutes.** A radio operator’s coded transmission leads to a ridge. The player can silence a relay fuse and approach through a service trench, or fight through the switchyard. Let them hear the sentries checking in. At the console, choose to warn the district of the next shipment or intercept a specialist lead. Use actual scheduled events and give a fallback if a lead is unavailable. Interrupt the General’s nightly address and hear the message repeated from speaker to speaker on the way down by cable car. A missed stealth attempt permits a short recovery encounter. Avoid a second defense wave. Make the resulting intelligence available in Tasks/History.

## Specialists

- Add a selectable **Full roster** playtest option for a fresh game. Include the three existing names in each role exactly once. Preserve the normal randomized 12–18-person campaign and old signing outcomes. Keep stable IDs, portraits, public auctions, finder credit, visible final tallies and the existing midnight resolution. All 33 can compete for work. The player is not guaranteed to win them all.
- Seed six early candidates across the six actual posts. Place up to one more candidate in each of the 20 councils, with the remaining seven rotating through the posts. A meeting with the council should be independent of a specialist conversation. Ensure every candidate has a reachable place or a scheduled move. Keep the K screen as the source of truth. Avoid simultaneous opening of all auctions.
- Guarantee at least one credible early opportunity for a farmer-oriented, military and research strategy. Preserve rival discovery and scoring. Keep one specialist’s visit from permanently blocking the next. Test the last recruit as well as the first.
- Use the Hiring job titles Farmer, Salesperson, Guard, Lumberjack, Miner, Botanist and Recruiter. Keep legacy perk identifiers internal. Make each perk observable. Give each person a characteristic activity and a short introduction tied to the location. A rescued miner is a regular volunteer unless explicitly assigned an existing specialist identity.

## Rival companies

- Keep Imperial Fruit, El Dorado and Paradise Produce. Use the same firms and cash, support, fleets, shipments, specialist commitments and revolution progress already recorded by the simulation. Use the shared starter settlement on the other three coasts, with company signs and a representative. Defer custom skylines. Preserve the aggregate simulation of rival labor.
- Proposed tendencies are Imperial Fruit prioritizing freight and large orders, El Dorado financing villages and rail, and Paradise Produce investing in botanists and higher-value fruit. These are preferences. Make every firm adapt when cash, storage, workers, access or demand become tight. Avoid guaranteed winners, unlimited stock and hidden free payouts.
- Show a recently won contract, a named hire or a new public investment when relevant. At a discovered site, show what the competitor is doing and when the player can respond. Preserve the privacy of rival pitches, undiscovered villages and unscouted territory. Keep messages brief and record them in history. Leave diplomacy and multiplayer for later.

## Acceptance

- Generate a seeded coverage report with one row per location or candidate, recording name, ID, world position or rotation trigger, discovery, interaction, ownership or signing outcome and persistence after reload. Include a manual play route with natural clues and a separate developer-only checklist with exact positions. Test progression in an ordinary fresh save without developer shortcuts.
- Confirm 20 council records plus Bahía, six functioning specialist posts, 33 distinct full-roster candidates, three rival firms plus the player, a working palace race and zero duplicate payouts. Test each partnership route, loss and challenge, specialist availability and signed history, route planning, expedition return, save recovery and day boundaries. Include cases where the rival arrives first. A 30-day soak should report auction overlap, alliance distribution, bottlenecks and any company that cannot progress.
- Review at player height, overhead and on both map views. Use the existing palette and 30 FPS Balanced setting. Stream distant sites. Benchmark real rendered frames, including dense towns, mine action, passing freight and a large raid. Preserve the existing menus. Document what was observed, what was simulated and any features still incomplete. Include the Terminal launch command.
