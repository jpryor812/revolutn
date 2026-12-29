# Independent review of the settlement tutorial

**Verdict — ready for a fresh playthrough.** The strongest improvement is the sequence of decisions. You see the route the soldiers will take, defend the warehouse, find the next threat in their written orders, and return to Doña Remedios. The residents have a reason to trust you when they arrive. The first sale then gives you a reason to buy transport.

I reviewed the implementation and rendered gameplay frames, then ran the opening and economic scenarios in Godot. I’d keep this structure. The biggest remaining question is whether new players retain all seven job explanations before making their first assignment.

## What I checked

| Moment | Result |
|---|---|
| Arrival | The full settlement header waits for the purchase. The arrival label shows $8,000 and the date and time. The normal walking controls, compass and navigation aids remain available. Starting supplies include wood and stone, with no metal or freight cart. |
| Preparation | The marked plantation and small warehouse come before the revolver. This gives the collectors a real target. The bloom clock advances before the first attack. The matriarch supplies the two metal needed for the gun. |
| North road | The route arrows lead to the actual warehouse. B keeps the founder on foot for the two barricades. The first wave has six soldiers. A failed defense offers a retry. |
| After the fight | E opens the original handwritten letter at a fallen soldier’s location. The next wave actually fielded 20 soldiers one game week later. The dropped orders survived saving and loading. |
| Hiring | One conversation welcomes both people. The roster covers twelve residents and seven roles. Each role has an individual and a team table. Saving midway and resuming returned to the correct lesson. The team examples use level 5 workers because headcount matters for some roles. |
| First sale | At the office, the player can compare production, storage, transport and ship capacity. The first guided contract comes before the $450 cart. A staffed purchase changes the hauling rate. The tested signed forecast matched the crates actually dispatched. |
| Expansion | Builders clear trees or boulders. The test matched resource returns to the quote and checked that clearing waits for a builder. Road and wheel upgrades consumed cash, materials where required and actual builder time. A staffed scouting office started a survey. |
| Journal | The P&L remains available. Production shows additions, losses and carryover. Shipping includes orders and fleet. Logistics shows vehicle images and rates. Selecting Plantain on the old research tree changed the active project. I found no sideways overflow in the tested journal screens. |

## Changes during this review

- Opening Logistics early used to let a first-time player skip the cart lesson. Guided games now explain that the first signature comes first. Ordinary management games retain direct purchasing.
- A player who reassigned every farmer could buy the tutorial cart and see zero improvement. Logistics now offers a direct route to Hiring to restore a driver before buying. Unaffordable vehicles show the cash shortfall.
- Home freight totals count the vehicles and drivers assigned to the home dock. Partner routes still have their own rows.

## What to watch in the next playtest

1. Ask a first-time player to explain why four farmers can pick more than the trees produce. If they struggle, put the current crew’s live output beside each lesson’s example.
2. Ask where the next payment comes from and when it will arrive. The signed-order and ship rows answer this, but the fleet is a long scroll below the offers. A one-line summary near the next sailing could help.
3. Check whether the player notices both the 72-hour shortage deadline and the seven-day raid countdown. They compete for attention during the first sale. If either gets missed, repeat both deadlines at the end of the cart lesson.

I ran nine automated suites covering landing, lessons, freight, building, citizens, campaign, controls, economy and pacing. All passed. The tests use scripted input, controlled positioning and accelerated time for some steps. They demonstrate that the actions work and the numbers reconcile in the tested scenarios. A first-time player still needs to judge the pace and readability. Existing saves can skip earlier story beats, so use **Land at the dock** for this test.

## Follow-up from the lead developer

After the review I put the crew’s actual production or staffing constraint beside each lesson, added the number of docked ships and ships at sea with a Havana capacity comparison near the top of Shipping, and repeated the active departure and raid deadlines after the first cart purchase. The 21-suite settlement run passed, followed by five focused checks after these last edits. The remaining playtest question is whether the pace feels right when you make these decisions yourself.
