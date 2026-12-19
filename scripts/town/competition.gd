extends Node
## All clocks are game minutes. The company save owns the persistent state.
const Road=preload("res://scripts/world/north_road.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Lab=preload("res://scripts/town/lab_tree.gd")
const VL=preload("res://scripts/world/village_layout.gd")
const Rules=preload("res://scripts/town/recruiting.gd")
const DAY=1440
const RIVALS=["Imperial Fruit","El Dorado","Paradise Produce"]
const ROLES={
	"Recruiter":["+1 radio reach with a staffed station","Lola Díaz","Ariel León","Mari Sol"],
	"Mercenary":["Guard mentor • capital guards gain one effective level","Esteban Bigote","Inés Bravo","Rafa Cruz"],
	"Botanist":["+12 lab research points every morning","Flora Pardo","Alba Flores","Tito Palma"],
	"Negotiator":["An extra day to fill every new contract • buyers pay 10% more","Marina Vela","Pepe Porto","Ana Río"],
	"Agronomist":["+2 trees per capital farmer","Paco Verde","Rosa Luz","Joel Sol"],
	"Engineer":["+4 crates per export sailing","Clara Rueda","Carlos Soto","Yara Vega"],
	"Doctor":["Capital workers recover 25% faster","Elena Mora","Isaac Peña","Pilar Lima"],
	"Accountant":["$2 extra per galley sale • new contracts pay 10% more","Luis Plata","Dora Costa","René Mar"],
	"Architect":["$4 less per new village improvement","Arturo Casa","Nina Puente","Leo Torres"],
	"Scientist":["+8 lab research points every morning","Eva Luna","Otto Rojo","Vera Paz"],
	"Chef":["$3 extra per rare crate delivered","Coco Gil","Marta Dulce","Pablo Sal"]}
const WORKS=[["Pump",14,14],["Tower",22,22],["School",30,29]]
## Rival pressure is private. The player completes two requests and a defense.
const WIN_FAVOR:=150
const PROTECT_FAVOR:=20
const PROTECT_COST:=2   # dollars a day for the guards you promise
## Your way in: pay the village, then beat off the troops the General sends to punish it.
## The first costs $50 and each one after half as much again ($75, $113...).
const VILLAGE_PRICE:=50
const MUSTER_MINUTES:=60.     # delay after choosing to defend
var _fights:Dictionary={}     # village index -> the soldiers sent against it (not saved)

func village_price() -> int:
	var taken:int=s.villages.filter(func(v): return v.owner==0 or (v.owner==-1 and v.get("paid",false))).size()
	return roundi(VILLAGE_PRICE*pow(1.5,taken))

func buy_village(v:Dictionary) -> bool:
	if not open(v) or not v.seen[0] or v.get("paid",false): return false
	if completed(v)<2: return false
	v.paid=true
	v.defense_at=now()+MUSTER_MINUTES
	print_news("Defend %s at %s."%[v.name,ui.when(v.defense_at)],true)
	refresh()
	return true

func defending(k:int) -> Array:
	return _fights.get(k,[]).filter(func(a): return is_instance_valid(a) and a.is_alive())

## Each tick: start the punishment raid when it's due, then win (all down) or lose (you're down,
## or you left them to it for four hours). Losing keeps your payment; they come back tomorrow.
func _village_fights() -> void:
	for k in s.villages.size():
		var v:Dictionary=s.villages[k]
		if v.owner!=-1 or not v.get("paid",false): continue
		if not _fights.has(k):
			if now()<float(v.defense_at): continue
			var at:Vector2=place(3+k)
			var n:int=maxi(1,int(v.get("defenders",8+4*s.villages.filter(func(x): return x.owner==0).size())))
			_fights[k]=co.world.raid.director.start_party(n,co.scene.point(at+Vector2(0,-45)),[],co.scene.point(at))
			for a in _fights[k]:
				co.main.nights.lantern(a)
				a.died.connect(fallen.bind(v,n))
			v.fight_started=now()
			print_news("Troops are attacking %s. Defend them!"%v.name,true)
			continue
		_chase_strays(k)
		var left:=defending(k)
		if left.is_empty():
			_fights.erase(k)
			v.owner=0
			v.hired=co.clock.day
			v.erase("defenders")
			partner(v)
			refresh()
		elif co.main.survivor.dead or now()-float(v.get("fight_started",now()))>240.:
			for a in left: co.world.raid.director.despawn(a)
			_fights.erase(k)
			v.erase("defenders")
			v.defense_at=now()+1440.
			print_news("The troops drove you off from %s. They'll be back tomorrow at the same time."%v.name,true)
const LOST:=12              # game minutes without getting anywhere, out of your sight: he's gone home
const LOST_NEAR:=40         # the same, wedged somewhere close by
const LAST:=3               # this many left get a label over their heads

## The last few wear a label and show on the map. One who wanders off, falls off the world or gets
## stuck behind something gives up, so a fight always ends.
func _chase_strays(k:int) -> void:
	var left:=defending(k)
	var home:Vector2=place(3+k)
	for a in left:
		var at:=Vector2(a.global_position.x,a.global_position.z)
		if left.size()<=LAST and not a.has_meta("last"):
			a.set_meta("last",true)
			co.scene.words(a,"▼",2.5,120.).modulate=Color("ff5a3c")
		var hurt:float=a.health.health
		if not a.has_meta("lost") or at.distance_to(a.get_meta("lost")[0])>2.5 or hurt<a.get_meta("lost")[2]: a.set_meta("lost",[at,now(),hurt])
		var idle:int=now()-int(a.get_meta("lost")[1])
		var gap:float=a.global_position.distance_to(co.main.survivor.global_position)
		var fallen_off:bool=a.global_position.y<co.main.world.terrain.ground_height(at.x,at.y)-4.
		if fallen_off or at.distance_to(home)>130. or (idle>=LOST and gap>25.) or idle>=LOST_NEAR:
			co.main.director.despawn(a)
			co.note("A soldier gave up and ran for home.")

## "Defend Las Brisas • 2 soldiers left" and where the nearest one is, or [] when there's no fight.
func fight_status() -> Array:
	if not active: return []
	for k in _fights:
		var left:=defending(k)
		if left.is_empty() or not co.near(place(3+k),150.): continue
		var me:Vector3=co.main.survivor.global_position
		left.sort_custom(func(a,b):return a.global_position.distance_to(me)<b.global_position.distance_to(me))
		return ["Defend %s   •   %d soldier%s left%s"%[s.villages[k].name,left.size(),"" if left.size()==1 else "s","   •   Nearest %d m"%ceili(left[0].global_position.distance_to(me)) if left.size()<=LAST else ""],
			left[0].global_position if left.size()<=LAST else co.scene.point(place(3+k))]
	return []

## A soldier down in a village fight leaves a bag to loot, like the ones at home.
func fallen(who:Node,v:Dictionary,n:int) -> void:
	v.defenders=maxi(0,int(v.get("defenders",n))-1)
	s.kos+=1
	co.main.campaign.drop_from(who)

const FRUIT=["Blue Java","Purple Majesty","Golden Emperor"]
const VILLAGES=["Santa Esperanza","Las Brisas","San Plátano","Tres Palmas"]
const POSTS=["South bend","Hunter's camp","Old quarry"]
## Only the South bend post and San Plátano sit on the north road. The other posts and the two
## small villages are out in the jungle, near these anchors (world x/z), found by exploring.
const OFF_ROAD:={1:Vector2(235,-185),2:Vector2(-235,-455),3:Vector2(-205,-300),4:Vector2(195,-385)}
const Z=[-238.,-305.,-413.,-277.,-371.,-476.,-531.]
var co:Node
var t:RefCounted
var ui:=preload("res://scripts/town/competition_cards.gd").new()
var s:Dictionary:
	get:return co.s.league
var markers:Array=[]
var labels:Array=[]
var displays:Array=[]
var huts:Array=[]
var last_tick:=-1
var active:bool:
	get:return co.s.invited and co.s.has("league") and s.start>=0
var won:bool:
	get:return co.s.has("league") and s.won

func setup(owner_company:Node) -> void:
	co=owner_company
	t=co.home
	ui.game=self
	co.clock.advanced.connect(tick)
	co.main.survivor.fired.connect(shot)
	co.main.day.payday.connect(payday)
	co.main.day.morning.connect(morning)
	t.trade.news.connect(trade_event)
	co.world.raid.over.connect(raid_event)
	restore()

func restore() -> void:
	last_tick=-1
	_works_drawn=-1
	ui.reset()
	if not co.s.has("league"):
		co.s.league={"start":-1,"won":false,"news":[],"heroes":[],"villages":[],"firms":[],"patents":[],"lab":-1,"funded":false,"strain":"","tender":{},"back":0,"orders":0,"record":0,"kos":0,"sales":0,"paid":-1,"round":0}
	if co.s.invited and not active: launch()
	if active: ensure_villages()
	for h in s.heroes:
		profile(h)
	for group in _fights.values():
		for a in group:
			if is_instance_valid(a): co.main.director.despawn(a)
	_fights.clear()
	for v in s.villages:
		for key in ["built","pledged"]: v[key]=v[key].map(func(k):return int(k))
		if v.get("paid",false) and v.owner==-1: v.defense_at=float(v.get("defense_at",now()))   # a fight in progress restarts shortly
	for j in s.news.size():
		var line:String=s.news[j]
		if " signs " in line and " for $" in line: s.news[j]=line.split(" for $")[0]+"."
	refresh()

func ledger_loaded() -> void:
	# Older Chapter 2 saves retain completed orders in the trading ledger.
	if s.orders==0:
		for contract in t.trade.contracts:
			if contract.state=="done":
				s.orders+=1
				s.record=maxi(int(s.record),int(contract.paid))
				s.sales+=int(contract.paid)
	refresh()

func now() -> int:
	return floori(co.now())

func firm(i:int) -> String:
	return str(t.civic.company) if i==0 else RIVALS[i-1]

func print_news(line:String,notify:=false) -> void:
	s.news.push_front("Day %d   •   "%co.clock.day+line)
	if co.main.updates: co.main.updates.post(line)
	if s.news.size()>60: s.news.pop_back()
	if notify: co.note(line)

func launch() -> void:
	if active or not co.s.invited: return
	s.start=now()
	for i in 4:
		s.firms.append({"cash":[0,135,100,95][i],"happy":[0,64,48,80][i],"kos":0,"orders":0,"record":0,"earn":0})
	var pool:=[]
	var first:=[]
	for role in ROLES:
		for number in randi_range(1,3):
			var h:={"role":role,"name":ROLES[role][number+1],"rate":randi_range(4,9),"found":-1,"by":-1,"owner":-1,"bids":[0,0,0,0],"hired":-1}
			if number==0 and role in ["Mercenary","Botanist","Negotiator"]: first.append(h)
			else: pool.append(h)
	pool.shuffle()
	s.heroes=first+pool
	for h in s.heroes: profile(h)
	ensure_villages()
	for name in FRUIT:
		s.patents.append({"name":name,"progress":[0,0,0,0],"owner":-1,"until":0,"last":-1})
	if TENDERS: new_tender()
	print_news("Three rivals arrive. One specialist waits at the gold flag on the north road; others are out in the jungle. Find them before the rivals' scouts do.",true)
	refresh()

func count_role(role:String,i:=0) -> int:
	if not active or (i==0 and s.back>0): return 0
	var n:=0
	for h in s.heroes:
		if h.owner==i and h.role==role and not gone(h): n+=1
	return n

## One of yours who has been taken away. No perk and no pay until they're back.
func gone(h:Dictionary) -> bool:
	if h.owner!=0 or not h.has("uid"): return false
	var p:Dictionary=t.person(h.uid)
	return p.is_empty() or p.has("away")

func territories(i:int) -> int:
	var n:=1

	for v in s.villages:
		if v.owner==i: n+=1
	return n

## What only their own file says: likes, job levels and bonus, then every pitch and promise so far.
## People in older saves get theirs here.
func profile(h:Dictionary) -> void:
	if h.role=="Shipper": h.role="Negotiator"   # shippers became salespeople
	if h.has("likes"):   # JSON decodes numbers as floats
		h.likes=h.likes.map(func(x):return int(x))
		for i in 4:
			h.pitches[i]=h.pitches[i].map(func(x):return [int(x[0]),int(x[1]),float(x[2])])
			for d in h.deals[i]:
				for key in ["turn","down","rest","points"]: d[key]=int(d[key])
		return
	h.likes=Rules.LIKES.duplicate()
	h.likes.shuffle()
	h.levels=Rules.levels(h.role,int(h.rate))
	h.bonus=Rules.BONUS.keys().pick_random()
	h.pitches=[[],[],[],[]]   # for each company: [topic, day of the race, points]
	h.deals=[[],[],[],[]]     # for each company: {id, turn, down (paid), rest (due when they sign), points}
	h.ai=[-1,-1,-1,-1]
	if h.has("used"):
		# A race from the old rules starts over, and what you'd spent on it comes back.
		if h.found>=0 and h.owner==-1: h.restart=true
		for key in ["used","rates","traits","points","acts","gift","bought"]: h.erase(key)

## How much of a topic your company has.
func amount(k:int) -> int:
	match String(Rules.TOPICS[k].id):
		"soldiers": return int(s.kos)
		"camps": return co.main.expedition.camps.filter(func(b):return b.clear).size()
		"villages": return territories(0)-1
		"guns": return t.guns_owned()
		"defense":
			return int(co.main.campaign.community.levels()[3][1])
		"varieties": return Lab.state(s).known.size()
		"grown": return t.crates_grown()
		"sold": return t.trade.crates_sold()
		"contracts": return int(s.orders)
		"boats": return t.trade.prestige()
		"people": return t.present().size()
		"happy":
			var row:Array=co.main.campaign.community.levels()[4]
			return int(row[1])-int(row[2])
	return 0

## A company's grade in a topic, as a place in Rules.GRADES.
func grade(i:int,k:int) -> int:
	if i==0: return Rules.grade(k,amount(k))
	if Rules.TOPICS[k].id=="villages": return Rules.grade(k,territories(i)-1)
	return Rules.rival_grade(i,k,float(now()-int(s.start))/DAY)

## Which day of the race it is, from 0. Days turn over at midnight, so the day they're found is the
## first one however late it is. (Villages count whole days from when they were found.)
func round_for(h:Dictionary) -> int:
	if h.has("seen"): return (now()-int(h.found))/DAY
	return now()/DAY-int(h.found)/DAY

## The race closes at midnight on its last day. The answer comes at 7 the next morning.
const ANSWER:=420
func closes(h:Dictionary) -> int:
	return (int(h.found)/DAY+Rules.RACE_DAYS)*DAY

func answers(h:Dictionary) -> int:
	return closes(h)+ANSWER

## Closed, but they haven't said who they picked yet.
func deciding(h:Dictionary) -> bool:
	return not h.has("seen") and h.found>=0 and h.owner==-1 and not open(h)

## Races you could still do something in today: [[person, pitches left], ...]
func to_do() -> Array:
	if not active: return []
	var out:=[]
	for h in s.heroes:
		if not open(h): continue
		var left:=mini(pitches_left(h),Rules.TOPICS.size()-h.pitches[0].size())
		if left>0: out.append([h,left])
	return out

func open(h:Dictionary) -> bool:
	if h.has("seen"): return h.found>=0 and h.owner==-1   # villages: open until someone wins them
	return h.found>=0 and h.owner==-1 and round_for(h)<Rules.RACE_DAYS

func discover(h:Dictionary,i:int) -> void:
	if h.found>=0: return
	h.found=now()
	h.by=i
	if i==0:   # finding a specialist yourself: +5 XP, then +3 more for each one after (+8, +11…)
		var n:int=int(s.get("heroes_found",0))
		s.heroes_found=n+1
		co.main.campaign.community.gain(5+3*n)
		co.main.hud.toast("Specialist found: %s   •   +%d XP"%[h.name,5+3*n])
	rival_turn(h)
	print_news("%s found %s. Today is day 1 of %d to win them over."%[firm(i),h.name,Rules.RACE_DAYS],true)
	refresh()

# ---------------------------------------------------------------- winning a specialist over

func pitch_total(h:Dictionary,i:int) -> float:
	var n:=0.
	for x in h.pitches[i]: n+=x[2]
	return n

func promise_total(h:Dictionary,i:int) -> int:
	var n:=0
	for d in h.deals[i]: n+=int(d.points)
	return n

## Your Recruiting skill adds three points a rank with everyone.
func skill_points(i:int) -> int:
	return 3*int(t.civic.get("skills",{}).get("Recruiting",0)) if i==0 else 0

## A company counts once it has offered a salary.
func score(h:Dictionary,i:int) -> float:
	if int(h.bids[i])<=0: return 0.
	return pitch_total(h,i)+promise_total(h,i)+Rules.PER_DOLLAR*int(h.bids[i])+(Rules.FINDER if i==h.by else 0)+skill_points(i)

## Our place among the four companies (0 = first).
func standing(h:Dictionary,i:=0) -> int:
	var ahead:=0
	for other in 4:
		if other!=i and score(h,other)>score(h,i): ahead+=1
	return ahead

func leading_rival(h:Dictionary) -> float:
	return maxf(score(h,1),maxf(score(h,2),score(h,3)))

func least(h:Dictionary) -> int:
	return Rules.least(int(h.rate))

## Their own job, and what they'd be promised if you promise only that.
func wants(h:Dictionary) -> String:
	return Rules.WANTS[h.role]

## Salary per day. Below the least they'd take means you're out of the race. It can move until they
## sign; after that it's a floor: it only goes up, 50 cents for every level they gain (`salary`).
func offer(h:Dictionary,delta:int) -> void:
	if not open(h): return
	var to:=int(h.bids[0])+delta
	if to<least(h): to=0 if delta<0 and int(h.bids[0])<=least(h) else least(h)
	h.bids[0]=mini(to,99)

## Pitching or promising puts you in the race at the least they'd take.
func _enter(h:Dictionary,i:int) -> void:
	if int(h.bids[i])<=0: h.bids[i]=least(h)

func spend(amount:int,label:String) -> bool:
	if amount<0 or t.money<amount or not t.wage_ok(amount,label): return false
	if amount>0: t.book(-amount,"civic",label)
	return true

func pitched(h:Dictionary,k:int,i:=0) -> Array:
	for x in h.pitches[i]:
		if x[0]==k: return x
	return []

func pitches_left(h:Dictionary,i:=0) -> int:
	var turn:=round_for(h)
	return Rules.PITCHES-h.pitches[i].filter(func(x):return x[1]==turn).size() if open(h) else 0

## Talk up one topic. Shows how much they care, and scores that times your grade today.
func pitch(h:Dictionary,k:int,i:=0) -> bool:
	if pitches_left(h,i)<=0 or not pitched(h,k,i).is_empty(): return false
	_enter(h,i)
	h.pitches[i].append([k,round_for(h),Rules.pitch_points(h.likes[k],grade(i,k))])
	return true

func promised(h:Dictionary,id:String,i:=0) -> Dictionary:
	for d in h.deals[i]:
		if d.id==id: return d
	return {}

func promises_left(h:Dictionary,i:=0) -> int:
	var turn:=round_for(h)
	return Rules.PROMISES_A_DAY-h.deals[i].filter(func(d):return d.turn==turn).size() if open(h) else 0

## Half now. The rest is due when they sign, or the promise is off.
func promise(h:Dictionary,id:String,i:=0) -> bool:
	var p:=Rules.promise(id)
	if p.is_empty() or promises_left(h,i)<=0 or not promised(h,id,i).is_empty(): return false
	var down:=Rules.down(id)
	if i==0:
		if not spend(down,"Promise to %s • half now"%h.name): return false
	elif s.firms[i].cash<down: return false
	else: s.firms[i].cash-=down
	_enter(h,i)
	h.deals[i].append({"id":id,"turn":round_for(h),"down":down,"rest":Rules.rest(id),"points":int(p.points)})
	return true

func still_owed(h:Dictionary,i:=0) -> int:
	var n:=0
	for d in h.deals[i]: n+=int(d.rest)
	return n

func cash_of(i:int) -> int:
	return maxi(0,t.money if i==0 else int(s.firms[i].cash))

## The race is over. First place signs them if it can pay the other half of its promises. Any it
## can't pay stop counting, and if that costs it first place the next company is asked.
func settle_hero(h:Dictionary) -> void:
	while true:
		var best:int=h.by
		for i in 4:
			if score(h,i)>score(h,best): best=i
		if score(h,best)<=0:
			h.owner=-2
			print_news(h.name+" leaves without an offer.")
			return
		var left:=cash_of(best)
		var broken:=[]
		for d in h.deals[best]:
			if int(d.rest)<=left: left-=int(d.rest)
			else: broken.append(d)
		if broken.is_empty():
			var bill:=still_owed(h,best)
			if best==0 and bill>0: t.book(-bill,"civic","Promises to %s • other half"%h.name)
			elif best>0: s.firms[best].cash-=bill
			for d in h.deals[best]: d.rest=0
			hire(h,best)
			return
		for d in broken:
			h.deals[best].erase(d)
			if best==0: print_news("You couldn't pay the other half of a promise to %s: %s. Its points are gone."%[h.name,String(Rules.promise(d.id).name).to_lower()],true)

## What a specialist of yours earns a day: what you signed for, plus 50 cents for every job level
## gained since, whatever job they're in.
const RAISE:=.5
func salary(h:Dictionary) -> float:
	return int(h.bids[0])+RAISE*levels_gained(h)

func levels_gained(h:Dictionary) -> int:
	var p:Dictionary=t.person(h.get("uid",""))
	if p.is_empty() or not h.has("base"): return 0
	return maxi(0,level_sum(p)-int(h.base))

func level_sum(p:Dictionary) -> int:
	var n:=0
	for job in Rules.JOBS: n+=t.level(p,job)
	return n

func hire(h:Dictionary,i:int) -> void:
	h.owner=i
	h.hired=co.clock.day
	if i==0:
		co.main.campaign.community.gain(15)
		move_in(h)
	print_news("%s signs %s."%[firm(i),h.name],true)
	refresh()

## A specialist you sign comes to live and work in town. Their salary is paid here, not with wages.
func move_in(h:Dictionary) -> void:
	var job:=wants(h)
	var p:Dictionary=_newcomer(h.name)
	p.special=true
	p.talent=job
	p.only=job if not promised(h,"job").is_empty() else ""
	p.about="%s. %s."%[h.role,Rules.BONUS[h.bonus]]
	for each in h.levels: t.civic.xp[p.id+each]=16*maxi(0,int(h.levels[each])-(2 if each==job else 1))
	h.uid=p.id
	h.base=level_sum(p)
	if not t.hire(p.id,job): t.hire(p.id)   # no radio tower yet: put them on something else meanwhile
	match String(h.bonus):
		"repeater","revolver":
			var gun:="hunting_rifle" if h.bonus=="repeater" else "38_revolver"
			t._add_spare(gun,1)
			t.give_gun(p.id,gun)
		"savings": t.book(40,"finds","%s's savings"%h.name)
		"toolbox":
			t.stock.add("wood",15)
			t.stock.add("scrap_metal",15)
		"cousin":
			var cousin:=_newcomer("%s %s"%[["Toño","Lupita","Chucho","Meche"].pick_random(),String(h.name).get_slice(" ",1)])
			cousin.about="Came with %s, their cousin."%h.name
	co.main.campaign.community.allocate()

func _newcomer(who:String) -> Dictionary:
	var p:Dictionary=t.add_resident(who,VL.PLAZA+Vector2(t.people.size()%5-2,1))
	co.world.spawn_worker(p)
	return p

func find_village(v:Dictionary,i:int) -> void:
	if v.seen[i] or (i!=0 and v.owner!=-1): return
	var first=v.found<0
	if v.found<0: v.found=now()
	v.seen[i]=true
	if i!=0: return
	var xp=10+5*int(s.get("firsts",0)) if first else 5
	if first: s.firsts=int(s.get("firsts",0))+1
	co.main.campaign.community.gain(xp)
	preload("res://scripts/ui/postcard.gd").new().reveal(co.main,v,xp)
	if v.owner==-1: draw_tasks(v)
	print_news("You found %s. Open M to review the village."%v.name)

func village_bid(v:Dictionary,delta:int) -> void:
	if open(v) and v.seen[0]: v.bids[0]=clampi(int(v.bids[0])+delta,0,12)

func cost(k:int) -> int:
	return maxi(1,int(WORKS[k][1])-4*count_role("Architect"))

func project(v:Dictionary,k:int,pledge:bool) -> void:
	if not (open(v) or v.owner==0) or not v.seen[0] or k in v.built or k in v.pledged: return
	if not pledge and not co.near(place(3+s.villages.find(v)),6.): return
	var price:=cost(k)
	if not spend(price,("Deposit • " if pledge else "Built • ")+WORKS[k][0]): return
	if pledge:
		v.pledged.append(k)
		v.reserve+=price
	else:
		v.built.append(k)
		v.aid[0]+=WORKS[k][2]
		refresh()

func protects(v:Dictionary,i:int) -> bool:
	return bool(v.get("protect",[false,false,false,false])[i])

func protect(v:Dictionary,on:bool) -> void:
	if not open(v) or not v.seen[0]: return
	if not v.has("protect"): v.protect=[false,false,false,false]
	v.protect[0]=on
	refresh()

func favor(v:Dictionary,i:int) -> int:
	if not v.seen[i] or v.bids[i]<=0: return 0
	var points:int=v.bids[i]*10+v.aid[i]+(PROTECT_FAVOR if protects(v,i) else 0)
	if i==0:
		for k in v.pledged: points+=int(WORKS[k][2]) * 2 / 3
	return points

func settle_village(v:Dictionary) -> void:
	var best:=-1
	for i in range(1,4):
		if favor(v,i)>0 and (best<0 or favor(v,i)>favor(v,best)): best=i
	if best<0: return
	v.owner=best
	v.hired=co.clock.day
	if best==0: v.built.append_array(v.pledged)
	elif v.reserve>0: t.book(int(v.reserve),"finds","Returned village deposit")
	if best!=0 and int(v.get("paid",0))>0:
		t.book(int(v.paid),"finds","Refund from "+v.name)
		v.erase("paid")
	v.reserve=0
	v.pledged=[]
	print_news(v.name+(" stays independent." if best<0 else " sides with "+firm(best)+"."),true)
	refresh()

## Rounded up to the dollar, like the village wages.
func upkeep(i:=0,due_only:=false) -> int:
	if not active: return 0
	var n:=0.
	for h in s.heroes:
		if h.owner==i and (not due_only or h.hired<co.clock.day) and not gone(h):
			n+=salary(h) if i==0 else float(h.bids[i])
	return ceili(n-.001)

func due() -> int:
	if not active: return 0
	return int(s.back)+(0 if s.paid==co.clock.day else upkeep(0,true))

func payday() -> void:
	if not active or s.paid==co.clock.day: return
	var bill:=due()
	var paid:=mini(bill,maxi(0,t.money))
	if paid>0: t.book(-paid,"wages","Specialists")
	s.back=bill-paid
	s.paid=co.clock.day
	if s.back>0: print_news("Unpaid specialists suspend their perks. Settle in K.",true)
	refresh()

func settle_back() -> void:
	if s.back>0 and t.money>=s.back:
		t.book(-int(s.back),"wages","Specialist arrears")
		s.back=0
		refresh()

func release(h:Dictionary) -> void:
	if h.owner!=0: return
	if s.paid!=co.clock.day and h.hired<co.clock.day:
		var last:=ceili(salary(h)-.001)
		var paid:=mini(t.money,last)
		if paid>0: t.book(-paid,"wages","Final specialist wage")
		s.back+=last-paid
	h.owner=-2
	var p:Dictionary=t.person(h.get("uid",""))
	if not p.is_empty():
		if p.state=="driving": t.cart.driver=""
		t.dismiss(p.id)
		p.arrives=999999
		p.task={}
		co.main.campaign.community.allocate()
		co.world.sync()
	print_news("Contract ended with "+h.name)
	refresh()

func trade_event(kind:String,info:Dictionary) -> void:
	if kind=="paid":
		s.orders+=1
		s.record=maxi(int(s.record),int(info.paid))
		s.sales+=int(info.paid)
		if active: print_news("%s pays $%d for your shipment."%[info.city,info.paid])

func raid_event(report:Dictionary) -> void:
	s.kos+=int(report.get("knocked_out",0))


## Hotel tenders (bid against the rivals for an exclusive order) are switched off for now.
## The code stays so they can come back; set this to true and give them a screen.
const TENDERS := false

func new_tender() -> void:
	var n:=int(s.round)
	var size:=6+2*(n%3)
	var b:=[0,9+n%3,8+(n+2)%3,10+(n+1)%3]
	s.tender={"bids":b,"total":size,"port":"havana" if n%2==0 else "new_orleans","end":now()+DAY}
	s.round+=1

func tender_score(i:int) -> int:
	var bid:int=s.tender.bids[i]
	if bid==0: return -1000
	var rep:int=t.trade.rep if i==0 else s.firms[i].orders
	return 5*(14-bid)+clampi(rep,-4,10)

func award() -> void:
	var b:Dictionary=s.tender
	var best:=0
	for i in range(1,4):
		if tender_score(i)>tender_score(best): best=i
	var price:int=b.bids[best]
	if best==0: special(b.port,b.total,price,"National hotel tender","")
	else:
		var f:Dictionary=s.firms[best]
		f.delivery=now()+DAY
		f.earn+=int(b.total)*price/3
		f.orders+=1
		f.record=maxi(f.record,int(b.total)*price)
	print_news("%s wins the hotel tender at $%d/crate.%s"%[firm(best),price," Sign in O within two days." if best==0 else ""],true)
	new_tender()

func special(port:String,n:int,price:int,buyer:String,strain:String) -> void:
	var o:Dictionary=t.trade._offer_from(t.trade.port(port),buyer,n,price,4.,"Exclusive • capital fruit only")
	o.exclusive=true
	o.strain=strain
	o.source="port"
	t.trade.offers.push_front(o)
	t.trade.changed.emit()

func lab_speed() -> int:
	return research_points()

## Research points each morning: botanists' levels plus Botanist and Scientist specialists.
func research_points() -> int:
	return Lab.per_day(t,count_role("Botanist"),count_role("Scientist"))

func research(k:int) -> void:
	if s.funded or s.patents[k].progress[0]>=100 or not spend(10,"Botanical trials"): return
	s.lab=k
	s.funded=true

func grow(k:int) -> void:
	if s.patents[k].progress[0]<100: return
	s.strain=s.patents[k].name
	refresh()

## Grow a variety you have bred. Gros Michel is the plain crate.
func grow_variety(name:String) -> void:
	if not Lab.known(s,name): return
	s.strain="" if name=="Gros Michel" else name
	refresh()

func advance_lab(p:Dictionary,i:int,n:int) -> void:
	if p.progress[i]>=100: return
	p.progress[i]=mini(100,int(p.progress[i])+n)
	if p.progress[i]<100: return
	if i==0:
		s.strain=p.name
		print_news("New trees now grow "+p.name+". Trees already planted keep their variety.",true)
	if p.owner==-1:
		p.owner=i
		p.until=co.clock.day+5
		print_news("%s first to grow %s. Five days of exclusive hotel orders!"%[firm(i),p.name],true)

func luxury(p:Dictionary) -> void:
	if p.owner==-1 or co.clock.day-p.last<2: return
	var price:int=14+2*s.patents.find(p)
	if p.until>co.clock.day and p.owner>0: s.firms[p.owner].earn+=15
	elif p.progress[0]>=100:
		special("new_orleans",6,price,p.name+" • Royal Hotel",p.name)
		print_news("Royal Hotel requests six "+p.name+" crates. Sign in L → Shipping.",true)
	else: return
	p.last=co.clock.day

func morning(day:int) -> void:
	if not active: return
	# Rival accounts pay salaries, finance competing bids and fund a research specialty.
	for i in range(1,4):
		var f:Dictionary=s.firms[i]
		f.cash+=int(f.earn)+[0,52,45,46][i]+16*(territories(i)-1)-upkeep(i)
		f.earn=0
		f.kos+=3+i
		f.happy=clampi(int(f.happy)+(2 if f.cash>0 else -8),15,95)
		var k:int=(i-1)%3
		for step in 3:
			var p:Dictionary=s.patents[(k+step)%3]
			if p.progress[i]<100 and f.cash>=10:
				f.cash-=10
				advance_lab(p,i,[0,12,10,16][i]+count_role("Botanist",i)*12+count_role("Scientist",i)*8)
				break
	var bred:String=Lab.advance(s,research_points())
	if bred!="":
		s.strain=bred
		print_news("The lab has bred %s. New harvests now grow it. Change varieties in L → Lab."%bred,true)
		var k:int=Lab.HOTEL.find(bred)
		if k>=0: advance_lab(s.patents[k],0,100)
	for p in s.patents: luxury(p)
	partner_day(day)
	for h in s.heroes:   # what the arrows on the Specialists page compare with
		if open(h) and int(h.bids[0])>0: h.was=standing(h)
	var unseen:Array=[]
	for post in 3:
		var visitor:=at_post(post)
		if not visitor.is_empty(): unseen.append(visitor)
	if not unseen.is_empty() and day>int(s.start)/DAY+1:
		discover(unseen[0],1+day%3)
	print_news("Morning edition • %d specialists choosing. Cash $%d, specialist and village wages $%d/day."%[s.heroes.filter(open).size(),t.money,upkeep()])
	refresh()

## The rivals follow your rules: three pitches a day, best subjects first, half of every promise
## now and half when they sign. Each has a kind of specialist it wants most.
const WANTED=[[],["Negotiator","Accountant","Chef"],["Mercenary","Architect","Engineer"],["Botanist","Scientist","Doctor"]]
func rival_turn(h:Dictionary) -> void:
	var turn:=round_for(h)
	h.updated=turn
	var ahead:bool=int(h.bids[0])>0 and standing(h)==0
	for i in range(1,4):
		if int(h.ai[i])>=turn: continue
		h.ai[i]=turn
		var f:Dictionary=s.firms[i]
		var roll:=absi(hash("%s/%d/%d"%[h.name,i,turn]))
		var focus:bool=h.role in WANTED[i]
		if roll%5==0 and not focus: continue   # busy elsewhere today
		var pay:=mini(int(f.cash)/6,int(h.rate)+(2 if focus else 0)+(1 if i==1 else 0)+roll%4-2)
		if pay>=least(h): h.bids[i]=maxi(int(h.bids[i]),pay)
		var topics:=range(Rules.TOPICS.size()).filter(func(k):return pitched(h,k,i).is_empty())
		topics.sort_custom(func(a,b):return grade(i,a)>grade(i,b) if grade(i,a)!=grade(i,b) else a<b)
		for k in topics: pitch(h,k,i)
		# One promise each, another for the kind they're after, another once they've been here a fortnight.
		if h.deals[i].size()>=1+int(focus)+int(now()-int(s.start)>=14*DAY): continue
		var order:=["share","statue","house"] if focus else ["statue","band","job"]
		for id in order:
			if promised(h,id,i).is_empty() and Rules.down(id)<=int(f.cash)/4:
				promise(h,id,i)
				break
	if ahead and standing(h)>0:
		print_news("You're no longer first with %s. Pitch or promise in K."%h.name,true)

func tick() -> void:
	if not active or last_tick==now(): return
	last_tick=now()
	if TENDERS and not s.tender.is_empty() and now()>=s.tender.end: award()
	for k in 3:   # walking past an outpost uncovers it on the map
		if not visited(k) and co.near(place(k),14.): s.visited=s.get("visited",[])+[k]
	for h in s.heroes:
		if h.owner==0 and not h.has("uid"): move_in(h)   # signed under the old rules
		if h.owner==0 and not h.has("base") and not t.person(h.uid).is_empty(): h.base=level_sum(t.person(h.uid))
		if h.get("restart",false):
			h.erase("restart")
			h.found=now()
			if int(h.get("spent",0))>0: t.book(int(h.spent),"finds","Refund: gifts to "+h.name)
			h.erase("spent")
			h.bids=[int(h.bids[0]),0,0,0]
			rival_turn(h)
		if h.found<0 or h.owner!=-1: continue
		if not open(h):
			if now()>=answers(h): settle_hero(h)
		elif now()%DAY>=120 and h.get("updated",-1)!=round_for(h): rival_turn(h)
	_village_fights()
	field_tasks()
	for k in s.villages.size():
		var v:Dictionary=s.villages[k]
		if not v.seen[0] and co.near(place(3+k),15.): find_village(v,0)
		if v.owner!=-1 or v.get("paid",false): continue
		if v.found>=0 and not _fights.has(k):
			var leader:=-1
			for i in range(1,4):   # rivals win by favor; you win by paying and defending
				if favor(v,i)>=WIN_FAVOR and (leader<0 or favor(v,i)>favor(v,leader)): leader=i
			if leader>=0:
				settle_village(v)
				continue
		for i in range(1,4):
			if now()-s.start>=(1+k*2+(i+1)%3)*DAY: find_village(v,i)
			if not v.seen[i] or v.ai_day[i]==round_for(v): continue
			v.ai_day[i]=round_for(v)
			var f:Dictionary=s.firms[i]
			if f.cash<10: continue
			# Rivals push a little harder every day: better wages, repairs, then guards.
			v.bids[i]=mini(8,3+(i+k)%3+round_for(v))
			if f.cash>30 and v.aid[i]<70:
				f.cash-=10
				v.aid[i]+=10 if i==2 else 7
			if round_for(v)>=3:
				if not v.has("protect"): v.protect=[false,false,false,false]
				v.protect[i]=true

func barrier() -> String:
	if won: return "The General has resigned. Free trade continues."
	if territories(0)<2: return "Earn a village partnership."
	if co.world.raid.active or co.front.lost: return "Finish the current defense."
	if s.back>0 or co.s.owed>0 or t.owed>0 or co.s.strike: return "Settle outstanding wages and strikes."
	if s.sales<300: return "Earn $300 from completed export orders."
	if t.money<200+due()+t.wages_due()+co.payroll_due(): return "Raise $200 beyond wages due."
	if not co.near(VL.RL.CENTER+VL.ELDER,6.): return "Return to Remedios in the capital plaza."
	return ""

func liberate() -> void:
	if not active or barrier()!="": return
	spend(200,"National strike fund")
	s.won=true
	co.front.state.orders.clear()
	co.main.day.warned=false
	co.main.day.night_warned=false
	print_news("BOMBARDÓN RESIGNS! Dockworkers and growers stop the national tribute. The republic is free.",true)
	ui.show("Victory")

func place(k:int) -> Vector2:
	if k==5: return Road.CENTER+Road.LEADER
	if OFF_ROAD.has(k): return off_road(k)
	return Road.trail(Z[k])+Vector2(4.5 if k%2==0 else -4.5,0)

## A dry, fairly flat spot near the anchor, chosen once and saved with the game.
func off_road(k:int) -> Vector2:
	var spots:Dictionary=co.s.get("spots",{})
	if spots.has(str(k)): return Vector2(spots[str(k)][0],spots[str(k)][1])
	var anchor:Vector2=OFF_ROAD[k]
	var found:=anchor
	var terrain=co.main.world.terrain
	for r in range(0,130,6):
		var hit:=false
		for a in 16:
			var p:=anchor+Vector2.from_angle(TAU*a/16.)*r
			if terrain.water_depth(p.x,p.y)>.05: continue
			var h:float=terrain.ground_height(p.x,p.y)
			var flat:=true
			for d in [Vector2(9,0),Vector2(-9,0),Vector2(0,9),Vector2(0,-9)]:
				if absf(terrain.ground_height(p.x+d.x,p.y+d.y)-h)>2.: flat=false
			if flat:
				found=p
				hit=true
				break
		if hit: break
	spots[str(k)]=[found.x,found.y]
	co.s.spots=spots
	return found

## Has the player been to specialist outpost k? The map keeps it under cloud until then.
func visited(k:int) -> bool:
	return k in s.get("visited",[]).map(func(x):return int(x))

func at_post(k:int) -> Dictionary:
	for i in range(k,s.heroes.size(),3):
		if int(s.heroes[i].found)/DAY==co.clock.day: return {}
		if s.heroes[i].found<0: return s.heroes[i]
	return {}

func build_world() -> void:
	for k in 3+VILLAGES.size():
		var at:=place(k)
		var n:Node3D=co.scene.node(co.scene.point(at))
		markers.append(n)
		var side:=1. if k%2==0 else -1.
		var host:=preload("res://scripts/town/bystander.gd").new()
		n.add_child(host)
		host.setup("",["villager_a","villager_b","villager_c"][k%3],"ffd049",Vector3.ZERO,-side*1.2,co.main.survivor)
		Art._tube(n,.07,.05,3.3,"764531",Vector3(side,1.65,0))
		Art._box(n,Vector3(1.1,.7,.05),"ffbe27",Vector3(1.55*side,2.85,0))
		labels.append(co.scene.words(n,"",3.8,46.))
		if k<3:
			Art._box(n,Vector3(1.9,.82,.6),"975828",Vector3(0,.41,.75))
			Art._box(n,Vector3(2,.1,.7),"ffc963",Vector3(0,.86,.75))
		else:
			for offset in ([] if k==5 else [-6.,6.]):
				var pos:=(at+Vector2(5.8*side,offset)) if OFF_ROAD.has(k) else Road.trail(at.y+offset)+Vector2(5.8*side,0)
				var hut:Node3D=co.scene.village._place("hut_a" if offset<0 else "hut_b",co.scene.point(pos),-side*PI*.5,130.,.88)
				hut.set_instance_shader_parameter("tint",Color("f7ac66" if k==3 else "62c3ab"))
				co.scene.village._solid(hut,Vector3(0,1.6,-.45),Vector3(4.9,3.2,4.2))
				huts.append(hut.get_node("Solid"))
				hut.reparent(n,true)
			var pieces:=[]
			for j in 3:
				var obj:=Node3D.new()
				n.add_child(obj)
				obj.global_position=co.scene.point(at+Vector2(side*(2.+j*1.65),-1))
				pieces.append(obj)
			Art._tube(pieces[0],.35,.25,1.7,"34849a",Vector3.UP*.85)
			Art._box(pieces[0],Vector3(1.1,.14,.13),"e4bc76",Vector3(0,1.55,0))
			Art._tube(pieces[1],.66,.58,4.4,"995535",Vector3.UP*2.2)
			Art._tube(pieces[1],1.15,.1,1.2,"ce4f25",Vector3.UP*5)
			Art._box(pieces[2],Vector3(2,2.6,3),"faf1be",Vector3.UP*1.3)
			Art._box(pieces[2],Vector3(2.4,.3,3.4),"458772",Vector3.UP*2.65)
			displays.append(pieces)

func refresh() -> void:
	var buffs:={}
	# A partner adds one contract slot and takes 5% of completed contracts. Both stop while it's in trouble.
	t.civic.partners=s.villages.filter(func(v):return v.owner==0 and v.get("trouble","")=="").size() if active else 0
	t.civic.erase("supply")
	t.civic.shares=s.heroes.filter(func(h):return h.owner==0 and not promised(h,"share").is_empty()).size() if active else 0
	if active:
		for role in ROLES: buffs[role]=count_role(role)
		if not s.strain.is_empty(): buffs.strain=s.strain
		for p in s.patents:
			if p.owner>0: buffs[p.name]=p.until
	t.civic["specialists"]=buffs
	t._assign_dirty=true
	if active and markers.is_empty(): build_world()
	if active: draw_works()
	if active and co.scene.signboard: co.scene.signboard.text="SAN PLÁTANO   /   "+(firm(s.villages[2].owner) if s.villages[2].owner>=0 else "Visit the gold flag")
	for solid in huts: solid.collision_layer=1 if active else 0
	for k in markers.size():
		markers[k].visible=active
		if not active: continue
		if k<3:
			var h:=at_post(k)
			markers[k].visible=not h.is_empty()
			labels[k].text=POSTS[k]+"  •  E to meet "+h.get("role","")
		else:
			var v:Dictionary=s.villages[k-3]
			labels[k].text=v.name+"   •   "+(firm(v.owner) if v.owner>=0 else "Village  E")
			for j in 3: displays[k-3][j].visible=j in v.built

func interact(k:int) -> void:
	if not active or not co.near(place(k),6.): return
	if k<3 and not visited(k): s.visited=s.get("visited",[])+[k]
	if k<3:
		var h:=at_post(k)
		if not h.is_empty(): ui.show("Meet",s.heroes.find(h))
	else:
		find_village(s.villages[k-3],0)
		ui.show("Council",k-3)

func interactions(add:Callable) -> void:
	if not active: return
	for k in 3+VILLAGES.size():
		if k>=3:
			for q in s.villages[k-3].get("tasks",[]):
				var key=str(k-3)+q.key
				if props.has(key) and q.key in ["mule","medicine"]:
					var pos=props[key].position
					add.call(key,"Recover "+q.key,Vector2(pos.x,pos.z)-VL.RL.CENTER,3.,.6,found.bind(q))
				if props.has(key) and BUILDS.has(q.key) and not q.done:
					var pos=props[key].position
					add.call(key,"%s   (%s)"%[REQUESTS[q.key],cost_text(BUILDS[q.key].cost)],Vector2(pos.x,pos.z)-VL.RL.CENTER,7.,0.,start_job.bind(k-3,q))
		if not markers[k].visible: continue
		add.call("league"+str(k),"Meet a specialist" if k<3 else "Visit "+VILLAGES[k-3],place(k)-VL.RL.CENTER,4.6,0.,interact.bind(k),-2.)


const REQUESTS={
	"bandits":"Clear the banana thieves","beds":"Build three beds","turret":"Build a turret",
	"rescue":"Free a prisoner at the checkpoint","jaguar":"Hunt the goat thief","blight":"Blight relief • 3 stored crates",
	"medicine":"Smuggle medicine","wedding":"Wedding feast • 2 stored crates","pump":"Repair the pump",
	"bell":"Repair the bell tower","mule":"Find the mayor’s mule","statue":"Recover the saint’s statue",
	"jobs":"Hire two local farmers","fiesta":"Fiesta shooting contest"}
## Requests you carry out in build mode, at a yellow marker near the village flag. `cost` is for one
## piece (15-25 materials for the whole job). Repairs snap onto the broken thing.
const BUILDS={
	"beds":{"piece":"bed","name":"Bed","count":3,"cost":{"wood":4,"scrap_metal":1,"cloth":2}},
	"turret":{"piece":"hand_peel","name":"Village turret","count":1,"cost":{"scrap_metal":8,"wood":6,"stone":4}},
	"pump":{"piece":"water_pump","name":"Pump repair","count":1,"repair":true,"cost":{"scrap_metal":8,"stone":4,"wood":4,"cloth":2}},
	"bell":{"piece":"guard_tower","name":"Bell tower repair","count":1,"repair":true,"cost":{"wood":10,"stone":8,"scrap_metal":4}}}
const SITE_RING:=6.
const Catalog=preload("res://scripts/build/piece_catalog.gd")
var _works:Array=[]          # nodes for what you've built in the villages
var _works_drawn:=-1
const TROUBLES=["Replant burned trees","Supply a turret","Repair the pump"]
var props={}
var patrols={}

func ensure_villages():
	for n in props.values():
		if is_instance_valid(n): n.queue_free()
	props.clear()
	for group in patrols.values():
		for a in group:
			if is_instance_valid(a): co.main.director.despawn(a)
	patrols.clear()
	while s.villages.size()<VILLAGES.size():
		s.villages.append({"name":VILLAGES[s.villages.size()],"found":-1,"seen":[false,false,false,false],"owner":-1,"bids":[0,0,0,0],"built":[],"pledged":[],"aid":[0,0,0,0],"ai_day":[-1,-1,-1,-1],"reserve":0,"hired":-1})
	if co.s.signed or co.s.discovered:
		var ridge=s.villages[2]
		ridge.seen[0]=true
		ridge.found=now()
		if co.s.signed:
			ridge.owner=0
			ridge.hired=co.clock.day
			co.s.strike=false
			co.s.deadline=0
			co.s.cart={}
			t.owed+=int(co.s.owed)
			co.s.owed=0
		co.s.signed=false
		co.s.met=false
		co.s.discovered=false
		co.main.build_grid.north_allowed=false
	for v in s.villages:
		if v.owner==-2: v.owner=-1
		if v.owner==0 and not v.has("residents"): partner(v)
		if v.owner==-1 and v.seen[0] and not v.has("tasks"):
			if v.get("paid",false): v.tasks=[]
			else: draw_tasks(v)
		for id in v.get("residents",[]):
			if v.get("returned",false) and not t.person(id).is_empty() and not co.front.state.held.has(id): co.front.status("port",t.person(id),"returned")

func draw_tasks(v):
	var pool=REQUESTS.keys()
	pool.shuffle()
	v.tasks=[]
	for key in pool.slice(0,2):
		var q={"key":key,"done":false}
		v.tasks.append(q)
		if key in ["bandits","rescue","statue"]:
			var ex=co.main.expedition
			var i=ex.target("Bandits" if key=="bandits" else "Army")
			if i>=0:
				q.camp=i
				ex.camps[i].marked=true

func completed(v):
	return v.get("tasks",[]).filter(func(q):return q.done).size()

func needs(v,q):
	if q.has("camp") and not co.main.expedition.camps[int(q.camp)].clear: return "Search the yellow circle on your map (M), clear the camp, then report here."
	if BUILDS.has(q.key):
		var job:Dictionary=BUILDS[q.key]
		var left:int=int(job.count)-int(q.get("placed",0))
		return "E or B at the yellow marker by the flag   •   %s%s"%[cost_text(job.cost),"  each, %d to go"%left if int(job.count)>1 else ""]
	if q.key in ["fiesta","jaguar","mule","medicine"] and not q.get("found",false):
		return {"fiesta":"Shoot the striped target 3 times in 15 seconds.","jaguar":"Shoot the spotted cat east of the flag.","mule":"The mule is loose in the yellow circle on your map (M). Press E beside it.","medicine":"The medicine is in the yellow circle on your map (M), under guard. Press E at the case."}[q.key]
	if not co.near(place(3+s.villages.find(v)),8.): return "Return to the village flag."
	if q.key in ["blight","wedding"] and t.count("store")<(3 if q.key=="blight" else 2): return "Hold the harvest in storage first."
	return ""

func finish_task(v,q,skip):
	if q.done or not open(v): return
	if skip:
		if not spend(village_price(),"Request • "+v.name): return
	else:
		if needs(v,q)!="": return
		if q.key in ["wedding","blight"]:
			for j in (3 if q.key=="blight" else 2): t._move(t.crates_at("store")[0],"donated")
		if q.key=="jobs":
			for i in 2:
				var p=arrive(v,i+6)
				t.hire(p.id,"farmer")
	q.done=true
	print_news(v.name+" • "+REQUESTS[q.key]+" complete.")
	refresh()

func cost_text(cost:Dictionary) -> String:
	return t.stock.format_cost(cost) if t.stock else ""

# ---------------------------------------------------------------- building for a village

## Where this job's marker stands: dry, level, open ground near the flag. Chosen once, then saved.
func job_site(k:int,q:Dictionary) -> Vector2:
	if q.has("at"): return Vector2(q.at[0],q.at[1])
	var home:=place(k+3)
	var land=co.main.world.terrain
	var space:PhysicsDirectSpaceState3D=co.main.get_world_3d().direct_space_state
	var others:Array=s.villages[k].tasks.filter(func(o):return o.has("at")).map(func(o):return Vector2(o.at[0],o.at[1]))
	var shape:=BoxShape3D.new()
	shape.size=Vector3(5,2,5)
	var best:=home+Vector2(12,6)
	for level in [.7,1.5]:
		for r in [12.,15.,18.,10.,22.]:
			for a in 16:
				var p:Vector2=home+Vector2.from_angle(a*TAU/16.)*r
				var h:float=land.ground_height(p.x,p.y)
				if land.water_depth(p.x,p.y)>.1 or others.any(func(o):return o.distance_to(p)<12.): continue
				var rough:=false
				for d in [Vector2(2.5,0),Vector2(-2.5,0),Vector2(0,2.5),Vector2(0,-2.5)]:
					if absf(land.ground_height(p.x+d.x,p.y+d.y)-h)>level: rough=true
				if rough: continue
				var query:=PhysicsShapeQueryParameters3D.new()
				query.shape=shape
				query.transform.origin=Vector3(p.x,h+2.4,p.y)
				query.collision_mask=1
				if not space.intersect_shape(query,1).is_empty(): continue
				q.at=[p.x,p.y]
				return p
	q.at=[best.x,best.y]
	return best

## The build-mode job at the marker you're standing beside, or {}.
func nearby_job() -> Dictionary:
	if not active: return {}
	for k in s.villages.size():
		var v:Dictionary=s.villages[k]
		if v.owner!=-1 or not v.seen[0]: continue
		for q in v.get("tasks",[]):
			if BUILDS.has(q.key) and not q.done and q.has("at") and co.near(Vector2(q.at[0],q.at[1]),16.): return build_job(k,q)
	return {}

func build_job(k:int,q:Dictionary) -> Dictionary:
	var row:Dictionary=BUILDS[q.key]
	var def:Dictionary=Catalog.get_def(row.piece).duplicate(true)
	def.merge({"name":row.name,"cost":row.cost.duplicate(),"price":0,"parts":{}},true)
	return {"def":def,"at":co.scene.point(job_site(k,q)),"ring":SITE_RING,"repair":row.get("repair",false),
		"left":int(row.count)-int(q.get("placed",0)),"done":job_placed.bind(k,q)}

func start_job(k:int,q:Dictionary) -> void:
	co.main.build_mode.start_job(build_job(k,q))

## Build mode calls this each time a piece goes down.
func job_placed(xform:Transform3D,k:int,q:Dictionary) -> void:
	var v:Dictionary=s.villages[k]
	if not v.has("works"): v.works=[]
	v.works.append({"piece":BUILDS[q.key].piece,"x":xform.origin.x,"z":xform.origin.z,"turn":xform.basis.get_euler().y})
	q.placed=int(q.get("placed",0))+1
	if q.placed>=int(BUILDS[q.key].count):
		q.done=true
		print_news(v.name+" • "+REQUESTS[q.key]+" complete.",true)
	refresh()

## Put up everything you've built in the villages, solid enough to take cover behind.
func draw_works() -> void:
	var rows:=[]
	for v in s.villages: rows.append_array(v.get("works",[]))
	if _works_drawn==rows.size(): return
	_works_drawn=rows.size()
	for n in _works:
		if is_instance_valid(n): n.queue_free()
	_works.clear()
	for row in rows:
		var def:Dictionary=Catalog.get_def(String(row.piece))
		if def.is_empty(): continue
		var n:Node3D=co.scene.node(co.scene.point(Vector2(row.x,row.z)))
		n.rotation.y=float(row.turn)
		Catalog.build_meshes(n,def)
		var solid:=StaticBody3D.new()
		n.add_child(solid)
		for box in Catalog.boxes_for(String(def.shape)):
			var part:=CollisionShape3D.new()
			part.shape=BoxShape3D.new()
			part.shape.size=box[1]
			part.position=box[0]
			solid.add_child(part)
		_works.append(n)

## The yellow marker: a ring on the ground, and for a repair the broken thing itself.
func job_marker(n:Node3D,key:String) -> void:
	var gold:=StandardMaterial3D.new()
	gold.albedo_color=Color("ffd21f")
	gold.emission_enabled=true
	gold.emission=Color("ffb800")
	gold.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring:=MeshInstance3D.new()
	ring.mesh=TorusMesh.new()
	var r:float=3. if BUILDS[key].get("repair",false) else SITE_RING
	ring.mesh.inner_radius=r-.14
	ring.mesh.outer_radius=r
	ring.material_override=gold
	ring.position.y=.2
	n.add_child(ring)
	if not BUILDS[key].get("repair",false): return
	var rust:=StandardMaterial3D.new()
	rust.albedo_color=Color("5d4a3a")
	rust.roughness=1.
	var wreck:=Node3D.new()
	n.add_child(wreck)
	wreck.rotation=Vector3(.16,.5,.3)
	wreck.position.y=-.25
	Catalog.build_meshes(wreck,Catalog.get_def(BUILDS[key].piece),rust)

func arrive(v,i,called:=""):
	var who=called if called!="" else ["Inés","Félix","Carla","Raúl","Maria","Pedro","Sara","Julio"][i]+" "+["Sol","Mar","Reyes","Cruz"][s.villages.find(v)]
	var p=t.add_resident(who,VL.PLAZA+Vector2(i,1))
	p.carrying=[]
	co.world.spawn_worker(p)
	return p

func partner(v):
	v.residents=[]
	v.bids[0]=0
	v.rank=s.villages.filter(func(x):return x.has("residents")).size()-1
	v.problems=randi_range(2,3)
	v.trouble=""
	v.next=co.clock.day+6
	v.seats=3+int(v.rank)
	v.picks=volunteers(v)
	print_news("%s is your partner • one extra contract slot. E at their flag (or M) to choose up to %d people to bring home."%[v.name,v.seats],true)

const VOLUNTEERS=["Adela","Bruno","Celia","Dario","Elvira","Fermín","Gloria","Héctor","Ivette","Joaquín"]
const TRADES=["farmer","shipper","guard","logger","miner","botanist","recruiter"]

## Who's willing to move: three more than you have seats for. Two are experts (level 4 or better in
## something); you can take one of them.
func volunteers(v:Dictionary) -> Array:
	var out:=[]
	var trades:=TRADES.duplicate()
	trades.shuffle()
	for i in int(v.seats)+3:
		var first:String=trades[i%trades.size()]
		var second:String=trades[(i+3)%trades.size()]
		var star:=i<2
		out.append({"name":VOLUNTEERS[i%VOLUNTEERS.size()]+" "+["Sol","Mar","Reyes","Cruz"][s.villages.find(v)],"talent":first,"star":star,"on":false,
			"levels":{first:mini(6,randi_range(4,5)+int(v.rank)/2) if star else randi_range(2,3),second:randi_range(1,2)}})
	return out

func picked(v:Dictionary) -> int:
	return v.get("picks",[]).filter(func(p):return p.on).size()

func pick(v:Dictionary,i:int) -> void:
	var who:Dictionary=v.picks[i]
	if who.on:
		who.on=false
		return
	if who.star:   # one expert: choosing the other swaps them
		for other in v.picks:
			if other.star: other.on=false
	if picked(v)<int(v.seats): who.on=true

## Everyone you chose moves to your town.
func welcome(v:Dictionary) -> void:
	if picked(v)==0: return
	var n:=0
	for who in v.picks:
		if not who.on: continue
		var p=arrive(v,n,String(who.name))
		p.talent=String(who.talent)
		p.about="Moved here from %s."%v.name
		p.line="%s sent me. Where do I start?"%v.name
		for job in who.levels:
			t.civic.xp[p.id+job]=16*maxi(0,int(who.levels[job])-(2 if p.talent==job else 1))
		v.residents.append(p.id)
		n+=1
	v.erase("picks")
	co.main.campaign.community.allocate()
	print_news("%d people from %s moved in. Give them jobs in L → Hiring."%[n,v.name],true)
	refresh()

func partner_day(day):
	for v in s.villages:
		if v.owner!=0 or v.get("delivered",-1)==day: continue
		v.delivered=day
		if v.problems>0 and day>=v.next and v.trouble=="":
			v.trouble=TROUBLES[int(v.problems)-1]
			v.since=day
			refresh()
			print_news(v.name+" • "+v.trouble+". Their contract slot is closed. Help in M by Day "+str(day+3)+".",true)
		if v.trouble!="":
			if day>=v.since+3 and not v.get("returned",false):
				for uid in v.residents:
					var p=t.person(uid)
					if p.is_empty(): continue
					if p.hired: t.dismiss(uid)
					if not p.has("away"): co.front.status("port",p,"returned")
				co.main.campaign.community.allocate()
				v.returned=true
				print_news(v.name+" • Residents went home.",true)

func resolve(v):
	if v.trouble=="" or not spend(35,v.trouble): return
	v.trouble=""
	v.problems-=1
	v.next=maxi(co.clock.day,int(v.delivered))+6
	print_news(v.name+" is back on its feet. Their contract slot is open again.",true)
	refresh()

const HIDDEN:=["mule","medicine"]   # out in the jungle, inside a yellow circle

## Where the mule or the medicine is: 70 to 110 m from the flag, dry and level, clear of camps and
## of your town, with an open walk from the village. Chosen once, then saved.
func quest_spot(k:int,q:Dictionary) -> Vector2:
	if q.has("at"): return Vector2(q.at[0],q.at[1])
	var home:=place(k+3)
	var land=co.main.world.terrain
	var camps:Array=co.main.expedition.camps
	var turn:=randf()*TAU
	var best:=home+Vector2(-29,0)
	for strict in [true,false]:
		for r in [85.,70.,100.,110.,55.,40.]:
			for a in 24:
				var p:Vector2=home+Vector2.from_angle(turn+a*TAU/24.)*r
				if not land.REGION.grow(-40.).has_point(p) or p.distance_to(VL.RL.CENTER)<130.: continue
				if camps.any(func(b):return not b.clear and Vector2(b.x,b.z).distance_to(p)<45.): continue
				if not _walkable(home,p,strict): continue
				q.at=[p.x,p.y]
				return p
	q.at=[best.x,best.y]
	return best

## A straight walk with no deep water and no cliff on the way.
func _walkable(from:Vector2,to:Vector2,strict:bool) -> bool:
	var land=co.main.world.terrain
	var steps:=int(from.distance_to(to)/2.5)
	var h:float=land.ground_height(to.x,to.y)
	for d in [Vector2(3,0),Vector2(-3,0),Vector2(0,3),Vector2(0,-3)]:
		if absf(land.ground_height(to.x+d.x,to.y+d.y)-h)>1.6 or land.water_depth(to.x+d.x,to.y+d.y)>.05: return false
	var last:float=land.ground_height(from.x,from.y)
	for i in range(1,steps+1):
		var p:=from.lerp(to,float(i)/steps)
		var y:float=land.ground_height(p.x,p.y)
		if absf(y-last)>(1.7 if strict else 2.4) or land.water_depth(p.x,p.y)>(.3 if strict else .9): return false
		last=y
	return true

## Circles for the maps (expedition.gd adds the camps). Off centre, so you still have to look.
func quest_rings() -> Array:
	var out:=[]
	if not active: return out
	for k in s.villages.size():
		var v:Dictionary=s.villages[k]
		if v.owner!=-1 or not v.seen[0]: continue
		for q in v.get("tasks",[]):
			if not q.key in HIDDEN or q.done or q.get("found",false): continue
			var off:=Vector2.from_angle(float(absi(hash(v.name+q.key))%628)/100.)*18.
			var what:="Mayor’s mule" if q.key=="mule" else "Medicine"
			out.append({"at":quest_spot(k,q)+off,"r":40.,"short":what,"for":"%s, %s"%[what,v.name]})
	return out

func field_tasks():
	for k in s.villages.size():
		var v=s.villages[k]
		for q in v.get("tasks",[]):
			if q.key not in ["mule","medicine","fiesta","jaguar"] and not BUILDS.has(q.key): continue
			var key=str(k)+q.key
			var hidden:bool=q.key in HIDDEN
			if v.owner!=-1 or q.done or q.get("found",false) or not v.seen[0] or not co.near(quest_spot(k,q) if hidden else place(k+3),100.):
				if props.has(key):
					props[key].queue_free()
					props.erase(key)
				for a in patrols.get(key,[]):
					if is_instance_valid(a): co.main.director.despawn(a)
				patrols.erase(key)
				continue
			if props.has(key): continue
			var n=StaticBody3D.new()
			add_child(n)
			props[key]=n
			var spot=job_site(k,q) if BUILDS.has(q.key) else (quest_spot(k,q) if hidden else place(k+3)+{"fiesta":Vector2(1,10),"jaguar":Vector2(26,0)}[q.key])
			n.global_position=co.scene.point(spot)
			co.scene.words(n,REQUESTS[q.key]+("   •   E" if BUILDS.has(q.key) else ""),2.7,42.)
			if BUILDS.has(q.key): job_marker(n,q.key)
			match q.key:
				"mule": n.add_child(Art.horse())
				"medicine":
					Art._box(n,Vector3(1,.8,.8),"faf8de",Vector3.UP*.4)
					for size in [Vector3(.5,.13,.85),Vector3(.14,.55,.85)]: Art._box(n,size,"c92720",Vector3.UP*.4)
					patrols[key]=co.main.director.spawn_squad("assault",3,n.position,n.position,7.)
					for a in patrols[key]: a.died.connect(co.main.campaign.drop_from)
				"fiesta","jaguar":
					var col=CollisionShape3D.new()
					col.shape=BoxShape3D.new()
					col.shape.size=Vector3(1.5,1.6,.9)
					col.position.y=1.
					n.add_child(col)
					n.set_meta("request",key)
					if q.key=="fiesta":
						for i in 5: Art._box(n,Vector3(1.45,.3,.2),"c53324" if i%2 else "ffedac",Vector3(0,.4+i*.3,0))
					else:
						Art._box(n,Vector3(1.6,.6,.6),"eda128",Vector3(0,.84,0))
						Art._box(n,Vector3(.55,.59,.58),"e8aa23",Vector3(-.8,1.17,0))
						for x in [-.56,.56]:
							for z in [-.2,.2]: Art._box(n,Vector3(.23,.72,.22),"af661a",Vector3(x,.37,z))
						for j in 16: Art._box(n,Vector3(.15,.12,.64),"352316",Vector3(randf_range(-.7,.7),randf_range(.66,1.1),0))
						var walk=n.create_tween().set_loops()
						walk.tween_property(n,"position:x",spot.x+3,2.)
						walk.tween_property(n,"position:x",spot.x-3,2.)

func shot(hit):
	if not active or not hit.has("collider") or not is_instance_valid(hit.collider): return
	var key=hit.collider.get_meta("request","")
	if key=="": return
	for q in s.villages[int(key.left(1))].tasks:
		if not key.ends_with(q.key) or q.done or q.get("found",false): continue
		if now()>q.get("until",-1):
			q.hits=0
			q.until=now()+15
		q.hits+=1
		if q.key=="jaguar" or q.hits>=3: found(q)
		else: co.note("Fiesta • %d / 3"%q.hits)

func found(q):
	q.found=true
	co.note("Return to the village flag to complete the request.")
