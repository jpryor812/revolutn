extends Node3D
## Chapter 1 requests.
const VL = preload("res://scripts/world/village_layout.gd")
const RL = preload("res://scripts/world/ranch_layout.gd")
const Art = preload("res://scripts/town/town_art.gd")
const Body = preload("res://scripts/build/buildable.gd")
const Catalog = preload("res://scripts/build/piece_catalog.gd")

const ORDER := ["alcazar", "chencho"]
const TITLES := {"chencho": "The banana grove", "remedios": "The chapel doors", "alcazar": "A place to stay", "lupe": "The village well"}
const GIVERS := {"chencho": "Don Chencho", "remedios": "Doña Remedios", "alcazar": "Nico and Nena", "lupe": "Lupe"}
const ABOUT := {"chencho": "the banana grove", "remedios": "the chapel", "alcazar": "a place to stay", "lupe": "the village well"}
const THEM := {"chencho": "him", "remedios": "her", "alcazar": "them", "lupe": "her"}
const PROJECT := {"chencho": "grove", "remedios": "church", "alcazar": "home", "lupe": "pump"}
const FARMERS := ["chencho", "tomas"]
const SHIPPERS := ["nico", "nena"]

const ROOM := Vector2(-31.6, 37.2)          # the back room built against the chapel's west wall
const ROOM_BED := Vector2(-32.3, 36.0)
const WELL := Vector2(0.0, 39.0)           # ranch_layout.gd's WELL: the plaza's caved-in well
const WELL_STONE := 6

var game: Node                              # campaign.gd
var room := Node3D.new()                    # the back room
var glow := StandardMaterial3D.new()
var _tick := 0.0
var _mended := false

var c: Dictionary:
	get: return game.c
var town: RefCounted:
	get: return game.town

func setup(owner: Node) -> void:
	game = owner
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("48ff76")
	add_child(room)
	_build_room()
	refresh()

# ---------------------------------------------------------------- state

func state() -> Dictionary:
	if not c.has("quests"):
		c["quests"] = {}
	return c.quests

func done(id: String) -> bool:
	return state().get(id, "") == "done"

func heard(id: String) -> bool:
	return state().get(id, "") != ""

## The request waiting now: the first in order not yet done, once the first raid is over.
func current() -> String:
	if game.main.standalone: return ""
	if not game.main.story.has("raid_1"):
		return ""
	for id in (["chencho","alcazar"] if c.has("bay") else ORDER):
		if not done(id):
			return id
	return ""

func planted() -> int:
	return maxi(0, town.plants().size() - (int(c.get("grove_target",4))-2))

func farming(id: String) -> bool:
	var p: Dictionary = town.person(id)
	return not p.is_empty() and p.hired and p.job == "farmer"

func has_water() -> bool:
	return done("lupe")

## "Don Chencho needs your help with the banana grove. Go talk to him and see how you could help."
func nudge(id: String) -> String:
	if id=="alcazar" and c.has("bay"):return "Meet your fishing crew by the plaza bench • E to discuss housing"
	var verb := "need" if id == "alcazar" else "needs"
	return "%s %s your help with %s. Go talk to %s and see how you could help." % [GIVERS[id], verb, ABOUT[id], THEM[id]]

## Where the person who asked is standing.
func giver_at(id: String) -> Vector2:
	match id:
		"remedios": return VL.ELDER
		"alcazar": return VL.FAMILY
	var p: Dictionary = town.person(id)
	return p.pos if not p.is_empty() else VL.PLAZA

# ---------------------------------------------------------------- the conversation

func talk(id: String) -> void:
	if id=="alcazar" and c.get("bay","home")!="home":return
	game.main.day.stop_waiting()
	game.main.story.card.open(card.bind(id))

func card(id: String) -> Dictionary:
	var items: Array = []
	if not heard(id):
		items.append({"say": _reward(id), "pencil": true})
		if id == "chencho":
			var fee := _farmers_fee()
			items.append({"text": "Get planting!" if fee==0 else "You're hired. Get planting!", "note": "Hires Chencho and Tomás as farmers   •   $%d for today" % fee if fee > 0 else "They get to work right away.",
				"off": "You need $%d for their first day" % fee if fee > town.money else "", "do": func():
					agree(id)
					game.main.story.card.close()})
		else: items.append({"text": "I'll do it", "note": "Adds the request to your journal (L).", "do": func(): agree(id)})
		return {"title": "Fishing crew" if id=="alcazar" and c.has("bay") else GIVERS[id], "who": "A REQUEST  ·  " + String(TITLES[id]).to_upper(), "corner": "$%d" % town.money,
			"text": _ask(id), "items": items, "close": "Not now", "width": 760.0}
	items.append_array(steps(id))
	items.append({"say": _reward(id), "pencil": true})
	if id == "alcazar" and _house_ready():
		items.push_front({"text": "Your house is ready", "note": "Your new hires can start work.", "do": func(): finish("alcazar")})
	return {"title": "Fishing crew" if id=="alcazar" and c.has("bay") else GIVERS[id], "who": String(TITLES[id]).to_upper(), "corner": "$%d" % town.money,
		"text": _ask(id), "items": items, "close": "Back to work", "width": 760.0}

