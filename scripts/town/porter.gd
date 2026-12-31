extends Node3D
## Freight has already credited the inventory. A single dockhand illustrates
## each nearby delivery, coalescing large convoys into a few carrying trips.
const Art=preload("res://scripts/town/town_art.gd")
const Rig=preload("res://scripts/anim/frontier_rig.gd")
const Model=preload("res://scripts/town/vehicle_art.gd")
const Paths=preload("res://scripts/town/freight_paths.gd")
const VL=preload("res://scripts/world/village_layout.gd")
const SPEED=1.75
const REACH=.85
var w
var rig
var parcel:MeshInstance3D
var last:={}
var pending:=0
var poll:=0.
var route:=PackedVector2Array()
var step:=0
var outbound:=true
var handoff:=0.
var here:Vector2
var facing:=PI*.5
var work = preload("res://scripts/town/work_motion.gd").new()
var pose_dt := 0.
var last_frame := -1
var far := false

func setup(world):
	name="ReceivingClerk"
	w=world
	hide()
	_read(false)

func _read(nearby:bool):
	var routes=w.town.civic.get("routes",{})
	for key in routes:
		var count=int(routes[key].get("delivered",0))
		if nearby and not (w.town.civic.has("estate") and w.town.Freight.domestic(routes[key])):
			pending=mini(3,pending+maxi(0,count-int(last.get(key,0))))
		last[key]=count
	for key in last.keys():
		if not routes.has(key): last.erase(key)

func _dress():
	var actor=Art.person("villager_b","d98136")
	add_child(actor)
	rig=Rig.new()
	add_child(rig)
	rig.setup(actor)
	var tool=Model.new()
	var sample=tool.unit("crate",tool.produce)
	parcel=MeshInstance3D.new()
	parcel.mesh=sample.mesh
	parcel.scale=Vector3.ONE*.72
	add_child(parcel)
	tool.free()

func _start():
	if w.main.standalone and not w.town.storage_sites: return false
	var store=w._store_at()
	# The apron begins beyond the end of a full wagon and its buffers.
	var start=Paths.YARD-VL.RL.CENTER+Vector2(3.8,0)
	# Load through the open front, not through the steel side brace.
	var finish=VL.RL.to_local(store.x,store.z)
	if not w.main.standalone: finish-=Vector2(.755,1.04)
	var a=Vector2(w.nav._open_near(start))
	var b=Vector2(w.nav._open_near(finish))
	if a.distance_to(start)>2 or b.distance_to(finish)>2: return false
	if w.nav.is_open(finish): b=finish
	var next=w.nav.path(a,b)
	if next.is_empty() or next[-1]!=b: return false
	var previous=a
	for p in next:
		if not w.nav._clear(previous,p): return false
		previous=p
	route=PackedVector2Array([a])
	route.append_array(next)
	here=a
	step=0
	outbound=true
	handoff=REACH
	pending-=1
	if not rig: _dress()
	work.clear()
	rotation.y=-PI*.5
	global_position=w._on_ground(here)
	show()
	return true

func _physics_process(dt):
	if not w or not w.live: return
	poll-=dt
	if poll<=0.:
		poll=.35
		var camera=get_viewport().get_camera_3d()
		var near=camera and camera.global_position.distance_squared_to(Vector3(Paths.YARD.x,1,Paths.YARD.y))<75.*75.
		far=near and camera.global_position.distance_squared_to(Vector3(Paths.YARD.x,1,Paths.YARD.y))>24.*24.
		_read(near)
		if not near:
			pending=0
			route.clear()
			hide()
			return
		if pending and not route and w.nav.ready_to_use():
			if not _start(): pending=0
	if not visible: return
	var velocity=Vector3.ZERO
	var action="carry" if outbound and route else ""
	var phase=0.
	if handoff>0:
		handoff=maxf(0.,handoff-dt)
		phase=1.-handoff/REACH
		var pickup=step==0
		action="collect" if pickup else "deliver"
		facing=-PI*.5 if pickup else 0.
		if pickup and phase>.78:
			# Turn in place once the load clears the knees, before walking.
			var way=here.direction_to(route[1])
			facing=lerp_angle(facing,atan2(way.x,way.y),smoothstep(.78,1.,phase))
		if handoff<=0.:
			if not pickup: outbound=false
			step+=1 if pickup else -1
	elif route:
		var next=here.move_toward(route[step],SPEED*dt)
		var dir=here.direction_to(route[step])
		velocity=Vector3(dir.x,0,dir.y)*SPEED
		facing=atan2(dir.x,dir.y)
		if outbound and step==route.size()-1:
			facing=lerp_angle(facing,0.,1.-smoothstep(.0,.45,next.distance_to(route[step])))
		here=next
		if here==route[step]:
			if step==0: route.clear()
			elif step==route.size()-1: handoff=REACH
			else: step+=1 if outbound else -1
	else:
		if poll<.34: return
		dt=.35
		facing=-PI*.5
	rotation.y=lerp_angle(rotation.y,facing,1.-exp(-10.*dt))
	pose_dt+=dt
	var frame=Engine.get_process_frames()
	if frame==last_frame or (far and pose_dt<.065): return
	last_frame=frame
	if velocity!=Vector3.ZERO: global_position=w._on_ground(here)
	work.prepare(action,phase,pose_dt,true)
	rig.update({"velocity":velocity,"crouch":work.crouch,"work_pose":work,
		"aim_point":global_position+global_basis.z*24.+Vector3.UP*1.4},pose_dt)
	pose_dt=0.
	parcel.visible=action in ["collect","carry","deliver"]
	if parcel.visible:
		parcel.transform=work.box.scaled_local(Vector3.ONE*.72)
		# The crate stays on the apron until the palms actually close.
		if action=="collect" and phase<.42: parcel.position=Vector3(0.,0.,.46)
		# Guide it over the front lip, then let it slide home as the fingers open.
		if action=="deliver": parcel.position.z+=.22*smoothstep(.65,.96,phase)
