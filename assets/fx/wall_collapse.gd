extends MultiMeshInstance3D
## A brief, nonblocking replacement for the lost panel. Rebuild each solid
## rectangle separately so the fragments never fill a window or doorway.
const Burst = preload("res://assets/fx/burst.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")
const Fx = preload("res://scripts/fx/fx.gd")
const TEXTURES := {
	"wood":preload("res://assets/textures/pieces/weathered_brown_planks_diff_1k.jpg"),
	"stone":preload("res://assets/textures/terrain/rock_boulder_dry_diff_1k.jpg"),
	"metal":preload("res://assets/textures/pieces/rusty_metal_sheet_diff_1k.jpg")
}
static var meshes := {}

class Fragment:
	var center: Vector3
	var size: Vector3
	var spin: Vector3
	var speed: Vector3
	var rotation := Basis.IDENTITY
	var delay: float
	var bottom: float
	var landed := false
	var rest := Basis.IDENTITY

var pieces: Array[Fragment] = []
var rng := RandomNumberGenerator.new()
var age := 0.
var material_id := ""
var thud := false
var floor_y := 0.

static func spawn(wall: StaticBody3D, at: Vector3, normal: Vector3) -> void:
	var root := wall.get_tree().current_scene
	if not root: root = wall.get_tree().root
	var fx = new()
	fx.name = "WallCollapse"
	root.add_child(fx)
	fx.start(wall,at,normal)

func start(wall: StaticBody3D, at: Vector3, normal: Vector3) -> void:
	rng.seed = wall.get_instance_id()
	global_transform = wall.global_transform.orthonormalized()
	material_id = Fx.surface_of(wall)
	if not TEXTURES.has(material_id): material_id = "wood"
	var exclude: Array[RID] = [wall.get_rid()]
	for sister in wall.get_parent().get_children():
		if sister is StaticBody3D and sister.is_queued_for_deletion():
			exclude.append(sister.get_rid())
	var ground := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		global_position+Vector3.UP*.1,global_position+Vector3.DOWN*12.,1,exclude))
	if not ground.is_empty(): floor_y = minf(0.,ground.position.y-global_position.y)
	for child in wall.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			var local: Transform3D = global_transform.affine_inverse()*child.global_transform
			var box: AABB = local*AABB(-child.shape.size*.5,child.shape.size)
			_fragment(box,to_local(at),global_basis.inverse()*normal)
	if pieces.is_empty():
		queue_free()
		return
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _chunk_mesh(material_id)
	multimesh.instance_count = pieces.size()
	for i in pieces.size():
		var f := pieces[i]
		multimesh.set_instance_transform(i,Transform3D(Basis.from_scale(f.size),f.center))
		var shade := rng.randf_range(.65,1.)
		multimesh.set_instance_color(i,Color(shade,shade*.96,shade*.91))
	_cloud(to_local(at))
	Sfx.play(self,"impact_"+material_id,at,0.,.24,75.)

