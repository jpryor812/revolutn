# Banana Company development roadmap

This is planned work. The README describes the playable build. For future design decisions, this document supersedes conflicting tutorial, construction and exploration plans in Design v2.

## Logistics after the production playtest

- Try a powered conveyor between warehouse and pier when the hauling forecast shows a bottleneck. Compare speed, throughput and operating costs against staffed carts.
- Prototype scheduled donkey convoys carrying bananas and dividends to partner villages. Escort assignments should reduce home defense. Interceptions should start a timed rescue with the crew, donkey and cargo at stake.

## Exploration milestone • supersedes earlier world plans

Every village outside player or company control starts government occupied. No independent or abandoned villages. Small outposts may host lone specialists. Liberate a village before bidding for its charter.

Pay scouts for 6, 12 or 24 hour surveys. More scouts, higher levels and longer assignments narrow the yellow search circle. Include the village but vary the center. Never mark the exact position, grant discovery or start a vote remotely. The player must find the village in person.

## Chapters 1 and 2 · implementation and playtest checklist

A new player should be able to house a family, predict a harvest, earn an export payment and explain why discovering another village matters. Keep village discovery possible before the end of the lessons.

### Chapter 1 — A place to stay

- [x] Keep Remedios’s opening defense, the supplied materials for the banana revolver, 20 bananas, two guard hires and the hour to prepare.
- [x] Keep Chencho’s two surviving trees and planting two harvested crates. Credit the request on planting. Begin with eight usable plots including the original two. Sell additional space in stages. Keep older saves with larger groves playable.
- [x] Start with a working well and chapel. Remove mandatory salvage, church repairs, well errands, individual house pieces and furniture from progression. Replace the old quest checks in the journal, objectives, dialogue, dock and company unlocks. Preserve completed progress on old saves.
- [ ] Nico and Nena arrive in the square with bags. They fled an occupied village. Their story gives a regional clue and explains that families choose between companies based on housing, work, happiness and protection.
- [ ] Captain Hale sells the missing materials. Show inventory, shortage, total price and cash remaining after payroll. Keep the purchase affordable even without looting. Let players who have supplies use them.
- [ ] Place one furnished house on an open lot, show the cost and completion time, then invite the family in person. Give the newcomers productive jobs and show what their wages change. Keep custom building optional.
- [ ] Explain early that other villages have workers, resources and political choices, and that rivals are looking too. Teach paid scouting without revealing destinations.

### Chapter 2 — Make the first shipment pay

- [ ] Replace the directed trip to San Plátano with the business lesson. Open the economy before requiring travel. Remove dependencies on the northern invitation for starting competitive systems.
- [ ] Show the next 24 hours of expected harvests from actual timers alongside mature capacity. Four mature trees at one crate every four hours yield up to 24 crates a day with prompt picking. Saplings first fruit after 24 hours. Explain stored, reserved and exportable stock.
- [x] Teach a first contract from offer through loading, departure, arrival and payment. Compare quick sales, payroll and reinvestment. Ensure a late learner can still complete the first order.
- [x] Show both planting options after the introductory harvest. Spend one harvested crate or buy planting stock from Hale. Explain forgone sales, purchase cost and additional land. Prevent instant resale for profit. Choose pricing and expansion tiers in playtesting.
- [ ] Explain public and private recruiting in the manual. Introduce bidding in play when any company discovers a specialist. Keep it outside the required chapter checklist.

## Exploration and expansion

- [ ] Search for the refugees’ home and other settlements in person. Vary leads and geography across campaigns. Require liberation before a council vote.
- [ ] Start occupied villages at 10 defenders. Suggested implementation uses ceil(10 × 1.25^n), with n prior qualifying discoveries, yielding 10, 13, 16, 20, 25. Fix the number on first discovery. Decide whether rival discoveries count. Keep this separate from daily raids.
- [ ] Allow solo travel, bringing residents along, or requesting scouts at the discovered location with an arrival timer of roughly one real minute. Show the economic and home defense costs of sending workers away.
- [ ] Liberation opens negotiations. Offer jobs, housing, happiness and protection to incorporate and retain residents. Show dissatisfaction, its causes and time to improve before anyone moves to another company.
- [ ] Prioritize useful discoveries over scattered pickups. Include villages, specialists, wild varieties, fertile valleys, deposits, harbors, mountain passes, abandoned labs, prisons, rivals, ruins and government strongholds. No trail caches. Consider employed scouts while keeping a personal discovery advantage.

## Troop boats at the dock (idea, not built)

River rushes already land soldiers at the dock. A later version should make the boat itself a target.

- [ ] Show the troop boat coming down the river early enough to react, with a lookout at the dock spotting it sooner.
- [ ] Let the player place a turret by the dock that reaches the water. Guards can work it.
- [ ] Give the boat health. Sink it and nobody lands. Damage it and fewer soldiers land, or they land late.
- [ ] Decide what washes up from a sunk boat and how the General answers (an escort, or armour on the next boat).

## Later construction and economy work

- [ ] Extend furnished placement to workplaces, public services and defenses. Preview location, rotation, affordability, construction workers and time. Let workers improve. Preserve optional custom building, styles, colors, interiors, landscaping, roads, fences, statues, upgrades and a personal mansion.
- [ ] Replace mandatory manual gathering with dock imports or domestic production. Connect lumber, quarrying, mining, smelting and textiles to jobs, local resources and transport. Use cash plus materials for construction.
- [ ] Give settlements distinct advantages and costs. Prototype port access, timber, fertile soil, iron, springs, flooding and long freight routes. Test whether importing, specializing and producing locally are all viable.
- [ ] Start with a dense region. Longer-term targets for playtesting are four companies, 8–12 occupied villages, 15–25 specialists, 8–12 major resource sites and 5–8 government installations. Adjust from travel times and meaningful decisions per trip.
- [ ] Keep overthrowing the dictator as the sole victory with continued play. Defer diplomacy, rival raids and multiplayer until these systems work well together.
