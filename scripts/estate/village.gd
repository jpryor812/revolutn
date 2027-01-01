extends Node
const Watch=preload("res://scripts/estate/watch_review.gd")
const Milestones=preload("res://scripts/estate/milestones.gd")
const MorningNews=preload("res://scripts/estate/morning_news.gd")
## The clock, payroll, transport, combat and recruiting systems still own their
## simulation. Only the standalone schedule and desk live here. Persist scalars
## and indices in civic.estate so manual and morning saves use the same state.
const VL = preload("res://scripts/world/village_layout.gd")
const Desk = preload("res://scripts/estate/desk.gd")
const Councils = preload("res://scripts/town/councils.gd")
const Turn=preload("res://scripts/estate/turn.gd")
var visits=preload("res://scripts/estate/visits.gd").new()
var recorder
var resolving=false
var damage=preload("res://scripts/estate/damage.gd").new()
var siege=preload("res://scripts/estate/siege.gd").new()
var workshop=preload("res://scripts/estate/ordnance.gd").new()
const Blast=preload("res://scripts/estate/blast.gd")
const RAID = 1380
const DAWN = 360
const LEGACY_PATROL_COST = 25
var m
var t
var league
var clock
var desk = Desk.new()
var state: Dictionary:
	get: return t.civic.estate
var bounds: Rect2
var lanterns = preload("res://scripts/estate/lanterns.gd").new()

func setup(game):
	visits.game=self
	m = game
	t = m.town_world.town
	clock = m.day.clock
	league = m.company.competition
	desk.game = self
	bounds = perimeter()
	lanterns.setup(m)
	damage.setup(self)
	m.campaign.turrets.discharge.connect(Watch.fired.bind(self))
	t.happened.connect(Milestones.promoted.bind(self))
	siege.setup(self)
	workshop.game=self
	var danger=preload("res://scripts/estate/incoming.gd").new()
	danger.name="Incoming"
	danger.game=self
	m.hud.add_child(danger)
	clock.advanced.connect(tick)
	m.town_world.raid.over.connect(after_raid)
	m.day.morning.connect(new_day)
	var args = OS.get_cmdline_user_args()
	if "--no-playtest" not in args and (DisplayServer.get_name() != "headless" or "--record-playtest" in args):
		enable_recorder()

func enable_recorder():
	if recorder: return
	recorder = preload("res://scripts/playtest/recorder.gd").new()
	add_child(recorder)
	recorder.setup(self)

func perimeter():
	return VL.rect_world(Rect2(-68,-100,136,244))

const Opening=preload("res://scripts/estate/opening.gd")
const Review=preload("res://scripts/estate/review.gd")

func begin(quick:=false):
	m.survivor.first_person=false
	if quick: t.buy_plot()
	t.civic.estate = {"scout":{}, "sent":0, "news":"", "pact":-1,
		"night":0, "failed":false, "history":[], "streak":0, "start_cash":1000,
		"net":0, "closed":0, "order":0}
	t.civic.merge({"accepted":true, "first_defense":true, "shipping":true,
		"briefed":true, "restore_grove":true, "intel":2},true)
	m.story.beats.merge({"met":true,"welcomed":true,"intro_defended":true,"raid_1":true},true)
	if quick:
		m.survivor.add_ammo("bananas",60)
		t.civic.bundle = t.int_cost(t.recipe("38_revolver").cost)
		m.story.craft("38_revolver")
	else:
		Opening.prepare(self)
	m.day.first_due = -2.
	m.day.second_done = true
	m.day.raided = false
	clock.hold_at = INF
	m.company.front.state.start = clock.day
	m.company.s.invited = true
	t.trade.Auction.refresh(t)
	league.launch()
	# The first planning turn starts after the clock's morning signal.
	# Let all firms commit ships before the player buys a report.
	league.race.morning(t.day)
	MorningNews.daily(self,t.day)
	m.survivor.global_position = m.town_world._on_ground(VL.PLAZA+Vector2(2.5,-4) if quick else VL.ELDER+Vector2(-.6,8.5))+Vector3.UP*.12
	m.survivor.spawn_point = m.survivor.global_position
	m.survivor.velocity = Vector3.ZERO
	m.survivor.orbit.rotation.y = 0.
	m.campaign.restore()
	# Begin the first shift at the forest work sites.
	for p in t.with_job("logger")+t.with_job("miner"):
		var task=t.forest_task(p)
		if task.is_empty(): continue
		p.pos=task.to
		p.task=task
		p.state=task.kind
		p.facing=p.pos.direction_to(task.face)
		p.path=PackedVector2Array()
		p.moving=false
	m.town_world.sync()
	survey()
	clock.running=false
	if recorder: recorder.start()
	state.baseline=Review.snapshot(self)
	m.save_morning()
	if quick: open_ledger()
	else: m.story.say(hint(),6.)

