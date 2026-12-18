extends Node3D
## Hand-authored procedural set dressing for the Haven settlement.
## The town centre stays level; the meadow rises into a ring of wooded hills.

var rng := RandomNumberGenerator.new()
var mats: Dictionary = {}
var meshes: Dictionary = {}
var built := false

func _ready() -> void:
	build()

func build() -> void:
	if built:
		return
	built = true
	rng.seed = 714209
	_palette()
	_terrain()
	_paths()
	_trees_and_rocks()
	_meadow()
	_fences()
	_decorations()
	_batch_static_geometry()

func _palette() -> void:
	for entry in [["grass", "648d35"], ["soil", "b29362"], ["earth", "806d49"], ["path", "b6a47c"], ["stone", "b2b6a7"], ["darkstone", "7c8e86"], ["trunk", "69503b"], ["leaf", "3f7134"], ["leaflight", "65913b"], ["leafdark", "2c5736"], ["wood", "8f7350"], ["woodlight", "b69a6b"], ["rust", "a85c3d"], ["metal", "638c86"], ["metalcream", "c4bd8b"], ["dark", "38423f"], ["rubber", "333c3c"], ["blue", "4d9294"], ["red", "b35239"], ["yellow", "e9bd59"], ["white", "fff4c5"], ["crop", "5a9440"]]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(entry[1])
		mat.roughness = 0.9
		if entry[0] in ["metal", "metalcream", "dark", "blue", "red"]:
			mat.metallic = 0.16
		mats[entry[0]] = mat

