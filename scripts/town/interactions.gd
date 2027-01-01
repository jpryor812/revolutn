extends Node
## What E (Triangle) does where you're standing: talk, hire, plant, tend, cut, carry, craft,
## scrap, send the cart, trade. The nearest thing you're facing wins. Tapping acts at once;
## the jobs you do with your hands fill a bar while you hold.

const VL = preload("res://scripts/world/village_layout.gd")
const RL = preload("res://scripts/world/ranch_layout.gd")
const Town = preload("res://scripts/town/town.gd")
const Pad = preload("res://scripts/core/gamepad.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")
const SCRAP_REACH := 2.3           # from the edge of a wreck

var main: Node
var world: Node3D
var town: RefCounted
var story: Node
var player: Node3D
## What's in reach: {key, text, at, hold, do} or {}.
var target := {}
var progress := 0.0
var _was_down := false
var _tapped := false
var _swallow := false              # a hold that just finished needs the key up first
var _had := false
var _nag := 0.0

var mission_notice:=Label.new()

func setup(the_main: Node, the_world: Node3D, the_story: Node) -> void:
	main = the_main
	main.hud.add_child(mission_notice)
	mission_notice.mouse_filter=Control.MOUSE_FILTER_IGNORE
	mission_notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	mission_notice.add_theme_stylebox_override("normal",preload("res://scripts/ui/paper.gd").sheet(Color("103e35f5"),Color("ffda65"),2,14,8))
	mission_notice.add_theme_color_override("font_color",Color("fff3cf"))
	mission_notice.hide()
	world = the_world
	town = world.town
	story = the_story
	player = main.survivor
	process_priority = 10          # after scavenging.gd, which writes the same prompt

func _busy() -> bool:
	return not main.exploring or get_tree().paused or not player.active or player.dead or player._building() \
		or player.mantling or player.climbing or (player.focus and player.focus.active) or main.day.waiting

## Pad Triangle also opens the build menu; with something in reach it means this instead.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode==KEY_E and event.pressed and not event.echo and mission_notice.visible and not _busy():
		var league=main.company.competition
		if not league.notices.is_empty():
			var notice=league.notices.pop_front()
			mission_notice.hide()
			get_viewport().set_input_as_handled()
			if main.standalone: main.estate.visits.show_council()
			else: league.ui.show("Council",notice.village)
			return
	if event is InputEventJoypadButton and event.button_index == Pad.TRIANGLE and event.pressed and not target.is_empty() and not _busy():
		_tapped = true
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.physical_keycode == KEY_E and event.pressed and not event.echo and not target.is_empty() and not _busy():
		_tapped = true
	elif event is InputEventKey and event.physical_keycode == KEY_O and event.pressed and not event.echo and target.has("alt") and not _busy():
		# The second thing you can do here (open a crate for bananas).
		target.alt.do.call()
		get_viewport().set_input_as_handled()

func _down() -> bool:
	return (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_physical_key_pressed(KEY_E)) or Pad.held(Pad.device(), Pad.TRIANGLE)

func _process(dt: float) -> void:
	if world == null:
		return
	_firing_hands()
	var notices:Array=main.company.competition.notices
	mission_notice.visible=not notices.is_empty() and not _busy()
	if mission_notice.visible:
		var notice:Dictionary=notices.front()
		mission_notice.text=notice.message+"\nE   View village missions"
		mission_notice.reset_size()
		mission_notice.position=Vector2((get_viewport().get_visible_rect().size.x-mission_notice.size.x)*.5,108)
		notice.left-=dt/Engine.time_scale
		if notice.left<=0: notices.pop_front()
	if _busy():
		_clear()
		_tapped = false
		return
	var found := best()
	if found.get("key", "") != target.get("key", ""):
		progress = 0.0
	target = found
	main.scavenging.quiet = not target.is_empty()
	if target.is_empty():
		_clear()
		_tapped = false
		return
	_had = true
	var down := _down()
	if not down:
		_swallow = false
	var hold := float(target.hold)
	if hold <= 0.0:
		if _tapped and not _swallow:
			_swallow = true
			use()
	elif down and not _swallow:
		progress += dt / hold
		if progress >= 1.0:
			progress = 0.0
			_swallow = true
			use()
	else:
		progress = maxf(progress - dt * 2.0, 0.0)
	_tapped = false
	if not target.is_empty():
		var key := "E" if player.last_input != "pad" else "△"
		var also: String = ("     O  " + String(target.alt.text)) if target.has("alt") else ""
		main.hud.set_prompt("%s%s  %s%s" % ["Hold " if hold > 0.0 else "", key, target.text, also], progress if progress > 0.0 else -1.0)

