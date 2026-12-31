extends RefCounted
## Loads buildable piece definitions from data/pieces.json and builds placeholder geometry.
## Piece origin is bottom-centre; edge pieces run along local X.

const DATA_PATH := "res://data/pieces.json"
const Content = preload("res://scripts/core/content.gd")

const MATERIALS := ["Standard","Wood","Metal","Stone"]
const RESOURCES := ["","wood","scrap_metal","stone"]
const TINT := ["","ad7648","5c858e","9e998a"]
static var _pieces: Array = []
static var _by_id: Dictionary = {}
static var _material_cache: Dictionary = {}

static func pieces() -> Array:
	if _pieces.is_empty():
		_load()
	return _pieces

static func get_def(id: String) -> Dictionary:
	if _pieces.is_empty():
		_load()
	return _by_id.get(id, {})

## Fallback definition for world objects tagged for salvage without a matching piece id.
static func salvage_def(display_name: String, salvage: Dictionary) -> Dictionary:
	return {"id": "salvage", "name": display_name, "slot": "free", "shape": "box", "cost": {}, "salvage": salvage,
		"health": 100, "wall": false, "supports": false, "bed": false, "role": "", "color": Color("888888")}

static func _load() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Could not parse %s" % DATA_PATH)
		return
	parsed.pieces.append({"id":"balcony","name":"Balcony with rail","category":"Floors","slot":"cell","shape":"balcony","role":"floor","cost":{"wood":4},"health":240,"color":"99714c"})
	for raw in parsed.get("pieces", []):
		var d: Dictionary = raw
		d["color"] = Color(String(d.get("color", "888888")))
		d["cost"] = int_dict(d.get("cost", {}))
		if d.has("building"):  # the spreadsheet's Buildings tab is the source of truth
			var row := Content.building(String(d["building"]))
			if row.is_empty():
				push_warning("Piece %s links to unknown building %s" % [d["id"], d["building"]])
			else:
				d["cost"] = Content.cost_of(row)
		d["salvage"] = int_dict(d.get("salvage", d["cost"]))
		d["health"] = int(d.get("health", 100))
		d["wall"] = bool(d.get("wall", false))
		d["supports"] = bool(d.get("supports", d["wall"]))
		d["stacks"] = bool(d.get("stacks", false))
		d["bed"] = bool(d.get("bed", false))
		d["role"] = String(d.get("role", ""))
		d["base_id"] = d.id
		d["material"] = "Standard"
		_pieces.append(d)
		for i in range(1,4):
			var alt: Dictionary = d.duplicate(true)
			alt.id = d.id+"__"+RESOURCES[i]
			alt.material = MATERIALS[i]
			alt.color = Color(TINT[i])
			alt.name = "Stackable half wall" if d.id=="stone_wall" else String(d.name).trim_prefix("Wood ").trim_prefix("Scrap Metal ").trim_prefix("Stone ").trim_prefix("Sheet Metal ")
			var amount := 0
			for key in d.cost:
				if key != "cloth": amount += int(d.cost[key])
			alt.cost = {RESOURCES[i]:maxi(1,amount)}
			if d.bed: alt.cost["cloth"] = 2
			alt.salvage = alt.cost.duplicate()
			alt.health = roundi(float(d.health)*[1.,1.,1.25,1.5][i])
			_by_id[alt.id] = alt
		_by_id[d["id"]] = d

	var cottage:Dictionary=_by_id.bed.duplicate(true)
	cottage.merge({"id":"cottage","base_id":"cottage","shape":"cottage","name":"Village Cottage","material":"Prefab","health":350,"bed":false,"cost":{"wood":8,"scrap_metal":2,"cloth":2,"stone":2}},true)
	cottage.salvage=cottage.cost
	_by_id.cottage=cottage
	_pieces[_pieces.find(_by_id.scrap_wall)]=cottage

	var metal:Dictionary=_by_id.wood_wall.duplicate(true)
	metal.merge({"id":"metal_wall","base_id":"metal_wall","material":"Metal","color":Color("728698"),"name":"Metal wall","health":roundi(metal.health*1.5),"cost":{"scrap_metal":3}},true)
	metal.salvage=metal.cost
	_by_id.metal_wall=metal
	_pieces.append(metal)
	for key in Services:
		var spec:Array=Services[key]
		var service:Dictionary=cottage.duplicate(true)
		var cost:={}
		if spec[1]>0: cost.wood=spec[1]
		if spec[2]>0: cost.scrap_metal=spec[2]
		if key=="road": cost={"stone":1}
		if key in STORAGE_STONE: cost.stone=STORAGE_STONE[key]
		service.merge({"id":key,"base_id":key,"name":spec[0],"shape":key,"cost":cost,"salvage":cost,"rank":spec[3],"benefit":spec[4],"defense":spec[5],"price":spec[6] if spec.size()>6 else 0,"parts":spec[7] if spec.size()>7 else {},"material":"Village"},true)
		_pieces.append(service)
		_by_id[key]=service
	for d in _pieces: d["row"]=row_of(d)
	# Sorted into rows by what each piece is for (stable, so pieces keep their order inside a row).
	var sorted:Array=[]
	for r in ROWS.size(): sorted.append_array(_pieces.filter(func(d): return int(d.row)==r))
	_pieces.clear()
	_pieces.append_array(sorted)

