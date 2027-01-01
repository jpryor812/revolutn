extends Node
## Conversations, village jobs, trade, fatigue and automatic payroll.

const VL = preload("res://scripts/world/village_layout.gd")
const Town = preload("res://scripts/town/town.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")
const Card = preload("res://scripts/ui/card.gd")
const WAKE_AFTER := 10.0           # seconds knocked out before you come round at home
const GUNS := {"38_revolver": "Banana Revolver", "hunting_rifle": "Banana Repeater"}

const Workbench = preload("res://scripts/ui/workbench_screen.gd")

var wire = preload("res://scripts/ui/telegraph.gd").new()
var bench: Control
var main: Node
var world: Node3D
var town: RefCounted
var card: CanvasLayer
var player: Node3D
## Things that have happened: welcomed, met, bargained, planted_self, carried_self, traded...
var beats := {}
var raids := []                    # each day's report
var _down := 0.0
var _loss := ""
const TIRED := 19.0 * 60.0
var _fade: ColorRect

func setup(the_main: Node, the_world: Node3D) -> void:
	main = the_main
	world = the_world
	town = world.town
	player = main.survivor
	card = Card.new()
	card.name = "Card"
	card.player = player
	add_child(card)
	bench = Workbench.new()
	bench.story = self
	var layer := CanvasLayer.new()
	layer.layer = 17
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.05, 0.03, 0.06, 0.0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	town.happened.connect(_on_happened)
	town.money_changed.connect(func(_balance,amount,reason):
		if amount>0: main.hud.income(amount,reason))
	var dispatch:=CanvasLayer.new()
	dispatch.layer=12
	add_child(dispatch)
	wire.town=town
	wire.game=main
	dispatch.add_child(wire)
	main.day.bugle.connect(_on_bugle)
	main.day.payday.connect(_on_payday)
	town.loses_workers = true
	town.guns_needed = true
	town.extra_due = func() -> int:
		var co: Node = main.company
		if co == null: return 0
		return (int(co.payroll_due()) if co.s.signed else 0) + (int(co.competition.due()) if co.competition.active else 0)
	world.raid.sighted.connect(func(_n): main.hud.announce(main.company.front.alert(),5.0))
	world.raid.arrived.connect(func(): main.hud.announce(main.company.front.alert(),3.))
	world.raid.over.connect(_on_raid_over)
	player.died_signal.connect(_on_knocked_out)
	town.trade.news.connect(_on_trade_news)

## After your first contract: time to see what's out there, on a donkey.
func _on_trade_news(kind: String, _info: Dictionary) -> void:
	if kind=="proposal":
		wire.notice("TRADE LETTER   /   "+_info.kind.to_upper(),"A rival has written with an offer. Open L → Commerce → Trade today." if main.standalone else "A rival has written with an offer. Open L → Republic → Trade before midnight.")
	if kind=="bid_results" and town.civic.get("shipping",false) and town.civic.get("bid_history",[])[0].results.any(func(o):return o.mine>0):
		wire.notice("COMPETITIVE BIDS   /   DAY %d"%_info.day,"%d awards for your company. Review the results in L → Commerce → Competitive bids."%_info.wins)
	if kind=="urgent":
		wire.notice("URGENT   /   "+_info.city.to_upper(),"%s   •   Sign today in Contracts."%town.trade.sum_text(_info) if main.standalone else "%s   •   Sail at midnight. Sign by %s in L → Shipping."%[town.trade.sum_text(_info),preload("res://scripts/ui/paper.gd").when(_info.expires)])
	if kind != "accepted" or town.civic.get("first_signed", false): return
	town.civic.first_signed = true
	if main.standalone:
		say("Signed • Check Contracts for departure and payment days.",6.)
		return
	if town.civic.has("bay"):
		town.civic.guidance=0.
		say(main.campaign.export_hint(),9.)
		return
	var donkey := "" if main.company.s.horse else " Buy Canela the donkey from Doña Remedios first ($100, G to ride)."
	card.open(func() -> Dictionary:
		return {"title": "Contract signed", "who": "DOÑA REMEDIOS", "text": "\"Good. The ship will carry what the farmers pick. Follow the north road. Search bandit tents for cash, intercept supply wagons for materials, and rescue people to join our village. M marks places you’ve discovered.%s\"" % donkey,
			"items": [{"say": "M opens the map. Villages and specialists appear as you find them."}] + ([{"say": "Check L → Shipping for the next order."}] if town.trade.offers.any(func(o): return o.get("starter", false)) else []), "close": "Will do"})

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(bench): bench.free()   # it lives outside the tree

func say(text: String, seconds := 5.0) -> void:
	main.hud.announce(text, seconds)

func has(beat: String) -> bool:
	return beats.has(beat)

func _process(dt: float) -> void:
	if not main.exploring or get_tree().paused:
		return
	if town.civic.has("guidance") and not card.is_open and not player.dead and not world.raid.active:
		var old:=float(town.civic.guidance)
		town.civic.guidance=old+dt/maxf(Engine.time_scale,.01)
		if town.civic.guidance<90 and int(old/30)!=int(town.civic.guidance/30):say(main.campaign.export_hint(),12.)
		if town.civic.guidance>=90:town.civic.erase("guidance")
	if world.raid.active and world.raid.opening and not player.dead and player.health.health<50 and not has("healing") and not card.is_open:
		beats.healing=true
		card.open(func(): return {"title":"Banana break","shortcut":KEY_H,"shortcut_action":main.campaign.eat,"who":"First defense   /   Paused","text":"Press H to eat a banana and recover 10 health, up to 100. Each one comes from your ammunition. Press X beside the boulder by the farm road to take cover.","items":[],"close":"Back to the village"})
		return
	if town.civic.get("needs_lesson",false) and not card.is_open and not world.raid.active:
		town.civic.needs_lesson=false
		var report=[]
		for stat in main.campaign.community.levels():
			if stat[0] in ["Food","Defense"]: report.append("%s   %d / %d   •   %s"%[stat[0],stat[1],stat[2],"Short" if stat[1]<stat[2] else "Covered"])
		card.open(func():return {"title":"A home for your crew","who":"TWO NEW RESIDENTS","text":"\n".join(report)+"\n\nCheck L → Settlement. Press B for a chicken coop or barricades. Arm guards in Hiring to protect us. Explore inland now. M opens the map and K shows specialists. Use L → Shipping to start exporting while you’re away.","items":[],"close":"Back to the village"})
		return
	if not has("welcomed"):
		beats["welcomed"] = true
		say("THE REPUBLIC OF PLATANERA, 1910\nYou have $%d, a moustache and a plan. The moustache is the stronger of the three." % town.money, 8.0)
	sync_fatigue()
	if not main.standalone and player.tired and not town.civic.get("warned_tired",false):
		town.civic["warned_tired"] = true
		say("You’re tired. Press Z at the plaza or beside a bed. Rest to restore sprint stamina.",7)
	if player.dead:
		_down += dt
		main.hud.death_label.text = "KNOCKED OUT\n%s\n\nYou come round at home in %d…\n\nTry a stronger weapon or bring a guard companion.\nF8   Load this morning instead" % [_loss, ceili(maxf(0.0, WAKE_AFTER - _down))]
		if _down >= WAKE_AFTER: wake_player()

