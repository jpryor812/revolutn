extends Node
## All clocks are game minutes. The company save owns the persistent state.
const Road=preload("res://scripts/world/north_road.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Lab=preload("res://scripts/town/lab_tree.gd")
const VL=preload("res://scripts/world/village_layout.gd")
const Rules=preload("res://scripts/town/recruiting.gd")
const Councils=preload("res://scripts/town/councils.gd")
const DAY=1440
const RIVALS=["Imperial Fruit","El Dorado","Paradise Produce"]
const ROLES={
	"Recruiter":["Settlers come 8 hours sooner with a staffed radio","Lola Díaz","Ariel León","Mari Sol"],
	"Mercenary":["Guard mentor • capital guards gain one effective level","Esteban Bigote","Inés Bravo","Rafa Cruz"],
	"Botanist":["Expert botanist • research points match their level","Flora Pardo","Alba Flores","Tito Palma"],
	"Negotiator":["An extra day to fill every new contract • buyers pay 10% more","Marina Vela","Pepe Porto","Ana Río"],
	"Agronomist":["Every capital tree grows 20 minutes faster","Paco Verde","Rosa Luz","Joel Sol"],
	"Engineer":["+4 crates per export sailing","Clara Rueda","Carlos Soto","Yara Vega"],
	"Doctor":["Capital workers recover 25% faster","Elena Mora","Isaac Peña","Pilar Lima"],
	"Accountant":["$2 extra per galley sale • new contracts pay 10% more","Luis Plata","Dora Costa","René Mar"],
	"Architect":["$4 less per new village improvement","Arturo Casa","Nina Puente","Leo Torres"],
	"Scientist":["Expert botanist • research points match their level","Eva Luna","Otto Rojo","Vera Paz"],
	"Chef":["Up to $3 extra on new hotel variety orders","Coco Gil","Marta Dulce","Pablo Sal"]}
const WORKS=[["Pump",28,14],["Tower",44,22],["School",60,29]]
## Rival pressure is private. Each council sets its own terms.
const WIN_FAVOR:=150
const PROTECT_FAVOR:=20
const PROTECT_COST:=4   # dollars a day for the guards you promise
## A local task earns the chance to defend. Legacy rival agreements still use a quote.
## Paid agreements grow by 50% for each partnership.
const VILLAGE_PRICE:=1000
const MUSTER_MINUTES:=60.    # delay after choosing to defend: time to build
var _fights:Dictionary={}     # village index -> the soldiers sent against it (not saved)

func village_price(owner:=0) -> int:
	var taken:int=s.villages.filter(func(v): return v.owner==owner or (owner==0 and v.owner==-1 and v.get("paid",false))).size()
	return roundi(VILLAGE_PRICE*pow(1.5,taken))

func buy_village(v:Dictionary) -> bool:
	if not open(v) or not v.seen[0] or v.get("paid",false): return false
	if not requests_done(v): return false
	if co.main.standalone:
		if not co.main.estate.visits.can_defend(v): return false
		v.defenders=defense_size(v)
		v.paid=true
		v.defense_at=now()
		_village_fights()
		return true
	v.defenders=defense_size(v)
	v.paid=true
	v.defense_at=now()+MUSTER_MINUTES
	var approach=raid_approach(v)
	print_news("Troops reach %s in one hour, from the %s. Press B to build defenses."%[v.name,bearing(approach).to_lower()],true)
	refresh()
	return true

# Keep the expected northern approach unless it would put the column on
# a cliff or in the river. The briefing, saved raid and spawn share one bearing.
func raid_approach(v:Dictionary)->Vector2:
	if v.has("column_offset"):return Vector2(v.column_offset[0],v.column_offset[1])
	var flag=place(3+s.villages.find(v))
	var land=co.main.world.terrain
	for r in [105.,90.,75.,60.]:
		for sector in [0,1,-1,2,-2,3,-3,4]:
			var offset=Vector2.UP.rotated(PI*.25*sector)*r
			var start=flag+offset
			if not land.REGION.grow(-18.).has_point(start) or land.near_water(start.x,start.y,11.):continue
			if not _walkable(flag,start,true):continue
			v.column_offset=[offset.x,offset.y]
			return offset
	return Vector2(0,-75)

func defending(k:int) -> Array:
	return _fights.get(k,[]).filter(func(a): return is_instance_valid(a) and a.is_alive())

## Each tick: start the punishment raid when it's due, then win (all down) or lose (you're down,
## or you left them to it for four hours). They come back tomorrow if you lose.
func _village_fights() -> void:
	for k in s.villages.size():
		var v:Dictionary=s.villages[k]
		if co.main.standalone and k!=co.main.estate.visits.index: continue
		if v.owner!=-1 or not v.get("paid",false): continue
		if not _fights.has(k):
			if now()<float(v.defense_at): continue
			if v.get("contested",false) and not v.get("checked_in",false):
				if not v.has("public_at"):
					v.public_at=now()
					v.claim=-1
					for i in 4: find_village(v,i)
					co.main.story.wire.notice("OPEN DEFENSE",v.name+" is under attack! First knockout claims the defense. Win to become partners.")
			else: v.claim=0
			var at:Vector2=place(3+k)
			var n:int=maxi(1,int(v.get("defenders",defense_size(v))))
			_fights[k]=co.world.raid.director.start_party(n,co.scene.point(at+raid_approach(v)),[],co.scene.point(at),true)
			for a in _fights[k]:
				co.main.nights.lantern(a)
				a.died.connect(fallen.bind(v,n))
			v.fight_started=now()
			print_news("Troops are attacking %s. Defend them!"%v.name,true)
			continue
		if v.get("claim",-1)==-1 and v.has("public_at") and now()>=v.public_at+30:
			relief(v)
			if v.owner!=-1 or not v.has("public_at"):
				for enemy in defending(k): co.world.raid.director.despawn(enemy)
				_fights.erase(k)
				continue
		_chase_strays(k)
		var left:=defending(k)
		if left.is_empty() and v.get("claim",0)==0 and not co.main.survivor.dead:
			v.erase("contested")
			v.erase("public_at")
			_fights.erase(k)
			if co.main.standalone:
				co.main.estate.visits.victory(v)
				return
			v.owner=0
			v.hired=co.clock.day
			v.erase("defenders")
			v.built.append_array(v.pledged)
			v.pledged=[]
			v.reserve=0
			v.erase("mandate")
			if not v.has("residents"): partner(v)
			else: print_news(v.name+" has rejoined your supply network.",true)
			refresh()
		elif (co.main.survivor.dead and v.get("claim",0)==0) or now()-float(v.get("fight_started",now()))>240.:
			for a in left: co.world.raid.director.despawn(a)
			_fights.erase(k)
			rematch(v,0)

func rematch(v,loser):
	for key in ["defenders","public_at","claim","checked_in","column_offset","fight_started"]: v.erase(key)
	v.paid=true
	v.defense_at=now()+1440.
	v.contested=true
	v.attempts=[]
	v.failed_company=loser
	if not v.seen[0]:
		v.seen[0]=true
		draw_tasks(v)
	co.main.story.wire.notice("24 HOURS TO DEFEND",firm(loser)+" lost at "+v.name+". Check in at the flag before the next attack or the defense opens to everyone.")

func check_in(v):
	if v.owner!=-1 or not v.get("contested",false) or now()>=v.defense_at: return
	if not co.near(place(3+s.villages.find(v)),14.): return
	v.checked_in=true
	print_news("Your company will defend "+v.name+". Stay near the flag.",true)
	refresh()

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
		# Local combat has no business clock. A marksman who is still
		# firing from cover is not stranded, even if he hasn't moved.
		var stamp:=now()
		if co.main.standalone:
			stamp=int(co.main.estate.visits.elapsed/co.clock.REAL_SECONDS_PER_GAME_MINUTE)
		var last:Array=a.get_meta("lost",[])
		if last.is_empty() or at.distance_to(last[0])>2.5 or hurt<last[2] or (co.main.standalone and a.shots_fired!=last[3]):
			last=[at,stamp,hurt,a.shots_fired]
			a.set_meta("lost",last)
		var idle:int=stamp-int(last[1])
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
	if v.get("claim",0)==-1:
		v.claim=0
		print_news("First knockout! Finish defending "+v.name+" to secure the partnership.",true)
	if is_instance_valid(who) and who.get_meta("defender_ko",false): s.guard_kos=int(s.get("guard_kos",0))+1
	v.defenders=maxi(0,int(v.get("defenders",n))-1)
	s.kos+=1
	co.main.campaign.drop_from(who)

const VILLAGES=["Santa Esperanza","Las Brisas","San Plátano","Tres Palmas","Piedra Alta","La Ceiba","Valle de Oro","Agua Clara","Monte Verde","El Mango","Los Cocos","Río Dulce","San Racimo","Las Hojas","Puerto Sol","El Tallo","Miraflores","El Faro","La Isla","Santa Rosa"]
const GIFTS={
	"fruit":"2 crates daily","wood":"5 wood daily","metal":"3 metal every other day","stone":"3 stone every other day",
	"fish":"+6 food","grow":"+5% tree growth","armory":"1 revolver every other day","hide":"2 leather daily",
	"lab":"+3 research per day","trade":"+3% on new ordinary orders","shipyard":"15% off boats","engineer":"10% off materials at Hale’s",
	"festival":"+5 happiness","clinic":"25% faster recovery","intel":"Bandit treasure lead every third day","transport":"10% faster donkey",
	"talent":"+5 specialist points","port":"+3 crates per sailing","jeweler":"Watch or necklace every other day","resist":"3 fewer garrison troops"}

# Stable village indices, independent of the physical site drawn for this company.
const STORIES={4:["metal","engineer","Mine"],7:["grow","lab","Irrigation"],8:["resist","talent","Radio ridge"]}

func benefit_text(v)->String:
	if v.gift=="intel" and t.civic.has("estate"): return "Two extra hours of raid warning"
	var label=GIFTS[v.gift]
	if v.has("bonus"):label+="   •   "+GIFTS[v.bonus]
	return label

func benefits(i:int) -> Array:
	var perks=[]
	for v in s.villages:
		if v.owner!=i or v.get("trouble","")!="" or v.has("picks"):continue
		perks.append(v.get("gift",""))
		if v.has("bonus"):perks.append(v.bonus)
	return perks

func requests_done(v)->bool:
	if v.has("mine"): return bool(v.mine.saved)
	return not v.get("tasks",[]).is_empty() and completed(v)==v.tasks.size()

func defense_size(v)->int:
	return int(v.get("defenders",force_size()))

func force_size() -> int:
	return battle_size(s.villages.filter(func(other):return other.owner==0 or (other.owner==-1 and other.get("paid",false) and not other.get("contested",false))).size())

static func battle_size(n:int) -> int:
	return 8+2*maxi(0,n)

const POSTS=["South bend","Hunter's camp","Old quarry","Cacao junction","East landing","Ridge station","Salt flats","Orchid bend","West lookout","Palm cove"]
# Preserve keys 3–6 in existing saves. Extra post markers follow the villages.
func post_key(i:int) -> int:
	return i if i<3 else i+VILLAGES.size()

func post_index(k:int) -> int:
	return k if k<3 else (k-VILLAGES.size() if k>=3+VILLAGES.size() else -1)

# Old campaign coordinates are authoritative. On a fresh island each
# district has room for one flag, plus the terrain's special landmarks.
const Island=preload("res://scripts/world/island.gd")
const OFF_ROAD={
	# Council districts along the lowland forks, river, passes and coasts.
	3:Vector2(-325,-312),4:Vector2(335,-490),6:Vector2(-790,-1548),
	8:Vector2(250,-180),9:Vector2(-615,-326),12:Vector2(-939,105),
	13:Vector2(968,-536),14:Vector2(-988,-347),15:Vector2(496,-836),
	16:Vector2(-394,-1711),17:Vector2(668,-1625),18:Vector2(-482,-934),
	19:Vector2(-36,-1593),20:Vector2(803,24),21:Vector2(61,-752),22:Vector2(-71,-1290),
	# Specialist stops fill the stretches between councils.
	1:Vector2(675,-302),2:Vector2(-968,-697),23:Vector2(-219,-873),
	24:Vector2(990,-1376),25:Vector2(317,-1550),
	26:Vector2(-355,53),27:Vector2(848,-866),28:Vector2(-684,-1235),29:Vector2(401,103)}
const STORY_ANCHORS={7:Island.MINES,10:Island.FARMLAND,11:Island.RIDGES}
const SOUTH_BEND_Z=-238.
const LEGACY_TRES_PALMAS_Z=-531.
var race=preload("res://scripts/town/revolution.gd").new()
var missions=preload("res://scripts/town/council_missions.gd").new()
var delegates=preload("res://scripts/town/envoy_scene.gd").new()
var posts=preload("res://scripts/town/company_posts.gd").new()
var mine=preload("res://scripts/town/missing_shift.gd").new()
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
	add_child(posts)
	add_child(delegates)
	delegates.g=self
	add_child(mine)
	mine.g=self
	co.clock.advanced.connect(tick)
	co.main.survivor.fired.connect(shot)
	co.main.day.payday.connect(payday)
	co.main.day.morning.connect(morning)
	t.trade.news.connect(trade_event)
	co.world.raid.over.connect(raid_event)
	restore()

func restore() -> void:
	if co.main.campaign and co.main.campaign.community:
		var cm=co.main.campaign.community
		cm.progress_before.clear()
		cm.progress_queue.clear()
		cm.shipment_key=""
	mine.reset()
	notices.clear()
	last_tick=-1
	_works_drawn=-1
	ui.reset()
	if not co.s.has("league"):
		co.s.league={"start":-1,"won":false,"news":[],"heroes":[],"villages":[],"firms":[],"strain":"","back":0,"orders":0,"record":0,"kos":0,"sales":0,"paid":-1,"round":0}
	t.firms=s.firms
	posts.reset(self)
	missions.reset()
	delegates.reset()
	if co.s.invited and not active: launch()
	if active:
		race.init(self)
		ensure_villages()
		for fruit in Lab.state(s).known:
			if fruit!="Gros Michel": unlock_seeds(fruit)
	for h in s.heroes:
		profile(h)
		if h.has("uid"):
			var resident=t.person(h.uid)
			if resident and resident.get("about","").begins_with(h.role+"."):
				resident.about=profession(h)+resident.about.trim_prefix(h.role)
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
	s.post_count=POSTS.size()
	s.rotation=randi_range(0,2)
	for i in 4:
		s.firms.append({"cash":[0,135,100,95][i],"happy":[0,64,48,80][i],"kos":0,"orders":0,"record":0,"earn":0})
	var pool:=[]
	var first:=[]
	var extra=ROLES.keys()+ROLES.keys()
	extra.shuffle()
	extra=extra.slice(0,randi_range(1,7))
	for role in ROLES:
		for number in 1+extra.count(role):
			var h:={"role":role,"name":ROLES[role][number+1],"rate":randi_range(4,9),"found":-1,"by":-1,"owner":-1,"bids":[0,0,0,0],"hired":-1}
			if number==0 and role in ["Mercenary","Botanist","Negotiator"]: first.append(h)
			else: pool.append(h)
	pool.shuffle()
	s.heroes=first+pool
	for h in s.heroes: profile(h)
	ensure_villages()
	race.init(self)
	if co.main.standalone:
		print_news("Three rivals are competing for contracts. Send a scout from M to find councils and specialists.")
	else: print_news("Three rivals arrive. One specialist waits at the gold flag on the north road; others are out in the jungle. Find them before the rivals' scouts do.",true)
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
	var n:=2 if t.civic.get("bay","")=="race" or ((i==0 or active) and t.civic.get("bay","")=="home") else 1

	for v in s.villages:
		if v.owner==i: n+=1
	return n

## What only their own file says: likes, job levels and bonus, then every pitch and promise so far.
## People in older saves get theirs here.
func profile(h:Dictionary) -> void:
	if h.role=="Shipper": h.role="Negotiator"   # shippers became salespeople
	if h.has("likes"):   # JSON decodes numbers as floats
		h.likes=h.likes.map(func(x):return int(x))
		if h.owner==-1:
			h.bids=h.bids.map(func(x):return clampi(int(x),0,Rules.MAX_SALARY))
		elif h.owner==0: Rules.teach(t.civic,h.role)
		for i in 4:
			h.pitches[i]=h.pitches[i].map(func(x):return [int(x[0]),int(x[1]),float(x[2])])
			for d in h.deals[i]:
				for key in ["turn","down","rest","points"]: d[key]=int(d[key])
				# Retain already-paid terms in an older active contest.
				if h.owner==-1 and d.id=="share": d.points=Rules.promise("share").points
		if h.owner!=0: h.levels[wants(h)]=maxi(int(h.levels[wants(h)]),Rules.expert(int(h.rate)))   # saves from when experts stopped at 6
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
func varieties_score(company:Dictionary) -> float:
	var tree:Dictionary=Lab.state(company)
	var total:=float(tree.known.size())
	for fruit in tree.progress:
		if fruit in tree.known or not Lab.VARIETIES.has(fruit): continue
		if float(tree.progress[fruit])*2.>=Lab.VARIETIES[fruit].cost:
			return total+.5
	return total

func amount(k:int) -> float:
	match String(Rules.TOPICS[k].id):
		"soldiers": return int(s.kos)
		"clean": return int(s.get("clean_defenses",0))
		"villages": return territories(0)-1
		"cash": return t.money
		"defense":
			return int(co.main.campaign.community.levels()[3][1])
		"varieties": return varieties_score(s)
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
	var f:Dictionary=s.firms[i]
	match Rules.TOPICS[k].id:
		"villages": return Rules.grade(k,territories(i)-1)
		"cash": return Rules.grade(k,f.cash)
		"defense": return Rules.grade(k,f.get("defense",0))
		"varieties": return Rules.grade(k,varieties_score(f))
		"grown": return Rules.grade(k,f.get("grown",0))
		"contracts": return Rules.grade(k,f.orders)
		"people": return Rules.grade(k,f.people+int(f.get("specials",0)))
		"happy": return Rules.grade(k,f.happy-2*(f.people+int(f.get("specials",0))))
		"sold": return Rules.grade(k,f.get("sold",0))
		"soldiers": return Rules.grade(k,f.get("kos",0))
		"clean": return Rules.grade(k,f.get("nights",0))
		"boats":
			var prestige:=0
			for kind in f.get("fleet",[]): prestige+=int(t.trade.data().fleet[kind].prestige)
			return Rules.grade(k,prestige)
	return Rules.rival_grade(i,k,float(now()-int(s.start))/(3.*DAY))

## Which day of the race it is, from 0. Days turn over at midnight, so the day they're found is the
## first one however late it is. (Villages count whole days from when they were found.)
func round_for(h:Dictionary) -> int:
	return now()/DAY-int(h.found)/DAY

## The race closes at 23:59 on its last day.
const ANSWER:=0
func closes(h:Dictionary) -> int:
	return (int(h.found)/DAY+Rules.RACE_DAYS)*DAY-1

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
	return h.found>=0 and h.owner==-1 and now()<closes(h)

func discover(h:Dictionary,i:int) -> void:
	if h.found>=0: return
	h.found=now()
	h.by=i
	if i==0:   # finding a specialist yourself: +5 XP, then +3 more for each one after (+8, +11…)
		var n:int=int(s.get("heroes_found",0))
		s.heroes_found=n+1
		co.main.campaign.community.gain(5+3*n)
		co.main.hud.toast("Specialist found: %s   •   +%d XP"%[h.name,5+3*n])
	h.updated=-1
	print_news("%s found %s. Today is day 1 of %d to win them over."%[firm(i),h.name,Rules.RACE_DAYS],true)
	refresh()

# ---------------------------------------------------------------- winning a specialist over

## Only interest and the original turn are fixed. Reprice every revealed
## topic through the closing instant, before the second half of gifts is paid.
func _live(h:Dictionary,i:int) -> void:
	if h.has("seen") or h.owner!=-1: return
	for x in h.pitches[i]:
		x[2]=Rules.pitch_points(h.likes[x[0]],grade(i,x[0]))

func pitch_total(h:Dictionary,i:int) -> float:
	_live(h,i)
	var n:=0.
	for x in h.pitches[i]: n+=x[2]
	return n

## Reserve remaining cash in pledge order, without spending anything until
## signing. A later deposit can suspend an earlier gift, and income restores it.
func unfunded(h:Dictionary,i:int) -> Array:
	var broken:=[]
	if h.owner!=-1: return broken
	var left:=cash_of(i)
	for d in h.deals[i]:
		if int(d.rest)<=left: left-=int(d.rest)
		else: broken.append(d)
	return broken

func promise_total(h:Dictionary,i:int) -> int:
	var n:=0
	var broken:=unfunded(h,i)
	for d in h.deals[i]:
		if d not in broken: n+=int(d.points)
	return n

func skill_points(i:int) -> int:
	var points:=5*benefits(i).count("talent")
	if i!=0: return points
	var staff:=0
	var towers:=int(t.civic.get("radios",0))
	for p in t.with_job("recruiter"):
		if towers<=0: break
		if p.state=="bonked": continue
		staff+=t.level(p,"recruiter")
		towers-=1
	points+=mini(15,staff)+3*int(t.facility("embassy") or t.civic.get("embassy",false))
	points+=3*int(t.civic.get("skills",{}).get("Recruiting",0))+5*int(t.learned(20))
	if t.learned(22): points+=mini(3,int(t.civic.get("civic_parks",0)))
	return points

func interested(h:Dictionary) -> bool:
	return h.by==0 or h.bids[0]>0 or not h.pitches[0].is_empty() or not h.deals[0].is_empty()

func score(h:Dictionary,i:int) -> float:
	if h.owner!=-1 and h.has("final_scores"): return float(h.final_scores[i])
	return pitch_total(h,i)+promise_total(h,i)+Rules.PER_DOLLAR*int(h.bids[i])+(Rules.FINDER if i==h.by else 0)+skill_points(i)

## Everyone keeps their points. A missing salary excludes a company from
## the award, and the finder has priority only on an exact tie.
func ranking(h:Dictionary) -> Array:
	var scores:=range(4).map(func(i):return score(h,i))
	var order:=[0,1,2,3]
	order.sort_custom(func(a,b):
		if (h.bids[a]>0)!=(h.bids[b]>0): return h.bids[a]>0
		if scores[a]!=scores[b]: return scores[a]>scores[b]
		if a==h.by or b==h.by: return a==h.by and b!=h.by
		return a<b)
	return order

func standing(h:Dictionary,i:=0) -> int:
	return ranking(h).find(i)

func leading_rival(h:Dictionary) -> float:
	return maxf(score(h,1),maxf(score(h,2),score(h,3)))

func least(h:Dictionary) -> int:
	return Rules.least(int(h.rate))

## Their own job, and what they'd be promised if you promise only that.
## Legacy role keys identify perk packs, never job titles.
func profession(h:Dictionary) -> String:
	return t.JOB_NAMES[wants(h)]

func wants(h:Dictionary) -> String:
	return Rules.WANTS[h.role]

## Salary is explicit. Pitches and deposits never create a wage commitment.
func offer(h:Dictionary,delta:int) -> void:
	if not open(h): return
	h.bids[0]=clampi(int(h.bids[0])+delta,0,Rules.MAX_SALARY)

func spend(amount:int,label:String) -> bool:
	if amount<0 or t.money<amount or not t.wage_ok(amount,label): return false
	if amount>0: t.book(-amount,"civic",label)
	return true

func pitched(h:Dictionary,k:int,i:=0) -> Array:
	_live(h,i)
	for x in h.pitches[i]:
		if x[0]==k: return x
	return []

func pitches_left(h:Dictionary,i:=0) -> int:
	var turn:=round_for(h)
	return Rules.PITCHES-h.pitches[i].filter(func(x):return x[1]==turn).size() if open(h) else 0

## Talk up one topic. Shows how much they care, and scores that times your grade today.
func pitch(h:Dictionary,k:int,i:=0) -> bool:
	if k<0 or k>=Rules.TOPICS.size() or pitches_left(h,i)<=0 or not pitched(h,k,i).is_empty(): return false
	h.pitches[i].append([k,round_for(h),Rules.pitch_points(h.likes[k],grade(i,k))])
	return true

func promised(h:Dictionary,id:String,i:=0) -> Dictionary:
	for d in h.deals[i]:
		if d.id==id: return d
	return {}

func promises_left(h:Dictionary,i:=0) -> int:
	var turn:=round_for(h)
	if not open(h): return 0
	var today:int=Rules.PROMISES_A_DAY-h.deals[i].filter(func(d):return d.turn==turn).size()
	return mini(today,Rules.PROMISES.size()-h.deals[i].size())

## Half now. The rest is due when they sign, or the promise is off.
func promise(h:Dictionary,id:String,i:=0) -> bool:
	var p:=Rules.promise(id)
	if p.is_empty() or promises_left(h,i)<=0 or not promised(h,id,i).is_empty(): return false
	var down:=Rules.down(id)
	if i==0:
		if not spend(down,"Promise to %s • half now"%h.name): return false
	elif s.firms[i].cash<down: return false
	else:
		s.firms[i].cash-=down
		s.firms[i].profit-=down
	h.deals[i].append({"id":id,"turn":round_for(h),"down":down,"rest":Rules.rest(id),"points":int(p.points)})
	_live(h,i)
	return true

func still_owed(h:Dictionary,i:=0) -> int:
	if h.owner!=-1: return 0
	var n:=0
	for d in h.deals[i]: n+=int(d.rest)
	return n

func cash_of(i:int) -> int:
	return maxi(0,t.money if i==0 else int(s.firms[i].cash))

## Freeze the same four budget-adjusted totals shown on the card before
## paying, moving anyone in or applying any personal or company perks.
func settle_hero(h:Dictionary) -> void:
	if h.owner!=-1: return
	var best:int=ranking(h).front()
	h.final_scores=range(4).map(func(k):return score(h,k))
	for i in 4:
		for d in unfunded(h,i):
			d.points=0
			if i==0:
				h.broken=true
				print_news("You couldn't pay the other half of a promise to %s: %s. Its points are gone."%[h.name,String(Rules.promise(d.id).name).to_lower()],true)
			d.rest=0
	if h.bids[best]<=0:
		h.owner=-2
		h.unsigned=true
		h.reason="No company offered a salary. Your %.2f points did not qualify."%h.final_scores[0]
		print_news(h.name+" leaves without an offer.",true)
		co.main.story.wire.notice("NO SIGNING   /   "+h.name,h.reason)
		return
	var bill:=still_owed(h,best)
	for d in h.deals[best]: d.rest=0
	if best==0 and bill>0: t.book(-bill,"civic","Promises to %s • other half"%h.name)
	elif best>0:
		s.firms[best].cash-=bill
		s.firms[best].profit-=bill
	hire(h,best)

## What a specialist of yours earns a day: what you signed for, whatever job they do.
func salary(h:Dictionary) -> float:
	return float(h.bids[0])

func hire(h:Dictionary,i:int) -> void:
	if h.owner!=-1: return
	if not h.has("final_scores"): h.final_scores=range(4).map(func(k):return score(h,k))
	var tally=[]
	for k in 4: tally.append("%s %.2f"%[firm(k),h.final_scores[k]])
	h.tally="  •  ".join(tally)
	var margin=float(h.final_scores[i])-float(h.final_scores[0])
	if i==0: h.reason="Signed with your company for $%d per day."%h.bids[0]
	elif h.bids[0]<=0: h.reason="No salary offered. Your %.2f points did not qualify."%h.final_scores[0]
	elif margin>0: h.reason="Lost by %.2f points."%margin
	else: h.reason="The finder won the tie." if h.by==i else "Tied on points. The standing company order decided."
	if h.get("broken",false): h.reason+=" Unpaid promises lost their points."
	h.owner=i
	h.hired=co.clock.day
	if i==0:
		if Rules.teach(t.civic,h.role): h.reason+=" Permanent benefit • "+Rules.EFFECTS[Rules.PROFESSIONS[h.role]]
		co.main.campaign.community.gain(15)
		move_in(h)
		s.cheer=s.get("cheer",[])+[h.name]
	else:
		var f:Dictionary=s.firms[i]
		if t.civic.get("charter",false):
			Rules.teach(f,h.role)
			preload("res://scripts/town/rival_workforce.gd").signing_bonus(f,h)
		f.specials=s.heroes.filter(func(candidate):return candidate.owner==i).size()
		f.shares=s.heroes.filter(func(candidate):return candidate.owner==i and not promised(candidate,"share",i).is_empty()).size()
		f.special_pay=upkeep(i)
	co.main.story.wire.notice("SIGNED   /   "+h.name,"%s • %s\n%s"%[firm(i),h.reason,h.tally])
	print_news("%s signs %s."%[firm(i),h.name],true)
	refresh()

## The banner for a specialist you've just won, as soon as you have a hand free for it.
func unlock_seeds(variety:String):
	if not t.civic.has("seed_packages"): t.civic.seed_packages={}
	if t.civic.seed_packages.has(variety): return
	t.civic.seed_packages[variety]=true
	s.cheer=s.get("cheer",[])+["seed/"+variety]
	print_news("New variety • "+variety+". Collect your free seed at the office desk.",true)

func cheer() -> void:
	var main=co.main
	if s.get("cheer",[]).is_empty() or main.story.card.is_open or main.story.sleeping or main.survivor.dead or co.world.raid.active or main.get_tree().paused: return
	var who:String=s.cheer.pop_front()
	if who.begins_with("seed/"):
		var fruit=who.trim_prefix("seed/")
		if main.standalone:
			co.note("New variety • "+fruit+" • Pick up seed at the office desk.")
			return
		var mark=main.expedition.trail.track.bind(VL.RL.CENTER+Vector2(-8.3,58.1))
		var banner=preload("res://scripts/ui/hired_banner.gd").new().setup({"name":fruit,"seed":true},0,"",mark,main.story.card.close)
		main.story.card.open(func():return {"screen":banner,"keys":banner.key})
		return
	for h in s.heroes:
		if h.name!=who or h.owner!=0: continue
		var page:Control=preload("res://scripts/ui/hired_banner.gd").new().setup(h,Rules.stars(int(h.rate)),t.JOB_NAMES[wants(h)],_assign_hero.bind(h),main.story.card.close)
		main.story.card.open(func():return {"screen":page,"keys":page.key})
		return

## "Assign to job": straight to the hiring chart, with them picked out.
func _assign_hero(h:Dictionary) -> void:
	var main=co.main
	main.story.card.close()
	main.management.panel.worker=String(h.get("uid",""))
	if main.standalone: main.campaign.open_tab("Hiring")
	elif main.management.active: main.management.panel.open("Hiring")
	else:
		main.campaign.open_book()
		main.campaign.switch_tab("Hiring")
		main.story.card.refresh()

## A specialist you sign comes to live and work in town. Their salary is paid here, not with wages.
func move_in(h:Dictionary) -> void:
	var job:=wants(h)
	var p:Dictionary=_newcomer(h.name)
	p.special=true
	p.talent=job
	p.only=job if not promised(h,"job").is_empty() else ""
	p.about="%s. %s."%[profession(h),Rules.BONUS[h.bonus]]
	for each in h.levels: t.civic.xp[p.id+each]=16*maxi(0,int(h.levels[each])-(2 if each==job else 1))
	h.uid=p.id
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
			t.arrive_with(cousin,TRADES.pick_random(),randi_range(1,5))
	co.main.campaign.community.allocate()

func _newcomer(who:String) -> Dictionary:
	var p:Dictionary=t.add_resident(who,VL.PLAZA+Vector2(t.people.size()%5-2,1))
	co.world.spawn_worker(p)
	return p

func find_village(v:Dictionary,i:int) -> void:
	if v.seen[i]: return
	var first=v.found<0
	if v.found<0: v.found=now()
	v.seen[i]=true
	if i!=0: return
	var xp=4+2*int(s.get("firsts",0)) if first else 2
	if first: s.firsts=int(s.get("firsts",0))+1
	co.main.campaign.community.gain(xp)
	if co.main.standalone:
		if v.owner==-1: draw_tasks(v)
		print_news("Scouts located "+v.name+(". Partnered with "+firm(v.owner)+"." if v.owner>0 else ". Review their request under Republic → Villages."))
		return
	preload("res://scripts/ui/postcard.gd").new().reveal(co.main,v,xp,first)
	if v.owner==-1: draw_tasks(v)
	if v.owner>0:
		var line="%s already supplies %s. Visit the flag to win local support."%[v.name,firm(v.owner)]
		co.main.story.wire.notice("EXISTING PARTNERSHIP",line)
		print_news(line,true)
	else: print_news("You found %s. Open M to review the village."%v.name)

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

# A rival's first knockout is simulated after their travel time. No instant claim during the grace period.
func relief(v:Dictionary) -> void:
	if not v.has("public_at") or now()<v.public_at+30 or v.get("claim",-1)!=-1: return
	var contenders=[1,2,3]
	contenders.shuffle()
	contenders.erase(int(v.get("failed_company",-1)))
	contenders=contenders.filter(func(j):return not Councils.at_limit(self,j))
	if contenders.is_empty():return
	var i=contenders[0]
	var strength=int(s.firms[i].get("defense",8))+(4 if protects(v,i) else 0)
	v.claim=i
	if strength+randi_range(-4,4)>=battle_size(territories(i)-1):
		settle_village(v,i)
	else: rematch(v,i)

func settle_village(v:Dictionary,best:=-1) -> void:
	if best<0:
		for i in range(1,4):
			if not Councils.at_limit(self,i) and favor(v,i)>0 and (best<0 or favor(v,i)>favor(v,best)): best=i
	if best<0: return
	if v.seen[0]: co.main.story.wire.notice("NEW PARTNERSHIP",firm(best)+" secured "+v.name+".")
	v.owner=best
	v.hired=co.clock.day
	if best==0: v.built.append_array(v.pledged)
	elif v.reserve>0: t.book(int(v.reserve),"finds","Returned village deposit")
	v.erase("contested")
	if best!=0 and int(v.get("paid",0))>0:
		if typeof(v.paid)!=TYPE_BOOL: t.book(int(v.paid),"finds","Refund from "+v.name)
		v.erase("paid")
	v.reserve=0
	v.pledged=[]
	if v.seen[0]: print_news(v.name+(" stays independent." if best<0 else " sides with "+firm(best)+"."),true)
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
	tick()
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
		var paid:=mini(maxi(0,t.money),last)
		if paid>0: t.book(-paid,"wages","Final specialist wage")
		s.back+=last-paid
	h.owner=-2
	var p:Dictionary=t.person(h.get("uid",""))
	if not p.is_empty():
		if p.state=="driving": t.cart.driver=""
		t.dismiss(p.id,true)
		p.arrives=999999
		p.task={}
		co.main.campaign.community.allocate()
		co.world.sync()
	print_news("Contract ended with "+h.name)
	refresh()

func trade_event(kind:String,info:Dictionary) -> void:
	if kind=="paid":
		if active: race.action("exports")
		s.orders+=1
		s.record=maxi(int(s.record),int(info.paid))
		s.sales+=int(info.paid)
		if active: print_news("%s pays $%d for your shipment."%[info.city,info.paid])

func raid_event(report:Dictionary) -> void:
	s.kos+=int(report.get("knocked_out",0))
	s.guard_kos=int(s.get("guard_kos",0))+int(report.get("guard_kos",0))
	var held: bool = report.get("plaza_held",report.get("knocked_out",0)>=report.get("sent",0))
	if report.get("garrison",false) and report.sent>0 and held: s.garrisons=int(s.get("garrisons",0))+1
	if report.get("sent",0)>0 and held:
		s.defended=int(s.get("defended",0))+1
		if not report.get("local",{}).values().any(func(site):return site.get("held",0)>0):
			s.clean_defenses=int(s.get("clean_defenses",0))+1


func lab_speed() -> int:
	return research_points()

## Research points each morning: one for each level of everyone working as a botanist.
func research_points() -> int:
	return Lab.per_day(t)

## A rival's research specialists count by level too (recruiting.gd `expert`).
func rival_botany(i:int) -> int:
	var n:=0
	for h in s.heroes:
		if h.owner==i and h.role in ["Botanist","Scientist"]: n+=Rules.expert(int(h.rate))
	return n

## Grow a variety you have bred. Gros Michel is the plain crate.
func grow_variety(name:String) -> void:
	if not Lab.known(s,name): return
	s.strain="" if name=="Gros Michel" else name
	refresh()

func morning(day:int) -> void:
	if not active: return
	race.morning(day)
	var bred:=""
	if t.civic.get("charter",false):
		bred=Lab.charter_day(t,s,day)
	else:
		var pts=research_points()
		var base=3*t.perk("lab")
		for p in t.with_job("botanist"): base+=t.level(p,"botanist")
		t.civic.lab_fraction=fposmod(float(t.civic.get("lab_fraction",0))+base*(t.productivity()+15*int(t.learned(26)))/100.,1.)
		bred=Lab.advance(s,pts)
	if bred!="":
		unlock_seeds(bred)
		race.discovered(bred,0,day)
	race.trade_day(day)
	partner_day(day)
	Councils.day(self,day)
	for h in s.heroes:   # what the arrows on the Specialists page compare with
		if open(h) and int(h.bids[0])>0: h.was=standing(h)
	var unseen:Array=[]
	for post in POSTS.size():
		var visitor:=at_post(post)
		if not visitor.is_empty(): unseen.append(post)
	if not unseen.is_empty() and day>int(s.start)/DAY+1:
		var post=int(unseen[day%unseen.size()])
		race.send_scout(post_key(post),1+day%3,day*DAY+960,at_post(post).name)
	print_news("Morning edition • %d specialists choosing. Cash $%d, specialist and village wages $%d/day."%[s.heroes.filter(open).size(),t.money,upkeep()])
	refresh()

## The rivals follow your rules: three pitches a day, best subjects first, half of every promise
## now and half when they sign. Each has a kind of specialist it wants most.
const WANTED=[[],["Mercenary","Architect","Engineer"],["Botanist","Scientist","Negotiator"],["Recruiter","Chef","Doctor"]]
func rival_turn(h:Dictionary,only:=0) -> void:
	var turn:=round_for(h)
	if only==0: h.updated=turn
	var ahead:bool=int(h.bids[0])>0 and standing(h)==0
	for i in range(1,4):
		if only!=0 and i!=only: continue
		if int(h.ai[i])>=turn: continue
		h.ai[i]=turn
		var f:Dictionary=s.firms[i]
		var roll:=absi(hash("%s/%d/%d"%[h.name,i,turn]))
		var focus:bool=h.role in WANTED[i]
		if (roll%5==0 and not focus) or f.cash<upkeep(i)+25: continue   # busy elsewhere today
		var pay:=mini(int(f.cash)/6,mini(20,5+i+int(f.get("score",0)/2)+Rules.expert(h.rate)/2+int(focus)))
		if pay>=least(h): h.bids[i]=maxi(int(h.bids[i]),pay)
		var topics:=range(Rules.TOPICS.size()).filter(func(k):return pitched(h,k,i).is_empty())
		topics.sort_custom(func(a,b):return grade(i,a)>grade(i,b) if grade(i,a)!=grade(i,b) else a<b)
		for k in topics: pitch(h,k,i)
		# One promise each, another for the kind they're after, another once they've been here a fortnight.
		# Keep enough working capital to grow the first fleet. A free
		# commitment can still make a focused opening offer competitive.
		var reserve=9000 if t.civic.get("charter",false) and f.get("boats",1)<2 else 3000
		if f.cash<3000+upkeep(i): continue
		if h.deals[i].size()>=1+int(focus)+int(now()-int(s.start)>=14*DAY): continue
		var order:=["share","statue","house"] if focus else ["statue","band","job"]
		for id in order:
			if promised(h,id,i).is_empty() and (Rules.down(id)==0 or Rules.down(id)*2+reserve<=int(f.cash)):
				promise(h,id,i)
				break
	if ahead and standing(h)>0:
		co.main.story.wire.notice("OUTBID","A rival passed you for "+h.name+". Open K to respond.")
		print_news("You're no longer first with %s. Pitch or promise in K."%h.name,true)

func tick() -> void:
	if not active or last_tick==now(): return
	last_tick=now()
	if t.civic.get("charter",false): preload("res://scripts/town/rival_ledger.gd").settle_all(t)
	else: race.tenders()
	race.patrols()
	race.tick()
	for k in POSTS.size():   # walking past an outpost uncovers it on the map
		if not visited(k) and co.near(place(post_key(k)),25.): s.visited=s.get("visited",[])+[k]
	for h in s.heroes:
		if h.owner==0 and not h.has("uid"): move_in(h)   # signed under the old rules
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
		elif h.get("updated",-1)!=round_for(h):
			var start=maxi(int(h.found),int(now()/DAY)*DAY)
			var span=mini(960,DAY-start%DAY)
			for rival in range(1,4):
				if now()>start and now()-start>=span*rival/4.: rival_turn(h,rival)
			if now()-start>=span*.75: h.updated=round_for(h)
	if co.main.standalone:
		missions.advance(self)
		for v in s.villages:
			if v.has("vote"): Councils.settle(self,v)
		cheer()
		return
	_village_fights()
	missions.advance(self)
	check_requests()
	field_tasks()
	for v in s.villages:   # saves from when people moved in one by one as you chose them
		if v.has("picks") and v.picks.any(func(p):return p.get("home",false)): welcome(v)
	cheer()
	for k in s.villages.size():
		var v:Dictionary=s.villages[k]
		if not v.seen[0] and co.near(place(3+k),14.): find_village(v,0)
		if v.has("vote"): Councils.settle(self,v)
		if v.owner!=-1: continue
		# The mine has its own rescue race. Other charter visits are dated assignments.
		if t.civic.get("charter",false) and not v.has("mine"): continue
		if v.get("paid",false): continue
		elif v.found>=0 and not _fights.has(k):
			var leader:=-1
			for i in range(1,4):
				if not Councils.at_limit(self,i) and favor(v,i)>=WIN_FAVOR and (leader<0 or favor(v,i)>favor(v,leader)): leader=i
			if leader>=0 and (not v.has("mine") or mine.rival_rescue(v,leader)):
				if v.get("entry","")=="military" and not v.has("mine") and int(s.firms[leader].get("defense",8))+randi_range(-4,4)<battle_size(territories(leader)-1):
					rematch(v,leader)
				else: settle_village(v,leader)
				continue
		for i in range(1,4):
			# Imperial scouts favor expansion, while the other firms get a head start in their regions.
			var first=int(v.lead)
			var arrival=int(s.start)+(k+1+k/4+(i-first+3)%3)*DAY
			if i==first and not v.seen[0] and not v.seen[i] and now()>=arrival-480 and now()<arrival:
				race.send_scout(3+k,i,arrival)
			if now()>=arrival: find_village(v,i)
			if not v.seen[i] or v.ai_day[i]==round_for(v): continue
			v.ai_day[i]=round_for(v)
			var f:Dictionary=s.firms[i]
			if f.cash<10: continue
			if territories(i)>5 and (round_for(v)%2==1 or f.cash<500): continue
			# Rivals push a little harder every day: better wages, repairs, then guards.
			v.bids[i]=mini(8,3+(i+k)%3+round_for(v))
			if f.cash>80+upkeep(i) and v.aid[i]<70:
				f.cash-=10
				f.profit-=10
				v.aid[i]+=10 if i==first else 7
				if int(v.aid[i]) in [20,40,21,42]: f.tasks+=1
			if round_for(v)>=3:
				if not v.has("protect"): v.protect=[false,false,false,false]
				v.protect[i]=true

func barrier() -> String:
	return race.barrier()

func liberate() -> void:
	race.launch(0)

func bearing(delta:Vector2)->String:
	return ["East","Southeast","South","Southwest","West","Northwest","North","Northeast"][posmod(roundi(delta.angle()*4./PI),8)]

func place(k:int) -> Vector2:
	if k==5:return Road.CENTER+Road.LEADER
	if k==0:return Road.trail(SOUTH_BEND_Z)+Vector2(4.5,0)
	if not co.s.has("expanded_map"):
		var legacy:Dictionary=co.s.get("spots",{})
		for j in range(10,13):
			if legacy.has(str(j)):
				legacy[str(j+13)]=legacy[str(j)]
				legacy.erase(str(j))
		co.s.expanded_map=true
	if not co.s.get("spots",{}).has(str(k)): _place_island()
	var xy=co.s.spots[str(k)]
	return Vector2(xy[0],xy[1])

# Build the whole set before a camp, sign or scout queries a single flag.
func _place_island():
	var spots:Dictionary=co.s.get("spots",{})
	if not spots.is_empty() and not spots.has("6"):
		# Tres Palmas used the old highway position without a saved coordinate.
		var old=Road.trail(LEGACY_TRES_PALMAS_Z)+Vector2(4.5,0)
		spots["6"]=[old.x,old.y]
	var occupied:Array=[place(0),place(5),Road.branch(0,Road.FORKS.min())+Vector2(0,-11)]
	occupied.append_array(co.main.world.terrain.Sites.ORIGINS)
	for xy in spots.values():occupied.append(Vector2(xy[0],xy[1]))
	var camps=t.civic.get("camps",[])
	if not co.s.has("story_sites"):co.s.story_sites={}
	for k in STORY_ANCHORS:
		if spots.has(str(k)):continue
		var options=STORY_ANCHORS[k]
		var order=range(options.size())
		order.shuffle()
		var choice=order[0]
		for j in order:
			var pos=options[j]
			if occupied.any(func(other):return other.distance_to(pos)<145.):continue
			if camps.any(func(b):return pos.distance_to(Vector2(b.x,b.z))<55.):continue
			choice=j
			break
		var at=options[choice]
		co.s.story_sites[str(k)]=choice
		spots[str(k)]=[at.x,at.y]
		occupied.append(at)
	for k in OFF_ROAD:
		if spots.has(str(k)):continue
		var at=_site_near(OFF_ROAD[k],occupied,camps,post_index(k)>=0)
		spots[str(k)]=[at.x,at.y]
		occupied.append(at)
	co.s.spots=spots

func _site_near(anchor:Vector2,occupied:Array,camps:Array,booth:bool)->Vector2:
	var land=co.main.world.terrain
	var origin=anchor+Vector2.from_angle(TAU*randf())*randf_range(4.,36.)
	var turn=TAU*randf()
	var best=Vector2.INF
	var score=INF
	for n in 1600:
		# Golden angle spiral. Widen the footprint only if the anchor is steep.
		var p=origin+Vector2.from_angle(turn+n*2.399963)*sqrt(float(n))*8.
		if not land.REGION.grow(-72.).has_point(p) or land.Sites.reserved(p,36.):continue
		if p.distance_to(VL.RL.CENTER)<190 or p.distance_to(Vector2(142,62))<124:continue
		var spacing=230. if n<400 else (195. if n<1000 else 160.)
		if occupied.any(func(other):return other.distance_squared_to(p)<spacing*spacing):continue
		if camps.any(func(b):return p.distance_squared_to(Vector2(b.x,b.z))<55.*55.):continue
		if t.civic.get("trails",[]).any(func(q):return p.distance_squared_to(Vector2(q.x,q.z))<42.*42.):continue
		var verge=minf(Road.paths(p),Road.track(p))
		if verge<9.:continue
		if land.near_water(p.x,p.y,10. if booth else 18.) or land.water_depth(p.x,p.y)>.05 or land.obstructed(p,3.6):continue
		var h=land.ground_height(p.x,p.y)
		var spread=0.
		for offset in [Vector2(9,0),Vector2(-9,0),Vector2(0,9),Vector2(0,-9)]:
			var xy=p+offset
			spread=maxf(spread,absf(land.ground_height(xy.x,xy.y)-h))
		if spread>2.:continue
		# Favor a visible turnoff on the road, while allowing remote coves.
		var cost=spread+minf(verge,90.)*(.022 if booth else .012)
		if cost<score:
			best=p
			score=cost
		if score<.72 or (n>75 and score<2.4):break
	if best.is_finite():return best
	push_warning("No clear ground around "+str(anchor))
	return anchor

## Has the player been to specialist outpost k? The map keeps it under cloud until then.
func visited(k:int) -> bool:
	return k in s.get("visited",[]).map(func(x):return int(x))

func at_post(k:int) -> Dictionary:
	var stride:=int(s.get("post_count",6))
	if k>=stride:return {}
	for i in range(k,s.heroes.size(),stride):
		if int(s.heroes[i].found)/DAY==co.clock.day: return {}
		if s.heroes[i].found<0: return s.heroes[i]
	return {}

# Place houses around the flag without narrowing a wagon road.
func house_site(wanted:Vector2,flag:Vector2,others:Array) -> Vector2:
	var land=co.main.world.terrain
	for radius in [0.,3.,6.,9.,12.]:
		for step in (1 if radius==0 else 12):
			var p=wanted+Vector2.from_angle(TAU*step/12.)*radius
			if Road.paths(p)<5.8 or Road.track(p)<5.8 or p.distance_to(flag)<5.5: continue
			if others.any(func(q):return p.distance_to(q)<6.2): continue
			if land.near_water(p.x,p.y,3.) or land.water_depth(p.x,p.y)>.05 or land.obstructed(p,3.): continue
			var h=land.ground_height(p.x,p.y)
			if absf(land.ground_height(p.x-2.3,p.y)-h)>.56 or absf(land.ground_height(p.x+2.3,p.y)-h)>.56:continue
			if absf(land.ground_height(p.x,p.y-2.3)-h)>.56 or absf(land.ground_height(p.x,p.y+2.3)-h)>.56:continue
			return p
	return Vector2.INF

const Square=preload("res://scripts/town/council_square.gd")

var _square_lots := {}
var _squares_visible := false

func build_world(only:=-1) -> void:
	_square_lots.clear()
	for k in POSTS.size()+VILLAGES.size():
		if only>=0 and k!=only: continue
		var at:=place(k)
		var n:Node3D=co.scene.node(co.scene.point(at))
		markers.append(n)
		var side:=1. if k%2==0 else -1.
		if k!=5: # Doña Luz already stands at the San Plátano flag.
			var host:=preload("res://scripts/town/bystander.gd").new()
			n.add_child(host)
			if only>=0:
				host.setup("","elder","ffd049",Vector3.ZERO,0.,co.main.survivor,1.)
				var portrait=preload("res://scripts/estate/elder_portrait.gd").elder(k-3)
				host.rig.fabric.set_instance_shader_parameter("livery",portrait.livery)
				preload("res://scripts/anim/cast_details.gd").dress(host.rig.sk,portrait,host.rig)
			else:
				host.setup("",["villager_a","villager_b","villager_c"][k%3],"ffd049",Vector3.ZERO,-side*1.2,co.main.survivor)
		Art._tube(n,.07,.05,3.3,"764531",Vector3(side,1.65,0))
		Art._box(n,Vector3(1.1,.7,.05),"ffbe27",Vector3(1.55*side,2.85,0))
		labels.append(co.scene.words(n,"",3.8,46.))
		if post_index(k)>=0:
			var booth=co.scene.village._place("stall_a" if k%2 else "stall_b",co.scene.point(at+Vector2(0,-2.2)),0.,100.,.85)
			booth.reparent(n,true)
			var light=co.scene.village._place("lamp",co.scene.point(at+Vector2(-2.,.8)),0.,90.)
			light.reparent(n,true)
		else:
			var lots=[]
			var beds := {}
			var offsets=[] if k==5 else ([-12.,-5.,5.,12.] if k>=7 or only>=0 else [-6.,6.])
			for offset in offsets:
				var pos:Vector2=at+Square.plot(k,side,offsets.find(offset))
				# Piedra Alta opens south. Leave the train apron and ramp to the
				# headframe accessible and keep the cottages off the rock face.
				if k==7:
					pos=at+{-12.:Vector2(-13,0),-5.:Vector2(-13,8),5.:Vector2(-5,11),12.:Vector2(3,12)}[offset]
					pos=house_site(pos,at,lots+[at+Vector2(10,2)])
				else:pos=house_site(pos,at,lots)
				if not pos.is_finite():continue
				lots.append(pos)
				var hut:Node3D=co.scene.village._place("hut_a" if offset<0 else "hut_b",co.scene.point(pos),atan2(at.x-pos.x,at.y-pos.y),130.,.88)
				hut.set_instance_shader_parameter("tint",Color(["f7ac66","62c3ab","ffffee","ffa992","9dbada","b7da74","f8c43a"][ (k-3)%7]))
				co.scene.village._solid(hut,Vector3(0,1.6,-.45),Vector3(4.9,3.2,4.2))
				huts.append(hut.get_node("Solid"))
				hut.reparent(n,true)
				Square.garden(hut,co.scene,k,lots.size()-1,offset<0,beds)
			Square.plant_beds(n,co.scene.land,beds)
			if k!=5:
				_square_lots[at]=lots
				Square.Detail.new().standard(n,side,Color(Square.DYES[k%Square.DYES.size()]),k)
			Square.dress(n,at,lots,co.scene,k)
			if k>7 or (only>=0 and k!=5):
				var details=[["cart","lamp","bench"],["bench","pot","stall_b"],["stall_a","pot","pot"]][posmod(k-7,3)]
				for j in details.size():
					var offset=Vector2(-side*4.5,(j-1)*6.)
					var site=at+offset
					if Road.paths(site)<3.4 or lots.any(func(lot):return lot.distance_to(site)<4.): continue
					var prop=co.scene.village._place(details[j],co.scene.point(site),side*PI*.5,100.)
					prop.reparent(n,true)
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
	_squares_visible = false

func refresh() -> void:
	Councils.sync(self)
	var buffs:={}
	# Partner production and revenue sharing pause during local trouble.
	t.civic.partners=s.villages.filter(func(v):return v.owner==0 and v.get("trouble","")=="").size() if active else 0
	# The 3% starts once you've agreed to it and their people have come.
	t.civic.sharing=s.villages.filter(func(v):return v.owner==0 and v.get("trouble","")=="" and not v.has("picks")).size() if active else 0
	t.civic.benefits=benefits(0) if active else []
	if t.civic.get("bay","") in ["home","race"]:
		t.civic.partners+=1
		t.civic.sharing+=1
	co.main.survivor.set_meta("fast_mount",t.perk("transport")==1)
	t.civic.varieties=Lab.state(s).known.duplicate()
	t.civic.erase("supply")
	t.civic.shares=s.heroes.filter(func(h):return h.owner==0 and not gone(h) and not promised(h,"share").is_empty()).size() if active else 0
	if active:
		for role in ROLES: buffs[role]=count_role(role)
	t.civic["specialists"]=buffs
	t._assign_dirty=true
	if co.main.standalone:
		if active and posts.places.is_empty(): posts.reset(self)
		if active and co.main.estate.visits.index>=0:
			draw_works()
			field_tasks()
		return
	if active and not markers.is_empty() and _works_drawn==-1:
		for k in markers.size():
			if markers[k].position.distance_to(co.scene.point(place(k)))<.1:continue
			for marker in markers:
				marker.get_parent().remove_child(marker)
				marker.queue_free()
			markers.clear()
			labels.clear()
			huts.clear()
			displays.clear()
			break
	if active and markers.is_empty(): build_world()
	# Loading a pre-league save hides both the markers and their ground paint.
	if active != _squares_visible:
		Square.approaches(co.scene.land,_square_lots if active else {})
		_squares_visible = active
	if active and posts.places.is_empty(): posts.reset(self)
	if active: draw_works()
	if active and co.scene.signboard: co.scene.signboard.text="SAN PLÁTANO   /   "+(firm(s.villages[2].owner) if s.villages[2].owner>=0 else "Visit the gold flag")
	for solid in huts: solid.collision_layer=1 if active else 0
	for k in markers.size():
		markers[k].visible=active
		if not active: continue
		if post_index(k)>=0:
			var h:=at_post(post_index(k))
			markers[k].visible=not h.is_empty()
			labels[k].text=POSTS[post_index(k)]+"  •  E to meet "+(profession(h) if h else "")
		else:
			var v:Dictionary=s.villages[k-3]
			labels[k].text=v.name+"   •   "+(firm(v.owner) if v.owner>=0 else ("Marisol Vega  E" if v.has("mine") else "Village  E"))
			for j in 3: displays[k-3][j].visible=j in v.built
			delegates.flag(markers[k],k,v.owner)

func interact(k:int) -> void:
	if not active or not co.near(place(k),6.): return
	if post_index(k)>=0:
		var index:=post_index(k)
		if not visited(index): s.visited=s.get("visited",[])+[index]
		var h:=at_post(index)
		if not h.is_empty(): ui.show("Meet",s.heroes.find(h))
	else:
		find_village(s.villages[k-3],0)
		ui.show("Council",k-3)

func meet_luz() -> void:
	if active:
		interact(5)
		return
	co.main.day.stop_waiting()
	co.card.open(func():
		var next="Help Doña Remedios at the plaza, then follow the beach east to Bahía Bonita."
		if co.main.campaign.bay.busy():
			next=co.main.campaign.bay.step()[2]
		elif t.civic.get("bay","")=="home":
			next="Build the fishing crew’s cottage on the marked plot at home, then return to San Plátano."
		return {"title":"San Plátano","who":"DOÑA LUZ   /   COUNCIL CHAIR","text":"“The general promises us a good price every season. We’re still waiting for last season’s money. Protect the fishing folk and build their crew a cottage. Then come back and we’ll talk terms.”","items":[{"say":next}],"close":"Back to the village"})

func interactions(add:Callable) -> void:
	if co.main.standalone: return
	add.call("luz","Talk to Doña Luz • San Plátano council",place(5)-VL.RL.CENTER,4.6,0.,meet_luz,-2.)
	if not active: return
	posts.interactions(add)
	delegates.interactions(add)
	mine.surface_actions(add)
	for k in POSTS.size()+VILLAGES.size():
		if post_index(k)<0:
			for q in s.villages[k-3].get("tasks",[]):
				var key=str(k-3)+":"+q.key
				if props.has(key) and q.key in ["mule","medicine"]:
					var pos=props[key].position
					add.call(key,"Recover "+q.key,Vector2(pos.x,pos.z)-VL.RL.CENTER,3.,.6,found.bind(q))
				if props.has(key) and BUILDS.has(q.key) and not q.done:
					var pos=props[key].position
					add.call(key,"%s   (%s)"%[REQUESTS[q.key],cost_text(BUILDS[q.key].cost)],Vector2(pos.x,pos.z)-VL.RL.CENTER,7.,0.,start_job.bind(k-3,q))
		if k==5 or not markers[k].visible: continue
		add.call("league"+str(k),"Meet a specialist" if post_index(k)>=0 else ("Talk to Marisol Vega" if k==7 and s.villages[4].has("mine") else "Visit "+VILLAGES[k-3]),place(k)-VL.RL.CENTER,4.6,0.,interact.bind(k),-2.)


const REQUESTS={
	"plant":"Plant three banana trees at the village","camp":"Clear the nearby army camp",
	"bandits":"Clear the banana thieves","beds":"Build a furnished three-bed house","turret":"Build a turret",
	"rescue":"Free a prisoner at the checkpoint","jaguar":"Hunt the goat thief","blight":"Blight relief • 3 crates",
	"medicine":"Smuggle medicine","wedding":"Wedding feast • 2 crates","pump":"Repair the pump",
	"bell":"Repair the bell tower","mule":"Find the mayor’s mule","statue":"Recover the saint’s statue",
	"jobs":"Hire two local farmers","fiesta":"Fiesta shooting contest"}
## Requests you carry out in build mode, at a yellow marker near the village flag. `cost` is for one
## piece (15-25 materials for the whole job). Repairs snap onto the broken thing.
const BUILDS={
	"beds":{"piece":"cottage","name":"Three-bed house","count":1,"cost":{"wood":20,"scrap_metal":5,"cloth":8,"stone":2}},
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
	# Preserve existing agreements, promises and missions on load.
	for idx in STORIES:
		var story=s.villages[idx]
		if not story.has("gift"):
			story.gift=STORIES[idx][0]
			story.bonus=STORIES[idx][1]
			if idx==7:story.entry="service"
			if idx==8:story.entry="military"
	if not co.main.standalone: mine.prepare(s.villages[4])
	var gifts=GIFTS.keys()
	for v in s.villages: gifts.erase(v.get("gift",""))
	gifts.shuffle()
	for v in s.villages:
		if not v.has("gift"): v.gift=gifts.pop_back()
		if not v.seen[0] and v.owner==-1 and not v.has("tasks") and not STORIES.has(s.villages.find(v)):
			v.short_entry=true
		if not v.has("lead"): v.lead=1+(s.villages.find(v)+int(s.get("rotation",0)))%3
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
		if co.main.standalone and v.owner==-1 and v.seen[0] and not v.get("tasks",[]):
			draw_tasks(v)
		if v.owner==-1 and v.seen[0] and not v.has("tasks"):
			if v.get("paid",false): v.tasks=[]
			else: draw_tasks(v)
		for id in v.get("residents",[]):
			if v.get("returned",false) and not t.person(id).is_empty() and not co.front.state.held.has(id): co.front.status("port",t.person(id),"returned")

func request_type(v) -> String:
	if co.main.standalone:
		var jobs=["blight","turret","plant","pump","wedding","bell","beds"]
		return jobs[s.villages.find(v)%jobs.size()]
	var options=["beds","plant","camp","turret","plant","camp","pump","bell"]
	return options[posmod(s.villages.find(v)+int(s.get("rotation",0)),options.size())]

func draw_tasks(v):
	if co.main.standalone:
		# No off-site hunts or open-world errands. Finish the request here.
		v.tasks=[{"key":request_type(v),"done":false}]
		return
	if v.has("mine"):
		v.tasks=[]
		return
	Councils.initialize(self,v)
	var pool=[request_type(v)]
	v.tasks=[]
	for key in pool:
		var q={"key":key,"done":false}
		v.tasks.append(q)
		if key in ["bandits","rescue","statue","camp"]:
			var ex=co.main.expedition
			var kind="Bandits" if key=="bandits" else "Army"
			var flag:=place(s.villages.find(v)+3)
			var i:=-1
			var best:=INF
			for j in ex.camps.size():
				var camp=ex.camps[j]
				if camp.clear or camp.kind!=kind: continue
				var distance:=flag.distance_to(ex.at(camp))
				if camp.get("marked",false): distance+=1500.
				if distance<best:
					i=j
					best=distance
			if i<0: i=ex.target(kind)
			if i>=0:
				q.camp=i
				ex.camps[i].marked=true
			else: q.key="pump"

func completed(v):
	return v.get("tasks",[]).filter(func(q):return q.done).size()

var notices:Array=[]

func tracking(v,q) -> bool:
	return not q.done and v.owner==-1 and s.get("tracked_village","")==v.name and s.get("tracked_request","")==q.key

func toggle_tracking(v,q) -> void:
	if tracking(v,q):
		s.erase("tracked_village")
		s.erase("tracked_request")
	elif open(v) and not q.done and v.seen[0]:
		s.tracked_village=v.name
		s.tracked_request=q.key

func donation_stock() -> Array:
	var stock:Array=t.crates_at("store")+t.crates_at("ship")
	return stock.filter(func(c):return not t.trade.rotten(c))

func donation_size(q) -> int:
	return 3 if q.key in ["blight","plant"] else 2

func needs(v,q):
	if q.key=="plant": return "Plant three fresh crates beside the flag • %d available"%donation_stock().size()
	if q.key in ["wedding","blight"]:
		var available:=donation_stock().size()
		return "%d available • Storehouse first, then dock. Reduces export stock."%available if available>=donation_size(q) else "Need %d more fresh crates in storage or at the dock."%(donation_size(q)-available)
	if q.key=="jobs": return "Bring two farmers onto your payroll."
	if q.has("camp") and not co.main.expedition.camps[int(q.camp)].clear: return "Clear the camp. Track to mark the search area on M."
	if BUILDS.has(q.key):
		var job:Dictionary=BUILDS[q.key]
		var left:int=int(job.count)-int(q.get("placed",0))
		return "E or B at the yellow marker by the flag   •   %s%s"%[cost_text(job.cost),"  each, %d to go"%left if int(job.count)>1 else ""]
	if q.key in ["fiesta","jaguar","mule","medicine"] and not q.get("found",false):
		return {"fiesta":"Shoot the striped target 3 times in 15 seconds.","jaguar":"Shoot the spotted cat east of the flag.","mule":"Track the runaway mule on M. Press E beside it.","medicine":"Track the guarded medicine on M. Press E at the case."}[q.key]
	return ""

func check_requests():
	if not active: return
	for v in s.villages:
		if v.owner!=-1 or not v.seen[0]: continue
		for q in v.get("tasks",[]):
			if not q.done and (q.has("camp") or q.get("found",false)):
				finish_task(v,q,false)

func finish_task(v,q,skip):
	if q.done or not open(v) or not v.seen[0]: return
	if skip: return
	elif co.main.standalone and (co.main.estate.visits.index!=s.villages.find(v) or v.owner!=-1): return
	elif q.key=="plant":
		if not co.near(place(3+s.villages.find(v)),14.): return
		var seeds:=donation_stock()
		if seeds.size()<3: return
		for j in 3: t._move(seeds[j],"seed")
		if v.has("site") and t.civic.estates.has(v.site):
			t.civic.estates[v.site].trees+=3
		else: v.planted=3
	elif q.key in ["wedding","blight"]:
		var stock:=donation_stock()
		var needed:=donation_size(q)
		if stock.size()<needed: return
		for j in needed: t._move(stock[j],"donated")
	elif q.key=="jobs":
		for i in 2:
			var p=arrive(v,i+6)
			t.hire(p.id,"farmer")
	elif BUILDS.has(q.key):
		if q.get("placed",0)<BUILDS[q.key].count: return
	elif q.has("camp"):
		if not co.main.expedition.camps[int(q.camp)].clear: return
	elif not q.get("found",false): return
	if tracking(v,q): toggle_tracking(v,q)
	q.skipped=skip
	q.done=true
	var message="%s • %s %s • %d/%d completed"%[v.name,REQUESTS[q.key],"skipped" if skip else "complete",completed(v),v.tasks.size()]
	print_news(message)
	notices.append({"village":s.villages.find(v),"message":message,"left":7.})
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
	if co.main.standalone:
		var k=co.main.estate.visits.index
		if k<0: return {}
		for q in s.villages[k].get("tasks",[]):
			if s.villages[k].owner==-1 and BUILDS.has(q.key) and not q.done and co.near(job_site(k,q),8.):
				return build_job(k,q)
		return defense_job(k)
	for k in s.villages.size():
		var v:Dictionary=s.villages[k]
		if v.owner!=-1 or not v.seen[0]: continue
		for q in v.get("tasks",[]):
			if BUILDS.has(q.key) and not q.done and q.has("at") and co.near(Vector2(q.at[0],q.at[1]),8. if not BUILDS[q.key].get("repair",false) else 5.): return build_job(k,q)
		if co.near(place(3+k),DEFENSE_RING+6.): return defense_job(k)
	return {}

# ---------------------------------------------------------------- defending a village

const DEFENSE_RING:=26.
const VILLAGE_TURRETS:=2     # the villagers have hands for two of them
const DEFENSES:=["barricade","metal_wall","stone_wall","guard_tower","hand_peel"]
const Bananas=preload("res://scripts/fx/banana_fx.gd")
const Fx=preload("res://scripts/fx/fx.gd")
const Sfx=preload("res://scripts/fx/sfx.gd")
var _turrets:Array=[]        # {node, head, k, cool, burst}: village turrets, worked by the villagers

## Anything you like around the flag, from the moment you find the village until it's yours.
func defense_job(k:int) -> Dictionary:
	var defs:=[]
	for id in DEFENSES:
		var def:Dictionary=Catalog.get_def(id).duplicate(true)
		def.merge({"price":0,"parts":{},"row":2},true)
		if id=="hand_peel": def.merge({"name":"Village turret","benefit":"Use with E. Load six bananas with R."},true)
		defs.append(def)
	return {"defs":defs,"at":co.scene.point(place(3+k)),"ring":DEFENSE_RING,"repair":false,"left":9999,
		"done":defense_placed.bind(k),"remove":remove_work,"limit":func(_def):return ""}

func start_defenses(k:int) -> void:
	ui.close()
	co.main.build_mode.start_job(defense_job(k))

func defense_placed(xform:Transform3D,id:String,k:int) -> void:
	var v:Dictionary=s.villages[k]
	if not v.has("works"): v.works=[]
	v.works.append({"piece":id,"x":xform.origin.x,"z":xform.origin.z,"turn":xform.basis.get_euler().y,"mine":true})
	refresh()

## R in build mode: take one of your defenses down again. What the village asked for stays up.
func remove_work(row:Dictionary) -> void:
	if not row.get("mine",false):
		co.main.hud.toast("That one belongs to the village")
		return
	for v in s.villages:
		if (v.owner==-1 or (co.main.standalone and co.main.estate.visits.index==s.villages.find(v))) and v.get("works",[]).has(row):
			v.works.erase(row)
			var cost:Dictionary=Catalog.get_def(String(row.piece)).cost
			t.stock.refund(cost)
			co.main.hud.toast("Taken down   •   +"+cost_text(cost))
			refresh()
			return

## The villagers' turrets open fire on troops they can see.
func _physics_process(dt:float) -> void:
	if _fights.is_empty() or _turrets.is_empty(): return
	for gun in _turrets:
		if not is_instance_valid(gun.node) or gun.node.rounds<=0 or co.main.campaign.turrets.gun==gun.node: continue
		gun.cool-=dt
		if gun.cool>0. or not is_instance_valid(gun.node): continue
		var from:Vector3=gun.head.global_position
		var best:Node3D=null
		for a in defending(gun.k):
			var d:float=from.distance_to(a.global_position)
			if d>42. or (best and d>from.distance_to(best.global_position)): continue
			var sight:=PhysicsRayQueryParameters3D.create(from+Vector3.UP*.5,a.aim_point(),1,[gun.solid])
			if gun.node.get_world_3d().direct_space_state.intersect_ray(sight).is_empty(): best=a
		if best==null:
			gun.cool=.4
			continue
		var to:Vector3=best.aim_point()
		gun.head.global_rotation.y=atan2(from.x-to.x,from.z-to.z)
		var hit:bool=randf()<.4
		if not hit: to+=Vector3(randf_range(-1,1),randf_range(0,1),randf_range(-1,1))
		var dir:=(to-from).normalized()
		gun.node.rounds-=1
		gun.node.get_meta("work").rounds=gun.node.rounds
		Bananas.shot(gun.node,from+dir,to,Callable(),1.2)
		Fx.burst(gun.node,"muzzle_revolver",from+dir,dir)
		Sfx.play(gun.node,"shot",from,-6.,.12,220.)
		if hit: best.take_damage(12.,to,-dir,{"source":gun.node,"kind":"bullet"})
		gun.burst=(gun.burst+1)%6
		gun.cool=.16 if gun.burst>0 else 1.8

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
		finish_task(v,q,false)
	else: refresh()

## Put up everything you've built in the villages, solid enough to take cover behind.
func draw_works() -> void:
	var rows:=[]
	var homes:=[]
	for k in s.villages.size():
		if co.main.standalone and k!=co.main.estate.visits.index: continue
		for row in s.villages[k].get("works",[]):
			rows.append(row)
			homes.append(k)
	var look:=hash(rows.map(func(w):return [w.piece,w.x,w.z,w.turn]))
	if _works_drawn==look: return
	_works_drawn=look
	for n in _works:
		if is_instance_valid(n): n.queue_free()
	_works.clear()
	_turrets.clear()
	for i in rows.size():
		var row:Dictionary=rows[i]
		var def:Dictionary=Catalog.get_def(String(row.piece))
		if def.is_empty(): continue
		var n:Node3D=co.scene.node(co.scene.point(Vector2(row.x,row.z)))
		n.rotation.y=float(row.turn)
		if row.piece=="hand_peel":
			var mount=preload("res://scripts/build/buildable.gd").new()
			n.add_child(mount)
			mount.setup(def)
			mount.key="v%d:%d"%[homes[i],i]
			mount.rounds=int(row.get("rounds",30))
			mount.set_meta("work",row)
			mount.add_to_group("village_guns")
			_turrets.append({"node":mount,"head":mount.head,"solid":mount.get_rid(),"k":homes[i],"cool":0.,"burst":0})
			_works.append(n)
			continue
		Catalog.build_meshes(n,def)
		if row.piece=="cottage":
			for bed_x in [-1.4,0.,1.4]:
				var bed=Node3D.new()
				n.add_child(bed)
				bed.position=Vector3(bed_x,.09,-.65)
				Catalog.build_meshes(bed,Catalog.get_def("bed"))
		var solid:=StaticBody3D.new()
		solid.set_meta("work",row)
		n.add_child(solid)
		if String(def.shape)=="tower":   # where you climb it, as in buildable.gd
			var ladder:=Marker3D.new()
			ladder.position=Vector3(0,0,1.03)
			ladder.set_meta("top",3.13)
			n.add_child(ladder)
			ladder.add_to_group("ladders")
		for box in Catalog.boxes_for(String(def.shape)):
			if box.size()>3 and not box[3]: continue   # only for show (ladder rungs)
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
	var who=called if called!="" else ["Inés","Félix","Carla","Raúl","Maria","Pedro","Sara","Julio","Juana"][i%9]+" "+["Sol","Mar","Reyes","Cruz","Peña","Ríos","Oro"][s.villages.find(v)%7]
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
	v.seats=mini(5 if v.has("mine") else 7,3+int(v.rank))
	v.picks=volunteers(v)
	print_news("%s has joined your supply network. E at their flag (or M) to choose up to %d new citizens."%[v.name,v.seats],true)

const VOLUNTEERS=["Adela","Bruno","Celia","Dario","Elvira","Fermín","Gloria","Héctor","Ivette","Joaquín","Katia","Luis"]
const TRADES=["farmer","shipper","guard","logger","miner","botanist","recruiter"]

## Three more volunteers than seats. Choose at most one local expert.
func volunteers(v:Dictionary) -> Array:
	var out:=[]
	var trades:=TRADES.duplicate()
	trades.shuffle()
	for i in int(v.seats)+3:
		var first:String=trades[i%trades.size()]
		if i==0:
			first=["farmer","shipper","guard","recruiter","miner","logger","botanist"][s.villages.find(v)%7]
			if s.villages.find(v)==8 and v.has("bonus"):first="recruiter"
		var second:String=trades[(i+3)%trades.size()]
		if second==first: second=trades[(i+4)%trades.size()]
		var star:=i<2
		var level=mini(5,randi_range(4,5)+int(v.rank)/2) if star else randi_range(2,3)
		if t.civic.get("charter",false):
			var era=clampi(t.civic.get("office_era",0),0,3)
			level=3+era if star else randi_range(3 if era==3 else 2,2+era)
		out.append({"name":VOLUNTEERS[i%VOLUNTEERS.size()]+" "+["Sol","Mar","Reyes","Cruz","Peña","Ríos","Oro"][s.villages.find(v)%7],"talent":first,"star":star,"on":false,
			"levels":{first:level,second:randi_range(1,2)}})
	if v.has("mine"): mine.match_crew(out)
	return out

func picked(v:Dictionary) -> int:
	return v.get("picks",[]).filter(func(p):return p.on).size()

## Choose someone, or change your mind. Nobody moves until you agree to the village's terms.
func pick(v:Dictionary,i:int) -> void:
	var who:Dictionary=v.picks[i]
	if who.on:
		who.on=false
		return
	if picked(v)>=int(v.seats): return
	if who.star and v.picks.any(func(p):return p.star and p.on): return   # one expert
	who.on=true

func move_home(v:Dictionary,who:Dictionary) -> void:
	if who.get("home",false): return
	who.home=true
	var p=arrive(v,v.residents.size(),String(who.name))
	p.talent=String(who.talent)
	p.about="Moved here from %s."%v.name
	p.line="%s sent me. Where do I start?"%v.name
	for job in who.levels:
		t.civic.xp[p.id+job]=16*maxi(0,int(who.levels[job])-(2 if p.talent==job else 1))
	v.residents.append(p.id)

## The deal is made: everyone you chose lives in your town from this moment (so pitches, beds and
## food count them), and the village takes its 3% of contracts. Places you left empty stay empty.
func welcome(v:Dictionary) -> void:
	var n:=picked(v)
	if n==0: return
	for who in v.picks:
		if who.on: move_home(v,who)
	v.erase("picks")
	co.main.campaign.community.allocate()
	refresh()
	co.main.hud.toast("%d new citizen%s   •   %d people in town"%[n,"" if n==1 else "s",t.present().size()])
	print_news("%d %s from %s moved in. Give them jobs in L → Hiring."%[n,"person" if n==1 else "people",v.name],true)

func delivery(v,day):
	if v.has("picks") or v.trouble!="" or day<=v.hired: return
	var age=int(day-v.hired)
	if v.gift!="intel":
		var gifts={"fruit":["fruit",2],"wood":["wood",5],"hide":["leather",2],"stone":["stone",3],"metal":["scrap_metal",3],"armory":["38_revolver",1],"jeweler":[["watch","necklace"].pick_random(),1]}
		if not gifts.has(v.gift) or not v.has("site"): return
		if v.gift in ["stone","metal","armory","jeweler"] and age%2!=0: return
		var pair=gifts[v.gift]
		var ok=preload("res://scripts/town/supply.gd").queue(t,v.site,pair[0],pair[1])
		print_news(v.name+(" • supplies ready for collection" if ok else " • no warehouse space for supplies"))
		return
	match v.gift:
		"intel":
			if age%3!=0: return
			for b in t.civic.get("camps",[]):
				if not b.clear and b.kind=="Bandits" and not b.get("lead",false):
					b.seen=true
					b.lead=true
					b.loot="cash"
					b.hidden_cash=40
					b.searched=false
					print_news(v.name+" marked a bandit tent with $40 on M.",true)
					return
			return
		_: return


func partner_day(day):
	for v in s.villages:
		if v.owner!=0 or v.has("picks") or v.get("delivered",-1)==day: continue
		v.delivered=day
		if v.problems>0 and day>=v.next and v.trouble=="":
			v.trouble=TROUBLES[int(v.problems)-1]
			v.since=day
			refresh()
			print_news(v.name+" • "+v.trouble+". Shipments are on hold. Help in M by Day "+str(day+3)+".",true)
		delivery(v,day)
		if v.trouble!="":
			if day>=v.since+3 and not v.get("returned",false):
				for uid in v.residents:
					var p=t.person(uid)
					if p.is_empty(): continue
					if p.hired: t.dismiss(uid,true)
					if not p.has("away"): co.front.status("port",p,"returned")
				co.main.campaign.community.allocate()
				v.returned=true
				print_news(v.name+" • Residents went home.",true)

func resolve(v):
	if v.trouble=="" or not spend(70,v.trouble): return
	v.trouble=""
	v.problems-=1
	if v.has("site"): Councils.Safety.support(t.civic.estates[v.site],10)
	v.next=maxi(co.clock.day,int(v.delivered))+6
	print_news(v.name+" is back on its feet. Shipments can resume.",true)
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
		if v.has("mine") and mine.tracked(v):
			return [{"at":mine.target(v),"r":9.,"short":"The Missing Shift","for":v.name}]
		for q in v.get("tasks",[]):
			if not tracking(v,q): continue
			if not q.key in HIDDEN:
				if q.has("camp"): continue
				var spot:=place(k+3)
				if BUILDS.has(q.key): spot=job_site(k,q)
				elif q.key=="jaguar": spot+=Vector2(26,0)
				elif q.key=="fiesta": spot+=Vector2(1,10)
				return [{"at":spot,"r":9.,"short":REQUESTS[q.key],"for":v.name}]

			var off:=Vector2.from_angle(float(absi(hash(v.name+q.key))%628)/100.)*18.
			var what:="Mayor’s mule" if q.key=="mule" else "Medicine"
			out.append({"at":quest_spot(k,q)+off,"r":40.,"short":what,"for":"%s, %s"%[what,v.name]})
	return out

func field_tasks():
	for k in s.villages.size():
		if co.main.standalone and k!=co.main.estate.visits.index: continue
		var v=s.villages[k]
		for q in v.get("tasks",[]):
			if q.key not in ["mule","medicine","fiesta","jaguar"] and not BUILDS.has(q.key): continue
			var key=str(k)+":"+q.key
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
	for q in s.villages[int(key.get_slice(":",0))].tasks:
		if not key.ends_with(q.key) or q.done or q.get("found",false): continue
		if now()>q.get("until",-1):
			q.hits=0
			q.until=now()+15
		q.hits+=1
		if q.key=="jaguar" or q.hits>=3: found(q)
		else: co.note("Fiesta • %d / 3"%q.hits)

func found(q):
	q.found=true
	check_requests()
