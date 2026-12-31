extends Node
## Campaign state belongs to the company save. Sites contain live references
## only. Their changing records, forecasts and roster use stable string keys.
const VL=preload("res://scripts/world/village_layout.gd")
const Road=preload("res://scripts/world/north_road.gd")
const General=preload("res://scripts/town/general.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Sfx=preload("res://scripts/fx/sfx.gd")
var co: Node
var main: Node
var raid: Node
var rules: Dictionary
var sites: Dictionary={}
var state: Dictionary
var clock: Node
var player: Node3D
var mode: String:
	get: return state.get("mode","Normal")
var occupied: bool:
	get: return state.sites.ridge.occupied
var lost: bool:
	get: return state.lost
var player_carry:=""
var exchange: Node3D
var last_minute:=0.

func setup(company: Node) -> void:
	co=company
	main=co.main
	clock=co.clock
	player=main.survivor
	raid=co.world.raid
	rules=co.home.data().raid.general
	exchange=co.scene.node(co.scene.point(exchange_at()))
	exchange.add_child(Art.person("villager_b","e7b77e"))
	Art._box(exchange,Vector3(1.65,.84,.65),"97613c",Vector3(0,.42,.72))
	Art._box(exchange,Vector3(1.8,.1,.75),"ffc558",Vector3(0,.88,.72))
	co.scene.words(exchange,"PRISONER EXCHANGE   •   E",2.5,52.)
	register_site("port","Puerto Platanera",co.home,VL.PLAZA,VL.STOREHOUSE,co.world.nav,Inventory)
	register_site("ridge","San Plátano",co.north,co.ORIGIN,co.ORIGIN+Road.DEPOT,co.nav,co.stock)
	restore()
	co.main.day.morning.connect(morning)
	clock.advanced.connect(advance)
	raid.over.connect(after_raid)
	player.died_signal.connect(on_down)

func register_site(id: String,title: String,town: RefCounted,plaza: Vector2,depot: Vector2,nav: Node,stock: Node) -> void:
	var site:={"id":id,"title":title,"town":town,"plaza":plaza,"depot":depot,"nav":nav,"stock":stock}
	sites[id]=site
	var root: Node3D=co.scene.node(co.world._on_ground(plaza+Vector2(-3,-1) if id=="ridge" else plaza+Vector2(2,1)))
	if id=="ridge":
		site.flag=co.scene.flag
	else:
		Art._tube(root,.08,.06,6.2,"ae713e",Vector3.UP*3.1)
		Art._tube(root,.16,.16,.24,"ffce54",Vector3.UP*6.28)
		site.flag=Art._box(root,Vector3(2.5,1.45,.06),"188566",Vector3(1.25,5.25,0))
	site.sign=co.scene.words(root,"",8.3,75.)
	site.depot_label=co.scene.words(co.scene.node(co.world._on_ground(depot)),"",4.,55.)
	town.happened.connect(on_person.bind(id))

func restore() -> void:
	var s: Dictionary=co.s
	if not s.has("war"):
		s.war={"mode":"Normal","sites":{},"held":{},"log":[],"orders":{},"leader":"","lost":false,"start":1,"liberated":false}
	state=s.war
	player_carry=""
	last_minute=co.now()
	for id in sites:
		if not state.sites.has(id):
			state.sites[id]={"occupied":false,"damage":0,"fire":0.,"hold":0.,"today":0,"yesterday":0,"evac":-1.,"abandoned":false}
		var site: Dictionary=sites[id]
		site.town.difficulty=mode
		site.town.rally=Vector2.INF
		site.town.alarm=false
		update_flag(site)
	main.build_grid.north_allowed=co.s.met and not occupied
	exchange.visible=has_exchange()

func has_exchange() -> bool:
	return mode!="Hard" and state.held.values().any(func(row):return not row.has("camp"))

func choose(difficulty: String) -> void:
	if not rules.modes.has(difficulty): return
	state.mode=difficulty
	exchange.visible=has_exchange()
	state.orders.clear()
	for site in sites.values(): site.town.difficulty=mode

func owned(id: String) -> bool:
	return (id=="port" or co.s.signed) and not state.sites[id].occupied

func deployed(id: String) -> bool:
	return raid.active and raid.targets.has(id)

func strength(day: int) -> int:
	if co.home.civic.has("estate"): return main.estate.strength(day)
	var reduction=3*co.home.perk("resist")
	if co.home.learned(34) and General.garrison_day(day):reduction+=co.home.trade.sharing()
	return maxi(0,General.total(rules,day,mode)-reduction)+(int(main.town_world.town.civic.get("anger",0)) if General.garrison_day(day) else 0)

func total(plan: Dictionary) -> int:
	var sum:=0
	for n in plan.values(): sum+=int(n)
	return sum

func plan(day: int,night:=false) -> Dictionary:
	if night or co.competition.won or (not co.home.civic.has("estate") and not General.garrison_day(day)): return {}
	return {"port":strength(day)}

func day_plan() -> Dictionary:
	if main.day.first_due>=0 and not main.day.raided: return {"port":6}
	if main.day.imminent() and main.day.is_river(): return {"port":main.day.skirmish_size()}
	return plan(clock.day) if main.day.last_garrison!=clock.day else {}

func estimate(n:int) -> String:
	if mode=="Easy": return str(n)
	var margin:=ceili(n*float(rules.estimate_margin))
	return "%d–%d"%[maxi(1,n-margin),n+margin]

func warning(order: Dictionary,detail:=false) -> String:
	var lines:=PackedStringArray()
	for id in order:
		var n:=int(order[id])
		var count:=estimate(n)
		var text: String=sites[id].title+"  "+count
		if detail:
			var types:=General.kinds(rules,total(order),n)
			for k in ["fast","heavy","sniper","rocket","second","sergeant","saboteur","thief"]:
				if types.has(k): text+="  ·  "+("%d "%types.count(k) if mode=="Easy" else "")+str(k)
		lines.append(text)
	return "   /   ".join(lines)

func wire(detail:=false) -> String:
	if co.competition.won: return "Free republic • No more collections."
	if co.home.civic.has("estate"): return main.estate.forecast()
	if main.day.imminent() and main.day.is_river():
		return "Attack within 30 minutes   •   Nobody is watching the dock" if co.home.lookout("dock").is_empty() else "Boats on the river!   •   "+warning(day_plan())
	if main.day.countdown()=="": return "Next attack unknown   •   Search fallen soldiers for their orders."
	return main.day.countdown()+"   •   11 pm   "+warning(plan(main.day.garrison_day()),detail)

func threatened(id: String) -> bool:
	if not owned(id) or deployed(id): return true
	if main.day.first_due==-1: return false
	if not main.day.raided and day_plan().has(id): return true
	if not main.day.night_done and plan(clock.day,true).has(id): return true
	return mode!="Hard" and (plan(clock.day+1).has(id) or plan(clock.day+1,true).has(id))

func prepare_forecasts() -> void:
	if main.day.first_due==-1. or lost: return
	for d in [clock.day,clock.day+1]:
		plan(d)
		plan(d,true)

func morning(d: int) -> void:
	for key in state.orders.keys():
		if int(key.left(-1))<d: state.orders.erase(key)
	for rec in state.sites.values():
		rec.yesterday=rec.today
		rec.today=0
	if mode=="Easy":
		for uid in state.held.keys():
			if not state.held[uid].has("camp") and d>=int(state.held[uid].day)+int(rules.easy_return): release(uid)
	prepare_forecasts()
func log_event(words: String) -> void:
	state.log.push_front("Day %d   •   "%clock.day+words)
	state.log.resize(mini(12,state.log.size()))
	co.note(words)

func on_person(kind: String,info: Dictionary,id: String) -> void:
	if kind=="bonked" and deployed(id): state.sites[id].today+=1

func _offensive(id:String) -> bool:
	return id=="port" and co.home.civic.has("estate") and main.estate.major(int(co.home.civic.estate.get("night",0)))

func hold_seconds(id:String) -> float:
	return 25. if _offensive(id) else float(rules.hold_seconds[id])

func update_flag(site: Dictionary) -> void:
	var rec: Dictionary=state.sites[site.id]
	var held: bool=rec.occupied or (site.id=="ridge" and not co.s.signed)
	var fraction:=clampf(float(rec.hold)/hold_seconds(site.id),0.,1.)
	var color: String="bc4135" if held else ("ffbc48" if fraction>0 else "188566")
	if site.get("color","")!=color or site.flag.material_override!=Art.mat(color):
		site.flag.material_override=Art.mat(color)
		site.color=color
	site.flag.position.y=5.25-3.8*fraction
	site.sign.text="OCCUPIED   •   Raise the flag" if rec.occupied else ("Flag falling   %ds"%ceili(hold_seconds(site.id)-rec.hold) if fraction>0 else "")
	site.depot_label.text="Depot disabled   •   L to repair" if rec.damage>=rules.depot_hp else ("Depot damaged" if rec.damage>0 else "")
	if site.id=="ridge" and rec.occupied: co.scene.signboard.text="SAN PLÁTANO   /   GENERAL’S OUTPOST"

func damage(id: String) -> void:
	var rec: Dictionary=state.sites[id]
	if rec.damage>=rules.depot_hp: return
	rec.damage=int(rec.damage)+1
	update_flag(sites[id])
	if rec.damage>=rules.depot_hp: log_event(sites[id].title+" depot down. Repair in L → Defense.")

func repair(id: String) -> void:
	var rec: Dictionary=state.sites[id]
	if not owned(id) or rec.damage<=0 or not sites[id].stock.spend(rules.repair): return
	rec.damage=0
	rec.hold=0.
	update_flag(sites[id])

func burn(id: String) -> void:
	state.sites[id].fire=co.now()+float(rules.rebuild_hours)*60.

func rallied(site: Dictionary) -> bool:
	if not player.dead and (co.here-VL.RL.CENTER).distance_to(site.plaza)<rules.flag_radius: return true
	for p in site.town.present():
		if p.bonked<=0 and p.state!="hauling": return true
	return false

func check_flag(id: String,enemy_here: bool,dt: float) -> void:
	if not owned(id): return
	var site: Dictionary=sites[id]
	var rec: Dictionary=state.sites[id]
	var danger: bool=enemy_here and raid.garrison and id=="port"
	var target: Vector2=site.plaza if enemy_here else Vector2.INF
	if site.town.rally!=target:
		site.town.rally=target
		for p in site.town.home_guards(): p.task={}
	# During a major offensive a guard posted to a distant tower or
	# coastal gun cannot simultaneously defend the flag.
	var local_only:=_offensive(id)
	var guarded:bool=danger and site.town.home_guards().any(func(p):
		return p.bonked<=0 and (not local_only or p.pos.distance_to(site.plaza)<rules.flag_radius))
	if not danger or guarded or (not player.dead and (co.here-VL.RL.CENTER).distance_to(site.plaza)<rules.flag_radius):
		if rec.hold>0:
			rec.hold=0.
			update_flag(site)
		return
	if rec.hold==0:
		pass  # bugle call off until it has a better sound
		log_event(site.title+" flag falling! Reach the plaza or revive a guard.")
	rec.hold+=dt
	update_flag(site)
	if rec.hold>=hold_seconds(id): fall(id)

func alert() -> String:
	for id in sites:
		var r: Dictionary=state.sites[id]
		if r.hold>0 and _offensive(id): return "Flag falls in %ds! Get within %d m of the plaza"%[ceili(hold_seconds(id)-r.hold),rules.flag_radius]
		if r.hold>0: return "%s   •   Flag falls in %ds! Reach the plaza or revive a guard"%[sites[id].title,ceili(hold_seconds(id)-r.hold)]
	if raid.retake: return "Reclaim San Plátano   •   Clear the garrison and raise the flag"
	if co.home.civic.has("estate"):
		if raid.retreating: return "Plaza lost   •   Soldiers withdrawing"
		if main.estate.siege.pending(): return "%d left   •   %s"%[raid.remaining("port"),main.estate.siege.summary()]
		return "%s   •   %d left   •   Hold the flag"%[main.estate.route(int(co.home.civic.estate.night)),raid.remaining("port")]
	var info:=PackedStringArray()
	for id in raid.targets:
		info.append("%s %d"%[sites[id].title,raid.remaining(id)])
	return "Collectors   •   "+"   /   ".join(info)+"   •   L defense"

func after_raid(report: Dictionary) -> void:
	for id in sites:
		var site: Dictionary=sites[id]
		site.town.rally=Vector2.INF
		state.sites[id].hold=0.
		update_flag(site)
		for p in site.town.home_guards(): p.task={}
	if report.get("retake",false):
		state.liberated=report.ran==0
		log_event("Garrison cleared • Press E at the northern flag" if state.liberated else "The garrison regrouped. Try again at the flag.")
		return
	for id in report.get("local",{}):
		var r: Dictionary=report.local[id]
		log_event("%s   •   %d stolen, %d held, %d fires, %d hits"%[sites[id].title,r.stolen,r.held,r.burned,r.blasted])

func body(id: String,p: Dictionary) -> Node3D:
	return co.bodies[co.north.people.find(p)] if id=="ridge" else co.world.bodies[p.id]

func status(id: String,p: Dictionary,reason: String) -> void:
	var b:=body(id,p)
	p.task={}
	p.moving=false
	p.path=PackedVector2Array()
	if reason=="":
		p.erase("away")
		p.bonked=0.
		p.state="idle"
		b.adopt(p)
		b._place(true)
	else:
		p.away=reason
		if reason!="carried":
			p.bonked=0.
			p.state="idle"
			b.adopt(p)
	b.visible=reason in ["","evacuating","refuge","returning"]
	b.collision_layer=2 if b.visible else 0
	if b.visible and not b.is_in_group("humans"): b.add_to_group("humans")
	if not b.visible and b.is_in_group("humans"): b.remove_from_group("humans")
	sites[id].town._assign_dirty=true

func sync_people() -> void:
	for id in sites:
		for p in sites[id].town.people:
			if state.held.has(p.id): status(id,p,"held")
			elif state.leader==p.id: status(id,p,"leader")
			elif p.get("away","")=="returned": status(id,p,"returned")
			elif p.get("away","")=="carried":
				if not raid.active: status(id,p,"")
			elif id=="ridge" and co.north.people.find(p)!=co.s.driver and state.sites.ridge.evac>=0: status(id,p,"evacuating")
			elif p.get("away","")=="refuge": status(id,p,"refuge")
			elif int(p.arrives)<=int(sites[id].town.day) and not body(id,p).visible: status(id,p,"")
	move_evacuees()
	if state.leader!="":
		var p:=find_person(state.leader)
		if not p.is_empty(): player.take_role(p.art)
	else: player.take_role("")
	for site in sites.values(): update_flag(site)

func find_person(uid: String) -> Dictionary:
	for site in sites.values():
		var p: Dictionary=site.town.person(uid)
		if not p.is_empty(): return p
	return {}

func hold(id: String,p: Dictionary) -> void:
	if state.held.has(p.id): return
	exchange.visible=mode!="Hard"
	var record={"site":id,"name":p.name,"day":clock.day}
	if p.id!="founder":
		var village=sites[id].town
		var skills=[]
		for job in ["farmer","shipper","guard","logger","recruiter"]:
			skills.append("%s %d"%[village.JOB_NAMES[job],village.level(p,job)])
		record.role=village.JOB_NAMES[p.job] if p.hired else "Unassigned"
		record.skills="   •   ".join(skills)
		record.unread=true
	state.held[p.id]=record
	if p.id==state.leader: state.leader=""
	if p.id!="founder":
		var t: RefCounted=sites[id].town
		if t.guns_needed: record.gun=t.drop_gun(p)   # it falls where they were taken
		if p.hired: t.dismiss(p.id,true)
		p.hired=false
		p.job="idle"
		p.post=-1
		if id=="ridge" and co.s.manager==t.people.find(p): co.s.manager=-1
		status(id,p,"held")
	log_event(p.name+" held by the General"+(" • Settlement → Defense" if co.home.civic.has("estate") else " • L for rescue"))

func _process(_dt:float) -> void:
	if not main or not main.exploring or state.is_empty() or lost or raid.active or co.card.is_open: return
	var missing=state.held.values().filter(func(row):return row.get("unread",false))
	if missing.is_empty(): return
	if co.home.civic.has("estate"):
		for row in missing: row.unread=false
		co.note("Captured • "+", ".join(missing.map(func(row):return row.name))+" • Settlement → Defense for recovery")
		return
	var items=[]
	for row in missing:
		row.unread=false
		items.append({"line":row.name+"   /   "+row.role,"value":sites[row.site].title})
		items.append({"say":row.skills})
		if String(row.get("gun",""))!="": items.append({"say":"They dropped their %s. It's back on your shelf at the workbench."%main.story.GUNS[row.gun]})
	var rescue_text="Hard difficulty has no prisoner exchanges or automatic releases."
	if mode!="Hard":
		rescue_text="Take $%d per person to the wooden mountain bridge. Press E at the exchange and choose Exchange. Reassign their jobs when they return."%rules.rescue_fee
		if mode=="Easy": rescue_text+=" Unpaid captives return after %d days."%rules.easy_return
	var search=missing.any(func(row):return row.has("camp"))
	if search: rescue_text="M • Search the yellow zone, clear the army camp and escort survivors home or to a travel point."
	items.append({"say":rescue_text})
	if mode!="Hard" and not search: items.append({"text":"Mark the exchange on my compass","do":mark_exchange})
	items.append({"text":"Review all captives","do":co.ui.show.bind(board)})
	co.card.open(func():return {"title":"Citizen captured" if missing.size()==1 else "%d citizens captured"%missing.size(),"who":"URGENT   /   WORKFORCE LOSS","corner":"Day %d"%clock.day,"width":810.,"items":items,"close":"Resume"})

func mark_exchange() -> void:
	state.track_exchange=true
	co.card.close()

func release(uid: String) -> void:
	if not state.held.has(uid): return
	var row: Dictionary=state.held[uid]
	state.held.erase(uid)
	if state.held.is_empty():
		state.track_exchange=false
		exchange.hide()
	if uid!="founder":
		var p:=find_person(uid)
		p.pos=p.home
		if owned(row.site) and state.sites[row.site].evac<0: status(row.site,p,"")
		else:
			p.pos=VL.PLAZA+Vector2(5,2)
			status(row.site,p,"refuge")
	log_event(row.name+" is free")

func exchange_at() -> Vector2:
	# Stand on the southern bank so the exchange works before bridge repairs.
	return Road.trail(Road.CUT)+Vector2(2.4,7.)

func resume_founder() -> void:
	if state.held.has("founder") or state.leader=="" or raid.active: return
	var p:=find_person(state.leader)
	state.leader=""
	var id:="ridge" if p.id.begins_with("ridge") else "port"
	p.pos=p.home
	if owned(id) and state.sites[id].evac<0: status(id,p,"")
	else:
		p.pos=VL.PLAZA+Vector2(4,3)
		status(id,p,"refuge")
	player.take_role("")
	co.card.close()
	log_event(co.home.civic.name+" is back in charge.")

func track_exchange() -> void:
	state.track_exchange=not state.get("track_exchange",false)
	co.card.close()

func rescue(uid: String) -> void:
	if mode=="Hard" or state.held.get(uid,{}).has("camp") or not state.held.has(uid) or (not co.home.civic.has("estate") and not co.near(exchange_at(),9.)): return
	if co.home.money<int(rules.rescue_fee): return
	co.home.book(-int(rules.rescue_fee),"mishap","Prisoner exchange")
	release(uid)

func pick_up(s: Dictionary,uid: String) -> void:
	var id: String=s.site
	var p: Dictionary={"name":co.home.civic.name,"art":"villager_a"} if uid=="player" else sites[id].town.person(uid)
	if uid=="player":
		player_carry=id
		player.visual.hide()
	else: status(id,p,"carried")
	s.captive=uid
	var figure:=Art.person(p.art,"dfb173")
	s.who.visual.add_child(figure)
	figure.position=Vector3(.78,1.36,.24)
	figure.rotation.z=PI*.5
	s.figure=figure
	co.scene.words(s.who,"RESCUE  •  "+p.name,2.42,75.)
	main.story.say("A collector is carrying "+p.name+"! Stop them before they reach the road.",5.)

func relinquish(s: Dictionary,escaped: bool) -> void:
	var uid: String=s.get("captive","")
	if uid=="": return
	s.captive=""
	if is_instance_valid(s.get("figure")): s.figure.queue_free()
	var pos: Vector2=raid._local(s.who)
	if uid=="player":
		player_carry=""
		player.visual.show()
		if escaped: taken_player(s.site)
		else:
			player.spawn_point=co.world._on_ground(pos)+Vector3.UP*.15
			player.respawn()
		return
	var p: Dictionary=sites[s.site].town.person(uid)
	if escaped:
		hold(s.site,p)
		if mode=="Hard" and not co.home.civic.has("estate"):   # nobody sells prisoners back on Hard, so there's a camp to raid instead
			var i:int=main.expedition.target("Army")
			if i>=0: state.held[uid].camp=i
		raid.report.local[s.site].held+=1
	else:
		p.pos=pos
		status(s.site,p,"")
		log_event(p.name+" rescued on the road")

func on_down() -> void:
	# You're never lost for good any more: you come round at home after a few seconds
	# (story.wake_player), or load this morning with F8.
	return
	if not main.exploring or not co.home.civic.accepted: return
	for site in sites.values():
		if owned(site.id) and (co.here-VL.RL.CENTER).distance_to(site.plaza)<rules.away: return
	taken_player.call_deferred("ridge" if co.at_north() else "port")

func taken_player(id: String) -> void:
	if not player.dead or lost or state.get("selecting",false): return
	if state.leader=="": hold(id,{"id":"founder","name":co.home.civic.name})
	else:
		var p:=find_person(state.leader)
		hold("ridge" if p.id.begins_with("ridge") else "port",p)
	state.selecting=true
	co.ui.show(successors)

func successors() -> Dictionary:
	var choices: Array=[]
	for site in sites.values():
		if not owned(site.id): continue
		for p in site.town.present():
			if p.bonked>0 or p.state in ["hauling","driving"]: continue
			choices.append({"text":p.name,"note":site.title+"  •  "+p.job.capitalize(),"tip":"Take over as this resident and leave their former job vacant.","do":succeed.bind(site.id,p.id)})
	if choices.is_empty():
		choices.append({"text":"Remedios calls a relief organizer","tip":"Continue while Puerto Platanera still stands.","do":succeed.bind("port","")})
	return {"title":"Held by the General","who":"Choose a successor","text":"The company survives. Your next leader steps away from their regular job.","items":choices,"close":""}

func succeed(id: String,uid: String) -> void:
	var actor: Dictionary=sites[id].town.person(uid)
	if uid!="":
		sites[id].town.dismiss(uid,true)
		if id=="ridge" and co.s.manager==co.north.people.find(actor): co.s.manager=-1
		status(id,actor,"leader")
	state.leader=uid
	state.selecting=false
	co.card.close()
	player.spawn_point=co.world._on_ground(sites[id].plaza)+Vector3.UP*.2
	player.respawn()
	player.take_role(actor.get("art",""))
	main.story.say("The company continues under "+actor.get("name","a relief organizer"),5.)

func evacuate() -> void:
	var rec: Dictionary=state.sites.ridge
	if not owned("ridge") or deployed("ridge") or rec.evac>=0: return
	rec.evac=0.
	rec.abandoned=true
	for p in co.north.present():
		if p.state=="hauling" or co.north.people.find(p)==co.s.driver: continue
		status("ridge",p,"evacuating")
	log_event("San Plátano is evacuating. The field is idle.")

func recall() -> void:
	var rec: Dictionary=state.sites.ridge
	if not owned("ridge") or deployed("ridge") or rec.evac<0: return
	rec.abandoned=false
	log_event("Workers returning to San Plátano")

func move_evacuees() -> void:
	var rec: Dictionary=state.sites.ridge
	for i in co.north.people.size():
		var p: Dictionary=co.north.people[i]
		if p.get("away","") not in ["evacuating","refuge","returning"]: continue
		if rec.evac<0:
			if occupied: continue
			p.pos=p.home
			status("ridge",p,"")
			continue
		var path: Curve3D=co.scene.path
		var length:=path.get_baked_length()
		var distance:=clampf(rec.evac,0.,length)
		var spot:=path.sample_baked(distance)
		var a:=path.sample_baked(maxf(0,distance-1))
		var b:=path.sample_baked(minf(length,distance+1))
		var dir:=Vector2(b.x-a.x,b.z-a.z).normalized()
		p.pos=Vector2(spot.x,spot.z)-VL.RL.CENTER+Vector2(i%3-1,i/3)*1.15
		p.facing=dir if rec.abandoned else -dir
		p.moving=distance<length or not rec.abandoned
		p.away=("evacuating" if rec.abandoned else "returning") if p.moving else "refuge"
		if not p.moving: p.pos=VL.PLAZA+Vector2(4+i%3,4+i/3)
		p.state="walking" if p.moving else "idle"

func advance() -> void:
	var minutes:=maxf(0.,co.now()-last_minute)
	last_minute=co.now()
	var rec: Dictionary=state.sites.ridge
	if rec.evac>=0:
		var length: float=co.scene.path.get_baked_length()
		var travel: float=minutes*float(rules.evacuation_metres_per_minute)
		if rec.abandoned: rec.evac=minf(length,float(rec.evac)+travel)
		else:
			rec.evac-=travel
			if rec.evac<=0: rec.evac=-1.
		move_evacuees()
	if occupied or rec.evac>=0:
		for i in co.s.grove.size():
			if co.s.grove[i]>0: co.s.grove[i]+=minutes

func fall(id: String) -> void:
	if not owned(id): return
	var site: Dictionary=sites[id]
	var rec: Dictionary=state.sites[id]
	if id=="port":
		rec.hold=0.
		if raid.garrison and not raid.retreating:
			main.expedition.defeat()
			raid.retreat()
		return
	rec.occupied=true
	rec.hold=0.
	state.orders.clear()
	prepare_forecasts()
	for p in site.town.people:
		if int(p.arrives)>int(site.town.day) or p.get("away","") in ["leader","held","carried"]: continue
		if id=="ridge" and site.town.people.find(p)==co.s.driver: continue
		if p.pos.distance_to(site.plaza)<rules.away: hold(id,p)
	if id=="port":
		state.lost=true
		defeat.call_deferred()
		return
	main.build_grid.north_allowed=false
	rec.abandoned=true
	co.take_fruit(co.s.fruit)
	state.liberated=false
	co.s.route=false
	for i in co.s.grove.size():
		if co.s.grove[i]>=0: co.s.grove[i]=co.now()+rules.rebuild_hours*60.
	update_flag(site)
	log_event("San Plátano fell. Surplus fruit lost. Ride to its flag to reclaim it.")

func defeat() -> void:
	if not lost: return
	if main.management.active: main.management.leave(true)
	co.ui.show(func():
		return {"title":"Puerto Platanera has fallen","who":"The last company dispatch","text":"The depot fell, the grove burned and the General took the flag. The company has lost its capital.","items":[
			{"text":"Resume last manual save","off":"" if FileAccess.file_exists(main.save_path) else "No previous save","tip":"Restore the last manual save.","do":reload_save},
			{"text":"Return to title","tip":"End this run. Keeps your manual save.","do":restart}],"close":""})

func reload_save() -> void:
	co.card.close()
	main.load_settlement()

func restart() -> void:
	co.card.close()
	get_tree().paused=false
	Engine.time_scale=1.
	get_tree().reload_current_scene()

func reclaim() -> void:
	if not occupied or raid.active or not co.near(Road.CENTER,7.): return
	if not state.liberated:
		if main.day.imminent():
			co.note("Defend the capital before challenging the garrison.")
			return
		raid.begin({"ridge":int(rules.garrison)},true)
		return
	var rec: Dictionary=state.sites.ridge
	rec.occupied=false
	rec.damage=0
	rec.fire=0.
	state.orders.clear()
	prepare_forecasts()
	main.build_grid.north_allowed=true
	co.s.route=true
	recall()
	move_evacuees()
	co.scene.refresh()
	update_flag(sites.ridge)
	log_event("San Plátano reclaimed. The fields will recover in 12 hours. L lists the missing.")

func interactions(add: Callable) -> void:
	if occupied:
		add.call("retake","Raise the company flag" if state.liberated else "Challenge the garrison",co.ORIGIN,5.,1.,reclaim,-5.)
	if has_exchange():
		add.call("rescue","Arrange a prisoner exchange",exchange_at()-VL.RL.CENTER,9.,0.,co.ui.show.bind(board),-4.)

func board() -> Dictionary:
	var items: Array=[{"say":wire(true)},{"say":"When all guards are down, the garrison can capture the plaza. Reach the flag or revive a guard to interrupt the capture."}]
	for site in sites.values():
		var id: String=site.id
		if id=="ridge" and not co.s.signed: continue
		var rec: Dictionary=state.sites[id]
		var status_text: String="Occupied" if rec.occupied else ("Flag falling" if rec.hold>0 else "Company flag")
		items.append({"line":site.title,"value":status_text+"   •   %d available"%site.town.present().size()})
		if rec.occupied:
			items.append({"say":"Clear the garrison on foot at the northern plaza with E, then raise the flag. The General sends reinforcements from this outpost."})
			continue
		var actions: Array=[]
		actions.append({"text":"Repair","tip":"Restore the depot with 4 local wood and 1 metal.","off":rec.damage==0 or not site.stock.can_afford(rules.repair),"do":repair.bind(id)})
		if id=="ridge":
			actions.append({"text":"Evacuate" if rec.evac<0 else "Recall","width":115.,"off":deployed(id) or (rec.evac>=0 and not rec.abandoned),"tip":"Move residents along the road before the raid. Production pauses until they return.","do":evacuate if rec.evac<0 else recall})
		var note:="Repair costs 4 wood, 1 metal."
		if rec.evac>=0: note="Evacuating to the capital" if rec.abandoned else "Returning to work"
		items.append({"row":"Depot %d/%d   •   %s"%[int(rules.depot_hp)-int(rec.damage),rules.depot_hp,"Burning" if rec.fire>co.now() else "Fields safe"],"note":note,"buttons":actions})
	if mode=="Easy" and co.home.plot_owned and co.home.money<co.home.wages_due()+1 and co.home.count("store")==0 and co.home.suckers==0 and state.get("gift",0)!=clock.day:
		items.append({"text":"Ask Remedios for a cutting","tip":"Easy assistance once a day while broke.","do":gift})
	if state.leader!="" and not state.held.has("founder"):
		items.append({"text":"Return as "+co.home.civic.name,"off":"Wait until the raid ends" if raid.active else "","tip":"Resume as the founder. Your replacement returns to the civilian roster.","do":resume_founder})
	items.append({"line":"Held by the General","value":str(state.held.size())})
	if has_exchange():
		items.append({"text":"Stop tracking exchange" if state.get("track_exchange",false) else "Track mountain crossing","tip":"Follow the compass diamond to the exchange. Raids take priority.","do":track_exchange})
	for uid in state.held:
		var row: Dictionary=state.held[uid]
		if row.has("camp"):
			items.append({"line":row.name,"value":"Escort to a travel point" if row.get("escort",false) else "M • Search the yellow zone"})
			continue
		var note:="No exchanges on Hard" if mode=="Hard" else "Meet the exchange at the mountain bridge • $%d"%rules.rescue_fee
		if mode=="Easy": note+="   •   Returns Day %d"%(row.day+rules.easy_return)
		if row.has("skills"): items.append({"say":row.role+"   /   "+row.skills})
		items.append({"row":row.name,"note":note,"buttons":[{"text":"Exchange","width":118.,"off":mode=="Hard" or not co.near(exchange_at(),9.) or co.home.money<rules.rescue_fee,"tip":"Ride to the wooden crossing between the villages to pay for a release.","do":rescue.bind(uid)}]})
	for entry in state.log: items.append({"say":entry,"size":15})
	return {"title":"Defense & rescue","who":mode+"   /   Company dispatches","corner":"Day %d   •   $%d"%[clock.day,co.home.money],"width":850.,"items":items,"close":"Return"}

func gift() -> void:
	state.gift=clock.day
	co.home.suckers+=1
	co.home.civic.seed.append(false)