func hold_reason() -> String:
	if main.standalone: return ""
	return ("Exhausted" if player.exhausted else "Tired")+"  •  Z to sleep at the plaza or a bed" if player.tired else ""

var sleeping:=false

func sleep_problem() -> String:
	if main.standalone: return "Rest follows tonight’s defense."
	if world.raid.active or main.day.first_due >= 0 and not main.day.raided: return "Defend the village first"
	if main.day.imminent(): return "Collectors approaching"
	var at: Vector3 = player.global_position
	if main.company and main.company.s.met and main.company.near(main.company.Road.CENTER+main.company.Road.DEPOT,6.): return ""
	if at.distance_to(VL.at(VL.PLAZA)) < 12: return ""
	if main.campaign.quests.by_own_bed(at): return ""
	for piece in main.build_grid.furniture.values():
		if piece.def.bed and piece.global_position.distance_to(at) < 3.0: return ""
	return "Go to the plaza or stand beside a bed to sleep"

func offer_sleep() -> void:
	var problem := sleep_problem()
	if problem != "":
		main.hud.toast(problem)
		return
	main.day.stop_waiting()
	card.open(sleep_options)

func sleep_options() -> Dictionary:
	var options=[]
	var c=main.day.clock
	for h in range(1,11):
		var wake=c.minute+60*h
		options.append({"text":"Sleep %d hour%s   •   Wake %s%s"%[h,"" if h==1 else "s",c.format_time(wake)," tomorrow" if wake>=1440 else ""],"note":rest_note(h*60.),"do":sleep_now.bind(h)})
	return {"title":"Rest","who":c.label(),"text":"Seven hours heals you fully. Under six and you tire faster when you sprint. Under three and your aim wobbles too. Workers keep going, and a bugle wakes you.","items":options,"close":"Stay up"}

## What a sleep this long (in minutes) does for you.
const FULL_HEAL := 420.0
const FULL_SPRINT := 360.0
const STEADY_AIM := 180.0
func rest_note(minutes:float) -> String:
	var out:=[]
	if minutes>=FULL_HEAL: return "Fully rested: health, sprint and aim all back to normal"
	out.append("Heals %d%% of your health"%int(minf(1.,minutes/FULL_HEAL)*100.))
	out.append("Shorter sprints" if minutes<FULL_SPRINT else "Full sprints")
	if minutes<STEADY_AIM: out.append("Wobbly aim")
	return "   •   ".join(out)

func sync_fatigue():
	player.tired=town.civic.get("rest",0)>0 or town.civic.awake>=TIRED
	player.exhausted=town.civic.get("rest",0)==2

func sleep_now(hours:=8) -> void:
	if sleep_problem() != "": return
	card.close()
	_fade.color.a = .9
	var clock: Node = main.day.clock
	var elapsed := 0.0
	sleeping=true
	for step in clampi(hours,1,10)*120:
		if world.raid.active or (main.day.imminent()): break
		clock.advance(.5)
		town.tick(.5,maxf(0.0,clock.minute-world._last_minute))
		world._last_minute = clock.minute
		elapsed += .5
	sleeping=false
	town.civic.awake=0.
	town.civic.rest=2 if elapsed<STEADY_AIM else (1 if elapsed<FULL_SPRINT else 0)
	town.civic["warned_tired"] = false
	sync_fatigue()
	if player.health:   # seven hours heals you fully; less heals a share
		player.health.heal(player.health.max_health*minf(1.0,elapsed/FULL_HEAL))
		player._push_hud()
	world.sync()
	create_tween().tween_property(_fade,"color:a",0.0,.75)
	say("You slept %dh %02dm. %s. %s" % [int(elapsed)/60,int(elapsed)%60, rest_note(elapsed), ("Boats on the river! Defend the dock." if main.day.is_river() else "The collectors are coming!") if main.day.imminent() else "The village kept working."],6.0)

# ---------------------------------------------------------------- talking

static func _money(n: int) -> String:
	return "$%d" % n

func _broke(cost: int) -> String:
	return "" if town.can_pay(cost) else "You have $%d" % town.money

func talk_elder() -> void:
	if main.standalone and not town.plot_owned:
		card.open(_first_meeting)
		return
	if main.standalone:
		main.estate.open_desk()
		return
	card.open(_elder)

func _elder() -> Dictionary:
	if main.company and not main.company.s.invited and main.company.unlocked():
		return {"title":"Beyond the plantation","who":"Doña Remedios","text":"A safe home brings people here. Find other villages yourself to meet their families. Look for gold flags and lone specialists at outposts. K opens specialists, M the map, L → Lab the banana lab.","items":[{"text":"Open the company and ride out" if main.company.s.horse else "Buy Canela   $100   •   Open the company","off":"Keep $100 beyond wages" if not main.company.s.horse and town.money<Town.price("donkey")+town.wages_due() else "","do":main.company.invite}],"close":"Later"}
	if town.civic.accepted and main.campaign.current() == "remedios":
		return main.campaign.quests.card("remedios")
	if town.civic.accepted and main.company.competition.active:
		return _company_elder()
	if town.civic.accepted: return _company_elder()
	return _first_meeting()

func _company_elder() -> Dictionary:
	return {"title":"Doña Remedios", "who":"VILLAGE MATRIARCH", "text":"“You keep the books. The founding crew earns its first pay at 11:59 pm. New hires get their first day on signing. Each worker earns $4 plus $2 per level, so level two pays $8.”",
			"items":[{"text":"Read the village requests", "do":main.campaign.open_book}] + ([] if main.company.s.horse else [{"text":"Buy Canela the donkey   •   $100","note":"G to ride or dismount. Keep enough for payroll.","off":"Short of cash after wages" if town.money<Town.price("donkey")+town.wages_due() else "","do":main.company.purchase}]) + _sucker_items(), "close":"Back to work"}