func agree(id: String) -> void:
	state()[id] = "heard"
	if id=="chencho":
		c.restore_grove=true
		for pid in FARMERS: _hire(pid,"farmer")
		for p in town.people:   # anyone already walking fruit to the storehouse turns round
			if p.task.get("kind","")=="stowing": p.task={}
	game.main.story.say(_first_hint(id), 8.0)

## What their first day costs, for whoever isn't working for you yet.
func _farmers_fee() -> int:
	var fee := 0
	for pid in FARMERS:
		var p: Dictionary = town.person(pid)
		if not p.is_empty() and not p.hired: fee += ceili(town.wage_at(town.own_level(p, "farmer")))
	return fee

func _ask(id: String) -> String:
	match id:
		"chencho":
			return "“We have fourteen trees left. Tomás and I can replant the first two crates we pick, right there in the field. After that, every crate is yours to export.”"
		"remedios":
			return "“The back room behind the chapel is yours.”"
		"alcazar":
			if c.has("bay"): return "“Emilio sent us from Bahía Bonita. Build us a cottage on the open plot and we’ll get to work. Captain Hale sells supplies at your dock.”"
			return "NICO   “The General took our village. We fled with two bags and one good shoe. Could you give us a home and work here?”\n\nNENA   “Find our village and free it before asking our neighbors to join. Families stay where they have jobs, safe homes and a good life. Other companies are hiring too.”"
		"lupe":
			return "“The soldiers dropped the bucket chain down the well and cracked the wall. Nobody has had clean water since. Captain Hale sells stone at the dock. Bring six and we’ll have water again.”"
	return ""

func _reward(id: String) -> String:
	if c.has("bay"):
		if id=="chencho":return "Next • Follow the beach east to the fishing village."
		if id=="alcazar":return "Your two new hires join the workforce."
	return "Reward:  " + String({"chencho": "Captain Hale docks at the pier. You can sell harvests and sign contracts (L → Shipping).",
		"remedios": "The chapel’s back room becomes your home. Press Z beside the bed to sleep.",
		"alcazar": "Nico and Nena move in and work for you, selling your bananas to buyers overseas.",
		"lupe": "The village has water again."}[id])

func _first_hint(id: String) -> String:
	match id:
		"chencho":
			return "CHENCHO   /   On it! Tomás and I will replant the first two crates. The rest are for export."
		"remedios":
			return "Sleep behind the chapel with Z."
		"alcazar":
			return "Buy missing supplies from Hale at the dock. Press B near the marked lot, aim at it and click to place Village Cottage. Then meet us in the square."
		"lupe":
			return "Buy six stone from Captain Hale at the dock, then E at the broken well."
	return ""

## The checklist for a request you've agreed to.
func steps(id: String) -> Array:
	var out: Array = []
	var tick := func(ok: bool, words: String) -> void:
		out.append({"line": ("✓  " if ok else "○  ") + words, "value": ""})
	match id:
		"chencho":
			tick.call(planted() >= 2, "Plant two banana trees   %d / 2" % mini(2, planted()))
			out.append({"say":"Your farmers plant the first two crates they pick. After that they carry the rest for export."})
			for pid in FARMERS:
				var job="farmer"
				var p=town.person(pid)
				out.append({"row":p.name,"buttons":[{"text":("✓ " if farming(pid) else "Hire • ")+town.JOB_NAMES[job]+" $%d/day"%ceili(town.wage_at(town.own_level(p,job))),"on":farming(pid),"do":_hire.bind(pid,job)}]})
		"alcazar":
			tick.call(_house_ready() or bill()==0,"Supplies from Hale   •   "+Inventory.format_cost(HOUSE))
			tick.call(_house_ready(),"B at green plot   •   Village Cottage   •   Left click to build")
			tick.call(false,"Meet your hires in the square")
	return out

func _hire(id: String, job: String) -> void:
	var p: Dictionary = town.person(id)
	if p.is_empty():
		return
	if not p.hired:
		town.hire(id, job)
	else:
		town.assign(id, job)