func _clear() -> void:
	target = {}
	progress = 0.0
	main.scavenging.quiet = false
	if _had:
		_had = false
		main.hud.set_prompt("")

## Does whatever is in reach now (tests call this too). False if nothing is.
func use() -> bool:
	if target.is_empty():
		return false
	var action: Callable = target.do
	target = {}
	action.call()
	return true

## You can't throw bananas with your arms full of them.
func _firing_hands() -> void:
	if world.carried > 0 and (player.intent.fire or player.aiming) and not player.weapon.is_empty():
		story.put_down()

# ---------------------------------------------------------------- what's in reach

func best() -> Dictionary:
	var at := Vector2(player.global_position.x, player.global_position.z) - RL.CENTER
	var look3: Vector3 = -player.player_camera.global_basis.z
	var look := Vector2(look3.x, look3.z).normalized()
	var top := {}
	var top_score := INF
	for o in options(at):
		var to: Vector2 = o.at - at
		var d := to.length()
		if d > float(o.reach):
			continue
		var facing := look.dot(to / maxf(d, 0.01)) if d > 0.5 else 1.0
		if d > 1.4 and facing < 0.2:
			continue
		var score := d - facing * 1.5 + float(o.get("later", 0.0))
		if score < top_score:
			top_score = score
			top = o
	return top

## Five bananas from your pockets bring a knocked-out worker round.
func revive(p: Dictionary) -> void:
	var cost: int = town.revive_bananas
	if p.state != "bonked" or int(player.ammo.get("bananas", 0)) < cost: return
	player.add_ammo("bananas", -cost)
	p.bonked = 0.01
	town.civic.revived = true
	main.hud.toast("%s comes round  •  −%d bananas" % [p.name, cost])

