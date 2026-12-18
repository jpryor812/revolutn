extends Node
## One charter, a second payroll and warehouse, and a caravan sharing the main clock.
const Road = preload("res://scripts/world/north_road.gd")
const Town = preload("res://scripts/town/town.gd")
const VL = Town.VL
const ORIGIN := Road.CENTER - VL.RL.CENTER
const PEOPLE := [
	["Yara Cruz","farmer",3,"The red ones bruise easily. My grandmother wrapped every bunch in a newspaper."],
	["Mateo Ríos","logger",5,"I kept the mill ledger. I can run a crew, too, if you’ll let me."],
	["Alba León","shipper",4,"I know all thirty bends of that road. My cart knows thirty-one."],
	["Rafa Sol","guard",2,"Give me the north watch. My brothers live down the hill."],
	["Pilar Soto","logger",3,"We need roofs more than we need another portrait of the General."],
	["Bruno Gil","farmer",2,"No one should have to skip supper on a mountain full of fruit."]]
const JOBS := ["idle","farmer","logger","shipper","guard"]
const TRUST := {"bridge":20,"mill":25,"food":15,"beds":20}
const COST := {"bridge":{"wood":8,"scrap_metal":2},"mill":{"wood":10,"scrap_metal":4},"clinic":{"wood":14,"scrap_metal":6,"cloth":4}}
const PACK := {"wood":16,"scrap_metal":8,"cloth":4,"stone":12}
const STOP := Vector2(-5,12)
const LEG := 75.0
var main: Node
var world: Node3D
var home: RefCounted
var north := Town.new()
var stock := preload("res://scripts/core/inventory.gd").new()
var nav := preload("res://scripts/town/nav.gd").new()
var scene := preload("res://scripts/town/north_scene.gd").new()
var ui := preload("res://scripts/town/company_cards.gd").new()
var bodies := []
var s: Dictionary
var here: Vector2:
	get: return Vector2(main.survivor.global_position.x,main.survivor.global_position.z)
var card: CanvasLayer:
	get: return main.story.card
var clock: Node:
	get: return main.day.clock
var survey := 0.
var riding := false
var last_notice := ""
var loaded := false
var competition:=preload("res://scripts/town/competition.gd").new()
var front:=preload("res://scripts/town/front.gd").new()

func setup(owner_game: Node) -> void:
	main = owner_game
	world = main.town_world
	home = world.town
	add_child(stock)
	stock.changed.connect(main.hud._refresh_resource_bar)
	add_child(nav)
	nav.AREA = Rect2i(Vector2i(ORIGIN)-Vector2i(35,55),Vector2i(70,92))
	nav.setup(world._terrain.ground_height,world._terrain.water_depth)
	north.paths = nav.path
	north.stock = stock
	add_child(scene)
	ui.co = self
	restore({})
	scene.setup(self)
	for p in north.people:
		var body := preload("res://scripts/town/villager.gd").new()
		body.setup(north,world,p)
		world.add_child(body)
		body.fresh_morning()
		bodies.append(body)
	main.build_grid.shelter_changed.connect(sync_grid)
	home.happened.connect(_event)
	world.raid.over.connect(_report)
	main.day.payday.connect(payroll)
	main.day.morning.connect(morning)
	add_child(front)
	front.setup(self)
	add_child(competition)
	competition.setup(self)
	clock.advanced.connect(advance)
	sync_grid()

func now() -> float:
	return clock.day*1440.0 + clock.minute

func save_state() -> Dictionary:
	var out := s.duplicate(true)
	out["stock"] = stock.counts.duplicate()
	out["xp"] = north.civic.xp.duplicate()
	out["workers"] = []
	for i in north.people.size():
		var p: Dictionary = north.people[i]
		out.workers.append([p.job,p.pos.x,p.pos.y,p.bonked,p.worked,bodies[i].pocket,p.get("away","")])
	return out

