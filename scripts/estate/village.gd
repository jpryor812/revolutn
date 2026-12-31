extends Node
## The clock, payroll, transport, combat and recruiting systems still own their
## simulation. Only the standalone schedule and desk live here. Persist scalars
## and indices in civic.estate so manual and morning saves use the same state.
const VL = preload("res://scripts/world/village_layout.gd")
const Desk = preload("res://scripts/estate/desk.gd")
const Councils = preload("res://scripts/town/councils.gd")
const RAID = 1380
const DAWN = 360
const SCOUT_HOURS = 4
const PATROL_COST = 25
const REQUESTS = [
	["Rebuild the bridge", "wood", 5],
	["Restore the pump", "stone", 5],
	["Equip the watch", "scrap_metal", 4],
]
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
	m = game
	t = m.town_world.town
	clock = m.day.clock
	league = m.company.competition
	desk.game = self
	bounds = perimeter()
	lanterns.setup(m)
	clock.advanced.connect(tick)
	m.town_world.raid.over.connect(after_raid)
	m.day.morning.connect(new_day)

func perimeter():
	return VL.rect_world(Rect2(-68,-100,136,244))

func begin():
	t.buy_plot()
	t.civic.estate = {"scout":{}, "sent":0, "news":"", "pact":-1,
		"night":0, "failed":false, "history":[], "streak":0, "start_cash":1000,
		"net":0, "closed":0, "order":0}
	t.civic.merge({"accepted":true, "first_defense":true, "shipping":true,
		"briefed":true, "restore_grove":true, "intel":2},true)
	m.story.beats.merge({"met":true,"welcomed":true,"intro_defended":true,"raid_1":true},true)
	m.survivor.add_ammo("bananas",60)
	t.civic.bundle = t.int_cost(t.recipe("38_revolver").cost)
	m.story.craft("38_revolver")
	m.day.first_due = -2.
	m.day.second_done = true
	m.day.raided = false
	clock.hold_at = INF
	m.company.front.state.start = clock.day
	m.company.s.invited = true
	league.launch()
	m.survivor.global_position = m.town_world._on_ground(VL.PLAZA+Vector2(2.5,-4))+Vector3.UP*.12
	m.survivor.spawn_point = m.survivor.global_position
	m.survivor.velocity = Vector3.ZERO
	m.survivor.orbit.rotation.y = 0.
	m.campaign.restore()
	survey()
	m.save_morning()
	open_desk()
	m.management.set_speed(0)

func restored():
	desk.page = "Today"
	survey()

func survey():
	for x in [-44,0,44]:
		for z in range(-88,145,40):
			m.management.chart.visit(VL.at(Vector2(x,z)))

func open_desk(page := "Today"):
	if m.story.card.is_open: m.story.card.close()
	if not m.management.active: m.management.enter()
	if not m.management.active: return
	desk.show(page)
	m.management.panel.open("Missions")
	m.management.desk.refresh()

func _physics_process(_dt):
	if not m or not m.exploring: return
	var p = m.survivor
	var pos = Vector2(p.global_position.x,p.global_position.z)
	if bounds.has_point(pos): return
	var edge = pos.clamp(bounds.position+Vector2.ONE*2,bounds.end-Vector2.ONE*2)
	p.global_position = m.town_world._on_ground(edge-VL.RL.CENTER)+Vector3.UP*.2
	p.velocity = Vector3.ZERO
	m.hud.toast("Village perimeter   •   Send scouts from M to reach the interior")

func hint():
	var step = t.Freight.instruction(t)
	if step != "": return step
	if not t.civic.get("first_signed",false): return "L → Commerce → Shipping   •   Sign your first export order"
	if can_send(): return "M → Scouts   •   Choose a village or a specialist before dusk"
	if m.company.front.state.held: return "M → Watch   •   Review captives and relief"
	if not m.campaign.community.shortages().is_empty(): return "L → Settlement → Buildings   •   Address shortages before a worker leaves"
	if t.trade.open_contracts().is_empty() and t.trade.offers: return "L → Commerce → Shipping   •   Review orders before midnight"
	if league.won: return "Free play   •   L for the ledger   /   M for partners"
	return "M   Village desk    •    B   Build    •    T   "+fast_target().name

