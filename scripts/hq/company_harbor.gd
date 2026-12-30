extends SubViewportContainer
## One inspectable miniature estate, shared by the audience and survey views.
## No simulation runs here. A ship on an outbound voyage leaves an empty berth.
const Firms=preload("res://scripts/hq/rival_firms.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Hull=preload("res://scripts/world/village.gd")
var lens=Camera3D.new()
var port=SubViewport.new()
var shore=Node3D.new()
var ships=[]
const Face=preload("res://scripts/town/recruit_portrait.gd")
const Vehicle=preload("res://scripts/town/vehicle_art.gd")
var carts=[]
var crew=[]
var distance=105.
var center=Vector2(0,13)
var survey=false
var elapsed=0.
var number=0
var has_cargo=false
var backdrop=ShaderMaterial.new()
var era=0
var kit
var random=RandomNumberGenerator.new()

func ground(p):
	return Vector3(p.x,.95,p.y)

func height_at(_p):
	return .95

func site(kind,x,z):
	number+=1
	var item=kit.make({"kind":kind,"id":number,"x":x,"z":z,"hp":1,"progress":1.},self,era)
	shore.add_child(item)
	return item

func terrain(at,extent,surface):
	var m=StandardMaterial3D.new()
	m.albedo_texture=load("res://assets/textures/terrain/village_"+surface+".jpg")
	m.uv1_scale=Vector3(extent.x/6.,extent.z/6.,1.)
	var block=Art._box(shore,extent,"ffffff",at)
	block.material_override=m
	return block

func plant(kind,x,z,h):
	var tree=MeshInstance3D.new()
	tree.mesh=load("res://assets/models/nature/plants/"+kind+"_0.res")
	tree.material_override=preload("res://assets/models/village/foliage.tres")
	tree.scale=Vector3.ONE*h/maxf(1.,tree.mesh.get_aabb().size.y)
	tree.position=Vector3(x,.87,z)
	tree.rotation.y=random.randf_range(0,TAU)
	shore.add_child(tree)

func setup(g,index):
	var f=g.s.rivals[index]
	random.seed=hash([int(g.s.seed),index,"harbor"])
	era=g.economy.Market.era(maxi(1,g.s.week-1))
	kit=g.land.materials
	stretch=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	port.own_world_3d=true
	port.msaa_3d=Viewport.MSAA_2X
	port.handle_input_locally=false
	backdrop.shader=preload("res://scripts/hq/harbor_focus.gdshader")
	add_child(port)
	port.add_child(shore)
	port.add_child(lens)
	lens.environment=Environment.new()
	lens.environment.sky=g.env.sky
	lens.environment.background_mode=Environment.BG_SKY
	lens.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	lens.environment.ambient_light_color=Color("f7f1dd")
	lens.environment.fog_light_color=Color("99b9c8")
	lens.environment.fog_density=.0016
	lens.environment.ambient_light_energy=.48
	lens.environment.tonemap_mode=Environment.TONE_MAPPER_ACES
	lens.environment.tonemap_exposure=.82
	var sun=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-39,-38,0)
	sun.light_energy=1.24
	sun.light_color=Color("ffedcc")
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=165.
	shore.add_child(sun)
	var water=MeshInstance3D.new()
	water.mesh=PlaneMesh.new()
	water.mesh.size=Vector2(920,920)
	shore.add_child(water)
	var shader=ShaderMaterial.new()
	shader.shader=g.land.WaterShader
	shader.set_shader_parameter("noise_tex",load("res://assets/textures/terrain/village_height_b.jpg"))
	shader.set_shader_parameter("bed_rect",Vector4(350,350,1,1))
	water.material_override=shader
	terrain(Vector3(0,-.1,-93),Vector3(400,2,244),"grass")
	terrain(Vector3(0,-.3,30),Vector3(400,1.65,4),"earth")
	terrain(Vector3(0,.91,-3),Vector3(5,.04,59),"earth")
	var road=mini(136,73+ceili((f.staff+f.specials)/12.)*11)
	terrain(Vector3(0,.91,8),Vector3(road,.05,4),"earth")
	terrain(Vector3(0,.91,-14),Vector3(78,.045,3),"earth")
	for x in [-24,24]:terrain(Vector3(x,.91,-3),Vector3(2.5,.038,22),"earth")
	var hills=FastNoiseLite.new()
	hills.seed=random.randi()
	var ridge=g.land.detail.highlands(hills)
	ridge.scale=Vector3(.26,.37,.26)
	shore.add_child(ridge)
	for k in 105:
		var x=random.randf_range(-126,126)
		var z=random.randf_range(-95,-51)
		if absf(x)>70:z=random.randf_range(-76,25)
		plant(["ceiba","palm_0","ceiba","flametree","jacaranda"][k%5],x,z,random.randf_range(10,26))
	for side in [-1,1]:
		for k in 7:
			var x=[9,15,19,35,42,46,65][k]
			plant("palm_"+str(k%3),side*x,26,random.randf_range(6,13))
			plant("hibiscus",side*(x+1),26,2.2)
		plant("jacaranda" if index==2 else "flametree",side*9,1,10)
	for k in 118:
		var x=random.randf_range(-66,66)
		if absf(x)<6.:continue
		var z=random.randf_range(22,26) if k<55 else random.randf_range(-9,-6)
		if z>0 and absf(x-roundf(x/27.)*27.)<6.:continue
		if absf(x)>38 and k%5==1:plant("palm_1",x,z,10.)
		plant(["fern","bush","flowers","hibiscus"][k%4],x,z,random.randf_range(.45,1.8))
	site("office",0,-2)
	var store=site("warehouse",-16,17)
	for stack in store.get_node("Inventory").get_children():
		stack.visible=stack.get_index()*40<f.fruit
	has_cargo=Firms.active(f)>0
	site("packing",16,17)
	site(["tower","market","park"][index],-29,16)
	site("well",27,16)
	for k in mini(16,ceili((f.staff+f.specials)/6.)):
		var x=(16+(k/2)%5*11)*(1 if k%2 else -1)
		site("cottage",x,-2-9*(k/10))
	for k in f.plots:
		var x=(10+(k/2)%5*18)*(1 if k%2 else -1)
		site("farm",x,-25-16*(k/10))
	if f.specials:site("school",-52,-11)
	if f.specials>=3:site("lab",52,-11)
	for k in mini(4,f.partners):site("market",(-1 if k%2 else 1)*(41+12*(k/2)),17)
	var hulls=Firms.fleet(g.economy,f,era)
	for k in ceili(f.fleet/2.):
		var x=0 if not k else ceili(k/2.)*27*(-1 if k%2 else 1)
		site("dock",x,26)
		for side in [-1,1]:
			var slot=k*2+int(side==1)
			if slot>=hulls.size() or hulls[slot].load>0:continue
			var vessel=MeshInstance3D.new()
			var type=hulls[slot].kind
			vessel.mesh=Hull.mesh_of("boat_"+type)
			vessel.position=Vector3(x+side*7,0,44)
			vessel.scale=Vector3.ONE*minf(1.,22./vessel.mesh.get_aabb().size.z)
			shore.add_child(vessel)
			ships.append(vessel)
	# Show a sample of people at work. Exact population requires an informant.
	for j in mini(f.staff,6+era):
		var worker=f.roster[j]
		if j==0 or (j==1 and f.fleet>=4):
			var cart=Vehicle.new()
			shore.add_child(cart)
			cart.setup(["small","large","truck","truck"][era])
			cart.set_driver(Face.driver(worker))
			cart.operator.remove_from_group("cast_rigs")
			carts.append(cart)
			continue
		var actor=Art.person(Face.costume(worker),"")
		shore.add_child(actor)
		var rig=Face.Rig.new()
		shore.add_child(rig)
		rig.setup(actor)
		Face.Details.dress(actor,worker,rig)
		rig.remove_from_group("cast_rigs")
		rig.fabric.set_instance_shader_parameter("livery",Face.livery(worker))
		rig.look_at_point(Vector3(0,2,25),1e6)
		crew.append([actor,rig])
	frame_view(false)

