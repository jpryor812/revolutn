# Banana Company · Piedra Alta · The Missing Shift

For the current implementation, see [the playable route and test notes](playtest/piedra/README.md). This document retains the original design targets.

Implement and playtest a complete, optional mining-village mission in the existing Banana Company Godot project. Work inside `banana-company/` only. Preserve unrelated work, existing saves and the dormant Settlement Defender game. Start by reading the current code. Treat the numbers and dialogue below as starting points for this pass. Finish implementation, testing and a short handoff.

## The promise

At Bahía Bonita the player stands still and holds off an army. In Piedra Alta they descend into a mountain, hear a crew tapping behind a wall, turn a mine cart into moving cover and bring the workers back into daylight. The player should remember the sound of the lift bell, and later recognize the same workers when they arrive at the settlement.

Target 12–15 minutes from first conversation to partnership, under 20 on a first attempt without travel. Make the mission playable solo with the starting revolver, without requiring a companion, a rare skill, purchased supplies or a second trip home. Reward a careful player who avoids most of the fighting. Keep the economic reason to come here visible from the first conversation.

## Six playable beats

1. **The empty shift change · 1–2 minutes.** Give Piedra Alta a distinctive mountain face, timber headframe, ore tipper, winding house, lamp rack and a narrow rail spur. Six brass name tags still hang on the underground side of the shift board. Friends and family wait by the cage. A government notice declares the mine empty. The player hears three faint knocks. A forewoman, Marisol Vega, knocks three times back. Approach her safely and press E. Give her a face, an occupation and something to do with her hands.

   > MARISOL — The General says the lower gallery is empty.  
   > [Three knocks. She taps the rail with her wrench.]  
   > MARISOL — Empty galleries rarely ask for their supper.  
   > FOUNDER — How many are down there?  
   > MARISOL — Six. Bring them up and we’ll talk about who gets to buy our ore.

   Offer **I'll get them out**, **What can the mine supply?** and **I'll come back**. Show the actual benefit, share and volunteer terms. Accepting starts one trackable mission. No extra council errands.

2. **Follow the sound · 2 minutes.** Soldiers have commandeered the lift to move confiscated ore. Take a maintenance route down two short ladders and a sloping haulage tunnel. Use daylight at the entrance, amber lanterns, painted return arrows and a blue stripe on the air pipe. A chalk tally, discarded lunch tins and an interrupted game of dominoes tell the story. Let the knocking get louder as the player descends. Provide a visible pulse on the pipe and captions for people playing without audio. No darkness meter or platforming over instant death.

3. **The moving barricade · 3 minutes.** In a long gallery, two sentries and a government gunner overlook the switch house. A hand lever releases a loaded ore cart that rolls slowly to the far stop. Let the player walk behind it as real cover while the gunner tracks the cart. The cart clatters, sparks at the wheels and stops against a buffer. A longer maintenance crawlway behind the timber supports gets a stealthy player to the same position. Give the gunner a clear firing arc, a warning before bursts and a recovery gap. Flank, disable the emplacement at its feed lever, or knock out the crew. No bullet sponge. A missed cart can be called back. Prevent crushing, clipping and fire through the load or rock. No global alert from one shot through two levels of stone.

4. **Five bananas and a bad idea · 2 minutes.** The miners tap behind a marked collapse, safely beyond a dogleg. The crew needs a maintenance opening cleared. At the old blasting locker the player finds a sealed, fictional quest item labeled “Old dynamite powder.” At the nearby workbench combine it with five loose bananas to make one mission-only Banana Grenade. If the player lacks bananas, provide just the missing fruit from the miners’ lunch box for this recipe. Never open an export crate or spend reserved stock automatically.

   > MARISOL, over the speaking tube — We have a blasting locker. No charges left.  
   > FOUNDER — How fresh are the lunches?

   Use an aimable throw, a clear landing marker, a safe cover cue and an obvious cracked seam. Signal the miners to stand clear first. Give the blast a warm flash, a shower of peels and a delayed rumble. Change the visible rock, collision and navigation together. A miss permits another try without paying again, farming free items or becoming trapped. Keep the existing Weapons Grade Potassium skill and normal combat economy intact.

5. **Bring them up · 3–4 minutes.** The foreman inside knows the lift. The General’s last ore wagon still occupies the spur. Let the player throw the points to divert the ore, then pull the hoist brake from the protected side of the switch house. Show the effects physically. The cage descends, the workers board and the load indicator changes. If the gunner is still active, the crew waits behind cover until the route is safe. A disabled gun counts. Avoid an escort where one stuck NPC can lose the mission. Use short authored paths and boarding slots, with a recovery fallback for a blocked worker. The last miner rings the bell three times. Ride up with them or take the unlocked return path. No final horde or mandatory kill count.