func add_arrival(who:String) -> void:
	if not s.has("arrivals"): s.arrivals=[]
	s.arrivals.append(who)
	var p:Dictionary=north.add_resident(who,ORIGIN+Road.HOMES[s.arrivals.size()%6]+Vector2(0,4.))
	p.id="ridge"+str(north.people.size()-1)
	var body:=preload("res://scripts/town/villager.gd").new()
	body.setup(north,world,p)
	world.add_child(body)
	bodies.append(body)

func restore(save: Dictionary) -> void:
	while bodies.size()>6: bodies.pop_back().queue_free()
	if riding: mount(false)
	s = {"invited":false,"discovered":false,"met":false,"signed":false,"quests":{},"food":0,
		"pack":{"wood":0,"scrap_metal":0,"cloth":0,"stone":0},"track":"bridge","trust":5,"happy":42,"influence":85,
		"offer":{"cash":30,"wage":2,"jobs":4,"share":10,"clinic":false},"deadline":0,"penalty":false,
		"timber":{},"fruit":0,"grove":[],"route":true,"keep":10,"hold":1,"supplies":true,"driver":-1,
		"cart":{},"trips":0,"manager":-1,"auto":true,"budget":5,"owed":0,"revenue":0,"shares":0.,
		"lost":0,"risk":0,"sign_day":0,"last":now(),"raid_north":false,"strike":false,"report":"","wild":false,
		"picked":[],"tower_crop":{},"built_clinic":false,"horse":false,"today":0,"first_sale":false,"last_pay":0}
	s.merge(save.duplicate(true),true)
	main.build_grid.north_allowed=s.met
	s.erase("cache")
	for key in ["driver","manager","sign_day","trust","deadline","fruit","trips","food","keep","hold","risk","lost","revenue","budget","owed","influence","happy","today","last_pay"]:
		s[key]=int(s[key])
	for key in ["wage","jobs","cash","share"]: s.offer[key]=int(s.offer[key])
	stock.set_counts(s.get("stock",{"wood":8,"scrap_metal":2,"cloth":0}))
	north.new_game()
	north.people.resize(6)
	north.civic.xp = s.get("xp",{})
	north.plot_owned = true
	if s.grove.is_empty():
		for i in 12: s.grove.append(0. if i in [4,5,6] else -1.)
	for i in PEOPLE.size():
		var p: Dictionary = north.people[i]
		var start: Vector2 = ORIGIN+Road.HOMES[i]+Vector2(0,3.7)
		var row: Array = s.workers[i] if s.has("workers") else ["idle",start.x,start.y,0.,false,12]
		p.merge({"arrives":1,"name":PEOPLE[i][0],"id":"ridge"+str(i),"talent":PEOPLE[i][1],"spot":start,"home":start,"pos":Vector2(row[1],row[2]),"bonked":float(row[3]),"worked":row[4],"hired":row[0]!="idle","job":row[0]},true)
		if row.size()>6 and row[6]!="": p.away=row[6]
		if p.bonked>0: p.state="bonked"
		if i<bodies.size():
			bodies[i].adopt(p)
			bodies[i].pocket = int(row[5])
			bodies[i]._place(true)
	var newcomers:Array=s.get("arrivals",[]).duplicate()
	s.arrivals=[]
	for who in newcomers:
		add_arrival(who)
		var index:=north.people.size()-1
		var p:Dictionary=north.people[index]
		var row:Array=s.workers[index]
		p.merge({"job":row[0],"hired":row[0]!="idle","pos":Vector2(row[1],row[2]),"bonked":row[3],"worked":row[4]},true)
		if row[6]!="": p.away=row[6]
		bodies[index].pocket=int(row[5])
	s.erase("workers")
	s.erase("stock")
	s.erase("xp")
	last_notice = ""
	if loaded:
		front.restore()
		competition.restore()
		sync_grid()
		scene.refresh()
	loaded = true

func unlocked() -> bool:
	for k in ["grove","church","home","pump"]:
		if not home.civic.projects.has(k): return false
	return main.story.has("raid_1") and (s.invited or (home.civic.get("briefed",false) and main.campaign.staffed()))

func at_north() -> bool:
	return Road.LOT.grow(14).has_point(here)