func _box(pos: Vector3, size: Vector3, material: String, yaw: float = 0.0, collision := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := "box_%s" % size
	if not meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		meshes[key] = mesh
	mi.mesh = meshes[key]
	mi.material_override = mats[material]
	mi.position = pos
	mi.rotation.y = yaw
	add_child(mi)
	if collision:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		mi.add_child(body)
	return mi

func _sphere(pos: Vector3, size: Vector3, material: String) -> MeshInstance3D:
	if not meshes.has("sphere"):
		var mesh := SphereMesh.new()
		mesh.radius = 1.0
		mesh.height = 2.0
		mesh.radial_segments = 12
		mesh.rings = 7
		meshes["sphere"] = mesh
	var mi := MeshInstance3D.new()
	mi.mesh = meshes["sphere"]
	mi.material_override = mats[material]
	mi.position = pos
	mi.scale = size
	mi.rotation = Vector3(rng.randf_range(-0.18, 0.18), rng.randf_range(0, TAU), rng.randf_range(-0.18, 0.18))
	add_child(mi)
	return mi

func _cylinder(pos: Vector3, radius: float, height: float, material: String, top := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0 else top
	mesh.height = height
	mesh.radial_segments = 12
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mats[material]
	mi.position = pos
	add_child(mi)
	return mi

func _beam(a: Vector3, b: Vector3, width: float, material: String) -> MeshInstance3D:
	var mi := _box((a+b)*0.5, Vector3(width, a.distance_to(b), width), material)
	mi.quaternion = Quaternion(Vector3.UP, (b-a).normalized())
	return mi

func ground_height(x: float, z: float) -> float:
	var dist := Vector2(x, z+5.0).length()
	var edge := smoothstep(32.0, 59.0, dist)
	var rolling := 2.8 + 3.7*sin(x*0.038+z*0.043) + 2.0*cos(x*0.082-z*0.023) + 1.1*sin(z*0.13)
	var ridge_z := -109.0 + sin(x*0.028)*14.0 + cos(x*0.061)*6.0
	var ridge := exp(-pow((z-ridge_z)/26.0,2.0)) * (17.0+6.0*sin(x*0.047)+3.0*cos(x*0.092))
	var west_hill := exp(-pow((x+100.0)/32.0,2.0)-pow((z+16.0)/65.0,2.0))*13.0
	var east_hill := exp(-pow((x-98.0)/30.0,2.0)-pow((z+25.0)/58.0,2.0))*14.0
	return edge * (rolling + ridge + west_hill + east_hill)

func _terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var subdivisions := 160
	var step := 380.0 / subdivisions
	for iz in range(subdivisions):
		for ix in range(subdivisions):
			var x := -190.0 + ix*step
			var z := -190.0 + iz*step
			for off in [Vector2(0,0), Vector2(step,0), Vector2(0,step), Vector2(step,0), Vector2(step,step), Vector2(0,step)]:
				var vx: float = x + off.x
				var vz: float = z + off.y
				var noise: float = 0.5 + 0.25*sin(vx*0.16+vz*0.08) + 0.17*cos(vz*0.23-vx*0.04)
				var color := Color("668f35").lerp(Color("456e31"), noise)
				var slope := absf(ground_height(vx+1.0,vz)-ground_height(vx-1.0,vz)) + absf(ground_height(vx,vz+1.0)-ground_height(vx,vz-1.0))
				color = color.lerp(Color("858e71"), smoothstep(1.7,3.8,slope)*0.7)
				st.set_color(color)
				st.add_vertex(Vector3(vx, ground_height(vx,vz)-0.04, vz))
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "RollingMeadow"
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mi.material_override = mat
	add_child(mi)
	mi.create_trimesh_collision()
func _path_strip(points: Array[Vector3], width: float, material: String) -> void:
	var samples: Array[Vector3] = []
	for i in range(points.size()-1):
		var steps := maxi(2,int(points[i].distance_to(points[i+1])))
		for n in range(steps):
			samples.append(points[i].lerp(points[i+1],float(n)/steps))
	samples.append(points.back())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var left: Array[Vector3] = []
	var right: Array[Vector3] = []
	for i in range(samples.size()):
		var tangent := (samples[mini(i+1,samples.size()-1)]-samples[maxi(0,i-1)]).normalized()
		var side := tangent.cross(Vector3.UP)
		var q := samples[i]
		var edge_a := width*0.5+sin(q.z*1.71+q.x*.74)*0.15+sin(q.z*.41+q.x*.35)*0.33
		var edge_b := width*0.5+sin(q.z*1.24+q.x*.57+2.0)*0.17+cos(q.z*.55-q.x*.31)*0.27
		var pa := q-side*edge_a
		var pb := q+side*edge_b
		pa.y += ground_height(pa.x,pa.z)
		pb.y += ground_height(pb.x,pb.z)
		left.append(pa)
		right.append(pb)
	for i in range(samples.size()-1):
		for v in [left[i],left[i+1],right[i],left[i+1],right[i+1],right[i]]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mats[material]
	add_child(mi)

func _paths() -> void:
	_path_strip([Vector3(1,0.008,57),Vector3(-2,0.008,42),Vector3(-1,0.008,28),Vector3(0,0.008,16),Vector3(-1,0.008,5),Vector3(0,0.008,-10),Vector3(0,0.008,-19)], 5.7, "soil")
	_path_strip([Vector3(-17,0.012,0),Vector3(-8,0.012,1),Vector3(0,0.012,0),Vector3(9,0.012,-1),Vector3(17,0.012,-2)], 3.8, "soil")
	# Fractured concrete slabs mark the old road beneath the reclaimed meadow.
	for iz in range(9):
		for ix in range(2):
			if rng.randf() < 0.12:
				continue
			var z := 14.0-iz*3.2
			var x := -1.4+ix*2.75 + sin(z*0.12)*0.3
			var tile := _box(Vector3(x,0.025,z),Vector3(2.55,0.055,2.92),"path",rng.randf_range(-0.04,0.04))
			tile.rotation.z = rng.randf_range(-0.006,0.006)
	for i in range(36):
		var p := Vector3(rng.randf_range(-3.3,3.3),0.055,rng.randf_range(-15,25))
		_sphere(p, Vector3(rng.randf_range(0.07,0.21),0.05,rng.randf_range(0.08,0.22)), "stone")

func _leaf_mesh(variant: int) -> ArrayMesh:
	var key := "foliage_lobe_%s" % variant
	if meshes.has(key):
		return meshes[key]
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 14
	sphere.rings = 9
	var arrays := sphere.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in range(vertices.size()):
		var p := vertices[i]
		var lump := 1.0+0.085*sin(p.x*5.0+p.y*3.0+variant)+0.055*cos(p.z*6.0-p.x*2.0)
		vertices[i] = p*lump
		normals[i] = p.normalized()
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	meshes[key]=mesh
	return mesh

func _foliage(pos: Vector3, size: Vector3, material: String, variant: int) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _leaf_mesh(variant%3)
	mi.material_override=mats[material]
	mi.position=pos
	mi.scale=size
	mi.rotation=Vector3(rng.randf_range(-0.2,0.2),rng.randf()*TAU,rng.randf_range(-0.2,0.2))
	add_child(mi)

func _tree(pos: Vector3, height: float, variant: int) -> void:
	pos.y = ground_height(pos.x,pos.z)
	var lean := Vector3(rng.randf_range(-0.35,0.35),0,rng.randf_range(-0.3,0.3))
	var fork := pos+Vector3(0,height*0.39,0)+lean
	var trunk:=_beam(pos+Vector3(0,height*0.02,0),fork,height*0.075,"trunk")
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius=height*0.055
	shape.height=height*0.42
	collision.shape=shape
	body.position=pos+Vector3(0,height*0.21,0)
	body.add_child(collision)
	add_child(body)
	for branch in range(3):
		var a:=float(branch)*TAU/3.0+variant*0.43
		var tip:=pos+Vector3(cos(a)*height*0.19,height*0.64,sin(a)*height*0.19)
		_beam(fork,tip,height*0.042,"trunk")
	# Overlapping, asymmetric tiers create a contiguous crown with leafy edges.
	for layer in range(3):
		var count:=6 if layer==1 else (4 if layer==0 else 3)
		for i in range(count):
			var angle:=float(i)*TAU/count+layer*0.8+variant*0.37
			var radius:=height*(0.16 if layer!=2 else 0.10)
			var y:=height*(0.54+layer*0.16)+rng.randf_range(-0.04,0.04)*height
			var at:=pos+Vector3(cos(angle)*radius,y,sin(angle)*radius)+lean
			var size:=height*rng.randf_range(0.19,0.24)
			var mat:= "leafdark" if layer==0 else ("leaflight" if layer==2 and i%2==0 else "leaf")
			_foliage(at,Vector3(size*1.15,size*0.78,size),mat,variant+i)
	# Smaller edge tufts break the silhouette of each broad crown.
	for i in range(5):
		var a:=i*TAU/5.0+variant
		_foliage(pos+Vector3(cos(a)*height*0.31,height*(0.60+rng.randf()*0.16),sin(a)*height*0.31),Vector3(height*.12,height*.12,height*.13),"leaf",i)
	for i in range(3):
		var angle:=i*TAU/3.0
		_beam(pos+Vector3(cos(angle)*height*0.12,0.04,sin(angle)*height*0.12),pos+Vector3(0,height*0.08,0),height*0.04,"trunk")

func _trees_and_rocks() -> void:
	var tree_positions := [Vector3(-30,0,-21),Vector3(-34,0,-5),Vector3(-29,0,9),Vector3(-35,0,23),Vector3(-42,0,2),Vector3(-44,0,-30),Vector3(-25,0,-40),Vector3(-10,0,-43),Vector3(8,0,-45),Vector3(24,0,-41),Vector3(36,0,-29),Vector3(35,0,-12),Vector3(40,0,4),Vector3(45,0,20),Vector3(-49,0,37),Vector3(29,0,41),Vector3(-56,0,-48),Vector3(55,0,-41),Vector3(-65,0,12),Vector3(68,0,-7),Vector3(18,0,-66),Vector3(-14,0,-69)]
	for i in range(tree_positions.size()):
		_tree(tree_positions[i],rng.randf_range(6.6,10.2),i)
	# Groves follow the hills, leaving the arrival view and town silhouette open.
	for i in range(43):
		var x:=rng.randf_range(-96,96)
		var z:=rng.randf_range(-101,-43)
		_tree(Vector3(x,0,z),rng.randf_range(5.5,10.8),i+22)
	for i in range(12):
		var x:=rng.randf_range(-65,-38)
		var z:=rng.randf_range(-30,30)
		_tree(Vector3(x,0,z),rng.randf_range(5.8,9.0),i+65)
	for i in range(32):
		var angle := rng.randf()*TAU
		var distance := rng.randf_range(29,74)
		var p := Vector3(cos(angle)*distance,0,sin(angle)*distance-5)
		p.y = ground_height(p.x,p.z)
		var size := rng.randf_range(0.45,2.1)
		_sphere(p+Vector3(0,size*0.23,0),Vector3(size,size*0.62,size*0.8),"stone" if i%3 else "darkstone")
		if i%2==0:
			_sphere(p+Vector3(size,0.1,-size*0.3),Vector3(size*0.4,size*0.32,size*0.38),"stone")

func _is_clear_ground(x: float, z: float) -> bool:
	# Road, courtyard and house footprints are deliberately readable from above.
	if absf(x) < 3.8 and z > -27 and z < 58:
		return false
	if absf(z) < 2.7 and absf(x) < 20:
		return false
	for area in [Rect2(-18,-12,12,13),Rect2(5,-15,15,15),Rect2(-8,-28,16,12)]:
		if area.has_point(Vector2(x,z)):
			return false
	return true

func _grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in range(5):
		var angle:=blade*2.399
		var side:=Vector3(cos(angle),0,sin(angle))*0.045
		var base:=Vector3(sin(angle)*0.09,0,cos(angle)*0.09)
		var middle:=base+Vector3(cos(angle)*0.045,0.21+blade*0.018,sin(angle)*0.045)
		var top:=base+Vector3(cos(angle)*0.14,0.37+blade*0.025,sin(angle)*0.14)
		for v in [base-side,base+side,middle-side*.6,base+side,middle+side*.6,middle-side*.6,middle-side*.6,middle+side*.6,top]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.0,v.y*1.7))
			st.add_vertex(v)
	return st.commit()