## Build menu rows, by what a piece is for.
const ROWS := ["Walls & floors","Homes","Defense","Food","Water","Happiness","Utilities","Shops"]

static func row_of(d: Dictionary) -> int:
	var id: String = String(d.get("base_id", d.get("id", "")))
	if id in STORAGE: return 6
	if id in preload("res://scripts/town/shops.gd").LIST: return 7
	if id in ["cottage","bed","workbench"]: return 1
	if id in ["barricade","stone_wall","guard_tower","hand_peel","auto_peel","mortar"]: return 2
	if id in ["coop","dairy","butcher","peeler"]: return 3
	if id in ["well_house","water_pump","purifier"]: return 4
	if id in ["park","pitch"]: return 5
	if id in ["generator","radio_post","road"]: return 6
	return 0

const STORE_SIZES={"warehouse":Vector3(3.9,3.6,3.8),"extension":Vector3(5.8,4.1,3.8),"depot":Vector3(7.8,5.2,5.7)}
const STORAGE_STONE={"warehouse":4,"extension":8,"depot":12,"icehouse":14}
const STORAGE=["rack","industrial","warehouse","extension","depot","vents","icehouse","ice_hold","compost","research_bench"]
const Services={
	"rack":["Freight racks",6,4,1,"+40 slots per rack • needs a warehouse",0,500],
	"industrial":["Industrial refrigeration",8,12,3,"3 power • Icehouse required • 144 h export window",0,1800],
	"research_bench":["Research bench",4,2,0,"Lets hired botanists research new varieties",0,30],
	"warehouse":["Small warehouse",12,0,0,"80 crates • 12 wood and 4 stone",0,50],
	"extension":["Medium warehouse",20,4,1,"160 crates • independent warehouse",0,100],
	"depot":["Large warehouse",30,6,1,"320 crates • independent warehouse",0,150],
	"vents":["Ventilation",4,3,1,"Storehouse fruit ages 10% slower",0,50],
	"icehouse":["Cold storage",15,12,2,"+40 spaces • 1 power keeps fresh fruit for 96 h",0,130],
	"ice_hold":["Ice dock",6,5,1,"Outfits every ship with an ice hold • half aging at sea",0,180],
	"compost":["Compost yard",5,1,0,"4 spoiled crates feed 8 trees • 15% faster for 24h",0,30],
	"bakery":["Village bakery",6,2,1,"Lv 3 • Bread from ripe fruit • +3 food on sales days",0,50],
	"chips":["Banana chips",5,3,1,"Lv 4 • Fry surplus fruit into $2 bags",0,60],
	"stand":["NOT a Banana Stand",4,1,1,"Lv 2 • Local restaurant • $0.50 per banana • assign a seller.",0,20],
	"rum":["Platanera Rum",5,2,1,"Lv 4 • Rum at $0.75 per unit. Risk of fines.",0,40],
	"canoe":["Leaf canoes",8,3,2,"Lv 6 • Sell banana leaf boats at $6.",0,70],
	"arms":["Banana Repeaters",8,6,3,"Lv 8 • Banana guns at $1 per unit.",0,100],
	"coop":["Chicken coop",4,0,0,"+4 food from eggs",0,60],
	"dairy":["Dairy cow",6,0,0,"+6 food from milk. Comes with a fence.",0,80],
	"butcher":["Slaughterhouse",8,5,2,"+8 food from meat",0],
	"peeler":["Banana peeler",4,3,0,"+2 food a day. Needs power and one storehouse crate each morning.",0],
	"well_house":["Well",3,2,0,"+4 water",0],
	"purifier":["Purifier",5,7,2,"+12 clean water. Needs power.",0],
	"park":["Park",6,2,0,"+4 happiness",0],
	"pitch":["Soccer field",9,5,2,"+6 happiness",0],
	"road":["Paved path",0,0,0,"Flat walkable path",0],
	"generator":["Generator",0,4,0,"4 power within 14 m. Gears come from watches, crystals from necklaces (workbench).",0,0,{"gear":3,"crystal":2}],
	"radio_post":["Radio tower",6,4,0,"Needs power. Assign a recruiter to attract citizens",0],
	"hand_peel":["Banana Gatling Gun",5,4,1,"45 m • 1 banana per shot • +4 defense, +6 staffed",4,120],
	"auto_peel":["Auto turret",8,7,3,"35 m • 3 power • 1 banana per shot from storage • +10 defense",10,300],
	"mortar":["Banana mortar",8,10,2,"12–80 m • 5 bananas per shell • +6 defense, +8 staffed",6,400]}