func _first_meeting() -> Dictionary:
	return {"title":"The surviving grove", "who":"DOÑA REMEDIOS   /   VILLAGE MATRIARCH", "width":740.0,
		"text":"“%s, your charter brings $1,000 and a schooner. Our family planted sixteen banana trees. Under General Bombardón’s socialist quota we hand over the fruit every day. His men cut two trees down. Yesterday they took the fruit from my grandchild’s lunch.”\n\n“You want to build a corporate state here, %s and all. You call it capitalism. I call it keeping lunch. Pay $100 for the field, give my people paid jobs and share the profits when we ship our fruit. First, help us turn the collectors away.”" % [town.civic.name,town.civic.company],
		"items":[{"text":"Defend the village   ·   Buy the field for $100" if not town.plot_owned else "Defend the village",
			"note":"Hire Lupe and Beto, then assemble the revolver at the workbench." if main.standalone else "The soldiers will be here in one game hour (40 seconds). I’ll leave the kit at the workbench. Use these 20 bananas for your Banana Revolver. Lupe and Beto are already guarding the village. Review your 12 employees in L → Hiring.",
			"off":"" if town.plot_owned else _broke(Town.price("plot")), "do":_accept}], "close":"Give me a minute"}

func _accept() -> void:
	if town.civic.accepted or (not town.plot_owned and not town.buy_plot()):
		return
	town.civic.accepted = true
	if main.standalone:
		card.close()
		town.civic.bundle=Town.int_cost(Town.recipe("38_revolver").cost)
		player.add_ammo("bananas",60)
		say(main.estate.hint(),5.)
		return
	town.civic.bay = "grove"
	town.civic["first_defense"] = false
	town.civic["shipping"] = false     # Captain Hale docks once the grove is restored
	main.company.front.state.start=main.day.clock.day
	main.company.front.state.orders.clear()
	beats["met"] = true
	town.civic["bundle"] = Town.int_cost(Town.recipe("38_revolver").cost)
	player.add_ammo("bananas",20)
	main.day.first_due = main.day.clock.minute + 60.0 - main.day.FIRST_WALK
	main.company.front.prepare_forecasts()
	main.day.clock.hold_at = INF
	card.close()
	say("Follow the diamond to the workbench inside the old house. Press E to use the kit.\nL opens the live journal. Press Space there to pause the countdown.", 7.0)

func _sucker_items() -> Array:
	var full: bool = town.plants().size() + town.suckers >= town.capacity()
	var off := "Buy the field first" if not town.plot_owned else ("Field full" if full else "")
	var upgrades: Array=[]
	if town.expansion_price()>0:
		upgrades.append({"text":"Expand field   •   %d to %d trees   $%d"%[town.capacity(),town.capacity()+4,town.expansion_price()],"note":"Open more planting mounds. Keep enough for payroll.","off":"Keep wage money aside" if town.money<town.expansion_price()+town.wages_due() else off if not town.plot_owned else "","do":town.expand})
	return upgrades+[{"text":"Set aside one crate for planting", "note":"%d stored • %d reserved. A farmer plants it, or hold E at a mound. First bunch in 24 game hours." % [town.count("store"), town.suckers],
		"off":off if off != "" else ("Store a full crate first" if town.count("store") < 1 else ""), "do":town.earmark},
		{"text":"Cross two crates   ·   Sun Gold (+$4 per sale)", "do":town.earmark.bind(true),
		"off":off if off != "" else ("Requires a level 3 farmer" if not town.expert("farmer") else ("Needs two stored crates" if town.count("store") < 2 else ""))}]

var crew_book:=preload("res://scripts/town/crew_book.gd").new()

## Hiring lives in the business journal now (the old J jobs page is gone).
func open_crew() -> void:
	if not town.plot_owned:
		main.hud.toast("Nobody works for a man without a field. See Doña Remedios.")
		return
	main.campaign.open_tab("Hiring")

func _crew_note() -> String:
	var idle: int = town.with_job("idle").size() + town.present().filter(func(p): return not p.hired).size()
	return "%d of %d hired, %d without a job" % [town.hired().size(), town.present().size(), idle]

## Why this person can't take that job right now, "" if they can.
func _blocked(p: Dictionary, job: String) -> String:
	if crew_book.t != town: crew_book.prepare(self)
	return crew_book.job_block(p, job)

func _set_job(id: String, job: String) -> void:
	var p: Dictionary = town.person(id)
	var why: String = town.lock_reason(p) if town.shift_left(p)>0 else ("" if p.job == job else _blocked(p, job))
	if why != "":
		main.hud.toast("%s: %s" % [p.name, why])
		return
	if not p.hired:
		var cost: int = 0 if p.get("special", false) else ceili(Town.wage_at(town.own_level(p, job)))
		if town.money < cost:
			main.hud.toast("%s wants $%d for the day. You have $%d." % [p.name, cost, town.money])
			return
		town.hire(id, job)
		beats["hired"] = true
		main.hud.toast("Paid %s $%d for today: \"%s\"" % [p.name, cost, p.thanks])
	elif p.job == job:
		town.assign(id, "idle")
	elif not town.assign(id, job):
		main.hud.toast(("You promised %s only %s work" % [p.name, Town.JOB_NAMES[p.only].to_lower()]) if p.get("only", "") != "" else "%s is out on the road" % p.name)

## Botanists work for the banana lab, which opens with the company wire in Chapter 2.
func lab_open() -> bool:
	return main.company != null and main.company.competition.active

## Lumberjacks are a Chapter 2 job: the button appears once the mountain road is open.
func lumber_open() -> bool:
	return main.company != null and (main.company.s.invited or main.company.s.met)

## Shops you've built, for the second row on the talk card.
func _shop_row(p: Dictionary) -> Array:
	var built: Array = Town.Shops.LIST.keys().filter(func(id): return town.civic.get("shops", {}).has(id))
	return [] if built.is_empty() else [{"row": "Shop", "buttons": _job_buttons(p, built)}]