func near(p: Vector2,d := 4.) -> bool:
	return not main.management.active and here.distance_to(p)<d

func note(words: String) -> void:
	last_notice = words
	main.hud.toast(words)
	if main.management.active: main.management.message(words)

func change(key: String,delta: int) -> void:
	s[key] = clampi(int(s[key])+delta,0,100)

func purchase(remote:=false) -> void:
	if s.horse or not home.civic.accepted or (not remote and not near(VL.RL.CENTER+VL.ELDER,5.)): return
	if home.money<Town.price("donkey")+home.wages_due(): return
	home.book(-Town.price("donkey"),"civic","Canela the donkey")
	s.horse=true
	card.close()
	main.story.say("Canela is yours. Press G with empty hands to ride or dismount.",6.)

func invite() -> void:
	if s.invited or not unlocked() or (not near(VL.RL.CENTER+VL.ELDER,5.)): return
	if not s.horse: purchase()
	if not s.horse: return
	s.invited = true
	competition.launch()
	card.close()
	main.story.say("EXPLORE   /   Discover other villages\nG calls Canela. Ride north to the gold flags. K opens heroes, M the map, L → Lab the banana lab.",8.)

func mount(on: bool) -> void:
	var p: Node = main.survivor
	if on and (not s.horse or main.management.active or p.dead or world.carried>0 or p.climbing or p.mantling or main.build_mode.enabled):
		note("Buy Canela from Remedios in the plaza. Call her on foot with empty hands.")
		return
	riding = on
	p.riding = on
	scene.mount(on)
	if on: note("Canela  •  WASD ride  •  G dismount")
	
func _physics_process(dt: float) -> void:
	if not main.exploring: return
	var store: Node = stock if at_north() else Inventory
	if main.hud.stock!=store:
		main.hud.stock=store
		main.hud._refresh_resource_bar()
	if riding and (main.survivor.dead or main.build_mode.enabled or world.carried>0 or main.survivor.intent.fire or main.survivor.intent.aim):
		mount(false)
	if riding: scene.ride(dt)
	if not s.invited: return
	if not s.discovered and at_north() and not main.management.active:
		s.discovered = true
		main.campaign.community.earn("village_ridge",10)
		main.story.say("SAN PLÁTANO   /   Six families, one broken sawmill\nFind Doña Luz by the flag in the plaza.",7)
	if s.discovered:
		survey += dt
		if survey>.14:
			scene.display(survey)
			survey = 0.
		work(dt)

func meet() -> void:
	if not s.discovered or not near(Road.CENTER+Road.LEADER): return
	s.met = true
	main.build_grid.north_allowed=true
	ui.show(ui.council)

func pack_item(id: String,unload: bool) -> void:
	if not s.invited or (at_north() and front.occupied): return
	var wh: Node = stock if at_north() else Inventory
	if not at_north() and not near(VL.RL.CENTER+VL.STOREHOUSE,5): return
	if unload:
		wh.add(id,int(s.pack[id]))
		s.pack[id] = 0
	else:
		var n := mini(wh.count(id),int(PACK[id])-int(s.pack[id]))
		if n>0 and wh.spend({id:n}): s.pack[id]+=n

func food(load_up: bool) -> void:
	if not near(VL.RL.CENTER+VL.STOREHOUSE,5): return
	if load_up:
		for c in home.crates_at("store"):
			if s.food>=3: break
			if home.trade.rotten(c): continue
			home._move(c,"relief")
			s.food+=1
	else:
		for c in home.crates_at("relief"): home._move(c,"store",VL.STOREHOUSE)
		s.food=0

func beds() -> int:
	return local_beds().size()

func local_beds() -> Array:
	return main.build_grid.homes.filter(func(at): return Road.north(at))

