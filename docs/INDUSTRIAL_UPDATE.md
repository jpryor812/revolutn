# Banana Company · Industrial update

Planning specification for the next implementation pass. This version supersedes conflicting roadmap, design and preview assumptions. It does not describe the current playable build. Items marked **proposal** or **open** still need balancing or a decision. Preserve unrelated changes and the dormant Settlement Defender project.

## Campaign and scope

Aim for 10–20 real hours. A typical successful campaign should finish by Day 30, with earlier wins possible and no automatic loss on Day 30. At normal speed the existing clock spends 24 real minutes per full game day. Day 1 at 6 am to Day 30 at 6 am is 11 h 36 min before pauses, accelerated play or time spent with the clock held. Measure elapsed playtime and in-game dates separately.

Center the game on building, producing, selling, defending and reinvesting. Exploration earns advantages in those systems. Keep the fishing prologue, existing skill tree and achievement gates (20 achievements, at least three per category) and the revised financial gates below. Count operating partner trees toward agriculture goals, including the 16- and 32-tree goals. Prevent duplicate credit after a takeover. Recheck the 1,000-crate and six-variety goals against the new rates. Preserve 10 am settlement and midnight specialist decisions.

Prioritize a complete working route from headquarters through a partner farm to customers. Include both missing ships. Defer conveyors, belt logic, a separate warehouse profession, shift scheduling, soil depletion, disease, mixing strains, additional dungeon production and major skills work. Reserve island rail and map-based US expansion for the later transport pass. Preserve existing perks and routes when migrating old saves.

## Headquarters and people

- Start with small pier, office, two cottages, church, well, dirt paths, basic 16-crate shed and no advanced industry. Two mature trees on four plots. Plant two harvested crates for tutorial credit immediately. Expand to eight plots for $25, then twelve for $50. Release the cap with a usable Bahía Bonita supply route. Keep existing over-cap trees in migrated saves.
- A new tree takes 24 hours to mature before bonuses. Plant a whole crate of its variety or the first research seed. Removing a tree frees its plot. Show the lost production and maturation delay. No extra harvest for clearing. Replant on home or partner land.
- **Proposal** — each newly researched variety grants two dedicated plots at home, usable only for that variety. Any unlocked variety also fits any general plot. Eight discoveries beyond Gros Michel mean 12 general + 16 dedicated = 28 maximum. Compare with one per discovery if this undermines expansion. Never grant the plots twice on load. Require a staffed research bench to start botany and surface the requirement in Lab and Hiring.
- A mature tree produces one crate per six hours at baseline. An unpicked tree holds one ripe harvest and stops until picked. No accumulating missed yields. Each local field farmer reduces the cycle by 10 minutes at level 1 and 5 more per additional level. Sum reductions across active field farmers. One level 5 gives 330 minutes, two give 300. Preserve existing skill and happiness modifiers. **Proposal** — retain the existing 120-minute base floor before multipliers. Preserve fractional progress on assignment changes. No separate picking-speed bonus.
- Four, eight and twelve mature trees yield 16, 32 and 48 crates per day at baseline. Two level 5 field farmers and twelve mature trees average 57.6 crates/day over time. Show actual integer harvests by departure, not a rounded average. Explain blocked production by tree count and cause.
- Farmers harvest and haul to pier or storage. Assigning a farmer to a vehicle removes their field reduction and hauling contribution. One farmer per vehicle, one vehicle per assigned farmer. Multiple vehicles operate concurrently. Offer a before/after comparison including lost field yield, added pickups, wages and effect on shipments.
- Salespeople work in the office for better new contracts or in shops for more frequent sales. Never grant both benefits for one worker. Keep guard patrol and post duty, lumberjack and miner cycles, staffed radio recruitment and botanist levels. No new driver skill. Preserve assignment grace and lock rules.

## Inventory and dispatch