## Everything you could do within a few steps of `at` (hilltop-local).
func options(at: Vector2) -> Array:
	var out: Array = []
	var add := func(key: String, text: String, spot: Vector2, reach: float, hold: float, action: Callable, later := 0.0) -> void:
		if at.distance_to(spot) <= reach:
			out.append({"key": key, "text": text, "at": spot, "reach": reach, "hold": hold, "do": action, "later": later})
	if main.company.competition.mine.inside:
		main.company.competition.mine.actions(add)
		return out
	var y := player.global_position.y
	var turrets: Node = main.campaign.turrets
	if turrets.gun:
		return [{"key": "turret_leave", "text": turrets.prompt(), "at": at, "reach": 1.0, "hold": 0.0, "do": turrets.leave}]
	if main.standalone and main.estate.visits.active():
		main.estate.visits.interactions(add)
		main.campaign.interactions(add)
		return out
	if world.carried > 0:
		turrets.interactions(add)
		if town.plot_owned and VL.FIELD.grow(2).has_point(at) and town.plants().size()+town.suckers < town.capacity():
			for q in town.plots:
				if town.available(q.i,town.crate(world.carried).get("strain","")) and at.distance_to(q.pos) < 1.9:
					add.call("replant_"+str(q.i),"Plant this whole crate",q.pos,1.9,1.1,plant_carried.bind(int(q.i)),-2.7)
		var where := "Put the crate down"
		if main.company.s.horse and not main.expedition.at_home() and not town.civic.has("pack_eta"):
			where+="   •   G  Send home with Canela"
		if town.cart.built and town.cart.state == "parked" and at.distance_to(town.cart_pos()) < 4.2 and town.count("cart") < town.cart_room():
			where = "Put it on the cart  (%d of %d)" % [town.count("cart"), town.cart_room()]
		elif town.near_store(at):
			where = "Storage full • Put down outside" if town.storage_free()<=0 and not town.in_storage(town.crate(world.carried)) else "Put it in storage"
		elif at.distance_to(VL.DOCK) < 7.0 and town.civic.get("shipping", false):
			where = "Put down • Only a staffed vehicle can deliver" if town.civic.get("charter",false) else story.dock_action()
		out.append({"key": "down", "text": where, "at": at, "reach": 1.0, "hold": 0.0, "do": story.put_down, "alt": _open_alt(world.carried)})
		return out
	main.campaign.bay.interactions(add)
	main.expedition.interactions(add)
	for fruit in town.civic.get("seed_packages",{}):
		if town.civic.seed_packages[fruit]:
			add.call("seed"+fruit,"Collect "+fruit+" seed at office desk",Vector2(-8.3,58.1),3.,0.,collect_seed.bind(fruit),-5.)
			break
	main.campaign.interactions(add)
	if main.standalone and main.estate.planning():
		var damage=main.estate.damage
		for obj in damage.repairs():
			var pos=obj.global_position
			var price=damage.materials(damage.quote([obj]))
			add.call("repair_"+str(obj.get_instance_id()),"Repair "+obj.def.name+" • "+price,Vector2(pos.x,pos.z)-RL.CENTER,6.,0.,func():
				if not is_instance_valid(obj) or not damage.repair(obj): main.hud.toast("Need "+price),-4.)
	add.call("elder", "Talk to Doña Remedios", VL.ELDER, 3.6, 0.0, story.talk_elder)
	add.call("captain", "Talk to Captain Hale" if not town.civic.get("shipping", false) else "Trade with Captain Hale", world.CAPTAIN, 4.4, 0.0, story.open_dock)
	for p in town.present():
		if p.state == "bonked":
			var cost: int = town.revive_bananas
			if cost <= 0:
				add.call("help_" + p.id, "Help %s up" % p.name, p.pos, 2.4, 1.2, func():
					p.bonked = 0.01
					town.civic.revived = true, -2.0)
			elif int(player.ammo.get("bananas", 0)) >= cost:
				add.call("help_" + p.id, "Give %s %d bananas to wake them" % [p.name, cost], p.pos, 2.4, 1.2, revive.bind(p), -2.0)
			else:
				add.call("help_" + p.id, "%s is out cold  •  needs %d bananas" % [p.name, cost], p.pos, 2.4, 0.0, func(): main.hud.toast("Open a crate at the storehouse for %d bananas" % town.shots_per_crate()), -2.0)
		elif p.state != "driving" and (not town.alarm or town.traveling(p)):
			add.call("talk_" + p.id, "Talk to %s%s" % [p.name, "" if p.hired else "  (looking for work)"], p.pos, 2.3, 0.0, story.talk_person.bind(String(p.id)), 0.6 if p.state in ["idle", "guarding"] or not p.hired else 1.6)
	if absf(y - RL.HILL) < 2.5:
		add.call("bench", "Use the workbench", VL.WORKBENCH, 3.3, 0.0, story.open_workbench, -2.5)
	if town.cart.built:
		if town.cart.state == "parked":
			# Cart and horse are five metres long: the nearest part of them counts.
			var along: Vector2 = town.cart_heading()
			var side: Vector2 = town.cart_pos() + along * clampf((at - town.cart_pos()).dot(along), -1.4, 3.2)
			add.call("cart", "The cart  (%d of %d aboard)" % [town.count("cart"), town.cart_room()], side, 2.8, 0.0, story.open_cart, -0.9 if town.count("cart") > 0 else 0.0)
	elif town.plot_owned:
		if main.standalone:
			for rig in world.traffic.rigs.values():
				if rig.spec[0]!="small" or not rig.units or not rig.units[0].visible: continue
				var pos=rig.units[0].global_position
				add.call("cart","Donkey cart • Manage freight",VL.RL.to_local(pos.x,pos.z),4.1,0.0,main.campaign.open_tab.bind("Logistics"))
		elif town.civic.get("charter",false):
			add.call("cart","Freight • Vehicles and drivers",VL.CART_YARD,3.6,0.0,main.campaign.open_tab.bind("Logistics"))
		else: add.call("cart", "Build the horse cart", VL.CART_YARD, 3.6, 0.0, story.open_cart)
	for c in town.crates_at("loose"):
		add.call("crate_%d" % c.id, "Pick up Sun Gold" if c.get("gold",false) else "Pick up the crate", c.pos, 2.0, 0.0, story.pick_up.bind(int(c.id)), -0.6)
		if not c.get("gold", false) and not out.is_empty() and out[-1].key == "crate_%d" % c.id: out[-1]["alt"] = _open_alt(int(c.id))
	# The stack on the dock sails at noon. Until then it's still yours to take from.
	var waiting: Array = town.crates_at("ship")
	if not waiting.is_empty():
		var top: int = int(waiting[-1].id)
		add.call("pier", "Take a crate back  (%d staged for export)" % waiting.size(), world.SHIPPED, 2.6, 0.0, story.pick_up.bind(top), -1.2)
		if not out.is_empty() and out[-1].key == "pier": out[-1]["alt"] = _open_alt(top)
	if (town.count("store") > 0 or town.plot_owned) and (not main.standalone or town.storage_sites):
		var pickup=town.storage_sites[0] if main.standalone else VL.STOREHOUSE
		for site in town.storage_sites:
			if at.distance_to(site)<at.distance_to(pickup): pickup=site
		var inside=town.count("store")
		var label="Storage  (%d / %d)" % [inside,town.storage_limit()]
		if main.standalone:
			label="Storage  (%d / %d used • %d inside)" % [town.storage_used(),town.storage_limit(),inside]
		add.call("store", label, pickup, 3.4, 0.0, story.open_storehouse, 0.4)
		if town.count("store") > 0 and not out.is_empty() and out[-1].key == "store": out[-1]["alt"] = _open_alt(int(town.crates_at("store")[-1].id))
	if town.plot_owned and VL.FIELD.grow(2.0).has_point(at):
		_field(at, add)
	return out

