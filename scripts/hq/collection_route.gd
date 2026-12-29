extends Node3D
## The demonstration and the collectors follow the same line, including the
## detour round the west side of the office to the player's actual warehouse.
const Pass=preload("res://scripts/hq/north_pass.gd")
const ROAD=Vector2(5,-14)
const POSTS=[Vector2(4,-14),Vector2(6,-14)]
const CORNERS=[Vector2(0,-7),Vector2(-8,2),Vector2(-8,17)]
var arrows=[]
var elapsed=0.

static func warehouse(g):
	for kind in ["small_warehouse","warehouse"]:
		var stores=g.sites(kind)
		if stores:return g.pos(stores[0])
	return Vector2(-16,36)

static func next_point(p,store):
	if p.y<ROAD.y-1.:return ROAD
	for point in CORNERS:
		if p.y<point.y-1.:return point
	return store

func show_route(g):
	var points=[]
	for z in range(int(Pass.START),int(ROAD.y),3):points.append(Vector2(Pass.lane(z),z))
	points.append(ROAD)
	points.append_array(CORNERS)
	points.append(warehouse(g))
	var shape=ImmediateMesh.new()
	shape.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.,1.]:
		for v in [Vector2(0,-.84),Vector2(.91,.16),Vector2(.91,.82),Vector2(.91,.82),Vector2(0,-.18),Vector2(0,-.84)]:
			shape.surface_add_vertex(Vector3(v.x*side,0,v.y))
	shape.surface_end()
	var material=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in range(1,points.size()):
		var start=points[i-1]
		var end=points[i]
		var segments=maxi(1,roundi(start.distance_to(end)/3.3))
		for j in segments:
			var p=start.lerp(end,float(j)/segments)
			var direction=(end-start).normalized()
			var arrow=MeshInstance3D.new()
			add_child(arrow)
			arrow.mesh=shape
			arrow.material_override=material.duplicate()
			arrow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			arrow.global_position=g.land.ground(p)+Vector3.UP*.24
			arrow.look_at(g.land.ground(p+direction)+Vector3.UP*.24)
			arrows.append(arrow)
	_process(0.)

func _process(dt):
	elapsed+=dt
	for i in arrows.size():
		var pulse=.5+.5*cos(i*1.5-elapsed*5.)
		arrows[i].material_override.albedo_color=Color(1.,.34+.43*pulse,.06,.36+.64*pulse)