Track quantity, origin, variety, packed day and exact game minute, accumulated age, storage conditions, reservation, current location and route. Use batches with stable identities and split them without cloning stock. Put a visible packing-day and variety sticker on world crates. The ledger groups counts by age, variety and origin. Never require individual crate management.

1. During the loading window reserve space aboard a present, eligible boat for the appropriate order first. Respect departure, variety, capacity, remaining signed need and arrival freshness. Use earliest eligible expiry first.
2. Next reserve cold storage, then ordinary storage. Reserve the destination before picking. If no valid slot exists, leave fruit on the tree. Release interrupted reservations. No ground stockpiles, overflow bins, outdoor aging tier or unlimited pier queue. Arriving carts retain cargo until a safe transfer is available.
3. Dry storage gives 48 export hours, refrigeration 96, industrial refrigeration 144, before variety and skill adjustments. Preserve fractional age through transfers and outages. Example — 24 hours dry uses half the window, leaving 48 hours refrigerated at baseline. Keep voyage aging and local compost separate. Never refresh a batch by moving it.
4. Forecast and live dispatch must use the same rules. Recompute following planting, opening a crate, equipment changes, reassignment, blockage, theft, route loss and contract changes. Simultaneous pickups cannot claim the same cargo or slot twice.

## Construction and defense

Place immediately. Free repositioning. Return all original construction inputs on dismantling, including paid cash, using stored actual costs to avoid resale exploits. Preserve cargo, occupancy and wiring integrity during moves and refunds. No arbitrary floor limit. Material improves durability and structural support. **Proposal** — make paint free and purely cosmetic. No ink, no happiness from recoloring. Dedicated amenities can retain intrinsic benefits.

Keep editable finished buildings, colorful modular walls, roofs, foundations, doors, windows, stairs, floors, balconies and saved blueprints. Allow furniture on floors, snap/free placement, rotation, duplication, undo, roof hiding and floor selection. Use racks, cold storage, workbenches, research benches, power and loading points to define function. Show power and costs before purchase. Damaged structures stay repairable, including custom designs.

| Defense | Operator | Fruit per shot | Initial test range | Test price |
|---|---|---:|---:|---:|
| Manual Banana Gatling | Player or guard | 1 | 45 m | $60 |
| Autonomous Gatling | 3 power | 1 | 35 m | $150 |
| Manual banana mortar | Player or guard | 5 | 80 m | $200 |

Mortar targets clustered enemies with an aiming arc, landing circle and minimum range. Aim for three nearby knockouts. Show staffed coverage, weak approaches and ammunition. Walls and gates affect pathfinding. Announce threats and allow intervention. Keep remote results consistent with current structures, power, guards and supplies.

## Partnerships

A village starts under government control. Discovery alone does not confer access. Each company separately records discovery. Show territory, owner, loyalty and council bidding only to companies that have discovered that village. A company cannot challenge an undiscovered village. Hide identifying alerts, map labels, track endpoints and rankings that would leak undiscovered locations. A sole discoverer still owes protection and payments.

Start from 50 support and award the following on fulfilling a visible entry agreement. The council explains terms before commitment. No additional generic defense wave after completing a signature mission. Pay rivals the same attention to elapsed time, prerequisites and failures.

| Route | Example | Initial loyalty |
|---|---|---:|
| Signature story | Rescue miners or save the fishing dock | 75 |
| Military liberation | Capture a radio post, free prisoners | 65 |
| Economic agreement | Fund irrigation or repay the village's debt | 55 |

A story takes longer but earns trust. Buying in is quick and initially vulnerable. Move some volunteers home, others remain local. A village operates and funds its own labor and ordinary expenses from its share. Give every partner a starter warehouse. Player decisions are planting by variety, field expansion, storage upgrades, pickup service and defense against theft. Show resulting output and cost on one row per partner. No local payroll, hiring roster, housing, street layout or full satellite management.

Each partner receives 3% of gross paid contract revenue by default, before expenses. Preserve the existing skill reducing that default to 2%. A negotiated higher rate replaces that village’s default.