func _open_alt(id: int) -> Dictionary:
	return {"text": "Open it: +%d bananas" % town.shots_per_crate(), "do": story.open_crate.bind(id)}

func plant_carried(i: int) -> void:
	if town.plant_carried(i,world.carried):
		world.carried = 0
		story.beats["planted_self"] = true

func _field(at: Vector2, add: Callable) -> void:
	for q in town.plots:
		if at.distance_to(q.pos) > 2.2:
			continue
		var i := int(q.i)
		if not q.planted:
			if not town.available(q.i,town.queued_strain()): continue
			if town.suckers > 0:
				add.call("plot_%d" % i, "Plant one crate  (%d left)" % town.suckers, q.pos, 2.0, 1.1, func():
					story.beats["planted_self"] = true
					town.plant_at(i))
		elif town.civic.has("estate"): continue
		elif int(q.stage) == 3:
			var blocked:bool=town.harvest_plan(q,town.yield_size()).is_empty()
			add.call("plot_%d" % i, "Full • make room for %d crates"%town.yield_size() if blocked else "Cut • %d crate(s)"%town.yield_size(), q.pos, 2.2, 1.0, func():
				var id: int = town.harvest(i, at)
				if id > 0:
					story.pick_up(id)
				else: story.say("Free a storage slot or load a signed order at the pier."), -0.8)
		elif q.care < float(town.data().growth.care_wanted):
			add.call("plot_%d" % i, "Tend the plant  (it's sulking)" if q.care <= 0.0 else "Tend the plant", q.pos, 1.9, 1.4, town.tend.bind(i), 0.5)


func collect_seed(fruit):
	if not town.civic.get("seed_packages",{}).get(fruit,false): return
	if not town.seed_room(fruit):
		story.say("Free a plot before collecting this seed.")
		return
	town.civic.seed_packages[fruit]=false
	town.civic.seed.push_front({"strain":fruit,"gold":false})
	town.suckers+=1
	town.update_grove()
	story.say(fruit+" starter collected. Hold E at an empty mound or let a farmer plant it.")
