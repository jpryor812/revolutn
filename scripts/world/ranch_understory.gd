extends RefCounted
## Short bunchgrass and scattered oats between the tall prairie clumps.
## Separate seed and no physics bodies so the settlement scatter stays stable.
static func _tuft() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in 21:
		var a := n*2.39996
		var radial := Vector3(cos(a),0,sin(a))
		var w := Vector3(-radial.z,0,radial.x)*(.012+.004*cos(a*3.))
		var root := radial*(.018+.007*n)-Vector3.UP*.022
		var blade := .105+.149*(1.-n/21.)+.071*sin(a*4.2)
		var end := root+radial*(.07+n*.007)+Vector3.UP*blade
		var arch := root.lerp(end,.54)+Vector3.UP*.041-radial*.029
		var dry := .5+.48*cos(a*3.)
		var tip := Color("919051").lerp(Color("d7b472"),dry)
		var points := [root-w,root+w,end]
		if n<7:
			points = [root-w,root+w,arch+w*.47,root-w,arch+w*.47,arch-w*.47,arch-w*.47,arch+w*.47,end]
		for v: Vector3 in points:
			var k := clampf(v.y/blade,0.,1.)
			var tint := Color("443f27").lerp(tip,k)
			s.set_color(Color(tint.r,tint.g,tint.b,k))
			s.set_normal((Vector3.UP+radial*.72).normalized())
			s.add_vertex(v)
	return s.commit()

static func plant(land) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 48933
	var material: ShaderMaterial = land.grass_material.duplicate()
	material.set_shader_parameter("tuft",true)
	material.set_shader_parameter("fade_start",24.)
	material.set_shader_parameter("fade_end",39.)
	var mesh := _tuft()
	for iz in range(-6,4):
		for ix in range(-3,3):
			var transforms := []
			var origin := Vector2(ix,iz)*16.
			for k in 940:
				var p := origin+Vector2(r.randf(),r.randf())*16.
				var bed := .47+.25*sin(p.x*.69+sin(p.y*.38)*1.8)+.21*cos(p.y*.81-p.x*.35)+.105*cos(p.y*2.7+p.x*2.1)
				if r.randf()>.11+bed*bed*1.22 or land._in_building_footprint(p,.56): continue
				var edge := smoothstep(1.17,2.61,land._track_distance(p)+.29*sin(p.y*1.4))
				if edge<.05 or land.near_water(p.x,p.y,.8): continue
				var size := (.54+.76*bed)*r.randf_range(.59,1.29)
				var rot := Basis(Vector3.UP,TAU*r.randf())
				var at := Vector3(p.x,land.ground_height(p.x,p.y),p.y)
				transforms.append(Transform3D(rot.scaled(Vector3(size,size*edge,size)),at))
			if transforms.is_empty(): continue
			var batch: MultiMeshInstance3D = land._make_multimesh("ShortGrass_%s_%s"%[ix,iz],mesh,material,transforms,0,46)
			batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
