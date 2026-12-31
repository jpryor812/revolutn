extends RefCounted
## Restored from the grid piece's health. No particle emitters or per-frame work.
const Catalog=preload("res://scripts/build/piece_catalog.gd")
static var overlays:Dictionary={}
static var materials:Dictionary={}

static func update(piece,tier:int,old:int):
	if old==-1 and tier==6: return
	if tier!=old:
		if old==0: clear_ruin(piece)
		if tier==0: collapse(piece)
		var coat=null
		if tier<6:
			if not overlays.has(tier):
				coat=StandardMaterial3D.new()
				coat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
				coat.albedo_color=Color(Color("2c1913"),.08*(6-tier))
				overlays[tier]=coat
			coat=overlays[tier]
		piece.quest_glow=coat
		piece.set_highlighted(false)
	var tag=piece.get_node_or_null("Condition")
	if tier==6:
		if tag: tag.free()
		return
	if not tag:
		tag=Label3D.new()
		tag.name="Condition"
		tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		tag.pixel_size=.004
		tag.font_size=32
		tag.outline_size=10
		piece.add_child(tag)
	tag.position.y=.95 if tier==0 else Catalog.shape_bounds(piece.def.shape).end.y+.42
	tag.visibility_range_end=25. if piece.slot=="furniture" else 9.
	tag.modulate=Color("ff9c78") if tier<3 else Color("ffda70")
	if tier==0: tag.text=piece.display_name()+"   •   Rebuild"
	else:
		tag.text="%d%% HP"%ceili(100.*piece.health/piece.max_health)
		if tier==1: tag.text+="   •   Offline"

static func clear_ruin(piece):
	piece.get_node("Ruins").free()
	piece.get_node("Footing").free()
	for node in piece.get_children():
		if not node.has_meta("buried"): continue
		if node is CollisionShape3D: node.set_deferred("disabled",false)
		else: node.show()
		node.remove_meta("buried")

static func collapse(piece):
	for node in piece.get_children():
		if node is CollisionShape3D and not node.disabled:
			node.set_meta("buried",true)
			node.set_deferred("disabled",true)
		elif node is Node3D and node.visible and node.name not in ["Condition","ProductionSign"]:
			node.set_meta("buried",true)
			node.hide()
	var root=Node3D.new()
	root.name="Ruins"
	piece.add_child(root)
	var bounds=Catalog.shape_bounds(piece.def.shape)
	var size=Vector3(bounds.size.x,.18,maxf(.32,bounds.size.z))
	var at=Vector3(bounds.get_center().x,.09,bounds.get_center().z)
	var base=CollisionShape3D.new()
	base.name="Footing"
	base.shape=BoxShape3D.new()
	base.shape.size=size
	base.position=at
	piece.add_child(base)
	fragment(root,size,at,Vector3.ZERO,"3e332c")
	var rng=RandomNumberGenerator.new()
	rng.seed=hash(piece.key)
	var colors=["81432a","a45b36","4a3224","5e5d56","a58a69"]
	for i in clampi(int(size.x*size.z*1.5),7,24):
		var pos=Vector3(rng.randf_range(-.36,.36)*size.x,.13+rng.randf()*.2,rng.randf_range(-.36,.36)*size.z)
		var spin=Vector3(rng.randf_range(-.3,.3),rng.randf_range(-1.,1.),rng.randf_range(-.35,.35))
		var plank=Vector3(rng.randf_range(.5,1.5)*minf(1.,size.x*.4),rng.randf_range(.09,.2),.2)
		fragment(root,plank,at+pos,spin,colors[i%colors.size()])
	if piece.slot=="furniture":
		for side in [-1,1]:
			fragment(root,Vector3(.14,.8,.18),at+Vector3(size.x*.4*side,.36,-size.z*.36),Vector3(.15,0.,side*.4),"392726")

static func fragment(root,size,at,spin,color):
	var chip=MeshInstance3D.new()
	chip.mesh=BoxMesh.new()
	chip.mesh.size=size
	if not materials.has(color):
		var mat=StandardMaterial3D.new()
		mat.albedo_color=Color(color)
		materials[color]=mat
	chip.material_override=materials[color]
	chip.position=at
	chip.rotation=spin
	chip.visibility_range_end=100.
	root.add_child(chip)