static func menu(row: int) -> Array:
	if row == 0: return pieces()
	var result := []
	for base in pieces():
		if base.id == "cottage" or Services.has(base.id): continue
		var alt:Dictionary=get_def(base.id+"__"+RESOURCES[row])
		if alt.is_empty(): continue
		alt["row"]=row_of(alt)
		result.append(alt)
	return result

static func int_dict(source) -> Dictionary:
	var out := {}
	if typeof(source) == TYPE_DICTIONARY:
		for k in source:
			out[String(k)] = int(source[k])
	return out

## Parses "wood:3, scrap_metal:1" (the format Blender custom properties use).
static func parse_amounts(text: String) -> Dictionary:
	var out := {}
	for part in text.split(",", false):
		var pair := part.strip_edges().split(":")
		if pair.size() == 2:
			out[pair[0].strip_edges()] = int(pair[1])
	return out

## Each entry: [centre, size, shade]. Used for both visuals and collision.
static func boxes_for(shape: String) -> Array:
	if shape in ["road","pitch"]: return [[Vector3(0,.03,0),Vector3(1.98,.06,1.98),1.,false]]
	if shape in STORE_SIZES:
		var size:Vector3=STORE_SIZES[shape]
		return [[Vector3(0,size.y*.5,0),size,1.]]
	if shape in STORAGE: return [[Vector3(0,1.12,0),Vector3(1.94,2.24,1.9),1.]]
	if shape in ["hand_peel","auto_peel","mortar"]: return [[Vector3(0,.85,0),Vector3(1.4,1.7,1.4),1.]]
	if Services.has(shape): return [[Vector3(0,.72,0),Vector3(1.75,1.4,1.75),1.]]
	match shape:
		"cottage":
			return [[Vector3(0,1.45,-.55),Vector3(5,2.9,4),1.0],[Vector3(0,.1,.5),Vector3(5.2,.4,5.9),1.0]]
		"wall":
			return [[Vector3(0, 1.5, 0), Vector3(2.0, 3.0, 0.2), 1.0]]
		"doorway":
			return [
				[Vector3(-0.82, 1.5, 0), Vector3(0.36, 3.0, 0.2), 1.0],
				[Vector3(0.82, 1.5, 0), Vector3(0.36, 3.0, 0.2), 1.0],
				[Vector3(0, 2.68, 0), Vector3(1.3, 0.64, 0.2), 0.85],
			]
		"window":
			return [
				[Vector3(0, 0.55, 0), Vector3(2.0, 1.1, 0.2), 1.0],
				[Vector3(0, 2.6, 0), Vector3(2.0, 0.8, 0.2), 1.0],
				[Vector3(-0.75, 1.65, 0), Vector3(0.5, 1.1, 0.2), 0.9],
				[Vector3(0.75, 1.65, 0), Vector3(0.5, 1.1, 0.2), 0.9],
			]
		"half_wall":
			return [[Vector3(0, 0.6, 0), Vector3(2.0, 1.2, 0.3), 1.0]]
		"slab":
			return [[Vector3(0,-0.065,0),Vector3(2.0,0.20,2.0),1.0]]
		"balcony":
			return boxes_for("slab")+[[Vector3(0,.5,-.94),Vector3(2.,1.,.12),.82]]
		"stairs":
			var steps := []
			for i in 16:
				steps.append([Vector3(0, (i+1)*.1875-.075, .875-i*.25),Vector3(1.84,.15,.25),.86 if i%2 else 1.,false])
			for side in [-.86,.86]:
				for i in [0,5,10,15]:
					steps.append([Vector3(side, (i+1)*.1875+.38, .875-i*.25),Vector3(.09,.8,.09),.75,false])
			return steps
		"pump":
			return [[Vector3(0,.14,0),Vector3(1.1,.28,1.1),.65],
				[Vector3(0,.91,0),Vector3(.38,1.42,.38),1.0],
				[Vector3(0,1.21,.34),Vector3(.16,.16,.56),1.3],
				[Vector3(0,1.1,.6),Vector3(.16,.23,.16),1.3],
				[Vector3(0,1.62,-.35),Vector3(.12,.12,1.1),.65]]
		"bed":
			return [
				[Vector3(0, 0.2, 0), Vector3(1.0, 0.4, 2.0), 0.7],
				[Vector3(0, 0.45, 0.05), Vector3(0.9, 0.15, 1.8), 1.0],
				[Vector3(0, 0.57, -0.7), Vector3(0.7, 0.1, 0.3), 1.25],
			]
		"bench":
			return [
				[Vector3(0, 0.85, 0), Vector3(1.8, 0.1, 0.8), 1.0],
				[Vector3(-0.8, 0.4, -0.3), Vector3(0.1, 0.8, 0.1), 0.7],
				[Vector3(0.8, 0.4, -0.3), Vector3(0.1, 0.8, 0.1), 0.7],
				[Vector3(-0.8, 0.4, 0.3), Vector3(0.1, 0.8, 0.1), 0.7],
				[Vector3(0.8, 0.4, 0.3), Vector3(0.1, 0.8, 0.1), 0.7],
				[Vector3(0.6, 0.97, 0.2), Vector3(0.25, 0.15, 0.15), 0.6],
			]
		"tower":
			# A 3 m lookout: four posts, a deck, waist-high rails on three sides, and a
			# ladder up the open (+z) side. Ladder boxes are visual only (4th value false),
			# so you can stand on its rungs' spot and climb.
			var out := []
			for x in [-0.88, 0.88]:
				for z in [-0.88, 0.88]:
					out.append([Vector3(x, 2.05, z), Vector3(0.16, 4.1, 0.16), 0.75])
			out.append([Vector3(0, 3.06, 0), Vector3(2.0, 0.14, 2.0), 1.0])
			out.append([Vector3(0, 3.65, -0.92), Vector3(1.9, 0.9, 0.08), 0.9])
			out.append([Vector3(-0.92, 3.65, 0), Vector3(0.08, 0.9, 1.9), 0.9])
			out.append([Vector3(0.92, 3.65, 0), Vector3(0.08, 0.9, 1.9), 0.9])
			for x in [-0.6, 0.6]:
				out.append([Vector3(x * 0.42, 2.05, 1.03), Vector3(0.07, 4.1, 0.07), 0.7, false])
			for i in range(8):
				out.append([Vector3(0, 0.35 + i * 0.4, 1.03), Vector3(0.5, 0.05, 0.05), 0.8, false])
			return out
	return [[Vector3(0, 0.5, 0), Vector3.ONE, 1.0]]