func problem(key: String) -> String:
	if front.occupied: return "Reclaim the village first"
	if key=="clinic":
		if not s.signed: return "Sign the charter first"
		if s.built_clinic: return "Clinic open"
	elif s.quests.has(key): return "Complete"
	elif not s.met: return "Talk to Doña Luz first"
	if key=="beds": return "" if beds()>=2 else "Build two sheltered beds here"
	if key=="food" and not at_north(): return "Bring to San Plátano"
	if key=="food": return "" if s.food>=3 else "Load 3 crates at the capital warehouse"
	if not stock.can_afford(COST[key]): return "Local stock needs "+stock.format_cost(stock.missing(COST[key]))
	return ""

func finish(key: String) -> void:
	if problem(key)!="": return
	if COST.has(key) and not stock.spend(COST[key]): return
	if key=="clinic":
		s.built_clinic=true
		change("happy",12)
		change("trust",8)
	else:
		if key=="food":
			s.food=0
			for c in home.crates_at("relief"): home._move(c,"donated")
		s.quests[key]=true
		change("trust",TRUST[key])
		change("happy",5)
		change("influence",-12)
		s.track = ""
	sync_grid()
	scene.refresh()
	note("Clinic opened" if key=="clinic" else "Request complete  •  Trust %d/100" % s.trust)

func score() -> int:
	var o: Dictionary = s.offer
	return int(s.trust)+int(o.cash)/5+int(o.wage)*7+int(o.jobs)*3+int(o.share)/2+(9 if o.clinic else 0)-int(s.influence)/5

func sign_problem() -> String:
	if s.signed: return "Charter signed"
	if not s.met or s.trust<60: return "Earn 60 trust"
	if not near(Road.CENTER+Road.LEADER): return "Meet Luz in person"
	if score()<85: return "The council needs a stronger offer"
	if home.money<s.offer.cash+home.wages_due(): return "Keep enough cash for payroll"
	return ""

func sign() -> void:
	if sign_problem()!="": return
	var o: Dictionary=s.offer
	home.book(-int(o.cash),"civic","San Plátano signing grant")
	s.signed=true
	s.wild=true  # Luz supplies the first cutting with the charter.
	front.state.orders.clear()
	front.prepare_forecasts()
	s.track=""
	s.sign_day=clock.day
	s.deadline=clock.day+5 if o.clinic else 0
	s.last=now()
	s.risk=25
	change("influence",-25)
	change("happy",int(o.cash)/10)
	for i in int(o.jobs): assign(i,PEOPLE[i][1])
	scene.refresh()
	card.close()
	main.story.say("TWO TOWNS   /   ONE COMPANY\nThe new charter flies over San Plátano. K opens staffing, trade and your promises.",8.)

func assign(i: int,job: String) -> void:
	if front.occupied or north.people[i].has("away") or not s.signed or not job in JOBS or i==s.driver: return
	var p: Dictionary=north.people[i]
	if job=="idle":
		north.dismiss(p.id)
		if i==s.manager: s.manager=-1
	elif p.hired: north.assign(p.id,job)
	else: north.hire(p.id,job)
	sync_grid()

func sync_grid() -> void:
	if s.quests.has("beds"):
		var houses:=local_beds()
		for i in 2:
			var worker: Dictionary=north.people[4+i]
			worker.home=Vector2(houses[i].x,houses[i].z)-VL.RL.CENTER if i<houses.size() else worker.spot
			worker.task={}
	north.towers.clear()
	var posts := []
	for p in main.build_grid.furniture.values():
		if not Road.north(p.global_position) or p.def.shape!="tower": continue
		var pos: Vector2 = Vector2(p.global_position.x,p.global_position.z)-VL.RL.CENTER
		var key := hash(str(p.key))
		var ladder: Vector3=p.get_node("Ladder").global_position
		north.towers[key]={"pos":pos,"tree":pos+Vector2(2.1,0),"ladder":Vector2(ladder.x,ladder.z)-VL.RL.CENTER,"deck":p.global_position.y+3.13}
		posts.append(key)
	posts.sort()
	for g in north.with_job("guard"):
		g.post=posts.pop_front() if not posts.is_empty() else -1
		g.task={}
	nav.rescan()
	if scene.co: scene.update_posts()

