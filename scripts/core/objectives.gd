extends Node
## What to do next, in one line at the top left, with a yellow diamond on the compass and the
## mini map. Day 1's beats in order, but forgiving: do them in any order and the first one
## not yet done shows. What's happening right now (a raid, a knockout) goes to the front.

const VL = preload("res://scripts/world/village_layout.gd")
const RL = preload("res://scripts/world/ranch_layout.gd")
const Town = preload("res://scripts/town/town.gd")
const CHECK_EVERY := 0.25
const ARRIVED := 3.0          # metres: close enough that the marker hides

signal changed(id: String)

var main: Node
var current := ""
var done: Dictionary = {}
var _timer := 0.0
var _target := Vector3.INF
var _text := ""

func setup(owner_main: Node) -> void:
	main = owner_main

func _process(delta: float) -> void:
	if main == null or main.hud == null or main.survivor == null or main.town_world == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = CHECK_EVERY
		_update()
	_show()

## The bridge end of the hilltop, where walls and guards go.
static func bridge_top() -> Vector3:
	return VL.at(Vector2(0.0, -62.0))

## Where the pass opens onto the village: flat ground to build on, and everyone comes through.
static func pass_mouth() -> Vector3:
	return VL.at(Vector2(0.0, -6.0))

## The steps of a day as [id, finished?, words, where].
func steps() -> Array:
	var t: RefCounted = main.town_world.town
	var s: Node = main.story
	var d: Node = main.day
	if main.standalone: return [main.estate.objective()]
	var out: Array = []
	if not t.civic.accepted:
		return [["elder",false,"Follow the diamond up the road. E talks to Doña Remedios in the plaza.", VL.at(VL.ELDER)]]
	if not t.crafted.has("38_revolver"):
		out.append(["gun",false,"E at the workbench inside the old house • Make your Banana Revolver",VL.at(VL.WORKBENCH)])
	if d.first_due >= 0 and not d.raided:
		if t.with_job("guard").size()<2:
			out.append(["guard",false,"L → Hiring • Click Guard beside Lupe and Beto to hire two defenders.",VL.at(t.person("lupe").pos)])
		out.append(["ready",false,"Face the farm boulder and press X for cover • Left click throws, R reloads",VL.at(VL.BOULDER+Vector2(0,1.6))])
		return out
	if not s.has("raid_1"):
		return out
	if t.civic.has("guidance"):return [["export_hint",false,main.campaign.export_hint(),Vector3.INF]]
	if main.company and main.company.s.invited and (main.company.s.discovered or main.campaign.graduated()): return [main.company.objective()]
	if main.campaign.bay.busy(): return [main.campaign.bay.step()]
	var request: String = main.campaign.current()
	var loose: Array = t.crates_at("loose")
	var q: Node = main.campaign.quests
	if main.town_world.carried > 0:
		if not t.civic.get("shipping", true):
			var spot: int = t.next_free_plot()
			out.append(["store",false,"Plant now, sell later • Hold E at an empty mound to plant this crate. Once the grove is restored you can sell harvests.", VL.at(t.plots[spot].pos if spot >= 0 else VL.STOREHOUSE)])
		else:
			out.append(["store",false,"Hold E at an empty mound to plant, E at the warehouse to store for the dock cart", VL.at(VL.STOREHOUSE)])
	elif request=="chencho" and not q.heard(request) and not t.civic.get("looted", false) and not t.civic.drops.is_empty():
		var near: Dictionary = t.civic.drops[0]
		for bag in t.civic.drops:
			if Vector2(bag.x, bag.z).distance_to(_here()) < Vector2(near.x, near.z).distance_to(_here()): near = bag
		out.append(["loot",false,"E • Loot the knocked-out soldiers (%d left) • Cash, bananas and valuables to sell to Hale" % t.civic.drops.size(), VL.at(Vector2(near.x, near.z))])
	elif request != "" and not q.heard(request):
		out.append(["ask_"+request,false,q.nudge(request),VL.at(q.giver_at(request))])
	elif t.count("cart") > 0 and t.cart.state == "parked" and not t.auto_cart:
		out.append(["send",false,"Send the loaded cart or turn on auto delivery in L",VL.at(VL.CART_YARD)])
	elif request=="alcazar":
		if q._house_ready(): out.append(["house",false,"E • Tell your new hires their home is ready",VL.at(VL.FAMILY)])
		elif q.bill()>0: out.append(["house",false,"Visit Hale at the dock • Buy missing cottage supplies for $%d"%q.bill(),VL.at(VL.DOCK)])
		else: out.append(["house",false,"B near the green plot • Aim Village Cottage at it and left click",VL.at(VL.LOT)])
	elif request=="":
		out.append(["business",false,main.campaign.lesson(),Vector3.INF])
	elif request=="chencho":
		out.append(["grove",false,("Chencho and Tomás are replanting the first two crates (%d/2)" if q.FARMERS.all(q.farming) else "L → Hiring • Make Chencho and Tomás farmers. They replant the first two crates (%d/2)")%q.planted(),VL.at(VL.FIELD.get_center())])
	elif t.suckers > 0:
		var i: int = t.next_free_plot()
		if i >= 0:
			out.append(["plant",false,"Hold E at a mound or let a farmer plant • %d crates reserved" % t.suckers,VL.at(t.plots[i].pos)])
	elif t.plants().size() < int(t.civic.get("grove_target",4)) and t.count("store") > 0:
		out.append(["grove",false,"L • Reserve a crate to replant" + (", or send it to the dock by cart." if t.civic.get("shipping", true) else ". Plant now: once the grove is restored you can sell harvests."),VL.at(VL.STOREHOUSE)])
	elif t.plants().size() < int(t.civic.get("grove_target",4)) and t.count("store") == 0 and t.count("cart") == 0:
		out.append(["harvest",false,"L • Restore the grove. Assign farmers in Hiring.", VL.at(VL.FIELD.get_center())])
	elif not t.cart.built:
		out.append(["cart",false,"Build the horse cart in the yard • 12 wood, 4 metal, $30",VL.at(VL.CART_YARD)])
	else:
		out.append(["payday",false,"Cross two crates in L with a level 3 farmer • Ship Sun Gold for a premium",VL.at(VL.CART_YARD)])
	return out

