extends RefCounted
## IDs follow the original founder board. Keep stable across saves.
const BRANCHES=["Capitalist","Revolutionary","Industrialist","Explorer","Politician","Botanist"]
const COLORS=["986122","a43f2d","305575","a45129","75476d","276644"]
const NAMES=[
"Silver Tongue","Preferred Customer","Trust in Equity","Corporate Connections","Too Big to Fail",
"Quick Peel","Gunsmith","Slip and Fall","Last Stand","Guns, no Butter",
"Measure Twice","Cold Chain","Master Architect","Economies of Scale","Assembly Line",
"Light Footed","Treasure Hunter","Donkey Express","The Buddy System","Escape Artist",
"Charming Smile","Word of Mouth","Cult of Personality","Employee of the Month","The People’s Champion",
"Green Thumb","Selective Breeding","A Bigger Bunch","“Sharing” Notes","Preservationist",
"Guerrilla Warfare","Vertical Integration","Banana Republic","Luxury Produce","Freedom Fighters","Jungle Intelligence","Weapons Grade Potassium","Corporate Raider"]
const EFFECTS=[
"+5% on new contracts, subject to buyer caps. Rounded once per order.",
"Save 15% at Hale’s dock. Unlock treasury reports in Trade.",
"One day of payroll grace every five days. Workers stay and morale holds.",
"One more private offer daily, up to four. From Industrial, +$1.25 on the fourth.",
"Receive $2,000 in investment capital once. No repayment.",
"Reload 25% faster.",
"Build your first Banana Repeater at the bench. Banana weapons deal 15% more damage.",
"Your opening hit trips an enemy for 2 seconds, interrupting their fire.",
"Below 25 HP, take 40% less damage and halve reload time.",
"Heavy weapons training. +30% more base damage and 25% faster manual Gatling fire.",
"Builder I. Save 15% on construction materials, rounded per resource.",
"Builder II. Cold storage keeps fresh fruit for 144 hours instead of 96.",
"Builder III. Unlock advanced structures, including automatic turrets.",
"Each ten trees add 2% to harvests, up to 20%.",
"Increases packing capacity from 240 to 360 crates per day.",
"Crouch 30% faster. Standing footsteps carry half as far.",
"Double the chance of valuables in soldier loot.",
"Canela returns automatically. Cart and wagon road travel takes 20% less time.",
"Talk to an armed guard to bring them along. Home defense loses their contribution.",
"Keep your weapon after one knockout outside town per day.",
"+5 recruiting points with every specialist. Unlock population reports in Trade.",
"Staffed radio towers attract settlers 25% faster, down to the minimum interval.",
"Each of your first three parks adds 2 happiness and 1 recruiting point.",
"Training is 25% faster. Promote a worker in person every three days.",
"Finish a road request for +10% productivity for 24 hours.",
"New trees mature in 18 hours instead of 24.",
"+15% daily research, with fractional progress carried over.",
"15% more fruit at harvest. Partial crates carry forward by variety.",
"Gain 20% of a variety’s research cost when a rival discovers it first.",
"Fruit lasts an extra 24 hours before cooling bonuses.",
"Double your first shot’s damage against an unaware soldier.",
"Staffed storefronts earn 30% more.",
"Partner villages take 2% of contracts each instead of 3%.",
"+20% on new rare export orders above the $6 tier, subject to price caps.",
"Partner patrols intercept one soldier per active partner before each garrison attack.",
"Complete a road request to mark a lead to an unseen village on your map.",
"Your opening shot splashes nearby soldiers for 50% damage within 3 metres.",
"Intercepted banana and material wagons yield 50% more cargo."]
# Branch, required depth, second branch, required depth.
const PAIRS=[[3,2,1,2],[0,3,2,3],[4,5,0,4],[0,4,5,4],[4,4,1,3],[3,2,4,1],[1,4,5,3],[0,2,3,3]]

static func owned(c:Dictionary,i:int)->bool:
	return c.get("founder",{}).has(str(i))

static func depth(c:Dictionary,b:int)->int:
	var n:=0
	for i in 5:n+=int(owned(c,b*5+i))
	return n

static func ready(c:Dictionary,i:int)->bool:
	if i<0 or i>=NAMES.size() or owned(c,i):return false
	if i<30:return i%5==0 or owned(c,i-1)
	var req=PAIRS[i-30]
	return depth(c,req[0])>=req[1] and depth(c,req[2])>=req[3]

static func requirement(c:Dictionary,i:int)->String:
	if i<30:return BRANCHES[i/5]+"   •   "+("Starting skill" if i%5==0 else "Requires "+NAMES[i-1])
	var p=PAIRS[i-30]
	return "%s %d/%d    +    %s %d/%d"%[BRANCHES[p[0]],depth(c,p[0]),p[1],BRANCHES[p[2]],depth(c,p[2]),p[3]]

static func budget(level:int,achievements:int)->int:
	return mini(NAMES.size(),level-1+mini(15,achievements*3/4))
