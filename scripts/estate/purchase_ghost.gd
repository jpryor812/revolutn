extends Node3D
## A preview only. The freight yard, port and plantation still own each purchase.
const Art=preload("res://scripts/town/town_art.gd")
const Ships=preload("res://scripts/world/industrial_ships.gd")
const Vehicle=preload("res://scripts/town/vehicle_art.gd")
const VL=preload("res://scripts/world/village_layout.gd")
var key=""
var plot=-1
var slot=Vector2.INF
var empty=[]
var next_probe=0
var tint=StandardMaterial3D.new()

func configure(option,t):
	key=option.key
	tint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	if option.art=="vehicle":
		var model=Vehicle.new()
		add_child(model)
		model.setup(key)
		model.animate(0.,0.,0.)
	elif option.art=="boat":
		var hull=MeshInstance3D.new()
		hull.mesh=Ships.model(key)
		hull.scale=Vector3.ONE*5./Ships.DIMENSIONS[key].z
		add_child(hull)
	else:
		for part in Art.mound_parts()+Art.plant_parts(0):
			var leaf=MeshInstance3D.new()
			leaf.mesh=part[0]
			leaf.transform=part[1]
			add_child(leaf)
	for node in find_children("*","GeometryInstance3D",true,false):
		node.material_override=tint
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reset(t)

func reset(t):
	next_probe=0
	slot=Vector2.INF
	if key=="tree":
		plot=t.next_free_plot()
		empty=t.plots.filter(func(q):return t.available(q.i))

func aim(office,option):
	var cam=office.player.player_camera
	var terrain=office.main.world.terrain
	var direction=-cam.global_basis.z
	var cursor=cam.global_position+direction*8.
	if direction.y<-.05:
		var ground=terrain.ground_height(cursor.x,cursor.z)
		cursor=cam.global_position+direction*clampf((ground-cam.global_position.y)/direction.y,2.,18.)
	var point=VL.RL.to_local(cursor.x,cursor.z)
	var preview=true
	var title="Buy "+option.title+"   ·   "+("Port" if option.art=="boat" else "Freight yard")
	if key=="tree":
		var distance=10.
		plot=office.town.next_free_plot() if plot<0 else plot
		for q in empty:
			var d=point.distance_squared_to(q.pos)
			if d<distance:
				distance=d
				plot=q.i
		if plot>=0:
			global_position=VL.at(office.town.plots[plot].pos,terrain.ground_height)
			preview=distance>=10.
			title="Plant in plot %d   ·   Blooms tomorrow"%(plot+1)
	elif key=="small":
		if Time.get_ticks_msec()>=next_probe:
			next_probe=Time.get_ticks_msec()+100
			var near=point.distance_to(VL.STOREHOUSE)<13.
			slot=office.main.town_world.traffic.yard_slot([],point if near else Vector2.INF)
		if slot.is_finite():
			global_position=VL.at(slot,terrain.ground_height)+Vector3.UP*.025
			preview=point.distance_to(slot)>4.
			rotation.y=-PI*.5
			if not preview: title="Place donkey cart in yard"
	# Remote berths and assigned plots get a scale model at the crosshair.
	# Only real building pieces can be placed on arbitrary construction sites.
	if preview:
		global_position=cam.global_position+direction*5.-cam.global_basis.y*.5
		rotation.y=cam.global_rotation.y-PI*.34+office.build.rotation_steps*PI*.5
		scale=Vector3.ONE*(1. if key=="tree" else .52)
	else:
		scale=Vector3.ONE
		if key=="tree": rotation.y=plot*2.399
	tint.albedo_color=Color(1.,.3,.25,.5) if option.problem else Color(.35,1.,.5,.5)
	return option.problem if option.problem else "LMB "+title