# A chamfered masonry block, a splintered board or a folded metal panel.
# The mesh and textured material are shared by all walls of each type.
static func _chunk_mesh(kind: String) -> ArrayMesh:
	if meshes.has(kind): return meshes[kind]
	var ring := [Vector2(-.5,-.38),Vector2(-.36,-.5),Vector2(.41,-.5),Vector2(.5,-.31),
		Vector2(.5,.4),Vector2(.37,.5),Vector2(-.4,.5),Vector2(-.5,.34)]
	if kind=="wood":
		ring = [Vector2(-.5,-.48),Vector2(-.16,-.36),Vector2(.11,-.5),Vector2(.5,-.41),
			Vector2(.5,.49),Vector2(.25,.35),Vector2(.03,.47),Vector2(-.5,.38)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: Array = []
	for z in [-1.,1.]:
		var verts := PackedVector3Array()
		for j in ring.size():
			var v: Vector2 = ring[j]
			var depth: float = z*.5
			if kind=="stone":
				v *= .92 if z<0. else 1.
				depth *= .87+.12*sin(j*2.)
			elif kind=="metal":
				v.x += .075*sin(v.y*5.+2.)
				depth += .12*v.x+.03*sin(v.y*5.)
			verts.append(Vector3(v.x,v.y,depth))
		sides.append(verts)
		for j in verts.size():
			var k := (j+1)%verts.size()
			var c := Vector3(0,0,z*.5)
			if z<0.: _face(st,c,verts[j],verts[k])
			else: _face(st,c,verts[k],verts[j])
	for j in ring.size():
		var k := (j+1)%ring.size()
		_face(st,sides[0][j],sides[1][j],sides[1][k])
		_face(st,sides[0][j],sides[1][k],sides[0][k])
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = TEXTURES[kind]
	mat.roughness = .78 if kind=="metal" else .95
	mat.metallic = .28 if kind=="metal" else 0.
	st.set_material(mat)
	meshes[kind] = st.commit()
	return meshes[kind]

static func _face(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3) -> void:
	var normal := (c-a).cross(b-a).normalized()
	for p: Vector3 in [a,b,c]:
		st.set_normal(normal)
		st.set_uv(Vector2(p.x+p.z*.23,p.y+p.z*.33)+Vector2(.5,.5))
		st.add_vertex(p)

func _fragment(box: AABB, hit: Vector3, normal: Vector3) -> void:
	var stone := material_id=="stone"
	var metal := material_id=="metal"
	var w := .37 if stone else (.5 if metal else .18)
	var h := .22 if stone else (.68 if metal else .83)
	var rows := clampi(roundi(box.size.y/h),1,10)
	# Stagger the breaks along each plank, sharing each cut with its neighbour.
	var splits := PackedFloat32Array()
	splits.resize(14)
	for row in rows:
		var cols := clampi(roundi(box.size.x/w)+(row%2 if stone else 0),1,14)
		var cell := Vector3(box.size.x/cols,box.size.y/rows,box.size.z)
		for col in cols:
			var f := Fragment.new()
			var low := splits[col]
			var high := 0. if stone or row==rows-1 else rng.randf_range(-.29,.29)
			splits[col] = high
			f.center = box.position+cell*Vector3(col+.5,row+.5+(low+high)*.5,.5)
			f.size = cell*Vector3(.99,(1.+high-low)*(1.11 if not metal and not stone else 1.),.9 if stone else (.18 if metal else .43))
			f.rest = Basis(Vector3.UP,rng.randf_range(-PI,PI))*Basis(Vector3.RIGHT,PI*.5)
			if stone:
				f.rest = Basis.from_euler(Vector3(rng.randf_range(-.35,.35),rng.randf_range(-PI,PI),rng.randf_range(-.49,.49)))
			elif metal:
				f.rest = f.rest*Basis(Vector3.UP,rng.randf_range(-.38,.38))
			var falloff := exp(-f.center.distance_to(hit)*1.6)
			f.speed = Vector3(rng.randf_range(-1.3,1.3),rng.randf_range(.1,1.5),rng.randf_range(-1.65,1.65))
			f.speed += (f.center-hit).normalized()*falloff*2.2-normal*(.22+1.9*falloff)
			if stone:
				f.speed.x *= 1.38
				f.speed.z *= 1.47
				f.speed.y *= .63
			f.rotation = Basis.from_euler(Vector3(rng.randf_range(-.08,.08),rng.randf_range(-.14,.14),rng.randf_range(-.04,.04)))
			f.spin = Vector3(rng.randf_range(-7.,7.),rng.randf_range(-4.,4.),rng.randf_range(-5.,5.))
			f.delay = rng.randf_range(0.,.075)+minf(.16,f.center.y*.05)*(1.-falloff)
			f.bottom = floor_y+rng.randf_range(.0,.032)
			if stone:
				# Course blocks that fall close to the base pile up on the first row.
				var scatter := Vector2(f.speed.x,f.speed.z).length() * sqrt(maxf(0.,f.center.y-floor_y)/7.)
				f.bottom += minf(.22,row*.061)*(1.-smoothstep(.2,.92,scatter))
			pieces.append(f)

func _cloud(pos: Vector3) -> void:
	var dust := Burst.new()
	dust.effect = "wall_dust"
	dust.transform = Transform3D(Basis(Vector3.RIGHT,PI*.5),pos)
	add_child(dust)

func _process(dt: float) -> void:
	age += dt
	if age>2.8:
		queue_free()
		return
	var sink := smoothstep(1.65,2.8,age)
	for i in pieces.size():
		var f := pieces[i]
		if age<f.delay: continue
		if not f.landed:
			f.speed.y -= dt*14.
			f.center += f.speed*dt
			f.rotation = Basis.from_euler(f.spin*dt)*f.rotation
			# Height of the lowest corner of the tumbling piece.
			var r := f.rotation
			var half := Vector3(r.x.y,r.y.y,r.z.y).abs().dot(f.size)*.5
			if f.center.y<=f.bottom+half and f.speed.y<0.:
				f.center.y = f.bottom+half
				if not thud and age>.23:
					thud = true
					_cloud(Vector3(0,floor_y+.09,0))
					Sfx.play(self,"land",global_position,-2.,.18,65.)
					Sfx.play(self,"impact_"+material_id,global_position,-4.,.23,65.)
				if absf(f.speed.y)<1.1:
					f.landed = true
				f.speed *= Vector3(.49,-.24,.49)
				f.spin *= .53
		else:
			f.rotation = f.rotation.slerp(f.rest,1.-exp(-10.*dt))
			var r := f.rotation
			f.center.y = f.bottom+Vector3(r.x.y,r.y.y,r.z.y).abs().dot(f.size)*.5
		var pos := f.center-Vector3.UP*sink*f.size.length()
		multimesh.set_instance_transform(i,Transform3D(f.rotation.scaled_local(f.size),pos))
