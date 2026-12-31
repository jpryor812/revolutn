extends SubViewportContainer
## A private 3D viewport for either the leader or their estate. No campaign
## actors, collisions, time, or economic rules run in this world.
const Rig=preload("res://scripts/anim/frontier_rig.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Village=preload("res://scripts/world/village.gd")
const Trade=preload("res://scripts/town/company_trade.gd")
static var meshes={}
var lens=Camera3D.new()
var scene=SubViewport.new()
var rig
var center=Vector2.ZERO
var zoom=1.
var pan_limit=30.
var pointer=false
var leader=0

static func berths(t,i):
	var f=t.firms[i]
	var result=[]
	for k in f.fleet.size():
		result.append("" if f.back[k]>t.trade.now() else f.fleet[k])
	return result

func initialize(i,portrait):
	leader=i
	stretch=true
	mouse_filter=Control.MOUSE_FILTER_IGNORE if portrait else Control.MOUSE_FILTER_STOP
	custom_minimum_size=Vector2(148,154) if portrait else Vector2(420,284)
	if not portrait:size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scene.size=Vector2i(custom_minimum_size)
	scene.own_world_3d=true
	scene.handle_input_locally=false
	scene.msaa_3d=Viewport.MSAA_2X
	scene.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE if portrait else SubViewport.UPDATE_ONCE
	add_child(scene)
	scene.add_child(lens)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.environment=Environment.new()
	lens.environment.background_mode=Environment.BG_COLOR
	lens.environment.background_color=Color("184339").lerp(Color(Trade.FLAGS[i]),.45) if portrait else Color("86bdbf")
	lens.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	lens.environment.ambient_light_color=Color("d8e2fb")
	lens.environment.ambient_light_energy=.58
	var sun=DirectionalLight3D.new()
	scene.add_child(sun)
	sun.rotation_degrees=Vector3(-42,-32,0)
	sun.light_energy=1.45
	sun.light_color=Color("ffedcc")
	sun.shadow_enabled=not portrait

func portrait(i):
	initialize(i,true)
	# Setup needs a live viewport so the eyes can be framed in world space.
	ready.connect(_seat)

func _seat():
	if DisplayServer.get_name()=="headless":return
	var actor=Art.person(["","villager_a","villager_b","villager_d"][leader],"")
	actor.rotation.y=.22 if leader!=2 else -.22
	scene.add_child(actor)
	rig=Rig.new()
	scene.add_child(rig)
	rig.setup(actor)
	rig.remove_from_group("cast_rigs")
	rig.fabric.set_instance_shader_parameter("day",.83)
	var eye=rig.head_position()
	lens.size=1.12
	lens.position=Vector3(eye.x,eye.y-.235,3)
	rig.look_at_point(Vector3(.3,eye.y,4.),100000.)

func _process(delta):
	if rig and is_visible_in_tree():rig.update({},minf(delta,.06))

func model(kind,at,width=0.):
	if not meshes.has(kind):meshes[kind]=Village.mesh_of(kind)
	var item=MeshInstance3D.new()
	item.mesh=meshes[kind]
	scene.add_child(item)
	item.position=at
	if width>0.:
		var extent=item.mesh.get_aabb().size
		item.scale=Vector3.ONE*width/maxf(extent.x,extent.z)
	return item

func harbor(t,i):
	initialize(i,false)
	tooltip_text="Drag to pan • scroll to zoom • an empty berth means the ship is away."
	if DisplayServer.get_name()=="headless":return
	var f=t.firms[i]
	var quay=Node3D.new()
	scene.add_child(quay)
	Art._box(quay,Vector3(400,.4,400),"278f9e",Vector3(0,-.3,0))
	Art._box(quay,Vector3(300,1.5,145),"dda852",Vector3(0,.1,-72))
	Art._box(quay,Vector3(300,1,145),"7ba145",Vector3(0,.48,-74))
	Art._box(quay,Vector3(135,.05,2.4),"e3c18a",Vector3(0,1,-4))
	Art._box(quay,Vector3(3,.05,28),"dfc38b",Vector3(0,1,-14))
	var berths_today=berths(t,i)
	var count=berths_today.size()
	for j in count:
		var x=(j-(count-1)*.5)*12.
		Art._box(quay,Vector3(1.6,.6,14),"ae7645",Vector3(x-5,.52,6))
		for k in 4:
			Art._tube(quay,.2,.2,1.8,"7e4826",Vector3(x-5,.44,1+3.8*k))
		if berths_today[j]!="":model("boat_"+berths_today[j],Vector3(x,.1,8),10.).rotation.y=PI*.5
	# Cottages represent neighborhoods rather than individual employee counts.
	var homes=clampi(2+f.roster.size()/10,3,10)
	for j in homes:
		var x=(1 if j%2 else -1)*(5.+(j/2)*8.5)
		var house=model("hut_a" if j%2 else "hut_b",Vector3(x,1,-10),7.)
		house.set_instance_shader_parameter("tint",Color(Trade.FLAGS[i]))
	for j in mini(20,f.grove):
		var x=(j%10-4.5)*8.
		var z=-20.-(j/10)*7.
		Art._box(quay,Vector3(7.5,.12,6.6),"926542",Vector3(x,1,z))
		for k in 4:model("banana_plant_2",Vector3(x+3*(k%2)-1.5,1.2,z+3*(k/2)-1.5),3.5)
	for j in 16:
		var x=(j-7.5)*7.
		model("banana_plant_3",Vector3(x,1,-34.+(j%3)),7.)
	zoom=maxf(31.,7.*count)
	pan_limit=54.
	_position_camera()
	resized.connect(_position_camera)

func _position_camera():
	lens.size=zoom
	var target=Vector3(center.x,0,center.y-4.)
	lens.position=target+Vector3(0,68,65)
	lens.rotation_degrees=Vector3(-46.3,0,0)
	scene.render_target_update_mode=SubViewport.UPDATE_ONCE

func _gui_input(event):
	if mouse_filter==Control.MOUSE_FILTER_IGNORE:return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:pointer=event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(.84 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.18),9.,85.)
			_position_camera()
	elif event is InputEventMouseMotion and pointer:
		center-=event.relative*(zoom/maxf(size.y,1.))
		center=center.clamp(Vector2(-pan_limit,-35),Vector2(pan_limit,21))
		_position_camera()
	accept_event()