func planning():
	return t.civic.has("estate") and not visits.active() and not resolving and not m.town_world.raid.active and not state.night and not m.company.front.lost and m.survivor.is_alive()

func open_ledger():
	if not planning(): return
	# The management pause stops Main._process before it can light the new day.
	m._apply_daylight(1.)
	var panel=m.management.panel
	panel.outlook_start=0
	panel.set_meta("bid_history_open",false)
	panel.set_meta("bid_draft",{})
	m.campaign.journal_map()
	if not m.management.active: return
	m.management.set_speed(0)
	# Compute the offer schedules at dawn. These are data rows only, with
	# no navigation, controls, or changes to which decisions were visited.
	# Trade.project keeps the results until a decision changes the inputs.
	panel.dashboard(m.campaign,t)
	if t.civic.get("auctions",[]): panel.AuctionBook.rows(panel)

func next_task():
	Turn.advance(self)

func end_day():
	Turn.end(self)

func restored():
	t.trade.Auction.refresh(t)
	siege.restore()
	resolving=false
	clock.running=false
	if not m.town_world.raid.active:
		m.day.warned=false
		state.night=0
		if m.day.last_garrison==clock.day:
			state.cleared=clock.day
	m.survivor.first_person=false
	survey()

func survey():
	for x in [-44,0,44]:
		for z in range(-88,145,40):
			m.management.chart.visit(VL.at(Vector2(x,z)))

func open_desk(page := "Scouts"):
	m.campaign.open_tab({"Partners":"Villages","Watch":"Defense"}.get(page,page))

func _physics_process(_dt):
	if not m or not m.exploring: return
	if visits.active():
		visits.tick(_dt)
		return
	if m.town_world.raid.active and siege.data:
		if m.town_world.raid.retreating: siege.finish()
		else: siege.tick(_dt)
	var p = m.survivor
	var pos = Vector2(p.global_position.x,p.global_position.z)
	if bounds.has_point(pos): return
	var edge = pos.clamp(bounds.position+Vector2.ONE*2,bounds.end-Vector2.ONE*2)
	p.global_position = m.town_world._on_ground(edge-VL.RL.CENTER)+Vector3.UP*.2
	p.velocity = Vector3.ZERO
	m.hud.toast("Village perimeter   •   Send scouts from M to reach the interior")

func hint():
	if planning() and state.get("intro",false): return Opening.step(self)[2]
	if siege.pending(): return siege.summary()
	if planning() and damage.needs_warehouse_repair(): return "Settlement → Defense   •   Repair storage"
	var step = t.Freight.instruction(t)
	if step != "": return step
	if not t.civic.get("first_signed",false) and not t.trade.contracts: return "L → Commerce → Contracts   •   Sign your first export order"
	if can_send(): return "M → Scouts   •   Choose a village or a specialist"
	if m.company.front.state.held: return "Settlement → Defense   •   Review captives and relief"
	if not m.campaign.community.shortages().is_empty(): return "L → Settlement → Needs   •   Address shortages before a worker leaves"
	if t.trade.open_contracts().is_empty() and t.trade.offers: return "L → Commerce → Contracts   •   Review orders today"
	if league.won: return "Free play   •   L for the ledger   /   M for scouts"
	return "M   Scouts    •    B   Build    •    T   Next task"

