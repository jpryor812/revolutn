extends RefCounted
## Ballistic preview and flight use the same trajectory. The shell bursts
## on the first intervening surface, hitting enemies inside the burst radius.
const Bananas=preload("res://scripts/fx/banana_fx.gd")
const MIN_RANGE:=12.
const RANGE:=80.
const BATTERY_RANGE:=220.
const RADIUS:=6.
const COST:=5
const RELOAD:=3.

static func eligible(from:Vector3,to:Vector3,limit:=RANGE) -> bool:
	var d:=Vector2(from.x,from.z).distance_to(Vector2(to.x,to.z))
	return d>=MIN_RANGE and d<=limit

static func position_at(from:Vector3,to:Vector3,f:float) -> Vector3:
	return from.lerp(to,f)+Vector3.UP*4.*f*(1.-f)*maxf(4.,from.distance_to(to)*.23)

static func preview(owner:Node,line:MeshInstance3D,from:Vector3,to:Vector3,limit:=RANGE) -> MeshInstance3D:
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
	var color:=Color("ffcf50") if eligible(from,to,limit) else Color("ef543f")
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
	var piercing:bool
	var damage:float
	var elapsed:=0.
	var duration:float
	var record:Dictionary
	var flights:Array

	func _exit_tree():
		if record: flights.erase(record)

	func _physics_process(dt:float):
		elapsed+=dt
		if record: record.elapsed=elapsed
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
		var parts=get_tree().get_nodes_in_group("siege_targets")
		for part in parts:
			if not is_instance_valid(part) or not part.is_alive(): continue
			# A direct hit on the broadside counts even far from its center.
			var d:=0. if hit.get("collider")==part else global_position.distance_to(part.aim_point())
			if d>RADIUS: continue
			part.take_damage(damage*(1.-.65*d/RADIUS),global_position,Vector3.UP,{"kind":"mortar","ap":piercing})
		if record: flights.erase(record)
		record={}
		if parts: preload("res://scripts/estate/blast.gd").burst(self,global_position,RADIUS)
		Bananas.splat(self,global_position,Vector3.UP)
		queue_free()

static func launch(piece,point:Vector3,by:Node,defender:bool,damage:float,limit:=RANGE,piercing:=false,battery:Dictionary={}) -> bool:
	var from:Vector3=piece.head.global_position+Vector3.UP*.9
	if piece.health<=0 or piece.rounds<COST or not eligible(from,point,limit): return false
	piece.rounds-=COST
	var shell=_spawn(piece.get_parent(),piece.get_rid(),from,point,by,defender,damage*5.,piercing,0.)
	if battery and piece.key is Vector3i:
		if not battery.has("counterfire"): battery.counterfire=[]
		shell.record={"origin":[from.x,from.y,from.z],"to":[point.x,point.y,point.z],"elapsed":0.,
			"mount":[piece.key.x,piece.key.y,piece.key.z],"guard":by.person.id if defender and by.get("person") else "",
			"defender":defender,"damage":shell.damage,"ap":piercing}
		shell.flights=battery.counterfire
		shell.flights.append(shell.record)
	return true

# The ammunition was already spent at launch. Resume the saved arc without
# consuming five more bananas, even if the emplacement was subsequently lost.
static func restore(main,battery:Dictionary):
	for rec in battery.get("counterfire",[]):
		var pos=rec.mount
		var piece=main.build_grid.furniture.get(Vector3i(pos[0],pos[1],pos[2]))
		var owner=main.town_world.bodies.get(rec.guard) if rec.defender else main.survivor
		var at=Vector3(rec.origin[0],rec.origin[1],rec.origin[2])
		var end=Vector3(rec.to[0],rec.to[1],rec.to[2])
		var shell=_spawn(main.build_grid,piece.get_rid() if piece else RID(),at,end,owner,rec.defender,rec.damage,rec.ap,rec.elapsed)
		shell.record=rec
		shell.flights=battery.counterfire

static func _spawn(grid,mount,from,point,by,defender,damage,piercing,elapsed):
	var shell:=Shell.new()
	shell.mesh=Bananas.banana()
	shell.start=from
	shell.end=point
	shell.mount=mount
	shell.source=by
	shell.defender=defender
	shell.piercing=piercing
	shell.damage=damage
	shell.duration=sqrt(8.*maxf(4.,from.distance_to(point)*.23)/32.)
	shell.elapsed=elapsed
	shell.top_level=true
	grid.add_child(shell)
	shell.add_to_group("defense_shells")
	shell.global_position=position_at(from,point,elapsed/shell.duration)
	shell.scale=Vector3.ONE*3.
	return shell