func pick_post(key: int,by_player:=false) -> int:
	if not north.towers.has(key) or s.tower_crop.get(str(key),0.)>now(): return 0
	s.tower_crop[str(key)]=now()+240.
	if by_player: main.survivor.add_ammo("bananas",10)
	scene.update_posts()
	return 10

func count_job(job: String) -> int:
	return north.with_job(job).size()

func payroll_due() -> int:
	return int(s.owed)+north.people.filter(func(p): return p.worked).size()*int(s.offer.wage)

func payroll() -> void:
	if not s.signed: return
	var due := payroll_due()
	var paid := mini(maxi(0,home.money),due)
	home.book(-paid,"wages","San Plátano payroll")
	s.last_pay=paid
	s.owed=due-paid
	for p in north.people: p.worked=false
	var shortfall: int=maxi(0,int(s.offer.jobs)-north.hired().size()) if not front.occupied and front.state.sites.ridge.evac<0 else 0
	if s.owed>0 or shortfall>0:
		change("trust",-10)
		change("happy",-12)
		change("influence",8)
		s.report="Broken promise • $%d owed, %d jobs short" % [s.owed,shortfall]
	else:
		change("trust",2)
		change("happy",int(s.offer.wage))
		change("influence",-2)
	if s.deadline>0 and clock.day>=s.deadline and not s.built_clinic and not s.penalty:
		s.penalty=true
		change("trust",-25)
		change("happy",-20)
		s.report="Clinic deadline missed. Build it to restore confidence."
	s.strike = s.owed>0 or s.trust<30 or s.happy<25
	if s.strike: main.story.say("San Plátano is on strike. Open K to settle with the council.",6.)
	elif s.owed==0 and shortfall==0:
		main.hud.toast("San Plátano payroll  •  $%d paid  •  %d happy"%[paid,s.happy])

func settle() -> void:
	if not s.signed or home.money<s.owed+12: return
	home.book(-int(s.owed),"wages","Back pay")
	home.book(-12,"dividends","San Plátano relief dividend")
	s.owed=0
	change("happy",18)
	change("trust",12)
	s.strike = s.trust<30 or s.happy<25
	s.report="More relief needed to end the strike" if s.strike else "Dividends paid • Work resumed"

func morning(_d: int) -> void:
	if not s.signed: return
	s.today=0
	s.raid_north=false
	for i in bodies.size():
		bodies[i].fresh_morning()
		north.people[i].worked=north.people[i].hired and not front.occupied and not north.people[i].has("away")
	if s.manager>=0 and s.auto and not front.occupied and front.state.sites.ridge.evac<0:
		var jobs: Array = ["farmer","logger","shipper","guard","logger","farmer"]
		for i in jobs.size():
			if north.hired().size()>=s.offer.jobs: break
			if not north.people[i].hired: assign(i,jobs[i])
		if s.budget>0:
			var funds:=mini(int(s.budget),maxi(0,home.money-home.wages_due()-payroll_due()))
			var n:=mini(funds/2,maxi(0,6-stock.count("scrap_metal")))
			if n>0:
				home.book(-n*2,"materials","Manager’s local purchases")
				stock.add("scrap_metal",n)

func _event(kind: String,info: Dictionary) -> void:
	if not s.signed or kind not in ["sold","red_contract"] or not info.get("red",false) or int(info.price)<=0: return
	s.revenue+=int(info.price)
	s.today+=int(info.price)
	s.first_sale=true
	s.shares+=float(info.price)*float(s.offer.share)*.01
	var pay:=floori(s.shares)
	if pay>0:
		home.book(-pay,"dividends","Red banana sales share")
		s.shares-=pay
	change("risk",1)

func _report(report: Dictionary) -> void:
	if not s.signed or report.get("retake",false): return
	change("risk",2)
	if not report.get("north",false): return
	var n:=int(report.get("local",{}).get("ridge",report).stolen)
	change("trust",4 if n==0 else -4)
	change("happy",4 if n==0 else -6)
	change("influence",-5 if n==0 else 5)
	s.report="Collectors left San Plátano • %d loads lost" % n
	s.lost+=n