| Loyalty event | Change |
|---|---:|
| Pay an owed dividend / maintain adequate protection | +1 each per day |
| Fulfill a request / major mission | +10 / +20 |
| Defend successfully | +8 |
| Inadequate protection | −2 per day |
| Miss payment / fail defense | −10 / −15 |
| Lose caravan / employee captured | −3 / −8 |

Clamp to 0–100. Apply each event once. Exclude the entry task from recurring rewards. **Proposal** — five-day grace, tutorial protection, challenge protection above 75, then three-day council contest. Score current local support plus five points per offered percentage point, up to 10%. Include completed new projects once through support. Resolve ties for incumbent. Show votes, rival terms, counteroffer cost, deadline and consequences. Test an 8% challenger against a 3% incumbent. No silent changes.

On transfer, land and planted trees stay. **Proposed** — permanent works and unpicked crops stay, loaded vehicles and company guards return, movable gear gets a withdrawal window. Recompute contracts, access, benefits and routes once. Tracks retain ownership, station access is renegotiated.

## Vehicles and routes

| Type | Purchase | Capacity | Maintenance/day before driver |
|---|---:|---:|---:|
| Pack donkey | $15 | 4 | $0 |
| Small cart | $60 | 12 | $1 |
| Large cart | $150 | 24 | $3 |
| Motor truck | $300 | 48 | $8 |
| Locomotive | $1,000 | Per car | $20 |
| Freight car | $200 | 60 | $3 |

All operated routes need one farmer-driver per vehicle or train, including pack donkeys. Charge maintenance plus driver wage once. Keep ordinary wages of $1 plus $0.50 per level above one. A level 6 farmer driving a large cart costs $3.50 wages plus $3 upkeep per day.

Standard dirt-road cycle = 360 minutes minus 15 per farmer level. Level 8 completes a round trip in four hours. Each full cycle picks up at most one vehicle load. Scale with road speed relative to dirt. Wilderness 60%, dirt 100%, gravel 125%, stone 150%, industrial 175%. Show travel time, next pickup, cargo and daily throughput. Publish whether a displayed timer is outbound, return or full cycle. Never simulate remote movement twice when the player approaches.

Provide escort and interception telegrams, intervention deadlines, rescue, remote response or accepting loss. Clearing a camp may protect roads without changing garrison size. Include wood, metal and other village bonuses in route capacity. Later rail lines are company-colored with negotiated track access.

## Fleet, demand and competition

Industrial scale targets for testing. Keep the $100 start and free first schooner. Tune prices, capacities and upkeep together.

| Ship | Base price | Crates per voyage | Daily upkeep |
|---|---:|---:|---:|
| Wooden schooner | $500 | 50 | $5 |
| Coastal steamer | $7,500 | 250 | $75 |
| Steel tramp freighter | $100,000 | 1,000 | $1,000 |
| Great White liner | $1,000,000 | 3,000 | $7,500 |

Build both missing ships, distinctive harbor models, collisions, silhouettes and chart icons. See BOATS_BRIEF.md for visual references only. Preserve six berths, signed orders, higher tiers covering shorter routes, salesperson gates, resale safeguards, fleet prestige and skills. Verify model import, anchorage spacing and timings. Hold size is per voyage. Check actual return times and freshness before counting capacity.

Use spot, competitive and recurring agreements. Gros Michel and Cavendish can earn large, reliable volume orders, including 2,000 crates. Premium and luxury orders each have a hard ceiling of 500 crates. Treat the ceiling as exceptional, not a typical request. Proposed tests — 50–250 premium and 20–100 luxury, with fewer buyers and less frequent replenishment. Map Very rare to premium and Legendary to luxury for testing. Keep ordinary sales valuable throughout a campaign.