func _meadow() -> void:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_disabled;
varying vec4 instance_tint;
void vertex(){
 instance_tint=INSTANCE_CUSTOM;
 float bend=sin(TIME*1.8+INSTANCE_CUSTOM.a*25.0+VERTEX.y*1.5);
 VERTEX.x+=bend*VERTEX.y*VERTEX.y*0.16;
}
void fragment(){
 vec3 low=vec3(0.11,0.24,0.045);
 vec3 high=vec3(0.36,0.52,0.11);
 ALBEDO=mix(low,high,clamp(UV.y*1.5,0.0,1.0))*(0.80+instance_tint.r*0.40);
 ROUGHNESS=0.95;
 BACKLIGHT=vec3(0.15,0.24,0.045);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _grass_mesh()
	mm.instance_count = 36000
	var placed := 0
	for i in range(180000):
		if placed >= mm.instance_count:
			break
		var extent:=60.0 if placed<25000 else 95.0
		var x := rng.randf_range(-extent,extent)
		var z := rng.randf_range(-extent,extent)
		var patch:=0.5+0.27*sin(x*.39+sin(z*.2)*2.0)+0.23*cos(z*.47+x*.11)
		if rng.randf()>patch*0.92:
			continue
		if not _is_clear_ground(x,z):
			continue
		var scale_factor := rng.randf_range(0.60,1.05)*(0.72+patch*.45)
		var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*scale_factor)
		mm.set_instance_transform(placed,Transform3D(basis,Vector3(x,ground_height(x,z),z)))
		mm.set_instance_custom_data(placed,Color(rng.randf(),0,0,rng.randf()))
		placed+=1
	mm.visible_instance_count = placed
	var grass := MultiMeshInstance3D.new()
	grass.name = "WindSweptMeadow"
	grass.multimesh = mm
	grass.material_override = mat
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass)
	# Flower heads share one instanced mesh per colour.
	for color in ["yellow","white"]:
		var fm := MultiMesh.new()
		fm.transform_format = MultiMesh.TRANSFORM_3D
		var sphere := SphereMesh.new()
		sphere.radius=0.075
		sphere.height=0.07
		sphere.radial_segments=6
		sphere.rings=3
		fm.mesh=sphere
		fm.instance_count=450
		var count := 0
		for i in range(1000):
			if count>=450:
				break
			var x := rng.randf_range(-38,38)
			var z := rng.randf_range(-33,43)
			if not _is_clear_ground(x,z):
				continue
			fm.set_instance_transform(count,Transform3D(Basis.IDENTITY,Vector3(x,ground_height(x,z)+rng.randf_range(0.25,0.45),z)))
			count+=1
		fm.visible_instance_count=count
		var flowers := MultiMeshInstance3D.new()
		flowers.multimesh=fm
		flowers.material_override=mats[color]
		flowers.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(flowers)