func _job_buttons(p: Dictionary, jobs: Array = ["farmer", "shipper", "guard", "logger", "miner", "botanist", "recruiter"]) -> Array:
	var out := []
	if town.civic.has("estate") and "farmer" in jobs:
		jobs=jobs.duplicate()
		jobs.insert(1,"scout")
	for job in jobs:
		var why: String = "" if p.hired and p.job == job else _blocked(p, job)
		out.append({"job":job,"text": "%s %d" % [Town.JOB_NAMES[job],town.level(p,job)], "on": p.hired and p.job == job, "off": why != "", "do": _set_job.bind(String(p.id), job), "width": 128.0 if job in ["logger","shipper"] else 104.0,
			"tip": (why + "\n\n" if why != "" else "") + _job_tip(p, job) + (("\n\nSalaried, whatever the job." if p.get("special", false) else "\n\nLevel %d   •   %s a day." % [town.level(p, job), Town.wage_text(Town.wage_at(town.own_level(p, job)))]))})
	return out

## The pencil note beside a job tag: what this person would actually do in it.
func _job_tip(p: Dictionary, job: String) -> String:
	if town.civic.get("charter",false):
		var grade:int=town.level(p,job)
		if job in Town.Shops.LIST:
			return "Serves %d customers a day at most, 8 am–8 pm. Each crate supplies 30 units at $%.2f each before variety bonuses."%[(4+grade)*30,Town.Shops.unit_cents(town,job)*.01]
		match job:
			"scout": return "Choose a village or specialist search with M. Level %d saves %.1f days from the 10-day search."%[grade,grade*.5]
			"farmer": return "+%d%% daily yield, including drivers. "%grade+town.growth_label() if main.standalone else "Level %d shortens every tree’s cycle by %d minutes. "%[grade,grade*Town.Economy.MINUTES_PER_LEVEL]+("Drivers keep this bonus. " if town.civic.has("estate") else "")+town.growth_label()
			"shipper": return "Adds %d%% to the price and quantity of new private offers after seven full days of export duty."%grade
			"botanist": return "Needs a research bench. Each level above one cuts three days from base research time."
			"recruiter": return "Needs a powered radio tower. One arrival per %.2f days with current bonuses."%(main.campaign.community.radio_period(town,p)/1440.)
	if job=="stand":
		var crowd:Vector2i=town.Shops.crowd(town,p)
		return "Sells bananas at $0.50 each, 8 am to 8 pm. At sales level %d, %d–%d people stop by each day and buy two apiece. Each level brings five more. Uses about a crate for every five customers."%[town.level(p,job),crowd.x,crowd.y]
	if job in Town.Shops.LIST: return "Serves customers at "+Town.Shops.LIST[job][0]+" from 8 am to 8 pm."
	var lv:int=town.level(p,job)
	match job:
		"farmer":
			return "Plants and harvests for the warehouse. Can drive a freight vehicle instead. Makes every tree bear %d minutes sooner, and farmers add up: trees bear every %s now. %s"%[10*lv,Town.span(town.grow_minutes()),"Can mix Sun Gold." if lv>=3 else "Sun Gold needs a level 3 farmer."]
		"shipper":
			return "Gets buyers to pay %d%% more on every new contract. Salespeople add up. Your best salesperson's level also opens bigger ports, and from level 3 new orders get an extra day."%town.sales_cut(p)
		"guard":
			return "%d%% of throws land within 25 m, fewer at longer range. Adds %d to defense with a gun. %s"%[roundi(town.guard_accuracy(p)*100),town.guard_defense(p),"20% shorter wait between throws." if town.guard_interval_factor(p)<1 else "Effective level 3 cuts the wait between throws by 20%."]
		"logger":
			return "Sends %d wood every %d hours. Each level is 4 hours faster."%[town.data().work.lumber_yield,town.load_minutes(p,job)/60.]
		"miner":
			return "Sends %d stone and %d metal every %d hours. Each level is 4 hours faster."%[town.data().work.mine_stone,town.data().work.mine_metal,town.load_minutes(p,job)/60.]
		"botanist":
			return "Earns %d research point%s each morning for the banana lab (L → Lab). One point per level."%[town.level(p,job),"" if town.level(p,job)==1 else "s"]
		"recruiter":
			return "Brings settlers %d hours sooner from a radio tower. They come every 72 hours less everyone's share, never under %d. One recruiter per tower."%[town.radio_hours(p),main.campaign.community.SOONEST]
	return ""

func _talent(p: Dictionary) -> String:
	return "%s · Lv %d" % [Town.JOB_NAMES[p.job],town.level(p,p.job)] if p.hired and p.job != "idle" else "Free"


func promote(p):
	if not town.learned(23) or town.day<town.civic.get("promotion_day",0) or not p.hired or p.job=="idle":return
	var key=p.id+town.craft_of(p.job)
	town.civic.xp[key]=int(town.civic.xp.get(key,0))+16
	town.civic.promotion_day=town.day+3
	say(p.name+" promoted • "+town.JOB_NAMES[p.job])

func talk_person(id: String) -> void:
	if main.standalone and main.estate.Opening.talk(main.estate,id): return
	if main.campaign.request_for(id) != "":
		main.campaign.follow(id)
		return
	card.open(func() -> Dictionary:
		var p: Dictionary = town.person(id)
		var out := {"width":820.0,"title": p.name, "who": ("%s  ·  %s" % [Town.JOB_NAMES[p.job], _doing(p)]).to_upper() if p.hired else "LOOKING FOR WORK  ·  $4 A DAY PLUS $2 PER LEVEL", "corner": _money(town.money),
			"text": p.about + ("" if String(p.get("gun","")) == "" else "\nCarries a %s." % GUNS[p.gun]) + "\n\n\"" + (p.thanks if p.hired else p.line) + "\""}
		if not town.plot_owned:
			out.items = [{"say": "Buy the field first: Doña Remedios is in the plaza."}]
		else:
			out.items = [{"row": "Job" if p.hired else "Hire as", "tag": _talent(p), "buttons": _job_buttons(p)},
				{"text": "The whole crew", "note": _crew_note(), "do": func(): crew_book.open(self)}]
			for row in _shop_row(p): out.items.insert(1, row)
			if p.hired and p.job == "guard":
				if not town.traveling(p): out.items.insert(1, main.campaign.posts(p))
				out.items.insert(1,main.expedition.guard_option(p))
			if p.hired:
				if town.learned(23) and p.job!="idle" and town.level(p,p.job)<town.MAX_LEVEL:
					var due=town.civic.get("promotion_day",0)
					out.items.append({"text":"Promote • +1 "+town.JOB_NAMES[p.job],"off":"Available Day %d"%due if due>town.day else "","do":promote.bind(p)})
				out.items.append({"text": "Let %s go" % String(p.name).split(" ")[0], "note": "No refund on today's pay. Future wages stop.", "quiet": true, "off": town.lock_reason(p), "do": func(): town.dismiss(id)})
		out.close = "Carry on"
		return out)