Apply the ceiling across all installments of one specialty agreement, not per ship, as a proposed interpretation. Limit combined specialty demand per buyer and period so splitting a large request cannot bypass scarcity. Keep a separate, larger staple market. Never let generic cheap-fruit slots create new luxury demand. Reserve by city and delivery date at award, convert to delivered once, release canceled or expired allocations. Never quietly allocate capacity per company. Standing orders reserve each date. Inland routes use the US chart, financing, transit, tolls, freshness and track-use agreements. No US 3D world.

Retire the prototype demand figures as late-game limits. Even the largest city previously accepted only 250 crates/day. Scale shared demand, plot yields, loading, storage, cart loads, capital costs, research and cash achievements together. For multi-day bulk contracts show reserved quantities by day. Preserve the six-hour starting cycle. Exact commercial yield multipliers and the visible plantation layout remain open. A 2,000-crate order needs a feasible source, route, schedule and buyer before it can be offered.

Rivals run the same economic rules without physical employees. Track money, staff, wages, stock, research, fields, protection, maintenance, routes, contracts, discovery, dividends, markets and victory. Preserve strategic differences between Imperial Fruit, Paradise Produce and El Dorado. Test cash rush, exploration, defense, research and production strategies against each other. Do not use the old Day 30 production and profit targets as quotas.

## Industrial victory and balance

Require $10,000,000 in company asset value and $1,000,000 available to commit when declaring, alongside the achievement gates. Check simultaneously before spending. Proposal — include uncommitted cash once in valuation, alongside owned fleet, buildings, equipment, route rights, recoverable plantation improvements and inventory at conservative values. Exclude villages themselves, unsigned orders and projected sales. Do not double count financed assets, cargo or refunds. Show each component in the ledger. Apply the same check and stake to rivals. Failed attempts consume the stake.

Retain meaningful early pocket money, watches and necklaces. Increase later rewards through government payroll convoys, cargo depots, equipment, strategic captures and specialist rescues. Avoid scaling ordinary wallets with company wealth. Offer guard-assisted recovery later.

Before locking prices, compare net profit per occupied plot-day and per ship-day across bulk, specialty and mixed play. At illustrative prices 2,000 × $10 and 100 × $200 both gross $20,000. The specialty buyer consumes one twentieth of the cargo space. Track repeat demand, unmet supply, spoilage, idle vessels, throughput and time to both financial gates. Test 500 accepted and 501 rejected for specialty orders, 2,000 permitted for staples when feasible, and split bids across four firms. Confirm no long cash-only wait after achievement eligibility.

## Journal and testing

Retain the illustrated company journal. The HTML study is an older visual reference. Replace its belts, packing bottleneck, local hiring, outdoor overflow, four-hour baseline and instant maturity assumptions. Show grove → collection and route → storage and loading → scheduled vessel → payment. Separate stock, flow, committed sales and actual receipts. Show confirmed booking shortfall, next 10 am, spoilage, blocked ripe trees, top constraint and the predicted effect of each investment. Group partner farms with totals and expandable funding controls.

1. Before parallel work, assign one integration owner for save schema, time ordering, reservations, stock and financial transactions. Capture a known-good build and save fixtures.
2. Implement farm, construction, storage and fishing-partner pickup as a single playable loop. Pair UI and simulation tests for blocked harvest, transfer age, assignment change, refunds and old saves.
3. Split subsequent work by subsystem — ships and port, market dispatcher, defense and roads, loyalty and rival decisions, art and journal. Integrate through shared rules. Leave founder skill redesign alone.
4. Target 30 FPS only. Profile representative Mac hardware at home and away, including six ships, many buildings and remote routes. Log frame times, memory and long-session growth. Batch distant updates and invalidate forecasts on relevant changes.
5. Run seeded campaigns to victory and record real playtests. Report winner, day, elapsed time, strategy, failures, market saturation, cash, villages, missed orders and bottlenecks. Check that all rivals can win fairly and that no route, plot grant, payment or reward duplicates on reload. Distinguish modeled results from observed playtime.
