extends Node3D
## Presentation layer. Stock counts, capacity and electricity come from the town.
const W=preload("res://scripts/build/workshop_art.gd")
const Bake=preload("res://scripts/build/component_mesh.gd")
var world
var bays:Array[Transform3D]=[]
var motors=[]
var rotors={}
var last_drivers={}
var countdown=0.
var shelf

func setup(w):
	world=w
	# In Village Defense the entire loading area starts empty. Only paid
	# buildings provide display bays, and only their doors accept stock.
	if w.main.standalone:
		w.main.build_grid.shelter_changed.connect(refresh,CONNECT_DEFERRED)
		return
	var frame=Node3D.new()
	for side in [-1,1]:
		for z in [-.57,.57]:
			W.plank(frame,1.23*side,1.,z,.095,2.,.096,W.GREEN)
			W.plank(frame,1.23*side,.14,z,.12,.27,.12,W.BRASS)
		W.bar(frame,[1.23*side,.12,-.56],[1.23*side,1.95,.56],.065,W.STEEL)
	for level in 4:
		var y=.13+.57*level
		for j in 5:W.plank(frame,0,y,(j-2)*.242,2.44,.064,.229,W.OAK)
		for z in [-.61,.61]:
			W.plank(frame,0,y,z,2.56,.093,.054,W.GREEN)
			for x in [-1.12,0.,1.12]:
				W.plank(frame,x,y,z*1.06,.14,.064,.024,W.BRASS)
	shelf=MeshInstance3D.new()
	shelf.mesh=Bake.bake(frame.get_children())
	frame.free()
	add_child(shelf)
	shelf.visibility_range_end=100
	shelf.position=w._store_at()

func display_slots()->int:
	return bays.size()+(24 if shelf else 0)

func stow(i:int)->Transform3D:
	if i<bays.size():return bays[i]
	var k=i-bays.size()
	return Transform3D(Basis(),shelf.position+Vector3((k%3-1)*.755,.188+.57*floori(k/6.),(.5-k%6/3)*.52))

func fan(obj,pt,radius,powered):
	var name="CoolingWheel"+("L" if pt.x<0 else "R")
	var unit=obj.get_node_or_null(name)
	if not unit:
		if not rotors.has(radius):
			var shape=Node3D.new()
			for j in 6:
				var a=TAU*j/6.
				W.plank(shape,.52*radius*cos(a),.52*radius*sin(a),0,radius*.64,.27*radius,.05,W.STEEL,a+.24)
			W.pipe(shape,0,0,.038,radius*.21,.12,W.BRASS,1)
			rotors[radius]=Bake.bake(shape.get_children())
			shape.free()
		unit=MeshInstance3D.new()
		unit.name=name
		unit.position=pt
		unit.mesh=rotors[radius]
		unit.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		unit.visibility_range_end=65
		obj.add_child(unit)
	if powered:motors.append(unit)

func refresh():
	var c=world.main.campaign.community
	bays.clear()
	motors.clear()
	for id in ["warehouse","rack","extension","depot","ice_hold","vents","industrial","icehouse"]:
		for obj in c.structures.get(id,[]):
			if not is_instance_valid(obj) or not obj.visible:continue
			match id:
				"industrial":
					for side in [-1.,1.]:fan(obj,Vector3(.413*side,.55,.856),.292,c.live.has(obj))
				"icehouse":fan(obj,Vector3(0,1.01,.896),.25,c.live.has(obj))
				"ice_hold":fan(obj,Vector3(0,1.,.836),.52,true)
				"vents":fan(obj,Vector3(0,1.06,.946),.49,true)
				_:
					var rack=id=="rack"
					for j in (12 if rack or id=="depot" else 8):
						if bays.size()>=40:break
						var off=Vector3((j%2-.5)*.77,(.302 if rack else .223)+(.60 if rack else .47)*floori(j/4.),(.5-j%4/2)*.68)
						bays.append(obj.global_transform*Transform3D(Basis(),off))

func _process(dt):
	if not world.live:return
	countdown-=dt
	if countdown<=0:
		countdown=.35
		refresh()
		var drivers=world.town.civic.get("drivers",{})
		if drivers!=last_drivers:
			for id in world.bodies:
				if drivers.has(id)!=last_drivers.has(id):world.sync_presence(world.bodies[id])
			last_drivers=drivers.duplicate()
	var cam=get_viewport().get_camera_3d()
	if not cam:return
	for rotor in motors:
		if is_instance_valid(rotor) and cam.global_position.distance_squared_to(rotor.global_position)<55.*55.:
			rotor.rotation.z-=dt*5.
