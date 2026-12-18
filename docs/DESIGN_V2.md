# Banana Company — Design v2: Grow, Guard, Go

See the [development roadmap](ROADMAP.md) for updated tutorial, construction and exploration plans.

Written Dec 14, 2026, for the next build pass. The owner has agreed to the direction. Numbers are starting points to tune, not promises. Anything marked **(owner decides)** needs a yes from the owner before you build it.

## 1. The game in one breath

You run a banana company in the Republic of Platanera, 1910. General Bombardón gets stronger **every single day, no matter what you do**. Growing (more villages, fields, contracts) is the only way to afford the heroes and weapons that can beat him. But every new village is one more place he can hit. You can't be everywhere: leaving to explore finds heroes, blueprints and materials, while raids keep coming at home. Take the General's outposts, then storm his palace to win. Lose your main settlement and the game is over.

The tone stays silly. Every gun fires bananas, nobody dies, and knocked-out people are **captured**, not killed.

Three verbs, one tension:

| Verb | What it gives | What it costs |
|---|---|---|
| **Grow** | money, fruit, citizens, contracts | more places to defend; the General's raids grow with your wealth |
| **Guard** | keeps what you have | guards don't farm; mercenaries cost wages every day |
| **Go** (explore) | heroes, blueprints, resources, refugees, outposts | you're away from home, and out there you can be captured |

## 2. Win and lose

- **Win:** storm the General's palace (north). Taking it frees every captive and ends the game.
- **Lose:** your **main settlement** (Puerto Platanera, the hilltop village) falls. Outlying villages can fall without ending the game.
- **The snowball (intended):** a village falls, so its fruit stops, so contracts fail, so wages go unpaid, so mercenaries leave, so the next (bigger) raid is harder. That is the core tension. It must feel like a result of your choices, so comebacks are hard but possible (§5.4).

## 3. The General's clock

### 3.1 Strength rises every day

Replace the current cap in `Town.raid_size()` (`mini(most, 4 + plants/3)`). That cap shrinks raids for a struggling farm, which contradicts the new design.

```
strength(day) = base + per_day * (day - 1)          # always grows
              + wealth_men()                          # already exists: cash, crates, upgrades, plants, towers
              + villages_owned * per_village
              - outposts_taken * outpost_cut          # the only way to slow him
```

Starting values (`data/town.json` → `raid.general`): `base 4`, `per_day 2`, `per_village 2`, `outpost_cut 3`, `max 40`.

Strength sets three things:
- **Men per raid**: split across the settlements he hits (see 3.2).
- **The kinds of soldier** (3.3).
- **How often he raids.** One raid a day at noon to start. From strength 20, a second, smaller night raid on a random village.

### 3.2 Where he hits

- Each raid has a **target list**. The main settlement is always on it. Each village is on it with a chance that rises with that village's stored fruit and the number of its defenders who were knocked out yesterday.
- The **wire warns you a day ahead** in the Cable Office and the overhead ticker, for example: "Tomorrow noon: 9 men on San Plátano, 2 torches. 6 men on Puerto Platanera." This is a planning game, not a surprise.
- When you're out exploring, the raid still happens. Its result is reported to you when it ends.

### 3.3 Soldier kinds (some already in the code)

| Kind | From strength | Does | Notes |
|---|---|---|---|
| Rifleman | 0 | throws bananas, grabs crates | exists |
| Torch man | 8 | burns plants with fire bottles | exists (`raid.gd` `_torch_command`) |
| Rocket man | 12 | banana rockets at buildings and the storehouse | exists (`_rocket_command`) |
| **Snatcher** | 6 | carries knocked-out citizens off to the road (captures, §6) | new |
| **Sergeant** | 16 | wakes knocked-out soldiers nearby, once each | new |
| **Armoured cart** | 24 | slow rolling cover, soaks banana fire, needs a rocket or catapult | new |
| **Defected mercenary** | special | a hero you failed to pay, now leading his squad | new (§4.3) |

`Town.raid_kinds()` already mixes kinds by day and wealth. Change it to use strength.

## 4. Mercenary heroes

### 4.1 What they are

Named specialists you hire for **daily wages** ($4–12 a day, paid at 6 pm with the crew). Each does one thing nobody else can. You find them while exploring (camps, cantinas, a shipwreck) or they show up at the Cable Office as telegrams. At most 4 hired at once to start.

| Hero | Wage | Ability | Where found |
|---|---|---|---|
| **"Deadeye" Dolores Vidal** | $8 | Sharpshooter. Banana rifle, very long range, aims at rocket men first | Cantina in San Plátano |
| **Ignacio "Boom" Fuentes** | $10 | Sapper. Lays peel mines and repairs towers twice as fast | Wrecked army depot |
| **Sister Perpetua** | $6 | Medic. Wakes knocked-out allies in half the time, so they aren't snatched | The ruined chapel |
| **El Toro** | $9 | Brawler. Charges and bowls over 3 soldiers, but is slow to recover | Fighting pit at the river ford |
| **Captain Hale's first mate, Mr. Quill** | $5 | Quartermaster. Ships sail even if the pier is threatened, and +2 hold | Via the Cable Office |
| **La Condesa** | $12 | Talker. Once a day, turns one raid squad away, which then raids a neighbouring estate instead | Masked ball at the palace outskirts (late) |