func _doing(p: Dictionary) -> String:
	if p.job=="scout" and p.state=="idle": return "Searching for a "+main.estate.search(p).kind.to_lower() if main.estate.search(p) else "Choose a target with M"
	if p.state == "chopping": return "Digging ore" if p.job == "miner" else "Cutting timber"
	return {"idle": "waiting for a job", "walking": "on the way", "tending": "minding a plant", "planting": "planting", "harvesting": "cutting a bunch",
		"lifting": "picking up a crate", "loading": "taking crates from the storehouse", "stowing": "putting crates down", "driving": "on the road",
		"guarding": "watching the north", "hiding": "indoors until it's over", "bonked": "seeing stars", "resting": "having a breather"}.get(p.state, p.state)

# ---------------------------------------------------------------- workbench, cart, storehouse, dock

## The bench is a screen of its own (ui/workbench_screen.gd). `at`: one you built yourself.
func open_workbench(at := Vector3.INF) -> void:
	bench.open(at)

func buy_repeater() -> void:
	if not town.buy_repeater(): return
	player.give_weapon("hunting_rifle", true)
	player.switch_to_id("hunting_rifle")
	Sfx.play_ui(self, "cash", -6.0)
	card.close()
	say("The %s. \"Reaches the far side of the bridge,\" says Hale. \"Mostly.\"" % GUNS["hunting_rifle"], 5.0)

func _repeater_item() -> Dictionary:
	if town.crafted.has("hunting_rifle"): return {}
	return {"text":"Buy the Banana Repeater   •   $%d"%town.REPEATER_PRICE,"note":"Longer reach than the revolver. Once you own one, craft more at the workbench.","off":_broke(town.REPEATER_PRICE),"do":buy_repeater}

func _equip_new(id:String) -> void:
	player.give_weapon(id, true)
	player.switch_to_id(id)
	player.mag = mini(player.mag, int(player.ammo.get("bananas",0)))
	player.add_ammo("bananas", -player.mag)
	Sfx.play_ui(self, "reload", -4.0)

func craft(id: String) -> void:
	if town.crafted.has(id) or not town.craft(id):   # your own gun, the first of its kind
		return
	_equip_new(id)
	card.close()
	if id=="38_revolver" and main.standalone:
		if main.estate.state.get("intro",false): main.estate.end_day.call_deferred()
		say("Lupe and Beto guard the village. Left click to shoot, R to reload, X for cover.",5.)
	elif id == "38_revolver":
		say("The %s. It's beautiful, and slightly ripe.\nLeft click to throw, R to reload. L → Hiring • Choose Guard beside Lupe and Beto. X takes cover beside the farm boulder." % GUNS[id], 6.0)
	else:
		say("The %s. Reaches the far side of the bridge." % GUNS[id], 4.0)

func _ammo_item() -> Dictionary:
	var off := ""
	if player.weapons.is_empty():
		off = "Nothing to fire it with yet"
	elif town.count("store") <= 0:
		off = "No crates in the storehouse"
	return {"text": "Break open a crate: %d shots" % town.shots_per_crate(), "note": "%d in the storehouse. On a contract that crate would fetch $%d." % [town.count("store"), town.trade.next_offer()],
		"do": take_ammo, "off": off}

## O beside (or holding) a crate: open it on the spot for bananas.
func open_crate(id: int) -> void:
	if world.carried == id: world.carried = 0
	if town.open_crate(id):
		player.add_ammo("bananas", town.shots_per_crate())
		Sfx.play_ui(self, "pluck", -6.0)
		main.hud.toast("+%d bananas" % town.shots_per_crate())

func take_ammo() -> void:
	if town.fire_crate("you"):
		player.add_ammo("bananas", town.shots_per_crate())
		Sfx.play_ui(self, "pluck", -6.0)

func _toggle_shipping() -> void:
	town.auto_cart = not town.auto_cart
	if not town.auto_cart: town.cancel_send()

func _shipping_item() -> Dictionary:
	return {"row":"Automatic delivery","note":"Staff a dock vehicle in Logistics. %d crates held in storage." % town.reserve,
		"buttons":[{"text":"On" if town.auto_cart else "Off","on":town.auto_cart,"do":_toggle_shipping}]}

func open_cart() -> void:
	card.open(func() -> Dictionary:
		var out := {"title": "The horse cart", "corner": _money(town.money), "close": "Done"}
		if not town.cart.built:
			var cost := Town.cart_cost()
			out.who = "%s, AND ONE HORSE" % Inventory.format_cost(cost).to_upper()
			out.text = "Twelve crates a trip instead of one under each arm. The horse is extra. She knows."
			out.items = [{"text": "Build the cart and buy the horse  ($%d)" % Town.price("horse"), "note": "You have %d wood and %d metal." % [Inventory.count("wood"), Inventory.count("scrap_metal")],
				"do": func():
					if town.build_cart():
						Sfx.play_ui(self, "cash", -8.0)
						card.close(), "off": town.cart_problem()}]
			return out
		var aboard: int = town.count("cart")
		out.who = "%d OF %d CRATES ABOARD  ·  %d in the storehouse" % [aboard, town.cart_room(), town.count("store")]
		out.text = _cart_state()
		var worth := 0
		for i in aboard:
			worth += town.trade.next_offer()
		out.items = [
			{"text": "Send it to the dock" if not town.cart.asked else "Hold it here", "note": "Sells for about $%d. A salesperson drives; it's back in about an hour." % worth,
				"do": func():
					if town.cart.asked:
						town.auto_cart = false
						town.cancel_send()
					else:
						town.send_cart()
						card.close(), "off": town.send_problem() if not town.cart.asked else ""},
			{"row": "Reserve for planting or ammo", "note": "Crates your farmers leave in the storehouse. One crate is %d shots." % town.shots_per_crate(),
				"buttons": [{"text": "−", "width": 44.0, "do": func(): town.set_reserve(town.reserve-1)}, {"text": str(town.reserve), "width": 44.0, "on": true}, {"text": "+", "width": 44.0, "do": func(): town.set_reserve(town.reserve+1)}]},
			_shipping_item()]
		return out)

func _cart_state() -> String:
	match String(town.cart.state):
		"out": return "On its way down to the dock."
		"unloading": return "At the dock, being unloaded and complained about."
		"home": return "On its way back."
	if town.cart.asked:
		return "Waiting for a salesperson to climb up."
	if town.count("cart") == 0:
		return "Parked and empty. Bring crates over yourself."
	return "Parked. The horse has eaten one banana and is being very open about it."