func _fence_section(a: Vector3, b: Vector3, variant: int) -> void:
	var center := (a+b)*0.5
	var length := a.distance_to(b)
	var yaw := atan2((b-a).z,(b-a).x)
	var height := 1.65 + float(variant%3)*0.13
	_box(center+Vector3(0,height*0.5,0),Vector3(length-0.13,height,0.14),["wood","metal","metalcream","rust"][variant%4],-yaw,true)
	_box(a+Vector3(0,1.02,0),Vector3(0.19,2.04,0.19),"wood")
	for h in [0.35,1.30]:
		_box(center+Vector3(0,h,0),Vector3(length+0.04,0.11,0.18),"rust",-yaw)
	# Seams and ribs stop the scrap enclosure reading as unbroken flat panels.
	for i in range(3):
		var p := a.lerp(b,(i+0.5)/3.0)+Vector3(0,height*0.5,0)
		_box(p,Vector3(0.055,height,0.19),"woodlight" if variant%4==0 else "rust",-yaw)

func _fences() -> void:
	var index := 0
	for side in [-1,1]:
		for i in range(15):
			var a := Vector3(side*23,0,16-i*3.1)
			_fence_section(a,a+Vector3(0,0,-3.1),index)
			index+=1
		for i in range(6):
			var a := Vector3(side*(4.3+i*3.1),0,17)
			_fence_section(a,a+Vector3(side*3.1,0,0),index)
			index+=1
	for i in range(15):
		var a:=Vector3(-23+i*3.05,0,-30.5)
		_fence_section(a,a+Vector3(3.05,0,0),index)
		index+=1
	for side in [-1,1]:
		_box(Vector3(side*4.1,2.35,17),Vector3(0.40,4.7,0.44),"wood",0,true)
		_beam(Vector3(side*4.1,1.0,17),Vector3(side*5.1,0.1,18),0.16,"wood")
	_box(Vector3(0,4.1,17),Vector3(8.8,0.34,0.5),"wood")
	_box(Vector3(0,4.12,17.28),Vector3(4.25,1.0,0.12),"blue")
	var sign := Label3D.new()
	sign.name="HavenGateSign"
	sign.text="S U N B R E A K   /   0 7"
	sign.font_size=46
	sign.pixel_size=0.006
	sign.modulate=Color("fff1bd")
	sign.outline_modulate=Color("345251")
	sign.outline_size=6
	sign.position=Vector3(0,4.13,17.37)
	add_child(sign)
	# Open gates swing outward, framing rather than closing the playable entrance.
	for side in [-1,1]:
		_box(Vector3(side*3.6,1.1,18.9),Vector3(0.16,2.2,3.5),"metal",side*0.20,true)

