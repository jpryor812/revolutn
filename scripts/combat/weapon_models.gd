extends RefCounted
## Held and displayed gun models: the Banana Revolver and the Banana Rifle, built by
## tools_dev/characters/props.py. Both point down -Z (the barrel) with a "muzzle" node at
## the tip, origin at the grip, the same size as the guns they replaced. The code-built
## shapes below are only a fallback for when the files are missing.

const REVOLVER_PATH := "res://assets/models/weapons/banana_revolver.glb"
const RIFLE_MODEL := "res://assets/models/weapons/banana_rifle.glb"
const PLANKS := "res://assets/textures/pieces/weathered_brown_planks_diff_1k.jpg"

## Which body a weapon id uses.
static func kind_of(weapon_id: String) -> String:
	return "rifle" if weapon_id.contains("rifle") else "revolver"

static func make(weapon_id: String) -> Node3D:
	if kind_of(weapon_id) == "rifle":
		return rifle()
	if ResourceLoader.exists(REVOLVER_PATH):
		return _finish((load(REVOLVER_PATH) as PackedScene).instantiate(),false)
	return _placeholder_revolver()

## A bolt-action hunting rifle, about 1.1 m long. Origin at the trigger grip.
static func rifle() -> Node3D:
	if ResourceLoader.exists(RIFLE_MODEL):
		var model := (load(RIFLE_MODEL) as PackedScene).instantiate() as Node3D
		if model.find_child("muzzle", true, false) == null:
			var m := Marker3D.new()
			m.name = "muzzle"
			m.position = Vector3(0, 0.05, -0.8)
			model.add_child(m)
		return _finish(model,true)
	var root := Node3D.new()
	root.name = "HuntingRifle"
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("7a5136")
	wood.roughness = 0.6
	if ResourceLoader.exists(PLANKS):
		wood.albedo_texture = load(PLANKS)
		wood.albedo_color = Color("e6af7a")
		wood.uv1_triplanar = true
		wood.uv1_scale = Vector3(2.4,2.4,.79)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("484751")
	steel.metallic = 0.68
	steel.roughness = 0.35
	wood.vertex_color_use_as_albedo = true
	var carved := MeshInstance3D.new()
	carved.mesh = _walnut()
	carved.material_override = wood
	root.add_child(carved)
	# Receiver, bolt handle, trigger guard (steel).
	_box(root, Vector3(0, 0.035, -0.06), Vector3(0.04, 0.045, 0.2), steel)
	_box(root, Vector3(0.04, 0.045, -0.0), Vector3(0.06, 0.015, 0.015), steel)
	_box(root, Vector3(0, -0.045, -0.01), Vector3(0.012, 0.03, 0.07), steel)
	# Barrel.
	var barrel := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.011
	tube.bottom_radius = 0.014
	tube.height = 0.62
	tube.radial_segments = 10
	barrel.mesh = tube
	barrel.material_override = steel
	barrel.rotation.x = PI / 2
	barrel.position = Vector3(0, 0.04, -0.47)
	root.add_child(barrel)
	var sight := MeshInstance3D.new()
	var post := BoxMesh.new()
	post.size = Vector3(0.006, 0.02, 0.01)
	sight.mesh = post
	sight.material_override = steel
	sight.position = Vector3(0, 0.06, -0.76)
	root.add_child(sight)
	var muzzle := Marker3D.new()
	muzzle.name = "muzzle"
	muzzle.position = Vector3(0, 0.04, -0.79)
	root.add_child(muzzle)
	return root

static func _placeholder_revolver() -> Node3D:
	var root := Node3D.new()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("484751")
	_box(root, Vector3(0, 0.02, -0.08), Vector3(0.03, 0.04, 0.2), steel)
	_box(root, Vector3(0, -0.04, 0.01), Vector3(0.03, 0.09, 0.04), steel)
	var muzzle := Marker3D.new()
	muzzle.name = "muzzle"
	muzzle.position = Vector3(0, 0.02, -0.19)
	root.add_child(muzzle)
	return root

static func _box(parent: Node3D, at: Vector3, size: Vector3, mat: Material, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)

# Sweep a softly squared profile along the painted prop. Narrow, darker
# bands at the heel and an edge highlight keep it legible against the coat.
static var _walnut_mesh: ArrayMesh
static func _walnut() -> ArrayMesh:
	if _walnut_mesh: return _walnut_mesh
	var rings := [
		Vector4(-.461,.005,.001,.001), Vector4(-.454,.005,.022,.021),
		Vector4(-.391,.004,.026,.026), Vector4(-.13,.004,.029,.028),
		Vector4(-.034,.001,.027,.033), Vector4(.044,-.008,.023,.029),
		Vector4(.084,-.021,.021,.024), Vector4(.126,-.029,.022,.023),
		Vector4(.164,-.023,.024,.035), Vector4(.188,-.015,.027,.049),
		Vector4(.236,-.017,.028,.052), Vector4(.327,-.027,.029,.058),
		Vector4(.34,-.029,.029,.059), Vector4(.346,-.03,.029,.06),
		Vector4(.355,-.031,.029,.06), Vector4(.361,-.032,.029,.061),
		Vector4(.383,-.035,.029,.062), Vector4(.387,-.035,.029,.062),
		Vector4(.397,-.035,.028,.061), Vector4(.401,-.035,.024,.055),
		Vector4(.401,-.035,.001,.001)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rings.size():
		var row: Vector4 = rings[i]
		for j in 16:
			var a := TAU*j/16.
			var v := Vector2(cos(a),sin(a))
			var pt := v.sign()*Vector2(pow(absf(v.x),.72),pow(absf(v.y),.72))
			var c := Color(1.12,.98,.9) * (.87+.17*pt.y)
			if i in [12,15,16]: c = Color(.29,.24,.21)
			if i in [13,14,17]: c = Color(2.45,1.92,1.21)
			if i>=18: c = Color(.21,.24,.28)
			c.a = 1.
			st.set_color(c)
			st.add_vertex(Vector3(pt.x*row.z,row.y+row.w*pt.y,row.x))
			if i>0:
				var b := (i-1)*16+j
				var d := (i-1)*16+(j+1)%16
				for k in [b,b+16,d,d,b+16,d+16]: st.add_index(k)
	st.generate_normals()
	_walnut_mesh = st.commit()
	return _walnut_mesh


## Recessed bore and front bead follow the imported muzzle socket. Keep the
## cylinder, grip origin and firing marker intact on every held instance.
static func _finish(model:Node3D,long_gun:bool)->Node3D:
	var socket=model.find_child("muzzle",true,false)
	if not socket: return model
	var Batch=preload("res://scripts/build/component_mesh.gd")
	var id="longSight" if long_gun else "shortSight"
	if not Batch.cache.has(id):
		var parts=Node3D.new()
		var art=preload("res://scripts/town/town_art.gd")
		var radius=.021 if long_gun else .026
		art._tube(parts,radius*.82,radius*.82,.002,"181b20",Vector3(0,0,-.001),Vector3(PI/2,0,0),18)
		art._tube(parts,radius*.45,radius*.45,.003,"090f15",Vector3(0,0,-.002),Vector3(PI/2,0,0),16)
		art._box(parts,Vector3(.007,.011,.019),"293b45",Vector3(0,radius+.005,.016))
		art._box(parts,Vector3(.008,.005,.007),"ffab31",Vector3(0,radius+.012,.019))
		Batch.store(id,parts)
	var details=Batch.install(model,id,null)
	details[0].position=socket.position
	return model