func open_storehouse() -> void:
	if town.civic.get("charter",false) and not town.storage_limit():
		main.campaign.open_tab("Production")
		return
	card.open(func() -> Dictionary:
		var n: int = town.count("store")
		var stock="%d / %d CRATES" % [n,town.storage_limit()]
		if main.standalone:
			stock="%d / %d USED  ·  %d INSIDE" % [town.storage_used(),town.storage_limit(),n]
		return {"title": "The storehouse", "who": stock+"  ·  "+_store_age(), "corner": _money(town.money),
			"items": [
				_sucker_items()[0],
				_shipping_item(),
				_ammo_item(),
				{"text": "Pick one up", "note": "Stock the warehouse. A farmer drives your cart to the docks.", "do": func():
					if n > 0 and world.carried == 0:
						pick_up(int(town.crates_at("store")[-1].id))
						card.close(), "off": "Visit in person to carry a crate" if world.overhead else "There's nothing here yet" if n == 0 else ("Your hands are full" if world.carried > 0 else "")},
				{"row": "Reserve for planting or ammo", "note": "Farmers leave these in storage. The goat protects the last three on Easy.",
					"buttons": [{"text": "−", "width": 44.0, "do": func(): town.set_reserve(town.reserve-1)}, {"text": str(town.reserve), "width": 44.0, "on": true}, {"text": "+", "width": 44.0, "do": func(): town.set_reserve(town.reserve+1)}]}],
			"close": "Done"})

func _store_age() -> String:
	var list: Array = town.crates_at("store")
	if list.is_empty():
		return "EMPTY, AND THE GOAT IS BORED"
	var worst := INF
	for c in list:
		worst = minf(worst, town.trade.hours_left(c)/town.storage_rate())
	return "OLDEST TURNS IN %d H" % maxi(0, int(worst)) if worst > 0 else "SOMETHING IN HERE HAS TURNED"

func dock_action() -> String:
	var crate:Dictionary=town.crate(world.carried)
	if town.trade.rotten(crate): return "Discard spoiled fruit"
	if crate.get("bought",false) and town.trade.loading==0: return "Put down purchased crate"
	if town.trade.galley_open(): return "Sell to the galley  (+$%d now)"%town.offer(crate)
	if not town.trade.loadable([crate]).is_empty(): return "Load for departure  •  Paid on return"
	return "No matching boat   •   Send to storage"

func open_dock() -> void:
	var q: Node = main.campaign.quests
	if not town.civic.get("shipping", false):
		if q.current()=="alcazar" and q.heard("alcazar"):
			card.open(func():return {"title":"Cottage supplies","who":"CAPTAIN HALE","text":"The family needs eight wood, two metal, two stone and two cloth. You only pay for what’s missing.",
				"items":[{"text":"Buy cottage supplies   •   $%d"%q.bill(),"off":"Ready to build • B at the green plot" if q.bill()==0 else _broke(q.bill()),"do":q.buy_kit}]+([{"text":"Sell all watches and necklaces   •   $%d"%main.campaign.valuables(),"do":main.campaign.sell_valuables}] if main.campaign.valuables()>0 else [])+_material_rows(true),"close":"Back to town"})
			return
		card.open(func() -> Dictionary:
			return {"title": "Captain Prudence Hale", "who": "S.S. MODEST PROFIT  ·  not loading", "corner": _money(town.money),
				"text": "\"Nothing to sell me yet. Come back once there's a grove worth shipping. I do have one thing for sale, mind.\"", "items": [_repeater_item()].filter(func(i): return not i.is_empty())+_material_rows(false), "close": "Aye aye"})
		return
	beats["traded"] = true
	card.open(func() -> Dictionary:
		var items := []
		items.append(main.expedition.market_row())
		var valuables:int=main.campaign.valuables()
		if valuables>0:
			items.append({"text":"Sell all watches and necklaces   •   $%d"%valuables,"tip":"%d watches and %d necklaces at $4 each"%[town.civic.watch,town.civic.get("necklace",0)],"do":main.campaign.sell_valuables})
		if q.current()=="alcazar" and q.heard("alcazar") and not q._house_ready() and q.bill()>0:
			items.append({"text":"Buy cottage supplies   •   $%d"%q.bill(),"note":"Missing only   •   "+Inventory.format_cost(Inventory.missing(q.HOUSE)),"off":_broke(q.bill()),"do":q.buy_kit})
		if world.carried > 0:
			items.append({"text": dock_action(), "do": put_down})
		items.append_array(_material_rows(true))
		for id in ["necklace","gear","watch","crystal"]:
			var n:int=town.civic.get(id,0)
			var buttons:=[]
			if id in ["necklace","crystal"]:
				buttons.append({"text":"Buy 1   $%d"%Town.TRINKET_PRICE,"width":124.0,"off":_broke(Town.TRINKET_PRICE)!="","tip":_broke(Town.TRINKET_PRICE),"do":func():
					if town.buy_trinket(id): Sfx.play_ui(self,"cash",-10.0)})
			if Town.SALES.has(id): buttons.append(_sell_button(id,1,n))
			items.append({"row":id.capitalize(),"note":"You have %d. %s"%[n,{"necklace":"Take it apart at a workbench for a crystal.","watch":"Take it apart at a workbench for a gear.","gear":"A generator needs three.","crystal":"A generator needs two."}[id]],"buttons":buttons})
		if not _repeater_item().is_empty(): items.append(_repeater_item())
		items.append({"text":"Buy a banana crate   •   $%d"%town.crate_cost(""),"note":"Goes straight into your hands. Carry it to an empty mound and hold E to plant it.","off":"Visit in person to carry a crate" if world.overhead else ("Your hands are full" if world.carried>0 or town.count("pack")>=2 else _broke(town.crate_cost(""))),"do":buy_crate})
		for fruit in town.civic.get("varieties",[]):
			if fruit=="Gros Michel": continue
			var price=town.crate_cost(fruit)
			items.append({"text":fruit+" crate   •   $%d"%price,"off":"Visit with free hands" if world.overhead or world.carried>0 or town.count("pack")>=2 else _broke(price),"do":buy_crate.bind(fruit)})
		items.append_array(_sucker_items().slice(0, 1))
		items.push_front({"text": "Read the cables  (L → Shipping)", "note": "Contracts from buyers abroad, the pier, the sea chart and improvements.", "do": func():
			card.close()
			main.cables.open.call_deferred()})
		return {"title": "Captain Prudence Hale", "who": "S.S. MODEST PROFIT  ·  open day and night", "corner": _money(town.money),
			"text": "\"%s\"" % _captain(), "items": items, "close": "Aye aye"})