func _crate(p: Vector3, size: float = 0.85) -> void:
	_box(p+Vector3(0,size*0.5,0),Vector3(size,size,size),"wood",0,true)
	for h in [0.13,size-0.13]:
		_box(p+Vector3(0,h,size*0.51),Vector3(size+0.04,0.12,0.08),"woodlight")
		_box(p+Vector3(size*0.51,h,0),Vector3(0.08,0.12,size+0.04),"woodlight")
	_beam(p+Vector3(-size*0.4,0.17,size*0.56),p+Vector3(size*0.4,size-0.17,size*0.56),0.075,"woodlight")

func _barrel(p: Vector3, material: String) -> void:
	_cylinder(p+Vector3(0,0.57,0),0.40,1.14,material)
	for h in [0.09,0.36,0.82,1.07]:
		_cylinder(p+Vector3(0,h,0),0.425,0.065,"rust")
	_cylinder(p+Vector3(0.13,1.15,0.03),0.055,0.025,"dark")

func _tire(p: Vector3, standing := false) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius=0.25
	mesh.outer_radius=0.49
	mesh.rings=16
	mesh.ring_segments=8
	var mi:=MeshInstance3D.new()
	mi.mesh=mesh
	mi.material_override=mats["rubber"]
	mi.position=p
	if standing:
		mi.rotation.x=PI/2
	add_child(mi)