## Model folders, checked in order: the user's Meshy pieces, then Astra's piece kit.
const MODEL_DIRS := ["res://assets/models/pieces_meshy/", "res://assets/models/pieces/"]
## Pieces that stay gray boxes even if a model file exists (set while a model is being fixed).
const BOX_ONLY: Array = []

static var _model_cache: Dictionary = {}

## Overall size of a shape's boxes (what a model is stretched to fill).
static func shape_bounds(shape: String) -> AABB:
	var out := AABB()
	var first := true
	for box in boxes_for(shape):
		var b := AABB(box[0] - box[1] * 0.5, box[1])
		out = b if first else out.merge(b)
		first = false
	return out

static func model_for(id: String) -> PackedScene:
	if _model_cache.has(id):
		return _model_cache[id]
	var scene: PackedScene = null
	if not id in BOX_ONLY:
		for dir in MODEL_DIRS:
			var path: String = dir + id + ".glb"
			if ResourceLoader.exists(path):
				scene = load(path)
				break
	_model_cache[id] = scene
	return scene

## Adds a piece's look under parent: its model fitted to the piece's footprint, or
## placeholder boxes if there's no model. Returns the MeshInstance3D nodes.
static func build_meshes(parent: Node3D, def: Dictionary, override: Material = null) -> Array:
	if Services.has(def.get("shape","")):
		return preload("res://scripts/build/service_art.gd").make(parent,def.id,override)
	if def.get("shape")=="cottage":
		var hut:=MeshInstance3D.new()
		hut.mesh=preload("res://scripts/world/village.gd").mesh_of("hut_a")
		parent.add_child(hut)
		hut.material_override=override
		hut.set_instance_shader_parameter("tint",Color("ffcf87"))
		return [hut]
	var scene := model_for(String(def.get("id", "")))
	# The original neutral timber kit has a painted counterpart. Keep authored
	# Meshy overrides and the separate masonry and metal models intact.
	var painted: bool = def.get("id","") in ["bed","workbench","wood_wall","wood_doorway","wood_window","wood_floor"]
	if scene and (not painted or scene.resource_path.begins_with(MODEL_DIRS[0])):
		var fitted := _build_model(parent, scene, shape_bounds(String(def.get("shape", "box"))), override)
		if not fitted.is_empty():
			return fitted
	if def.get("shape","") in ["wall","half_wall","window","doorway","slab","balcony","pump","tower","stairs","bed","bench"] and def.has("material"):
		return preload("res://scripts/build/joinery.gd").make(parent,def,boxes_for(def.shape),override)
	var made: Array = []
	var base: Color = def.get("color", Color("888888"))
	for box in boxes_for(String(def.get("shape", "box"))):
		var mesh := BoxMesh.new()
		mesh.size = box[1]
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = box[0]
		mi.material_override = override if override else _shaded(base, box[2])
		if override:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		made.append(mi)
	return made