func objective():
	if m.day.warned:
		var dock = m.day.dock_wave(clock.day)
		return ["muster",false,route(clock.day)+"   •   Fortify the approach with B. Protect the plaza flag.",VL.at(VL.GATE if dock else VL.BOULDER)]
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

func strength(day):
	if not t.civic.has("estate") or not league.active: return 6
	if state.get("warning_day",0)==day: return int(state.order)
	var n = 6 + mini(20,2*int((day-1)/2)) + (4 if day%3==0 else 0)
	n += {"Easy":-2,"Normal":0,"Hard":3}[m.company.front.mode]
	n -= 3*t.perk("resist")
	if t.learned(34): n -= t.trade.sharing()
	n += int(t.civic.get("anger",0))
	if int(state.pact)>=0 and state.get("pact_day",0)==day:
		n = maxi(n,league.force_size())
	if final_watch(day): n += 10
	return clampi(n,4,48)

# Only choose existing unit types. Navigation, targeting and gunplay are
# handled by the same actors used in the exploration campaign.
func attackers(day):
	if final_watch(day): return ["heavy","sergeant","fast","sniper"]
	if day%3==0:
		return [["fast","fast"],["heavy","fast"],["sergeant","heavy"]][posmod(int(day/3)-1,3)]
	if day>=4 and day%2==0: return ["thief"]
	return []

func intel(day):
	var roles = attackers(day)
	if not roles: return "Rifle patrol   •   Cover the approach and keep the plaza clear."
	if "thief" in roles: return "Crate thieves   •   Protect the warehouse and cut off their retreat."
	if "sniper" in roles: return "Final assault   •   Sniper, heavy infantry and a sergeant."
	if "sergeant" in roles: return "Reinforced assault   •   Take the sergeant down first."
	if "heavy" in roles: return "Heavy infantry   •   Set up crossfire from your towers."
	return "Fast infantry   •   Place barriers to slow the rush."

func route(day):
	return "Dock" if m.day.dock_wave(day) else "North road"

func forecast():
	if league.won: return "Free republic   •   No more collections"
	if m.town_world.raid.active: return "%s   •   Hold the plaza"%route(int(state.night))
	var day = m.day.garrison_day()
	var count = m.company.front.estimate(strength(day))
	return "%s   •   Day %d at 11 pm   •   %s soldiers"%[route(day),day,count]

func warning(n):
	state.order = n
	state.warning_day = clock.day
	m.day.stop_waiting()
	if m.management.active: m.management.leave(true)
	m.story.wire.warn(m.day,forecast()+"\n"+intel(clock.day))

func muster(n):
	if m.management.active: m.management.leave(true)
	m.day.stop_waiting()
	state.night = clock.day
	state.failed = false
	state.order = n
	m.fast_forward = false
	Engine.time_scale = 1.

func breached():
	if state.failed: return
	state.failed = true
	var damage = 0
	for q in t.plants():
		if t.burn_plot(q.i): damage+=1
		if damage==2: break
	m.story.wire.notice("PLAZA OVERRUN","%d trees lost. Replant and strengthen the approach before tomorrow."%damage)

func after_raid(report):
	if not t.civic.has("estate") or state.night<=0: return
	var day = int(state.night)
	state.night = 0
	var held = report.plaza_held
	state.streak = int(state.streak)+1 if held else 0
	var line = "Night %d   •   %s   •   %s"%[day,route(day),"Held" if held else "Overrun"]
	state.history.push_front([line,"Knockouts  %d   •   Escaped  %d   •   Crates lost  %d"%[report.knocked_out,report.ran,report.stolen]])
	if state.history.size()>7: state.history.pop_back()
	if final_watch(day): league.race.state.attempt.gate = held
	if state.pact>=0 and day==state.pact_day: settle_pact(held)
	m.story.say(line+"   •   "+state.history[0][1]+"\nM for accounts and scouting   •   Z to rest in the plaza",8.)