func next_north() -> bool:
	return front.day_plan().has("ridge")

func next_size() -> int:
	return front.total(front.day_plan())

func track() -> Vector2:
	if not s.invited: return VL.RL.CENTER+VL.ELDER
	if not s.discovered:
		var z:=clampf(here.y-34.,Road.CENTER.y,-55.)
		return Road.trail(z)
	if not s.met: return Road.CENTER+Road.LEADER
	if not s.signed and s.trust>=60: return Road.CENTER+Road.LEADER
	if not s.signed or s.track!="":
		if s.track=="food" and s.food<3: return VL.RL.CENTER+VL.STOREHOUSE
		if s.track=="mill": return Road.CENTER+Road.MILL
		if s.track=="beds": return Road.CENTER+Vector2(13,1)
		if s.track=="bridge" and not s.quests.has("bridge"): return Road.trail(Road.CUT)
		return Road.CENTER+Road.LEADER
	return Road.CENTER+Road.DEPOT

func objective() -> Array:
	var target := track()
	var text := "Chapter 2 • Talk to Remedios in the plaza about her sister."
	if s.invited: text="Explore for villages and specialists • G ride • K heroes • M map"
	if s.discovered: text="E • Meet Doña Luz beside the flag in San Plátano"
	if s.met:
		text="K • Earn trust with local requests  %d / 60" % s.trust if s.trust<60 else "E • Negotiate the charter with Doña Luz by the flag"
		if s.trust<60 and s.track=="food" and s.food<3: text="K at the capital warehouse • Pack 3 harvested crates"
	if s.signed:
		text="K • Staff the mill and send your first red harvest to the capital"
		if not s.quests.has("bridge"): text="K • Council • Repair the crossing to open the freight route"
		elif count_job("shipper")==0: text="K • Crew • Hire a San Plátano shipper to drive the mountain cart"
		elif home.with_job("shipper").is_empty(): text="K • Capital crew • Hire a shipper to take red bananas to the dock"
		elif not home.auto_cart: text="Enable capital delivery or take the red crates to the dock yourself"
		elif s.first_sale: text="Two towns trading   •   Red sales $%d   •   M → Map to explore" % s.revenue
		if s.deadline>0 and not s.built_clinic: text="K • Build the promised clinic by Day %d at 6 pm" % s.deadline
		if s.strike: text="K • Settle the strike in San Plátano"
	if not s.signed and s.discovered and not at_north() and (s.track!="food" or s.food>=3) and s.track!="bridge":
		target=Road.CENTER+Road.LEADER
	if front.occupied:
		text="San Plátano occupied   •   E at its flag to reclaim it"
		target=Road.CENTER
	if competition.won: text="Victory • The republic is free. K for trade and recruiting."
	if main.day.imminent():
		text="%d min   •   "%ceili(main.day.next_march()-clock.minute)+front.warning(front.day_plan())
		target=Road.CENTER if s.raid_north and at_north() else VL.RL.CENTER
	return ["charter",false,text,world._on_ground(target-VL.RL.CENTER) if s.discovered else Vector3.INF]

func interactions(add: Callable) -> void:
	front.interactions(add)
	competition.interactions(add)
	if front.occupied or not s.invited: return
	if not s.discovered: return
	add.call("luz","Speak to Doña Luz",ORIGIN+Road.LEADER,3.5,0.,meet,-2.)
	add.call("north_store","San Plátano depot",ORIGIN+Road.DEPOT,4.2,0.,ui.show.bind(ui.stores),-1.)
	add.call("mill","Visit the sawmill",ORIGIN+Road.MILL,6.,0.,ui.show.bind(ui.council),-1.)
	if s.met and not s.quests.has("bridge"):
		add.call("cut","Repair the crossing",Road.trail(Road.CUT)-VL.RL.CENTER,8.,0.,ui.show.bind(ui.council))
	for i in bodies.size():
		var p: Dictionary=north.people[i]
		if p.has("away"): continue
		add.call(p.id,"Talk to "+p.name,p.pos,2.6,0.,ui.show.bind(ui.person.bind(i)))
	if not s.signed or front.state.sites.ridge.evac>=0: return
	for key in north.towers:
		if s.tower_crop.get(str(key),0.)<=now(): add.call("ridge_tree"+str(key),"Pick 10 bananas",north.towers[key].tree,2.3,.4,pick_post.bind(key,true))
	for i in 12:
		var pos:=ORIGIN+Road.plot(i)
		if ripe(i): add.call("red"+str(i),"Harvest red bananas for the depot",pos,2.4,.8,harvest.bind(i))
		elif s.grove[i]<0 and (s.wild or s.fruit>0): add.call("cutting"+str(i),"Plant a red cutting",pos,2.,.9,plant.bind(i))