func buy_crate(fruit:="") -> void:
	if town.count("pack")>=2 or world.carried > 0: return
	var id: int = town.buy_crate(fruit)
	if id == 0: return
	world.carried = id
	Sfx.play_ui(self, "cash", -8.0)
	card.close()
	say("You're carrying a banana crate. Hold E at an empty mound in the field to plant it.", 6.0)

## Building materials. You buy in lots of four and sell as little as Hale will take (town.gd `SALES`).
const LOT := 4
func _material_rows(buying: bool) -> Array:
	var out := []
	for id in ["wood", "scrap_metal", "cloth", "stone"]:
		var have: int = Inventory.count(id)
		if not buying and have <= 0: continue
		var word: String = "metal" if id == "scrap_metal" else id
		var cost: int = town.material_bill(id,LOT)
		var buttons := []
		if buying:
			var off: String = "Set aside $100 for the field" if not town.plot_owned and town.money-cost < Town.price("plot") else _broke(cost)
			buttons.append({"text": "Buy %d   $%d" % [LOT, cost], "width": 124.0, "off": off != "", "tip": off, "do": func():
				if town.buy_material(id, LOT): Sfx.play_ui(self, "cash", -10.0)})
		buttons.append(_sell_button(id, 1, have))
		buttons.append(_sell_button(id, LOT / int(Town.SALES[id][0]), have))
		out.append({"row": word.capitalize(), "note": "You have %d" % have, "buttons": buttons})
	return out

func _sell_button(id: String, lots: int, have: int) -> Dictionary:
	var n: int = lots * int(Town.SALES[id][0])
	return {"text": "Sell %d   $%d" % [n, lots * int(Town.SALES[id][1])], "width": 116.0, "off": have < n, "do": sell_material.bind(id, lots)}

func sell_material(id: String, lots := 1) -> bool:
	if town.sell_material(id, lots) < 0: return false
	Sfx.play_ui(self, "cash", -10.0)
	return true

func _captain() -> String:
	var t: RefCounted = town.trade
	var c: Dictionary = t.contract(t.loading)
	if c.get("state", "") == "open":
		return "Loading for %s. We sail as soon as the full order is aboard. %d crates on my pier. Bring me fruit that'll still be yellow when it gets there." % [c.city, town.count("ship")]
	return "I can buy %d more crates today at $%d each. Extra fruit waits for an export order. L → Shipping shows contracts." % [int(t.data().spot.per_day)-t.spot_today, t.spot_price()]

# ---------------------------------------------------------------- the player's own two hands

func pick_up(id: int) -> bool:
	if town.count("pack")>=2:
		say("Unload your two crates at the storehouse or dock first.")
		return false
	if world.carried > 0 or not town.take_crate(id):
		return false
	world.carried = id
	beats["carried_self"] = true
	Sfx.play_ui(self, "thud", -14.0)
	return true

func put_down() -> String:
	if world.carried == 0:
		return ""
	var id: int = world.carried
	world.carried = 0
	var at: Vector2 = Vector2(player.global_position.x, player.global_position.z) - world.RL.CENTER
	var fwd: Vector3 = -player.visual.global_basis.z
	var went: String = town.put_crate(id, at + Vector2(fwd.x, fwd.z) * 0.8)
	if went == "dock":
		match town.crate(id).get("at",""):
			"sold": main.hud.toast("Galley sale   •   $%d"%town.trade.spot_price())
			"ship": main.hud.toast("Cargo staged for the next departure")
			"store": main.hud.toast("Returned to storage")
			"loose": main.hud.toast("Storage full • Crate beside warehouse")
			"spoiled": main.hud.toast("Spoiled crate discarded")
	elif went == "cart":
		main.hud.toast("On the cart: %d of %d" % [town.count("cart"), town.cart_room()])
	return went

# ---------------------------------------------------------------- what happens

func _on_happened(kind: String, info: Dictionary) -> void:
	match kind:
		"grove":
			say("Grove restored! Both saplings count now. Teal suit unlocked in L • Wardrobe.",6)
		"timber":
			main.hud.toast("%s delivered %s" % [info.who, "%d stone and %d metal" % [town.data().work.mine_stone, town.data().work.mine_metal] if info.get("job","")=="miner" else "%d wood" % town.data().work.lumber_yield])
		"low_cash":
			tell("That leaves $%d for $%d due at day close. Three missed paydays pause partner harvests and a worker may quit. Click again to spend anyway." % [info.left, info.bill], 7.0)
		"walked_out":
			tell("%s quit for good. You were $%d short on wages." % [info.name, info.missing], 10.0)
		"unarmed":
			tell("%s has no gun. Craft one at the workbench, then hand it over." % info.who, 7.0)
		"ripe":
			if not has("ripe"):
				beats["ripe"] = true
				say("The first bunch is ripe!\nFarmers will cut it, or hold E at the plant yourself.", 5.0)
		"stored":
			if not has("stored"):
				beats["stored"] = true
				say("First crate in the storehouse.\nUse L to reserve it for planting. A farmer will plant it, or hold E at an empty mound.", 5.0)
		"cart_built":
			say("One cart, one horse. She has looked at you and drawn her own conclusions.", 5.0)
		"cart_sent":
			say("The cart is off to the dock with %d crate%s." % [int(info.crates), "s" if int(info.crates) != 1 else ""], 4.0)
		"load_sold":
			beats["sold"] = true
			say("Cart unloaded   •   $%d earned today   •   %d waiting at the pier" % [int(town.summary().sales), town.count("ship")], 4.0)
		"sold":
			if info.went=="sold" and not has("first_cash"):
				beats.first_cash=true
				say("First galley sale   •   +$%d. The galley buys four crates a day. Open L → Shipping to compare export orders."%info.price,7.)
			elif info.went=="pier" and not has("first_pier"):
				beats.first_pier=true
				say("Fruit waiting at the pier. Press O to check the loading order. Contracts pay when the full shipment arrives.",7.)
		"bonked":
			main.hud.toast("%s is down! Hold E beside them to wake them." % town.person(info.id).name)
			if not town.civic.get("revive_told", false):
				town.civic.revive_told = true
				if DisplayServer.get_name() != "headless" and not card.is_open: card.open(revive_card.bind(String(info.id)))
		"crate_fired":
			if info.by == "guards":
				main.hud.toast("The guards have broken open a crate: %d left in the storehouse" % town.count("store"))
		"stolen":
			main.hud.toast("A soldier got away with a crate!")

