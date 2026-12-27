# Piedra Alta · The Missing Shift

Launch from Terminal on the Mac.

```zsh
cd ~/Downloads/settlement-defender-game/banana-company && zsh "Play Banana Company.command"
```

Finish the Bahía introduction and build the cottage. When the company race opens, open **M** for a compass bearing from home. The north crossing signpost can point you toward the mine. Look for the timber headframe beyond the cyan marker. Press **E** at Marisol’s gold flag. Open **M** for the map and council, **K** for specialists and **L** for Logistics.

Start a new campaign for the extended mine. A mine already recorded in an older save keeps its original route. If the first landing has no pressure gate, skip the cistern and bell puzzles. An existing owner, pending vote, paid defense or generic request keeps its old rules. An older untouched village can keep a different supply bonus. Marisol quotes the actual terms. A new campaign gives the mine three metal every other day and 10% off materials at Hale’s.

![Piedra Alta](piedra.jpg)

## If you get stuck

1. [Accept Marisol’s offer](marisol.jpg). You have priority for 24 game hours. Leaving or reloading does not reset that clock. A rival needs enough favor, time, aid and funds to rescue the crew afterward. Finishing the rescue lets you put off signing.
2. Use **E** under the headframe east of the flag. Walk forward between the [yellow ladder rails](shaft.jpg) for both drops. **Backspace** returns you to the surface if you need to respond to a raid. You can also climb back and use **E** at the entrance. Your companion waits above ground.
3. Turn left at the first landing and follow the pipe into the [cistern](cistern.jpg). Open the valves that total 11. Look behind the waterwheel for the last one. Check the dial before returning to the second ladder.
4. Use **E** on the [cart lever](cart.jpg) and stay behind the ore. The second route follows the blue pipe down the right side of the wooden partition. Cut the feed behind the gun or knock out the gunner.
5. Head west from the locked red locker into the [bell hall](bells.jpg). The right aisle has a steam valve that can disperse the patrol. Look for Ofelia’s pay ledger in the left aisle. Repeat her shift call on the three bells, then take the key behind the middle bell.
6. Back at the red locker, collect the powder and use the bench. Five bananas come from your pocket first and the miners’ lunch box makes up any shortfall. Signal at the blue pipe. Stand behind the gold line, look at the [cracked seam](seam.jpg) and press **E** with the green marker. Misses are free to retry.
7. Throw the points and pull the brake. The crew boards the [lift](lift.jpg). When all six are aboard, use **E** at the cage. Speak to Marisol again to sign and select volunteers. The normal one-expert limit applies.
8. Open Logistics and put Piedra Alta on a collection route. The ore takes warehouse space and needs transport. Check the council’s current percentage of gross contracts before signing.

## Beyond Bahía

Each new campaign draws separate sites for Piedra Alta, Agua Clara and Monte Verde. The terrain and fog are shared with the rest of the world. Reloading a save keeps its locations. The mine rescue is playable. The two other story villages currently offer council requests while their full missions are being designed.

| Village | Current route | Active partner benefits in a new game |
| --- | --- | --- |
| Piedra Alta | Rescue the six miners | 3 metal every other day and 10% off Hale’s materials |
| Agua Clara | Restore a pump and provide three crates | 5% faster growth and 3 research points per day |
| Monte Verde | Help a captive, build a turret and defend the flag | 3 fewer garrison troops and 5 specialist recruiting points |

Welcome volunteers to activate the agreement. Trouble suspends the perks. Matching perks from other villages stack. The other 17 councils ask for a single favor, one favor plus a defense of at most 12 attackers, or irrigation funding worth twice the current request buyout. Existing requests retain their terms.

## Rival settlements

Find a company’s flag to mark its headquarters on the jungle map. Press **E** beside the representative for current fleet, alliances, known varieties, completed contracts and specialist signings. Each town copies the starter layout. Local workers and ships illustrate a starting settlement. The company simulation tracks the competing firms separately. Physical buildings do not expand alongside their balance sheets yet.

| Company | Search area | Representative |
| --- | --- | --- |
| [Imperial Fruit](rival1.jpg) | Southeast coast | Inés Costa |
| [El Dorado](rival2.jpg) | Northwest coast | Tomás Sierra |
| [Paradise Produce](rival3.jpg) | Northeast coast | Rosa Vega |

[Company plaza](imperial_plaza.jpg) · [Northern pier](northern_pier.jpg)

Specialist titles follow the seven Hiring jobs. Their individual perk, offer, salary and recruiting history still use the original save data. The active pool is still randomized.

## Verification

Use a disposable copy of the project and a separate Godot user directory. Run `tests/test_missing_shift.gd` headless at 30 fixed FPS. Run `tests/test_pit_walk.gd` for physical traversal of the two new wings without patrols. The main scenario uses the player controller on the ladders and pipe route, scripted moves between test positions, and real save/load and council actions. See also `test_council_tracking`, `test_bahia`, `test_competition`, `test_recruiting` and the industrial councils, network, rivals and save suites.

For the images run `tests/test_mine_capture.gd` windowed with the user argument `--industry`. The camera and mission states are staged for inspection. Balanced at 1280 × 800 on an M3 Pro averaged 29.99–30.03 FPS across seven 90-frame samples. The slowest 95th percentile was 34.41 ms. These samples exclude initial loading, transitions and screenshot writes. First-time human completion time and sustained combat performance are still open playtest questions.

Run `tests/test_rival_villages.gd` for location, entry and collision checks. For the three new towns, `tests/test_rival_capture.gd` with `-- --industry` stages a camera above each plaza. Three 90-frame samples averaged 30.00, 29.94 and 29.83 FPS on the M3 Pro at 1280 × 800. This measures the loaded towns and excludes streaming transitions.