func objective():
	if planning() and state.get("intro",false): return Opening.step(self)
	if visits.active(): return visits.objective()
	if m.day.warned:
		var post={"dock":VL.GATE,"road":VL.BOULDER,"forest":VL.PLAZA}[m.day.approach(clock.day)]
		return ["muster",false,route(clock.day)+"   •   Fortify the approach with B. Protect the plaza flag.",VL.at(post)]
	return ["village",false,hint(),Vector3.INF]

func fast_target():
	var now = league.now()
	var day = clock.day
	if m.day.warned: return {"at":day*1440+RAID,"name":"Start defense"}
	var event = {"at":day*1440+m.day.bugle_minute(), "name":"Advance to watch"}
	if clock.minute<DAWN or m.day.raided:
		event = {"at":(day+int(m.day.raided))*1440+DAWN, "name":"Advance to dawn"}
	if state.scout and state.scout.due>now and state.scout.due<event.at:
		event = {"at":state.scout.due,"name":"Scout report"}
	return event

func warning_minutes():
	return 60 + 60*t.Freight.warning_hours(t) + 120*t.perk("intel")

func final_watch(day):
	if not league.active: return false
	var attempt = league.race.state.attempt
	return attempt and attempt.who==0 and day==int((attempt.end-RAID)/1440)

func major(day):
	return day>0 and int(day)%5==0

func siege_kind(day):
	if day<12: return ""
	if day%10==5: return "naval"
	if major(day) or day%5==2: return "artillery"
	return ""

func fronts(day):
	var main=t.threat if state.night==day and day>0 else m.day.approach(day)
	var out=[main]
	if major(day):
		# Night five introduces just one extra direction. Rotate its identity
		# across campaigns without consuming random numbers during UI work.
		var other=["road","dock","forest"]
		other.erase(main)
		if m.day.river_seed%2: other.reverse()
		out.append(other[0])
		if day>=10: out.append(other[1])
	return out

func strength(day):
	if not t.civic.has("estate") or not league.active: return 6
	if state.get("warning_day",0)==day: return int(state.order)
	if day<=3 and not final_watch(day): return 10 if day==1 else 12
	var n=10+2*int(day/2)
	n += {"Easy":-2,"Normal":0,"Hard":3}[m.company.front.mode]
	n -= 3*t.perk("resist")
	if t.learned(34): n -= t.trade.sharing()
	n += int(t.civic.get("anger",0))
	n+=int(state.get("pressure",0))
	if int(state.pact)>=0 and state.get("pact_day",0)==day:
		n = maxi(n,league.force_size())
	if final_watch(day): n += 10
	# Major assaults come in successive groups, limiting concurrent AI.
	if major(day): return clampi(ceili(n*1.6)+2,20,66)
	return clampi(n,12,48)

const DEBUT={"fast":3,"thief":4,"sniper":4,"heavy":6,"snatcher":7,"saboteur":8,"sergeant":9,"rocket":10,"torch":11,"second":13,"cart":16,"officer":18,"elite":20}
const SPECIALS=["fast","thief","sniper","heavy","snatcher","saboteur","sergeant","rocket","torch","second","cart","officer","elite"]
const NAMES={"fast":"fast infantry","thief":"crate thief","heavy":"heavy infantry","sniper":"sniper","second":"two lives","sergeant":"medic","rocket":"rocketeer","saboteur":"saboteur","snatcher":"captor","torch":"torch bearer","cart":"armoured cart","officer":"officer","elite":"elite infantry"}