func _decorations() -> void:
	for p in [Vector3(-18.5,0,-1.8),Vector3(-19.5,0,-2),Vector3(17.7,0,-1),Vector3(18.7,0,-1),Vector3(18.0,0.85,-1.1),Vector3(-7.8,0,-18),Vector3(-8.5,0,-18.7)]:
		_crate(p)
	for i in range(6):
		_barrel(Vector3(18.0+float(i%2)*0.95,0,-5.0-float(i/2)*0.95),"blue" if i%2 else "red")
	for i in range(5):
		_tire(Vector3(20,0.22+i*0.24,3),false)
	_tire(Vector3(18.9,0.48,3.4),true)
	# Raised kitchen garden: dark soil, plank rims and lush broad leaves.
	for i in range(3):
		var c:=Vector3(-15.5+i*3.3,0,9.5)
		_box(c+Vector3(0,0.17,0),Vector3(2.6,0.30,4.3),"earth")
		for side in [-1,1]:
			_box(c+Vector3(side*1.35,0.25,0),Vector3(0.13,0.5,4.55),"woodlight")
			_box(c+Vector3(0,0.25,side*2.20),Vector3(2.75,0.5,0.13),"woodlight")
		for row in range(4):
			for col in range(2):
				var p:=c+Vector3(-0.65+col*1.3,0.35,-1.5+row)
				_sphere(p+Vector3(0,0.15,0),Vector3(0.48,0.30,0.43),"crop")
				_sphere(p+Vector3(0.12,0.31,0),Vector3(0.26,0.22,0.25),"leaflight")
	# A small communal firepit, benches and well create an inhabited courtyard.
	for i in range(9):
		var a:=float(i)*TAU/9.0
		_sphere(Vector3(8+cos(a)*1.1,0.20,8+sin(a)*1.1),Vector3(0.36,0.25,0.30),"stone")
	for i in range(3):
		var log:=_cylinder(Vector3(8,0.23,8),0.13,1.45,"trunk")
		log.rotation=Vector3(PI/2,i*TAU/3,0)
	for pos in [Vector3(8,0,5.6),Vector3(8,0,10.4)]:
		_box(pos+Vector3(0,0.62,0),Vector3(2.6,0.16,0.55),"woodlight")
		for side in [-1,1]:
			_box(pos+Vector3(side*0.9,0.30,0),Vector3(0.18,0.60,0.42),"wood")
	# Pump basin next to the gardens.
	_cylinder(Vector3(-19,0.37,8),0.8,0.74,"stone")
	_cylinder(Vector3(-19,0.77,8),0.63,0.055,"dark")
	_cylinder(Vector3(-19,1.12,8),0.13,0.75,"metal")
	_box(Vector3(-18.73,1.43,8),Vector3(0.65,0.13,0.15),"metal")
	_beam(Vector3(-19,1.55,8),Vector3(-19.45,1.85,8),0.08,"dark")
	# Salvaged cable poles carry a loose overhead line along the workshop side.
	for z in [-17,2,13]:
		_cylinder(Vector3(20.5,2.8,z),0.11,5.6,"wood")
		_box(Vector3(20.5,5.45,z),Vector3(1.1,0.12,0.12),"wood")
	for ends in [Vector2(-17,2),Vector2(2,13)]:
		for i in range(12):
			var t1:=float(i)/12.0
			var t2:=float(i+1)/12.0
			var a:=Vector3(20.5,5.45-sin(t1*PI)*0.7,lerpf(ends.x,ends.y,t1))
			var b:=Vector3(20.5,5.45-sin(t2*PI)*0.7,lerpf(ends.x,ends.y,t2))
			_beam(a,b,0.028,"dark")