6. **Count them home · 1–2 minutes.** At the surface, six name tags move across the board. Marisol takes off her hard hat. The mine restarts. The first wagon rolls out carrying ore instead of soldiers. Make the new state persist on return. Show an itemized partnership offer using the existing council and volunteer UI. Offer qualified miners among the actual rescued crew. Respect the normal seat limit and let some stay home. Show the new pickup stop, its output and the cost of the partnership. Offer a direct link to Logistics to plan the first collection. Let the player defer signing without replaying the rescue.

## Campaign rules

- Use the existing Piedra Alta record, currently `v4` at world key 7. Resolve by stable identity and assert the mapping. Keep its saved anchor and use a nearby safe face or a short approach if the flag is on flat ground. Never move the live council, duplicate the settlement or obstruct a road, rail line, camp or neighboring site. Keep the mine entrance and activity recognizable from a distance.
- Make the rescue its own service entry with 75 starting loyalty. Replace the generic two tasks, irrigation shortcut and punishment raid at this village. A signed partnership uses the normal gross contract share, normally 3%, including the existing skill reduction and later renegotiation. Use the real partner handoff once, including volunteers, contract slot, starter estate, warehouse, map color, relations, defense, routes and achievement credit.
- For new games give Piedra Alta the existing metal benefit. Keep gift uniqueness by swapping before allocation, and preserve already assigned benefits on old saves. Show the quantity and schedule from the actual economic rules. Make the partner route useful. Ensure the same ore cannot arrive both by daily grant and by cart. No new ore currency or parallel inventory.
- Keep home production, deadlines, rival discovery, raids and the clock running according to the existing rules. Provide a short exit from each checkpoint if an urgent telegram arrives. Keep the mine optional. Offer a lead through a discovered contact after Bahía without automatically revealing or claiming it.
- On accepting the rescue show a fair, bounded opportunity to finish it. For this playtest reserve the attempt through the next 24 in-game hours. Show the expiration before accepting. Deduct elapsed time across saving, returning and leaving. Do not renew on re-entry. A rival may advance its own effort during that time. Require a comparable investment and a resolved rescue before it can claim the mine. Never apply generic favor capture halfway through a protected rescue. If another company wins, show the outcome, let the player leave safely and use the usual council challenge rules. Do not disable rival competition globally.
- Save the mission phase, cart and switch positions, cleared enemies, crew count, grenade state, checkpoint, claim window, deferred offer and awarded flags. Returning after a knockout must be safe. Never duplicate supplies, XP, loot, villagers, dividends or victory credit. Preserve existing owners, contested votes, active paid defenses and in-progress generic requests from old saves. Migrate only untouched instances automatically.

## Implementation and verification

- Start with `scripts/town/bahia.gd` and `landing.gd` for pacing, persistence and scene teardown. Inspect `competition.gd`, `competition_cards.gd`, `councils.gd`, `expedition.gd`, `interactions.gd`, `freight.gd`, `revolution.gd`, `founder.gd`, `scripts/ui/world_map.gd` and the current save and combat code. Treat live systems as authoritative. Keep mine state and art in dedicated modules. Give the next authored mission a small reusable entry point.
- Stream a compact interior if terrain cannot support tunneling. Preserve outdoor state, return position, companion, mount and normal inputs. No terrain clipping, sunlight leaking through ceilings, combat through floors, underground minimap discovery of surface sites or exiting into solid geometry. Test both camera shoulders, ladders, crouching, cover and retreat. Avoid a second full world simulation.
- Reuse the stylized tropical palette, existing character rigs, paper menus and banana weapons. Animate the lever, wheels, cable drum, cage, workers, lamp light and returning crew. Limit active lights, sleeping AI and offscreen mesh cost. Deactivate the interior and stop its audio on exit. Target Balanced 30 FPS on the existing Mac.
- Write repeatable tests covering stealth and combat, missed throw, zero bananas, interruption at the lift, save/load at each checkpoint, leaving during a home raid, rival victory, existing saves and duplicate reward prevention. Verify physical interaction prompts, precise mission guidance, the first material pickup, ledger totals and map state after signing. Recheck Bahía and ordinary councils.
- Run a rendered walkthrough and inspect the mine entrance, cart cover, breach, lift and restored village. Measure frame times separately from capture. Report real first-play duration if observed. Label automated timings, simulated outcomes and untested assumptions. Deliver a short playtest guide with the Mac Terminal launch command, screenshots and remaining issues.
