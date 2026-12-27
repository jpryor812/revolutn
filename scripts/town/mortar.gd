extends RefCounted
## Ballistic preview and flight use the same trajectory. The shell bursts
## on the first intervening surface, hitting enemies inside the burst radius.
const Bananas=preload("res://scripts/fx/banana_fx.gd")
const MIN_RANGE:=12.
const RANGE:=80.
const RADIUS:=6.
const COST:=5
const RELOAD:=3.

static func eligible(from:Vector3,to:Vector3) -> bool:
	var d:=Vector2(from.x,from.z).distance_to(Vector2(to.x,to.z))
	return d>=MIN_RANGE and d<=RANGE

static func position_at(from:Vector3,to:Vector3,f:float) -> Vector3:
	return from.lerp(to,f)+Vector3.UP*4.*f*(1.-f)*maxf(4.,from.distance_to(to)*.23)

static func preview(owner:Node,line:MeshInstance3D,from:Vector3,to:Vector3) -> MeshInstance3D:
	if not is_instance_valid(line):
		line=MeshInstance3D.new()
		line.mesh=ImmediateMesh.new()
		var mat:=StandardMaterial3D.new()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo=true
		line.material_override=mat
		line.top_level=true
		owner.add_child(line)
	var mesh:ImmediateMesh=line.mesh
	mesh.clear_surfaces()
	var color:=Color("ffcf50") if eligible(from,to) else Color("ef543f")
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	mesh.surface_set_color(color)
	for i in 21: mesh.surface_add_vertex(position_at(from,to,i/20.))
	mesh.surface_end()
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	mesh.surface_set_color(color)
	for i in 33: mesh.surface_add_vertex(to+Vector3(cos(i*TAU/32.),.12,sin(i*TAU/32.))*RADIUS)
	mesh.surface_end()
	line.show()
	return line

class Shell extends MeshInstance3D:
	var start:Vector3
	var end:Vector3
	var source:Node
	var mount:RID
	var defender:bool
	var damage:float
	var elapsed:=0.
	var duration:float

	func _physics_process(dt:float):
		elapsed+=dt
		var fraction:=minf(1.,elapsed/duration)
		var next:=start.lerp(end,fraction)+Vector3.UP*16.*duration*duration*fraction*(1.-fraction)
		var ray:=PhysicsRayQueryParameters3D.create(global_position,next,1|4,[mount])
		var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
		global_position=hit.get("position",next)
		if hit.is_empty() and elapsed<duration: return
		for who in get_tree().get_nodes_in_group("aliens"):
			if not is_instance_valid(who) or not who.is_alive(): continue
			var distance:=global_position.distance_to(who.aim_point())
			if distance>RADIUS: continue
			who.take_damage(damage*(1.-.65*distance/RADIUS),global_position,Vector3.UP,{"source":source if is_instance_valid(source) else self,"defender":defender,"kind":"bullet"})
		Bananas.splat(self,global_position,Vector3.UP)
		queue_free()

static func launch(piece,point:Vector3,by:Node,defender:bool,damage:float) -> bool:
	var from:Vector3=piece.head.global_position+Vector3.UP*.9
	if piece.health<=0 or piece.rounds<COST or not eligible(from,point): return false
	piece.rounds-=COST
	var shell:=Shell.new()
	shell.mesh=Bananas.banana()
	shell.start=from
	shell.end=point
	shell.mount=piece.get_rid()
	shell.source=by
	shell.defender=defender
	shell.damage=damage*5.
	shell.duration=sqrt(8.*maxf(4.,from.distance_to(point)*.23)/32.)
	shell.top_level=true
	piece.get_parent().add_child(shell)
	shell.global_position=from
	shell.scale=Vector3.ONE*3.
	return true