func _update() -> void:
	var raid: Node = main.town_world.raid
	var next: Array = []
	if main.survivor.dead:
		next = ["down", false, "", Vector3.INF]
	elif not main.story.someone_down().is_empty():
		var hurt: Dictionary=main.story.someone_down()
		next=["revive",false,"%s is down! Stand beside them and hold E to wake them   •   %d bananas"%[hurt.name,main.town_world.town.revive_bananas],VL.at(hurt.pos)]
	elif raid.active:
		var front: Node=main.company.front
		var ridge: bool=raid.targets.has("ridge") and (main.company.at_north() or not raid.targets.has("port") or front.state.sites.ridge.hold>0)
		next=["fight",false,front.alert(),main.company.scene.loc(Vector2.ZERO) if ridge else (VL.at(VL.PLAZA) if front.state.sites.port.hold>0 else VL.at(VL.DOCK) if raid.river else bridge_top())]
		if main.standalone and front.state.sites.port.hold<=0:
			if main.estate.siege.pending():
				var parts=main.estate.siege.targets()
				if parts: next[3]=parts.front().aim_point()
			elif raid.forest or main.estate.major(main.day.clock.day):
				next[3]=VL.at(VL.PLAZA)
		if raid.opening:
			var hint:="X by the farm boulder • %d collectors left"%raid.standing()
			if main.town_world.town.with_job("guard").size()<2: hint="L → Hiring • Choose Guard beside Lupe and Beto • "+hint
			if main.survivor.mag+main.survivor.reserve<=0: hint="E by the farm boulder for six bananas • R reloads"
			var marker:=VL.at(VL.BOULDER+Vector2(0,1.6))
			if main.survivor.global_position.distance_to(marker)<16.:
				var nearest:=INF
				for unit in raid.soldiers:
					if not is_instance_valid(unit.who) or not unit.who.is_alive(): continue
					var d:float=unit.who.global_position.distance_to(main.survivor.global_position)
					if d<nearest:
						nearest=d
						marker=unit.who.global_position
				if nearest<INF: hint+="   •   Nearest %d m"%ceili(nearest)
			next=["fight",false,hint,marker]
			if not main.town_world.town.crafted.has("38_revolver"): next=["gun",false,"E at the workbench • Make your Banana Revolver",VL.at(VL.WORKBENCH)]
	elif not main.company.competition.fight_status().is_empty():
		var fight: Array = main.company.competition.fight_status()
		next = ["village_fight", false, fight[0], fight[1]]
	elif main.company.front.state.get("track_exchange",false):
		var co: Node=main.company
		next=["exchange",false,"Ride to the mountain crossing  •  E to exchange prisoners",co.scene.point(co.front.exchange_at())]
	else:
		for s in steps():
			if not s[1]:
				next = s
				break
	for s in steps():
		if s[1]:
			done[s[0]] = true
	var id: String = next[0] if not next.is_empty() else ""
	_text = next[2] if not next.is_empty() else ""
	_target = next[3] if not next.is_empty() else Vector3.INF
	if id != current:
		current = id
		changed.emit(id)

## The current step in words (the HUD and the inventory show it), "" when there's none.
func text() -> String:
	return _text

func _show() -> void:
	var p: Node3D = main.survivor
	var held: String = main.story.hold_reason()
	if main.day.imminent() and not main.standalone: held="%d min   •   "%ceili(main.day.next_march()-main.day.clock.minute)+main.company.front.warning(main.company.front.day_plan())
	if main.day.first_due >= 0 and not main.day.raided:
		var left := ceili(maxf(0,main.day.first_due+main.day.FIRST_WALK-main.day.clock.minute))
		held = "Soldiers arrive in %s   •   L journal" % ("1 hour" if left >= 60 else "%d min" % left)
	main.hud.set_task(_text, held)
	main.hud.set_pitches([] if main.standalone and main.town_world.raid.active else main.company.competition.to_do(), main._open_heroes)
	if _text == "" or _target == Vector3.INF or not main.exploring:
		main.hud.set_objective(Vector3.INF)
		return
	var flat := Vector2(_target.x - p.global_position.x, _target.z - p.global_position.z)
	main.hud.set_objective(_target if flat.length() > ARRIVED else Vector3.INF)

## Where the player stands, in village coordinates.
func _here() -> Vector2:
	var at: Vector3 = main.survivor.global_position
	return Vector2(at.x, at.z) - RL.CENTER