func attackers(day):
	if final_watch(day) and not major(day): return ["heavy","sergeant","fast","sniper"]
	var roles=[]
	for kind in SPECIALS:
		if day>=DEBUT[kind]: roles.append(kind)
	if major(day):
		for kind in ["fast","thief","sniper","heavy","saboteur","rocket","elite"]:
			if day>=DEBUT[kind]: roles.append(kind)
	if day>20:
		for i in mini(8,int((day-18)/2)): roles.append(["elite","fast","heavy","sniper"][i%4])
	return roles.slice(0,strength(day))

func intel(day):
	var roles=attackers(day)
	if not roles: return "Regular riflemen   •   Protect the plaza flag."
	var labels=[]
	for kind in SPECIALS:
		if kind in roles: labels.append("%d × %s"%[roles.count(kind),NAMES[kind]])
	return "%d riflemen   •   "%(strength(day)-roles.size())+"   •   ".join(labels)

func route(day):
	var names={"road":"North road","dock":"Dock","forest":"Forest flanks"}
	var labels=[]
	for side in fronts(day): labels.append(names[side])
	return " + ".join(labels)

func forecast():
	if league.won: return "Free republic   •   No more collections"
	if m.town_world.raid.active: return "Hold the flag   •   "+route(int(state.night))
	return "Loot the field, then end the day" if cleared() else "Defend the plaza flag"

func cleared():
	return league.won or state.get("cleared",0)==clock.day

func toggle_scout(id):
	var p=t.person(id)
	var kind="Village" if search(p).get("kind","")=="Specialist" else "Specialist"
	if not assign_search(id,kind): m.hud.toast("No available search for "+kind)
	m.management.desk.refresh()
	m.management.panel.refresh()

func blast(at:Vector3,radius:float,power:float,source:String):
	if not m.town_world.raid.active or not state.get("night",0) or m.town_world.raid.retreating: return
	Blast.impact(self,at,radius,power,source)

func warning(n):
	state.order=n
	state.warning_day=clock.day

func muster(n):
	if m.management.active: m.management.leave(true)
	m.day.stop_waiting()
	state.night = clock.day
	Watch.begin(self)
	state.failed = false
	state.barrage={"hits":0,"wounded":[],"trees":0}
	siege.start(siege_kind(clock.day))
	state.order = n
	m.fast_forward = false
	Engine.time_scale = 1.

func breached():
	if state.failed: return
	state.failed = true
	siege.finish()
	var grove=t.plants()
	if major(state.night):
		# Leave a seed source even after repeated losses. The same chop path
		# frees the mound, invalidates work orders and refreshes the model.
		var lost=mini(4,maxi(0,grove.size()-1))
		for i in lost: t.chop(grove[i].i)
		if state.has("barrage"): state.barrage.trees=lost
		m.story.wire.notice("PLAZA OVERRUN","%d trees lost. Replant and fortify the plaza."%lost)
	else:
		var burned=mini(2,grove.size())
		for i in burned: t.burn_plot(grove[i].i)
		if state.has("barrage"): state.barrage.burned=burned
		m.story.wire.notice("PLAZA OVERRUN","Fruit burned on %d trees. They will grow back."%burned)

