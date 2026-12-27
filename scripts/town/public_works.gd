extends Node3D
const Art = preload("res://scripts/town/town_art.gd")
const VL = preload("res://scripts/world/village_layout.gd")
const Fruit = preload("res://scripts/fx/banana_fx.gd")
var game: Node
var sites := Node3D.new()
var orchard := Node3D.new()
var stands := {}

func setup(owner_game: Node) -> void:
	game = owner_game
	add_child(sites)
	add_child(orchard)
	for pos in game.town.TIMBER:
		var tree := site(pos,self)
		stands[pos] = tree
		var canopy := MeshInstance3D.new()
		canopy.mesh = preload("res://assets/models/nature/plants/mango_0.res")
		canopy.material_override = game.world._terrain.foliage_material
		var bounds := canopy.get_aabb()
		canopy.scale *= 5.5 / bounds.size.y
		canopy.position.y = -bounds.position.y * canopy.scale.y
		tree.add_child(canopy)
	game.town.happened.connect(func(kind, info):
		if kind == "timber":
			var tree: Node3D = stands[game.town.logging_spot(game.town.person(info.id))]
			var fall := tree.create_tween()
			fall.tween_property(tree,"rotation:z",1.5,.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			fall.tween_property(tree,"scale",Vector3.ONE*.08,.35)
			fall.tween_property(tree,"rotation:z",0.0,.05)
			fall.tween_property(tree,"scale",Vector3.ONE,30.0)
		if kind == "morning": trees())
	game.world.raid.over.connect(func(_report): refresh())

func site(pos: Vector2, parent := sites) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.global_position = game.world._on_ground(pos)
	return n

func solid(n: Node3D, extent: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = extent
	shape.shape = box
	shape.position.y = extent.y * .5
	body.add_child(shape)
	n.add_child(body)

func _process(_delta: float) -> void:
	for key in game.town.towers:
		if game.c.fruit.has(str(key)) and game.fruit_left(key) <= 0:
			game.c.fruit.erase(str(key))
			trees()

func trees() -> void:
	for child in orchard.get_children(): child.queue_free()
	for key in []:   # guard towers no longer come with a banana tree
		var n := site(game.town.towers[key].tree,orchard)
		for part in Art.plant_parts(3 if game.fruit(key) else 2):
			var mesh := MeshInstance3D.new()
			mesh.mesh = part[0]
			mesh.transform = part[1]
			mesh.material_override = part[2]
			n.add_child(mesh)
		n.scale *= .8

func refresh() -> void:
	for child in sites.get_children(): child.queue_free()
	for row in game.c.drops: bag(row,false)
	var done: Dictionary = game.c.projects
	# (The chapel doors and the well are quests.gd's.)
	for key in ["founder","fruit"]:
		if not done.has(key): continue
		var n := site(Vector2(-6 if key=="founder" else 6,43))
		solid(n,Vector3(1.2,1.25,1.2))
		for tier in [[1.0,.25,.125],[.72,.86,.68],[.88,.15,1.18]]:
			Art._tube(n,tier[0],tier[0],tier[1],"c9b68c",Vector3.UP*tier[2],Vector3.ZERO,8)
		Art._box(n,Vector3(.76,.34,.06),"c88b28",Vector3(0,.7,.72))
		if key=="founder":
			var statue: Node3D = load("res://assets/models/characters/cast/player.scn").instantiate()
			n.add_child(statue)
			statue.position.y = 1.26
			statue.scale *= 1.3
			statue.get_node("Tailored").material_override = Art.mat("cda044")
		else:
			Art._part(n,Fruit.banana(),"ffbf20",Vector3.UP*2.1,Vector3(.75,.96,0),Vector3.ONE*11)
	if done.has("pool"):
		var n := site(Vector2(18,58))
		solid(n,Vector3(5,.42,7))
		Art._box(n,Vector3(5,.4,7),"fff4ca",Vector3.UP*.2)
		Art._box(n,Vector3(4.45,.08,6.45),"29b9c9",Vector3.UP*.42)
		for x in [-.42,.42]:
			Art._tube(n,.045,.045,1.25,"eeeac9",Vector3(x,.65,3.05))
		for y in [.6,.9,1.2]:
			Art._box(n,Vector3(.9,.045,.05),"eeeac9",Vector3(0,y,3.05))
	if done.has("hospital"):
		var n := site(Vector2(-24,67))
		solid(n,Vector3(7,3.55,5))
		Art._box(n,Vector3(7,3.5,5),"ffe8bb",Vector3.UP*1.75)
		for side in [-1,1]:
			Art._box(n,Vector3(7.7,.28,3.2),"c56339",Vector3(0,4,side*1.38),Vector3(side*.36,0,0))
			Art._box(n,Vector3(1.4,1.5,.14),"247373",Vector3(side*2,1.75,2.55))
		Art._box(n,Vector3(1.3,2.25,.13),"714134",Vector3(0,1.12,2.55))
		for sz in [Vector3(1,.28,.2),Vector3(.28,1,.2)]: Art._box(n,sz,"198357",Vector3(0,2.98,2.57))

func bag(row: Dictionary, flying: bool) -> void:
	var n := site(Vector2(row.x,row.z))
	if row.has("deck_height"):n.global_position.y=row.deck_height
	dress_bag(n,flying,row)

func dress_bag(n:Node3D,flying:bool,row:Dictionary={}) -> void:
	var cap := Node3D.new()
	n.add_child(cap)
	Art._tube(cap,.19,.16,.25,"334665",Vector3.UP*.16)
	Art._tube(cap,.21,.21,.045,"dca842",Vector3.UP*.08)
	Art._box(cap,Vector3(.28,.035,.18),"3b3028",Vector3(0,.07,.17))
	var pants := Node3D.new()
	n.add_child(pants)
	for side in [-1,1]:
		Art._box(pants,Vector3(.17,.085,.63),"435776",Vector3(side*.12,.075,.08),Vector3(0,side*.14,0))
	Art._box(pants,Vector3(.42,.11,.24),"34415e",Vector3(0,.085,-.19))
	Art._box(n,Vector3(.28,.12,.11),"89482d",Vector3(.13,.08,.54))
	if int(row.get("orders",0))>0:   # folded orders sticking out: worth searching this one
		Art._box(n,Vector3(.34,.02,.24),"f4ecd2",Vector3(-.24,.19,.05),Vector3(0,.4,.25))
	Art._part(n,Fruit.banana(),"ffd336",Vector3(0,.16,.55),Vector3(0,PI/2,0),Vector3.ONE*2.6)
	for i in 3: Art._tube(n,.085,.085,.035,"ffcb37",Vector3(.12*i,.06,.27))
	for obj in [cap,pants]:
		var side := -1.0 if obj == cap else 1.0
		obj.position.x = side*.52
		if flying:
			obj.position = Vector3.UP * (1.78 if obj == cap else .8)
			var t: Tween = obj.create_tween().set_parallel()
			t.tween_property(obj,"position:x",side*.52,.68)
			t.tween_property(obj,"rotation:z",side*TAU,.68)
			t.tween_property(obj,"position:y",obj.position.y+.56,.19).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			t.chain().tween_property(obj,"position:y",0.,.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