func _house_ready() -> bool:
	return heard("alcazar") and game.capital_beds().size() >= 2

# ---------------------------------------------------------------- finishing

func finish(id: String) -> void:
	if done(id):
		return
	state()[id] = "done"
	if id == "alcazar":
		_move_in()
	var happy: Dictionary = {"grove": 6, "church": 8, "home": 4, "pump": 10}
	if not c.projects.has(PROJECT[id]):
		c.projects[PROJECT[id]] = happy[PROJECT[id]]
	match id:
		"chencho":
			c.restore_grove=false
			if c.has("bay"):
				c.bay="fish"
				game.main.story.say("CHENCHO   /   See the red roofs east of our dock? Follow the beach to Emilio. The General has taken his catch again.",8.)
				return
			c["shipping"] = true
			game.main.hud.toast("The grove is restored  •  Captain Hale has docked")
			game.main.story.say("CHENCHO   /   Our sixteen trees can earn wages for the village. Build a warehouse, buy a donkey cart and assign a farmer before signing the first order.", 8.0)
		"remedios":
			game.main.hud.toast("The church is ready  •  The back room is yours")
			game.main.story.say("REMEDIOS   /   Your room is behind the chapel. Press Z beside the bed to sleep. Try not to snore during Mass.", 8.0)
		"alcazar":
			for pid in SHIPPERS:
				_hire(pid, town.person(pid).talent if c.has("bay") else "shipper")
			game.main.story.card.close()
			game.community.earn("family",2)
			c.needs_lesson=true
			game.main.story.say("Two more mouths to feed! Check Food and Defense in L → Settlement. Build a warehouse in Production, buy a donkey cart in Logistics and assign a farmer to the dock. Then open Shipping.", 9.0)
		"lupe":
			game.main.hud.toast("The well is working  •  The village has water")
			game.main.story.say("LUPE   /   Clean water! I’ll stop pretending I like coconut milk.", 7.0)
	game.works.refresh()
	refresh()

## Nico and Nena take the beds you built (or the plaza, if a bed went missing) and start work.
func _move_in() -> void:
	c.projects["home"] = 4
	game.settle()
	game.community.allocate()
	for pid in SHIPPERS:
		var p: Dictionary = town.person(pid)
		p.pos = VL.FAMILY + Vector2.RIGHT * (1 if pid == "nico" else -1)
		p.task = {}
	game.world.sync()
	game.works.refresh()
	game.world.nav.rescan()
	game.main.hud.toast("Two new residents. Check daily wages in L → Hiring.")

const HOUSE={"wood":8,"scrap_metal":2,"cloth":2,"stone":2}

func bill() -> int:
	var cost:=0
	for id in HOUSE: cost+=maxi(0,HOUSE[id]-Inventory.count(id))*int(town.price(id))
	return cost

func buy_kit() -> void:
	var cost:=bill()
	if cost<=0 or town.money<cost or not town.wage_ok(cost,"kit"): return
	town.book(-cost,"materials","Family cottage supplies")
	for id in HOUSE:
		var n:=maxi(0,HOUSE[id]-Inventory.count(id))
		if n>0: Inventory.add(id,n)
	game.main.story.card.close()
	game.main.story.say("Supplies ready. Press B and aim Village Cottage at the green plot. Left click to build.",6.)

func interactions(add:Callable) -> void:
	if current()=="alcazar" and c.get("bay","home")=="home":
		add.call("alcazar","Talk to your new hires",VL.FAMILY,3.,0.,talk.bind("alcazar"),-3.)
## True when you're standing by your own bed in the chapel's back room.
func by_own_bed(at: Vector3) -> bool:
	return done("remedios") and at.distance_to(VL.at(ROOM_BED)) < 2.6

# ---------------------------------------------------------------- the world