func after_raid(report):
	if not t.civic.has("estate") or state.night<=0: return
	if recorder: recorder.raid_end(report)
	Watch.finish(self,report)
	var day = int(state.night)
	var approach = route(day)
	siege.finish()
	var losses=state.get("barrage",{})
	var captured=report.get("local",{}).get("port",{}).get("held",0)
	state.debrief="Knockouts  %d   •   Crates lost  %d   •   Captured  %d   •   Trees lost  %d"%[report.knocked_out,report.stolen,captured,losses.get("trees",0)]
	var scorched=losses.get("burned",0)+report.get("burned",0)
	if scorched: state.debrief+="   •   Crops burned  %d"%scorched
	if losses.get("hits",0):
		state.debrief+="\n%d blasts   •   %d residents hit"%[losses.hits,losses.wounded.size()]
		if losses.wounded.size():
			var names=[]
			for id in losses.wounded:
				var person=t.person(id)
				if person: names.append(person.name)
			if names: state.debrief+="   •   "+", ".join(names)
	state.night = 0
	var held = report.plaza_held
	state.streak = int(state.streak)+1 if held else 0
	var line = "Night %d   •   %s   •   %s"%[day,approach,"Held" if held else "Overrun"]
	state.history.push_front([line,state.debrief+"   •   %d escaped"%report.ran])
	if state.history.size()>7: state.history.pop_back()
	if final_watch(day): league.race.state.attempt.gate = held
	if state.pact>=0 and day==state.pact_day: settle_pact(held)
	m.story.say(line+"   •   "+state.history[0][1],6.)
	state.cleared=day
	resolving=false
	if clock.day>day:
		# Finish the already settled morning of a legacy continuous raid.
		resolving=true
		Turn.close.call_deferred(self,day)
		return
	if state.get("intro",false): Opening.arrive(self)
	else: m.hud.toast("Loot and repair • T or End Day when ready")

func new_day(day):
	if not t.civic.has("estate"): return
	state.reviewed=[]
	resolve_searches(day)
	state.net = t.money-state.start_cash
	state.closed = day-1
	state.start_cash = t.money
	MorningNews.daily(self,day)
	Watch.reassess(self)
	if not league.won:
		m.updates.post("Day %d closed   •   Cash change $%+d"%[day-1,state.net])

const LAB_COST = 100

func funding_row():
	var fruit = league.Lab.state(league.s).target
	if fruit=="": return {"say":"All varieties researched."}
	var days = league.Lab.remaining(t,league.s,fruit)
	if days<0: return {"say":"Staff a research bench to unlock extra funding."}
	if state.get("grant",0)==clock.day: return {"say":"Extra research funded today. New funding opens tomorrow."}
	var button = {"text":"Fund one extra day   $%d"%LAB_COST,"do":fund.bind(fruit),"off":t.money<LAB_COST}
	return {"row":fruit+"   •   %d days left"%days,"buttons":[button]}

func fund(fruit):
	var lab = league.Lab
	if state.get("grant",0)==clock.day or t.money<LAB_COST: return
	if lab.state(league.s).target!=fruit or not lab.open(league.s,fruit): return
	var duration = lab.research_days(t,fruit)
	if duration<=0 or not t.book(-LAB_COST,"civic","Lab overtime   •   "+fruit,"lab:"+str(clock.day)): return
	state.grant = clock.day
	var bred = lab.advance(league.s,float(lab.VARIETIES[fruit].cost)/duration)
	if bred!="":
		league.unlock_seeds(bred)
		league.race.discovered(bred,0,clock.day)
		league.refresh()

func options(kind):
	if kind=="Village":
		return league.s.villages.filter(func(v):return not v.seen[0])
	return league.s.heroes.filter(func(h):return h.found<0 and h.owner<0)

func ready_scouts():
	return t.with_job("scout").filter(func(p):return available(p) and not search(p))

func available(p):
	return p.hired and p.job=="scout" and p.arrives<=t.day and p.state not in ["bonked","driving"] and not p.has("away") and not t.scouted_today(p)

func search(p):
	return state.get("searches",{}).get(p.id,{})

func can_send():
	return planning() and not m.day.warned and not ready_scouts().is_empty() and (not options("Village").is_empty() or not options("Specialist").is_empty())

func assign_search(id,kind):
	var p=t.person(id)
	if not planning() or p.is_empty() or not available(p): return false
	if not state.has("searches"): state.searches={}
	if kind=="":
		state.searches.erase(id)
		return true
	if kind not in ["Village","Specialist"] or not options(kind): return false
	if search(p).get("kind","")!=kind:
		state.searches[id]={"kind":kind,"worked":0}
	if state.get("intro",false) and state.get("landed",false):
		var targets=t.with_job("scout").map(func(worker):return search(worker).get("kind",""))
		if "Village" in targets and "Specialist" in targets: state.assigned=true
	return true