func frame_view(wide):
	survey=wide
	material=null if wide else backdrop
	lens.fov=52. if wide else 38.
	lens.environment.fog_enabled=not wide
	if not wide:
		lens.position=Vector3(9,11,37)
		lens.look_at(Vector3(0,6,-2))
	else:pan(Vector2.ZERO)

func pan(motion):
	center=(center+motion).clamp(Vector2(-82,-48),Vector2(82,54))
	var focus=Vector3(center.x,0,center.y)
	lens.position=focus+Vector3(0,.81,.586)*distance
	lens.look_at(focus)

func _gui_input(event):
	if not survey:return
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		pan(-event.relative*distance/size.y)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(19,distance*.86)
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(145,distance*1.16)
	if event is InputEventMagnifyGesture:distance=clampf(distance/event.factor,19.,145.)

func _process(dt):
	elapsed+=dt
	if survey:
		var axis=Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
		pan(axis*dt*distance*.62)
	for j in carts.size():
		var cart=carts[j]
		var phase=elapsed*.135+j*PI
		cart.position=Vector3(cos(phase)*20,1.,8+sin(phase)*1.38)
		cart.rotation.y=atan2(-20*sin(phase),1.38*cos(phase))
		cart.animate(dt,2.7,1. if has_cargo and sin(phase)>0 else 0.)
	for k in crew.size():
		var actor=crew[k][0]
		var t=elapsed*.17+1.5*k
		var direction=Vector3(-sin(t),0,cos(t)*.09) if k<4 else Vector3(cos(t)*.12,0,-sin(t))
		actor.position=Vector3(12*cos(t)+(-15 if k%2 else 15),1.,(5.6 if k<2 else 10.4)+sin(t)) if k<4 else Vector3(1.65*sin(t),1.,-19.+13*cos(t))
		actor.rotation.y=atan2(direction.x,direction.z)
		crew[k][1].update({"velocity":direction*2.04},minf(.08,dt))
	for k in ships.size():
		ships[k].position.y=.10*sin(1.5*elapsed+k)
		ships[k].rotation.z=.024*cos(elapsed*1.4+k)