## The first time anyone goes down: what it means and what to do.
func revive_card(id: String) -> Dictionary:
	var who: Dictionary = town.person(id)
	return {"title": "%s is down!" % who.name, "who": "HOW TO WAKE SOMEONE", "items": [
		{"say": "1.   Run to them. The yellow marker on your compass and mini map shows where."},
		{"say": "2.   Stand beside them and hold E. It takes %d bananas out of your gun's supply." % town.revive_bananas},
		{"say": "3.   Out of bananas? Open a crate at the storehouse" + (", or take the spares by the farm boulder." if world.raid.opening else ".")},
		{"say": "They're on their feet again at once." if world.raid.opening else "Be quick: soldiers carry off anyone left lying for half a minute.", "color": Color("a3281c")}],
		"close": "Go and help"}

## Whoever you should be running to, until you've woken somebody once. {} when nobody's down.
func someone_down() -> Dictionary:
	if town.civic.get("revived", false) or not town.civic.get("revive_told", false): return {}
	var best := {}
	var here := Vector2(player.global_position.x, player.global_position.z) - VL.RL.CENTER
	for p in town.present():
		if p.state != "bonked": continue
		if best.is_empty() or p.pos.distance_to(here) < best.pos.distance_to(here): best = p
	return best

## Shown on foot and on the overhead map.
func tell(words: String, seconds := 5.0) -> void:
	main.hud.announce(words, seconds)
	if main.management and main.management.active: main.management.message(words)

func _on_bugle(count: int) -> void:
	if main.standalone:
		main.estate.warning(count)
		return
	var river:bool=main.day.is_river()
	var spotter:Dictionary=town.lookout("dock" if river else "road")
	var detail:String=main.company.front.warning(main.company.front.day_plan())
	if detail.is_empty(): detail="Soldiers sighted   •   %d"%count
	if river and spotter.is_empty():
		detail="No lookout at the dock. Direction unknown."
	elif not spotter.is_empty():
		detail="%s reports from the %s\n%s"%[spotter.name,"dock" if river else "road",detail]
	wire.warn(main.day,detail)

func _on_raid_over(report: Dictionary) -> void:
	if report.get("retake",false): return
	if not town.civic.get("first_defense",true): beats["raid_1"]=true
	town.civic["first_defense"] = true
	report = report.duplicate()
	report["day"] = town.day
	raids.append(report)
	beats["raid_%d" % town.day] = true
	if main.standalone: return
	var lines: PackedStringArray = []
	if report.get("north",false):
		say("Company dispatch   •   %d knocked out, %d ran, %d loads lost  •  L for details"%[report.knocked_out,report.ran,report.stolen],8.)
		return
	if int(report.stolen) == 0:
		lines.append("The collectors are leaving empty-handed. The harvest is ours.")
	else:
		lines.append("They're gone, and %d crate%s with them." % [int(report.stolen), "s" if int(report.stolen) != 1 else ""])
	lines.append("%d knocked out, %d ran." % [int(report.knocked_out), int(report.ran)] + ("  %d stolen crate%s dropped: bring %s in." % [int(report.dropped), "s" if int(report.dropped) != 1 else "", "them" if int(report.dropped) != 1 else "it"] if int(report.dropped) > 0 else ""))
	if not has("intro_defended"):
		beats["intro_defended"] = true
		beats["raid_1"] = true
		lines.append("L  •  The villagers have requests. You earned the golden hat!")
	say("\n".join(lines), 8.0)

func _on_knocked_out() -> void:
	if main.campaign and main.campaign.c.has("drops"):
		main.campaign.c.drops.clear()
		main.campaign.works.refresh()
	_down = 0.0
	_loss = "Inside town • Cash and equipment safe"
	var pos := player.global_position
	if main.campaign.bay.busy():
		_loss="Bahía Bonita • Checkpoint saved"
		return
	if main.standalone or VL.RL.in_claim(pos.x,pos.z,-0.5): return
	if world.carried > 0:
		put_down()
	var fee := clampi(town.money,0,5)
	if fee: town.book(-fee,"mishap","Knocked out outside town")
	_loss = "Outside town • Lost $%d" % fee
	var kit:Dictionary = player.kit_state()
	if kit.slot < 0 or kit.slot >= kit.weapons.size(): return
	var gun:Dictionary = kit.weapons[kit.slot]
	var id := String(gun.id)
	if town.learned(19) and town.civic.get("escape_day",-1)!=town.day:
		town.civic.escape_day=town.day
		_loss+=" • Escape Artist saved your weapon"
		return
	kit.weapons.remove_at(kit.slot)
	kit.slot = -1 if kit.weapons.is_empty() else 0
	kit.ammo.bananas = int(kit.ammo.get("bananas",0)) + int(gun.mag)
	player.load_kit(kit)
	if town.crafted.has(id): town.civic["lost_"+id] = true
	_loss += " and your %s. Visit the workbench." % GUNS.get(id,id)

func replace_weapon(id:String) -> bool:
	if player.has_weapon(id) or not town.crafted.has(id): return false
	if town.spares(id)==0 and not town.craft_spare(id): return false
	town._add_spare(id,-1)
	town.civic.erase("lost_"+id)
	_equip_new(id)
	return true

func wake_player() -> void:
	if _down < WAKE_AFTER or not player.dead or main.company.front.player_carry!="" or main.company.front.state.get("selecting",false) or main.company.front.lost:
		return
	player.spawn_point = world._on_ground(VL.PLAZA + Vector2(2.5, -4.0)) + Vector3.UP * 0.1
	player.respawn()
	_down = 0.0
	say("You come round in the plaza.\n" + _loss, 6.0)
	_loss = ""

# ---------------------------------------------------------------- evening

func _on_payday() -> void:
	var pay: Dictionary = town.payday()
	if town.civic.accepted:
		main.hud.toast("Wages paid   •   $%d" % int(pay.paid) if town.owed<=0 else "Wages paid $%d   •   $%d still owed" % [pay.paid,town.owed])

# ---------------------------------------------------------------- saving

func save_state() -> Dictionary:
	return {"beats": beats.keys(), "raids": raids.duplicate(true)}

func load_state(s: Dictionary) -> void:
	card.close()
	beats = {}
	for b in s.get("beats", []):
		beats[String(b)] = true
	raids = s.get("raids", []).duplicate(true)
	_fade.color.a = 0.0