# Only the first expedition of each kind gets the introductory duration.
# Half-day units keep fractional progress through daily turns and saves.
func initial(kind):
	if kind=="Village": return not league.s.villages.any(func(v):return v.seen[0])
	return not league.s.get("heroes_found",0) and not league.s.heroes.any(func(h):return h.get("by",-1)==0 and h.found>=0)

func duration(p,kind):
	if initial(kind):
		for scout in t.with_job("scout"):
			if search(scout).get("kind","")==kind and available(scout):
				if scout.id==p.id: return 2 if kind=="Specialist" else 4
				break
	return t.scout_half_days(t.level(p,"scout"))

func resolve_searches(day):
	if state.get("searched_day",0)>=day: return
	state.searched_day=day
	var reports=[]
	for p in t.with_job("scout"):
		var job=search(p)
		if not job or not available(p): continue
		if not options(job.kind):
			state.searches.erase(p.id)
			continue
		job.worked+=2
		var needed=duration(p,job.kind)
		if job.worked<needed: continue
		job.worked-=needed
		report(job.kind,p.name)
		reports.append(state.news)
		if not options(job.kind): state.searches.erase(p.id)
	if reports:
		state.news="\n".join(reports)
		state.report_day=day

func report(kind,scout_name):
	var choices=options(kind)
	if choices.is_empty():
		# A paid order in a pre-turn save lost its last available target.
		t.book(LEGACY_PATROL_COST,"civic","Scout fee returned")
		state.news = "No new contacts. Scout fee refunded."
	elif kind=="Village":
		var v = choices[0]
		league.find_village(v,0)
		v.report_day=clock.day
		state.news = scout_name+" found "+v.name+"   •   "+league.benefit_text(v)+"   •   Republic → Villages"
	else:
		var h = choices[0]
		league.discover(h,0)
		state.news = scout_name+" found "+h.name+"   •   "+h.role+"   •   K to pitch"
	m.story.wire.notice("SCOUT REPORT",state.news)

func tick():
	if not t.civic.has("estate") or not league.active: return
	# Competing guides surface candidates publicly. Pitches still use the same
	# three-day market as first discoveries made by our own scout.
	if clock.day>=3 and clock.day%2==1 and clock.minute>=720 and state.get("rival_day",0)!=clock.day:
		state.rival_day = clock.day
		var pool = options("Specialist")
		if pool: league.discover(pool.back(),1+int(clock.day/2)%3)
	# Resolve any outstanding paid guide from a legacy save once.
	if state.get("scout",{}):
		var kind=state.scout.kind
		state.scout={}
		report(kind,"Your guide")

func possible(v):
	return v.seen[0] and v.owner==-1 and state.pact!=league.s.villages.find(v) and planning() and not m.day.warned

# Honor an outstanding supply pledge from a pre-visit save.
func settle_pact(held):
	var v = league.s.villages[int(state.pact)]
	state.pact = -1
	v.erase("mandate")
	if not held:
		league.print_news(v.name+" withdrew. Visit the village to help the council.",true)
		return
	secure(v)

func secure(v):
	# Reclaiming a pact doesn't create a second pool of volunteers.
	if not v.has("recruits"):
		v.residents = []
		v.rank = int(t.civic.get("partners",0))
		v.seats = 2
		v.recruits = league.volunteers(v)
	v.trouble = ""
	v.problems = 2
	v.next = clock.day+6
	league.settle_village(v,0)
	league.print_news(v.name+" joined the network. Build a road and send a cart from Logistics.",true)

func recruit(v,index):
	if v.owner!=0 or v.get("trouble","")!="" or not v.has("recruits") or index<0 or index>=v.recruits.size(): return
	var person = v.recruits[index]
	if person.get("home",false) or v.residents.size()>=v.seats: return
	league.move_home(v,person)
	m.campaign.community.allocate()
	league.refresh()