static func _shaded(base: Color, shade: float) -> StandardMaterial3D:
	var key := "%s_%.2f" % [base.to_html(), shade]
	if not _material_cache.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(base.r * shade, base.g * shade, base.b * shade)
		mat.roughness = 0.9
		_material_cache[key] = mat
	return _material_cache[key]

## Fits a model into `target`: width and height are filled exactly; thin pieces (walls)
## keep the model's own depth ratio; a model much shorter than its slot (a 1.2 m steel
## panel in a 3 m wall) is stacked rather than stretched.
static func _build_model(parent: Node3D, scene: PackedScene, target: AABB, override: Material) -> Array:
	var probe := scene.instantiate() as Node3D
	var meshes: Array = probe.find_children("*", "MeshInstance3D", true, false)
	if probe is MeshInstance3D:
		meshes.append(probe)
	if meshes.is_empty():
		probe.free()
		return []
	var b := AABB()
	var first := true
	for mi: MeshInstance3D in meshes:
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != probe and n is Node3D:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var box: AABB = xf * mi.get_aabb()
		b = box if first else b.merge(box)
		first = false
	probe.free()
	if b.size.x < 0.01 or b.size.y < 0.01:
		return []
	var sx := target.size.x / b.size.x
	var thin := target.size.z < 0.5
	var sz := sx if thin else target.size.z / maxf(b.size.z, 0.01)
	# How many copies to stack: whichever count needs the least stretch.
	var natural_h := b.size.y * sx
	var tiles := 1
	var best := INF
	for count in range(1, 5):
		var stretch := absf(log(target.size.y / (natural_h * count)))
		if stretch < best:
			best = stretch
			tiles = count
	var tile_h := target.size.y / tiles
	var sy := tile_h / b.size.y
	var made: Array = []
	for i in tiles:
		var inst := scene.instantiate() as Node3D
		inst.scale = Vector3(sx, sy, sz)
		# Line the model's box up with the target box (centre in x/z, stacked in y).
		var centre := b.get_center()
		inst.position = Vector3(
			target.get_center().x - centre.x * sx,
			target.position.y + tile_h * i - b.position.y * sy,
			target.get_center().z - centre.z * sz)
		parent.add_child(inst)
		for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
			if override:
				mi.material_override = override
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			made.append(mi)
		if inst is MeshInstance3D:
			made.append(inst)
	return made