func _process(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 0.25
	var now := current()
	if now == "chencho" and heard("chencho") and planted() >= 2 and FARMERS.all(farming):
		finish("chencho")
	refresh()

func refresh() -> void:
	state()["lupe"]="done"
	if not c.projects.has("pump"): c.projects.pump=0
	game.main.world.village.show_church(done("remedios"))
	room.visible = done("remedios")
	if done("lupe") != _mended:
		_mended = done("lupe")
		game.main.world.mend_well(_mended)
	for body in room.find_children("*", "StaticBody3D", true, false):
		(body as StaticBody3D).collision_layer = 1 if room.visible else 0

func _on(at: Vector2) -> Vector3:
	return game.world._on_ground(at)

func _solid(parent: Node3D, size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	body.position = at

func _build_room() -> void:
	var corners: Array = [ROOM + Vector2(-2.1, -2.3), ROOM + Vector2(2.1, -2.3), ROOM + Vector2(-2.1, 2.3), ROOM + Vector2(2.1, 2.3)]
	var floor_y := -INF
	for p in corners:
		floor_y = maxf(floor_y, _on(p).y)
	var base := _on(ROOM)
	room.global_position = Vector3(base.x, floor_y, base.z)
	var w := 4.2
	var d := 4.6
	var h := 2.7
	Art._box(room, Vector3(w, .3, d), "b49a76", Vector3(0, -.05, 0))                    # floor
	Art._box(room, Vector3(w + .3, .2, d + .3), "a8473a", Vector3(0, h + .1, 0))         # roof, tiled red
	Art._box(room, Vector3(.25, h, d), "e8dcc2", Vector3(-w * .5, h * .5, 0))            # west wall
	Art._box(room, Vector3(w, h, .25), "e8dcc2", Vector3(0, h * .5, -d * .5))            # north wall
	Art._box(room, Vector3(1.6, h, .25), "e8dcc2", Vector3(-w * .5 + .8, h * .5, d * .5)) # south wall, west of the door
	Art._box(room, Vector3(1.4, h, .25), "e8dcc2", Vector3(w * .5 - .7, h * .5, d * .5))  # and east of it
	Art._box(room, Vector3(1.2, .5, .25), "e8dcc2", Vector3(-.2, h - .25, d * .5))        # over the door
	_solid(room, Vector3(.25, h, d), Vector3(-w * .5, h * .5, 0))
	_solid(room, Vector3(w, h, .25), Vector3(0, h * .5, -d * .5))
	_solid(room, Vector3(1.6, h, .25), Vector3(-w * .5 + .8, h * .5, d * .5))
	_solid(room, Vector3(1.4, h, .25), Vector3(w * .5 - .7, h * .5, d * .5))
	_solid(room, Vector3(w, .3, d), Vector3(0, -.05, 0))
	# The bed, against the west wall.
	var bed := VL.at(ROOM_BED) - room.global_position
	bed.y = 0.0
	Art._box(room, Vector3(1.0, .35, 2.0), "6b4a2e", bed + Vector3(0, .25, 0))
	Art._box(room, Vector3(.92, .16, 1.9), "f2ead8", bed + Vector3(0, .5, 0))
	Art._box(room, Vector3(.94, .08, 1.2), "2f6f8f", bed + Vector3(0, .6, .3))          # blanket
	Art._box(room, Vector3(.6, .12, .35), "fffaf0", bed + Vector3(0, .63, -.7))          # pillow
	Art._box(room, Vector3(1.0, .7, .1), "6b4a2e", bed + Vector3(0, .5, -1.0))           # headboard
	# The toilet in the north-east corner, with its tank on the wall.
	var loo := Vector3(1.4, 0, -1.7)
	Art._tube(room, .22, .26, .42, "f4f4f0", loo + Vector3(0, .21, 0))
	Art._tube(room, .25, .25, .05, "6b4a2e", loo + Vector3(0, .45, 0))                  # wooden seat
	Art._box(room, Vector3(.5, .32, .2), "f4f4f0", loo + Vector3(0, 1.6, -.35))
	Art._tube(room, .02, .02, 1.1, "8a8a8a", loo + Vector3(.18, 1.0, -.35))             # pipe
	Art._box(room, Vector3(.03, .3, .03), "c9a14a", loo + Vector3(.25, 1.4, -.25))       # chain pull
	# The sink beside it, with a brass tap and a small mirror.
	var sink := Vector3(-.1, 0, -1.95)
	Art._box(room, Vector3(.16, .8, .16), "f4f4f0", sink + Vector3(0, .4, .05))
	Art._box(room, Vector3(.65, .18, .45), "f4f4f0", sink + Vector3(0, .88, .1))
	Art._box(room, Vector3(.5, .06, .32), "9cc4d0", sink + Vector3(0, .95, .12))
	Art._tube(room, .025, .025, .22, "c9a14a", sink + Vector3(0, 1.08, -.05))
	Art._box(room, Vector3(.4, .5, .03), "c8d8dc", sink + Vector3(0, 1.6, -.08))
	var sign := Label3D.new()
	room.add_child(sign)
	sign.position = Vector3(0, h + .9, d * .5)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.text = "YOUR ROOM"
	sign.font_size = 34
	sign.outline_size = 10
	sign.pixel_size = .006
	sign.modulate = Color("ffe08a")
	sign.visibility_range_end = 30.0