func _batch_static_geometry() -> void:
	# Preserve independent collisions while rendering repeated meshes in batches.
	# Box dimensions move into the transform so all planks share one cube mesh.
	var groups: Dictionary = {}
	var unit_box := BoxMesh.new()
	unit_box.size=Vector3.ONE
	var cylinders: Dictionary = {}
	var torus_mesh: TorusMesh
	for child in get_children():
		if not child is MeshInstance3D:
			continue
		var mi: MeshInstance3D = child
		var mesh: Mesh = mi.mesh
		var transform:=mi.transform
		var mesh_key: String
		if mesh is BoxMesh:
			transform.basis=transform.basis.scaled_local(mesh.size)
			mesh=unit_box
			mesh_key="box"
		elif mesh is CylinderMesh:
			var ratio: float=mesh.top_radius/maxf(mesh.bottom_radius,0.001)
			mesh_key="cylinder_%.3f" % ratio
			transform.basis=transform.basis.scaled_local(Vector3(mesh.bottom_radius,mesh.height,mesh.bottom_radius))
			if not cylinders.has(mesh_key):
				var unit:=CylinderMesh.new()
				unit.bottom_radius=1.0
				unit.top_radius=ratio
				unit.height=1.0
				unit.radial_segments=12
				cylinders[mesh_key]=unit
			mesh=cylinders[mesh_key]
		elif mesh is TorusMesh:
			if torus_mesh==null:
				torus_mesh=mesh
			mesh=torus_mesh
			mesh_key="tire"
		else:
			mesh_key="mesh_%s" % mesh.get_instance_id()
		var key: String=mesh_key+"_"+str(mi.material_override.get_instance_id())
		if not groups.has(key):
			groups[key]={"mesh":mesh,"material":mi.material_override,"transforms":[]}
		groups[key]["transforms"].append(transform)
		for descendant in mi.get_children():
			descendant.reparent(self,true)
		remove_child(mi)
		mi.free()
	for key in groups:
		var data: Dictionary=groups[key]
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=data["mesh"]
		batch.instance_count=data["transforms"].size()
		for i in range(batch.instance_count):
			batch.set_instance_transform(i,data["transforms"][i])
		var node:=MultiMeshInstance3D.new()
		node.name="StaticBatch_"+key
		node.multimesh=batch
		node.material_override=data["material"]
		add_child(node)