### 4.2 What you do with them

- **Post** them at a settlement (defend it) **or take 1–2 on an expedition** with you.
- They use the existing guard and villager bodies with a distinct outfit colour and a name tag. Abilities hook into `raid.gd` and `villager.gd`.

### 4.3 If you can't pay

- One day unpaid: they grumble (journal line), and their ability is off the next day.
- Two days unpaid: they leave in the morning.
- **Three days unpaid, or fired while owed:** they **defect** and appear in a later raid as a squad leader with their ability turned against you.

This is a deliberate link in the snowball.

## 5. Settlements

### 5.1 What a village is

Each village (the main one, San Plátano in `company.gd`, and later ones found by exploring) has its own:
- **field and fruit store**, which feed contracts through the pier;
- **citizens**, who work it and can be captured;
- **defenders**: guards, posted heroes and towers;
- **village flag** at its plaza.

The second village already exists as `scripts/town/company.gd` (its own `Town`, crew, stock and raids). Generalise it into a list of villages rather than one special case.

### 5.2 How a village falls

A raid captures a village if, at any point, **soldiers hold its plaza flag for 30 seconds with no standing defender within 15 m**. You can see it happening: the flag lowers and a bugle plays.

### 5.3 What falling costs

- **Production stops.** Its plants go to the General, and its stored crates are lost. Any contract counting on it is now at risk.
- **Citizens still in the village are captured** (§6).
- It becomes a **General outpost**. Raids can start from there, so they arrive faster at your other villages. Its strength also adds to his.

### 5.4 Ways back (keep these, or players quit after the first loss)

- **Retake it:** a counterattack. You (and heroes) clear the outpost garrison and raise your flag. Citizens captured there stay captured; the field comes back, burnt.
- **Evacuate:** from the overhead view, order a village's citizens to walk to the main settlement before a raid. You save the people, the field is abandoned, and you have a shorter front.
- **Prison camp (mid-game):** a fortified camp found by exploring. Taking it frees up to half of everyone captured so far.

## 6. Captives

- A knocked-out **citizen, guard or hero** stays down for `bonk_seconds` as now.
- **Snatcher** soldiers (and any soldier with empty hands once crates run out) can **carry a knocked-out person** back up the road, the same way they carry crates (`raid.gd` already does this for crates; reuse that path).
- Carried past the bridge: **captured**. They're gone until the prison camp or the palace, and listed in the journal as "Held by the General".
- Knock out the carrier and the person drops and wakes up, the same as with crates.
- **The player:** if you're knocked out and carried off, or knocked out far from any settlement, you're captured, and you continue as another recruit (the planned "change body on capture" rule; pick a hired hero or a citizen). **(owner decides:** does the run end if no one is left?)

## 7. Exploration

### 7.1 The map

Fog over everything except Puerto Platanera (`scripts/overhead/discovery.gd` already does this). Points of interest:

| Place | Gives | Danger |
|---|---|---|
| Shipwrecks and wrecked wagons | wood, metal, cloth, sometimes a blueprint | none, but takes time |
| Smuggler caches | **blueprints**, Golden Bananas (§8) | locked; needs a crowbar or Boom Fuentes |
| Refugee camps | 2–4 new citizens who'll join a village | they need beds |
| Cantinas and camps | **heroes** to hire | sometimes a General patrol |
| Villages | a new settlement if you pay or help them (existing San Plátano flow) | increases the General's strength |
| General outposts | taking one: −3 strength, frees nearby land | garrisoned |
| Prison camp | frees half of all captives | heavily garrisoned |
| The palace | the win | the final battle |

### 7.2 The risk of going

- Time keeps running. Raids happen while you're away, and the wire tells you how they went.
- **General patrols** roam the roads. Get knocked out out there and you're captured (§6).
- **Carry limit:** you bring back what you, your heroes and a mule can carry. The horse (`company.mount`) can carry more.

## 8. Banana Wonders (whimsical power-ups)

Big, silly, game-changing tools. Their **blueprints are found only by exploring**. Building one costs normal materials plus **Golden Bananas**, a rare resource from caches, outposts and the odd perfect harvest. Each has a cooldown or charges so it's a decision, not a crutch.