func new_day(day):
	if not t.civic.has("estate"): return
	state.net = t.money-state.start_cash
	state.closed = day-1
	state.start_cash = t.money
	if not league.won:
		m.updates.post("Day %d closed   •   Cash change $%+d   •   %s tonight"%[day-1,state.net,route(day)])

const LAB_COST = 100

func funding_row():
	var fruit = league.Lab.state(league.s).target
	if fruit=="": return {"say":"All varieties researched."}
	var days = league.Lab.remaining(t,league.s,fruit)
	if days<0: return {"say":"Staff a research bench to unlock extra funding."}
	if state.get("grant",0)==clock.day: return {"say":"Extra research funded today. New funding opens at midnight."}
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

func can_send():
	return state.scout.is_empty() and state.sent!=clock.day and not m.town_world.raid.active and not m.day.warned and clock.minute+SCOUT_HOURS*60<RAID-warning_minutes() and t.money>=PATROL_COST

func send(kind):
	if kind not in ["Village","Specialist"] or not can_send() or not options(kind): return
	if not t.book(-PATROL_COST,"civic",kind+" scout","patrol:"+str(clock.day)): return
	state.sent = clock.day
	state.scout = {"kind":kind,"due":league.now()+SCOUT_HOURS*60}
	state.news = "Scouting for a "+kind.to_lower()+"."

func tick():
	if not t.civic.has("estate") or not league.active: return
	# Competing guides surface candidates publicly. Pitches still use the same
	# three-day market as first discoveries made by our own scout.
	if clock.day>=3 and clock.day%2==1 and clock.minute>=720 and state.get("rival_day",0)!=clock.day:
		state.rival_day = clock.day
		var pool = options("Specialist")
		if pool: league.discover(pool.back(),1+int(clock.day/2)%3)
	var order = state.scout
	if not order or league.now()<order.due: return
	state.scout = {}
	var choices = options(order.kind)
	if choices.is_empty():
		t.book(PATROL_COST,"civic","Scout fee returned")
		state.news = "No new contacts. Scout fee refunded."
	elif order.kind=="Village":
		var v = choices[0]
		league.find_village(v,0)
		state.news = v.name+"   •   "+league.benefit_text(v)+"   •   M → Partners"
	else:
		var h = choices[0]
		league.discover(h,0)
		state.news = h.name+"   •   "+h.role+"   •   K to pitch"
	m.story.wire.notice("SCOUT REPORT",state.news)
	if m.day.simulating(): m.day.stop_waiting()

func request(v):
	return REQUESTS[league.s.villages.find(v)%REQUESTS.size()]

func possible(v):
	return v.seen[0] and v.owner==-1 and state.pact<0 and not league.won and not m.day.warned and not m.town_world.raid.active and clock.minute<RAID-warning_minutes()

func pledge(v):
	if not possible(v): return
	var job = request(v)
	if not t.stock.spend({job[1]:job[2]}): return
	state.pact = league.s.villages.find(v)
	state.pact_day = clock.day
	v.mandate = true
	league.print_news(v.name+" accepted your shipment. Hold the plaza tonight to secure the pact.",true)

func settle_pact(held):
	var v = league.s.villages[int(state.pact)]
	state.pact = -1
	v.erase("mandate")
	if not held:
		league.print_news(v.name+" withdrew. Supply their request again to retry.",true)
		return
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
	league.print_news(v.name+" joined the network. Route a vehicle in Logistics and invite volunteers from Partners.",true)

func recruit(v,index):
	if v.owner!=0 or v.get("trouble","")!="" or not v.has("recruits") or index<0 or index>=v.recruits.size(): return
	var person = v.recruits[index]
	if person.get("home",false) or v.residents.size()>=v.seats: return
	league.move_home(v,person)
	m.campaign.community.allocate()
	league.refresh()