func ripe(i: int) -> bool:
	return s.grove[i]>=0 and s.grove[i]<=now()

func harvest(i: int) -> void:
	if front.occupied or front.state.sites.ridge.evac>=0 or not s.signed or not ripe(i): return
	s.grove[i]=now()+240.
	s.fruit+=1
	s.picked.append(now()-1440.)
	scene.crop(i)

func plant(i: int) -> void:
	if front.occupied or front.state.sites.ridge.evac>=0 or not s.signed or i<0 or s.grove[i]>=0: return
	if s.wild: s.wild=false
	elif s.fruit>0: take_fruit(1)
	else: return
	s.grove[i]=now()+1440.
	scene.crop(i)

# Preserve harvest time through both warehouses and the trip down the mountain.
func take_fruit(amount: int) -> Array:
	var dates: Array=[]
	for i in mini(amount,s.fruit):
		s.fruit-=1
		dates.append(s.picked.pop_front() if not s.picked.is_empty() else now()-1440.)
	return dates

func advance() -> void:
	var elapsed := maxf(0.,now()-float(s.last))
	s.last=now()
	if elapsed<=0: return
	if s.food>0:
		for c in home.crates_at("relief"):
			if home.trade.rotten(c):
				home._move(c,"spoiled")
				s.food-=1
				note("A relief crate spoiled. Restock at the capital.")
	if not s.signed: return
	while not s.picked.is_empty() and now()-1440.-s.picked[0]>=home.trade.shelf_minutes():
		take_fruit(1)
	if not s.strike and not north.alarm and not front.occupied and front.state.sites.ridge.evac<0:
		for p in north.with_job("logger"):
			if p.bonked>0: continue
			var progress:=float(s.timber.get(p.id,0.))+elapsed
			while progress>=240:
				progress-=240
				stock.add("wood",mill_yield())
				north.practice(p)
			s.timber[p.id]=progress
	if not s.cart.is_empty():
		s.cart.left-=elapsed
		if s.cart.left<=0: arrive()
	elif s.route and not s.strike and not north.alarm:
		dispatch()
	if main.story.sleeping: work(elapsed*2.)

func leg_minutes(driver:Dictionary) -> float:
	var leadership:int=PEOPLE[s.manager][2] if s.manager>=0 else 0
	return LEG-5.*leadership-2.*(north.level(driver,"shipper")-1)

func mill_yield() -> int:
	return 15 if s.quests.has("mill") else 10

func dispatch() -> void:
	if front.occupied or front.state.sites.ridge.evac>=0 or not s.signed or north.alarm or not s.quests.has("bridge") or not s.cart.is_empty() or s.strike: return
	var drivers:=north.with_job("shipper").filter(func(p): return p.bonked<=0)
	if drivers.is_empty(): return
	var fruit:=mini(12,maxi(0,s.fruit-s.hold))
	var wood:=mini(10*(12-fruit),maxi(0,stock.count("wood")-s.keep))
	if wood==0 and fruit==0 and not (s.supplies and ((stock.count("cloth")<4 and Inventory.count("cloth")>2) or (stock.count("scrap_metal")<6 and Inventory.count("scrap_metal")>4))): return
	s.driver=north.people.find(drivers[0])
	var harvest_dates:=take_fruit(fruit)
	stock.spend({"wood":wood})
	var duration:=leg_minutes(drivers[0])
	s.cart={"dates":harvest_dates,"out":true,"fruit":fruit,"wood":wood,"left":duration,"duration":duration,"cloth":0,"scrap_metal":0}
	drivers[0].task={}
	scene.freight(0.)