| Wonder | What it is | Effect | Cost | Limit |
|---|---|---|---|---|
| **Giant Banana Catapult** | A wooden trebuchet with a banana-bunch payload | You (or a posted hero) fire it from the overview or on foot. A huge bunch lands and splats everyone in 6 m; it also destroys armoured carts | 20 wood, 8 metal, 1 Golden Banana | One per settlement; 60 s reload |
| **The Bananaman** | A 4-metre walking banana with stubby arms and a tiny hat | Summoned during a raid. Soaks a lot of hits (soldiers love shooting it), throws bunches that knock down 2–3 at once, and roars a terrible fruity roar. Wilts after 90 s or when "peeled" | 2 Golden Bananas per summon | Once per raid |
| **Peel Minefield** | Peels in the grass, waxed to a dangerous shine | Soldiers who step on them slip, slide 3 m and are out for 6 s | 1 crate of fruit per 5 peels | Stays until stepped on |
| **Monkey Brigade** | Six capuchins in tiny company caps | They steal back crates soldiers are carrying and drop them at the storehouse | 1 Golden Banana | Once per day |
| **Plantain Mortar** | A stubby tube that lobs green plantains | Area fire at a point on the overview map, 3 shots | 10 metal, 1 Golden Banana | 3 charges, refilled at the workbench |
| **The Banana Split** | A bomb shaped like a dessert | Thrown; makes soldiers in 5 m drop everything they carry, people included | 1 Golden Banana | Carried, 1 at a time |

Art note: all of these need original models in the existing style (see `assets/models/village` and the cast). The Bananaman is the poster image. Make him charming, not scary.

## 9. Economy links (what exists, what changes)

Keep, as they are now:
- **Contracts, rot, sailings, the Cable Office** (`scripts/town/trade.gd`, `scripts/town/cable_office.gd`, `data/trade.json`).
- **Wages** at 6 pm (`town.payday()`). Mercenary wages join the same payroll.

Change:
- Contracts should name a **source village** when signed ("Load from San Plátano"), so a village falling visibly endangers specific contracts. The Cable Office should show a red warning on any contract whose source village is under threat.
- **Owed wages no longer carry over forever.** They still carry over for citizens (no debt spiral), but mercenaries leave (§4.3).

**Remove the safety nets** on normal difficulty (keep them on Easy):
- the goat guarding the last 3 crates (`raid.goat_guards`);
- Doña Remedios' free suckers when you're broke;
- the shrinking of raids for a struggling farm.

## 10. Difficulty settings

| | Easy | Normal | Hard |
|---|---|---|---|
| General `per_day` | 1 | 2 | 3 |
| Safety nets (goat, free suckers) | on | off | off |
| Raid warning | 1 day + exact numbers | 1 day, approximate | same day, approximate |
| Captives | come home after 2 days | until prison camp or palace | until palace only |

## 11. Things to trim (owner decides)

These don't feed the grow/guard/go tension and add reading: wardrobe outfits, sleep and tiredness, Sun Gold cross-breeding, and some happiness public works. Proposal: keep happiness only as "unhappy citizens work slower and may leave", and move the rest behind a later update.

## 12. Build order for Codex

Each phase should end with the game playable and all tests passing. Add tests in the style of `tests/test_contracts.gd` (pure rules, fast) and `tests/test_day_one.gd` (real game).

1. **The General's clock.** Strength formula (§3.1), the day-ahead warning on the wire and ticker, soldier kinds by strength, safety nets behind difficulty. Update `docs/ECONOMY.md` with new simulation tables (`tests/test_economy.gd` already signs contracts).
2. **Captives.** Snatchers carry knocked-out people, captured people leave the town lists, and a journal page shows who is held.
3. **Villages as a list.** Generalise `company.gd` into N villages; plaza flag capture; fall consequences; evacuate; retake. Contracts gain a source village.
4. **Mercenary heroes.** Hiring, wages, posts and expeditions, unpaid → leave → defect, and the 6 abilities.
5. **Exploration rewards.** Points of interest, blueprints, Golden Bananas, refugee camps, General patrols and capture while away.
6. **Banana Wonders.** Catapult and Bananaman first (they're the showpieces), then the rest.
7. **Prison camp and palace.** Mid-game rescue, final battle, win screen. The palace frees all captives.
8. **Difficulty settings** and a balancing pass. Aim for a normal run of about 12–15 game days, in which a careful player loses at most one village.

## 13. Ground rules (unchanged)

- Work only in `banana-company/`. Never edit the original `settlement-defender/` game.
- Numbers go in `data/*.json`, not in code.
- No network calls, downloads or paid services. Art is original: never copy Tropico's or another game's art, icons or UI.
- Menus use the shared paper style (`scripts/ui/paper.gd`, `scripts/ui/card.gd`). New screens should be cards with custom items, as the Cable Office does, and keep hover notes (`tip`) on every choice.
- The project treats inferred-Variant warnings as errors: give variables from dictionaries and untyped calls an explicit type.
- `tests/capture_menus.gd` and `tests/capture_raid.gd` take windowed screenshots. Use them to check new screens.
- Known failing tests before this pass: `test_content` (bed cost 5/5 in `data/content/buildings.json` vs 2/2 in `data/pieces.json`) and `test_ranch` (expects the rifle on day 1, then hangs). Fix or update both early.

## 14. Open questions for the owner

1. If you're captured and nobody is left to take over, does the run end?
2. Should retaking a fallen village bring back its captured citizens, or only the field?
3. How many villages can you hold at most before the palace (suggest 4)?
4. Which items in §11 should be cut now?