func arrive() -> void:
	var load_data: Dictionary=s.cart
	var unsafe_route: bool=front.occupied or front.state.sites.ridge.evac>=0
	if load_data.out:
		Inventory.add("wood",int(load_data.wood))
		for i in int(load_data.fruit):
			var crate: Dictionary=home._new_crate("store",VL.STOREHOUSE)
			crate["red"]=true
			if load_data.has("dates"): crate.born=load_data.dates[i]
		note("Capital delivery  •  %d wood, %d red crates" % [load_data.wood,load_data.fruit])
		if s.supplies and not unsafe_route:
			for id in ["cloth","scrap_metal"]:
				var n:=mini(maxi(0,(4 if id=="cloth" else 6)-stock.count(id)),maxi(0,Inventory.count(id)-(2 if id=="cloth" else 4)))
				if n>0 and Inventory.spend({id:n}): load_data[id]=n
		load_data.left=load_data.duration
		load_data.out=false
		if not unsafe_route:
			scene.freight(0.)
			return
	if not load_data.out:
		for id in ["cloth","scrap_metal"]:
			if unsafe_route: Inventory.add(id,int(load_data[id]))
			else: stock.add(id,int(load_data[id]))
		var p: Dictionary=north.people[s.driver]
		north.practice(p)
		p.pos=ORIGIN+STOP
		p.task={}
		p.state="idle"
		if unsafe_route:
			p.pos=VL.PLAZA+Vector2(4,4)
			front.status("ridge",p,"refuge")
		s.driver=-1
		s.trips+=1
		s.cart={}
	scene.freight(0.)

func work(dt: float) -> void:
	north.alarm=front.deployed("ridge")
	for i in north.people.size():
		var p: Dictionary=north.people[i]
		if p.has("away"): continue
		if p.bonked>0:
			p.bonked=maxf(0,p.bonked-dt*(1.5 if s.built_clinic else 1.))
			if p.bonked<=0: p.state="idle"
			continue
		if i==s.driver:
			p.state="hauling"
			p.moving=false
			p.pos=scene.route_at()-VL.RL.CENTER
			continue
		if front.occupied: continue
		if p.task.is_empty() or p.task.get("alert",false)!=north.alarm or p.task.get("strike",false)!=s.strike:
			var dest: Vector2=p.home
			var kind:="idle"
			var tree:=-1
			if p.job=="guard" and not s.strike:
				dest=north.post_at(p) if north.rally.is_finite() or north.towers.has(p.post) else ORIGIN+Vector2(-2+4*(i%2),-19+i)
				kind="guarding"
			elif north.alarm: kind="hiding"
			elif not s.strike:
				match p.job:
					"farmer":
						dest=ORIGIN+Road.FIELD+Vector2(-8,3+i)
						for j in 12:
							if ripe(j) and not north.people.any(func(other):return other.task.get("tree",-1)==j):
								tree=j
								dest=ORIGIN+Road.plot(j)+Vector2.LEFT
								kind="harvesting"
								break
					"logger":
						dest=ORIGIN+Road.LOGS[i%3]+Vector2.RIGHT
						kind="chopping"
					"shipper": dest=ORIGIN+STOP
			var task:=north._go(p,dest,kind,5.,Vector2.LEFT)
			task.merge({"tree":tree,"alert":north.alarm,"strike":s.strike})
			north._start(p,task)
		if north._walk(p,dt): continue
		p.state=p.task.kind
		p.facing=Vector2.UP if p.job=="guard" else Vector2.LEFT if p.job in ["logger","farmer"] else Vector2.DOWN
		p.task.left-=dt
		if p.task.left<=0:
			if p.state=="harvesting" and ripe(p.task.tree):
				harvest(p.task.tree)
				north.practice(p)
			p.task={}

