extends RefCounted
## Scenery shared by the away missions. Keep the playable rectangle flat.
const Detail=preload("res://scripts/hq/land_detail.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Coast=preload("res://scripts/town/coastal_art.gd")
const Houses=preload("res://scripts/hq/land_houses.gd")
const Bake=preload("res://scripts/build/component_mesh.gd")
const FLOOR=preload("res://scripts/hq/encounter_ground.gdshader")
const WATER=preload("res://scripts/hq/land_water.gdshader")
const COLORS={"fish":"219ca6","farm":"efa032","mine":"bc5b3f","timber":"348464","military":"44588d","stone":"906eb9"}
const CREAM="ffe7b4"
const GOLD="ebb344"
const RED="a33231"
const OAK="75402c"
const BLUE="173e4a"
var host
var kit=Houses.new()
var parts=Node3D.new()
var batches={}
var rng=RandomNumberGenerator.new()
var district
var dye

func _init(site,area):
	host=site
	district=area if area in COLORS else "farm"
	dye=COLORS[district]
	rng.seed=3581+district.hash()
	kit.load_kit()

func box(at,size,color):
	return Art._box(parts,size,color,at)

func prop(id,at,size=1.,yaw=0.):
	return kit.prop(host,id,at,size,yaw)

func flora(id,p,scale_factor=1.):
	if not batches.has(id):batches[id]=[]
	var basis=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*scale_factor)
	batches[id].append(Transform3D(basis,p-Vector3.UP*.035))

func finish():
	var detail=MeshInstance3D.new()
	detail.mesh=Bake.bake(parts.get_children())
	parts.free()
	host.add_child(detail)
	for id in batches:
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=load("res://assets/models/nature/plants/"+id+".res")
		mm.instance_count=batches[id].size()
		for i in mm.instance_count:mm.set_instance_transform(i,batches[id][i])
		var stand=MultiMeshInstance3D.new()
		stand.multimesh=mm
		stand.material_override=preload("res://assets/models/village/foliage.tres")
		if mm.mesh.get_aabb().size.y<2.:stand.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(stand)

func plane(width,length,at,shader,yaw=0.):
	var floor_mesh=MeshInstance3D.new()
	floor_mesh.mesh=PlaneMesh.new()
	floor_mesh.mesh.size=Vector2(width,length)
	floor_mesh.position=at
	floor_mesh.rotation.y=yaw
	var mat=ShaderMaterial.new()
	mat.shader=shader
	mat.set_shader_parameter("noise_tex",preload("res://assets/textures/terrain/village_height_b.jpg"))
	floor_mesh.material_override=mat
	floor_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(floor_mesh)
	return mat

func landscape():
	var coast=host.kind=="village" and district=="fish"
	var mat=plane(510,510,Vector3(0,-.012,198 if coast else 0),FLOOR)
	mat.set_shader_parameter("palace",host.kind=="palace")
	mat.set_shader_parameter("convoy",host.kind=="cart")
	mat.set_shader_parameter("soil",Color({"mine":"ffb397","stone":"d2d2da","timber":"dbbf9b"}.get(district,"ffffff")))
	for id in ["grass","earth","sett"]:
		var texture="sand" if coast and id=="earth" else id
		mat.set_shader_parameter(id,load("res://assets/textures/terrain/village_"+texture+".jpg"))
	if coast:
		# The sea shader runs south from local z=80. Turn it to face
		# the village's north beach, with a shallow shelf for the breaking waves.
		var sea=plane(800,800,Vector3(0,-.32,23),WATER,PI)
		var shelf=Image.create_empty(1,32,false,Image.FORMAT_RF)
		for y in 32:shelf.set_pixel(0,y,Color(-clampf((y-9.5)*.18,0.,2.),0.,0.))
		sea.set_shader_parameter("bed",ImageTexture.create_from_image(shelf))
		sea.set_shader_parameter("bed_rect",Vector4(-400,70,800,32))
		for side in [-1,1]:
			var ship=MeshInstance3D.new()
			ship.mesh=preload("res://scripts/world/village.gd").mesh_of("boat_schooner" if side<0 else "boat_coaster")
			host.add_child(ship)
			ship.position=Vector3(side*48,-.32,-146+side*19)
			ship.rotation.y=1.13*side
			ship.scale*=.73
		var pier=load(Art.VILLAGE+"pier.glb").instantiate()
		host.add_child(pier)
		pier.position=Vector3(-5,-.5,-55)
		pier.rotation.y=PI
	# Wrap the estate's folded mountain mesh around the arena. Leave the
	# fishing district's northern view open for the boats.
	var noise=FastNoiseLite.new()
	noise.seed=rng.randi()%10000
	noise.frequency=.024
	var ridge=Detail.new(Vector2.ZERO,1).highlands(noise)
	ridge.scale=Vector3(.18,.32 if district in ["mine","stone"] else .235,.18)
	ridge.rotation.y=PI
	ridge.material_override.disable_fog=false
	ridge.material_override.albedo_color=Color("bee2ff")
	host.add_child(ridge)
	if not coast:
		var north=ridge.duplicate()
		north.rotation.y=0
		host.add_child(north)
	for i in 165:
		var a=rng.randf()*TAU
		var d=Vector3(sin(a),0,cos(a))
		var p=d*rng.randf_range(62.,90.)/maxf(absf(d.x),absf(d.z))
		if coast and p.z< -53:continue
		flora(["mango_1","ceiba_1","raintree_1","palm_1_1","flametree_1"][i%5],p,rng.randf_range(.78,1.64))
	for side in [-1,1]:
		for i in 155:
			var x=rng.randf_range(8.2 if host.kind=="palace" else 5.6,54.)
			var z=rng.randf_range(-50.,51.)
			if absf(z+4.)<3.7 or (host.kind=="palace" and z< -27. and x<29.):continue
			flora("grass_1" if i%4 else "flowers_0",Vector3(side*x,0,z),rng.randf_range(.5,1.1))

func village():
	var trades={"fish":["fish_rack","net_rack"],"timber":["firewood","tool_shed"],"farm":["bed_maize","bed_beans"],
		"military":["sentry_box","crate_stack_a"],"mine":["trolley","tool_shed"],"stone":["cart","trolley"]}
	for side in [-1,1]:
		for i in 4:
			var p=Vector3(side*17,0,-26+i*14)
			var front=p-Vector3(side*3.35,0,0)
			flora("palm_0_0" if i%2 else "jacaranda_0",p+Vector3(side*3.25,0,-2.85),.86)
			prop("pot",front+Vector3(0,0,-2.45),.9)
			prop(trades[district][i%2],front+Vector3(0,0,2.27),.75,-side*1.25)
			for j in 4:flora("hibiscus_0",p+Vector3(j*1.35-2,0,3.37),.74)
		if district=="mine":
			var winch=Vector3(side*14,0,-59)
			for dx in [-1,1]:
				Coast.beam(parts,winch+Vector3(dx*4.,0,0),winch+Vector3(dx*2.,13,0),.54,OAK)
				Coast.beam(parts,winch+Vector3(dx*4.,0,0),winch+Vector3(-dx*2.7,8,0),.28,OAK)
				Coast.beam(parts,winch+Vector3(dx*3.,0,-8),winch+Vector3(dx*2.,13,0),.46,OAK)
			for y in [5,9,13]:box(winch+Vector3.UP*y,Vector3(7,.45,.65),OAK)
			Coast.ring(parts,winch+Vector3(0,12,.42),2.,BLUE)
			Coast.rope(parts,winch+Vector3(0,14,.42),winch+Vector3(side*21.,1,.42),.83)
			prop("tool_shed",winch+Vector3(0,0,2),2.)
		elif district=="stone":
			for i in 5:
				for j in 5-i:
					box(Vector3(side*(12+4*j+2*i),1.+2*i,-58),Vector3(3.94,1.96,4),["c9ab8b","dbbf9a","b19f92"][(i+j)%3])
		elif district!="fish":
			var landmark={"military":"lookout","farm":"chapel","timber":"tool_shed"}[district]
			prop(landmark,Vector3(side*15,0,-63),1.1 if landmark=="chapel" else 2.8)
	# Pennants attach to the existing porches, clear of the chair's prompt.
	for z in [16,-12,-26]:
		for side in [-1,1]:
			box(Vector3(side*13.7,2.82,z),Vector3(.16,5.65,.16),OAK)
			prop("paper_lantern",Vector3(side*13.7,5.77,z),1.65)
		var last=Vector3(-13.7,5.4,z)
		for i in 22:
			var t=(i+1)/22.
			var next=Vector3(-13.7+t*27.4,5.4-.86*sin(t*PI),z)
			Coast.beam(parts,last,next,.047,OAK)
			var center=(last+next)*.5
			Art._tube(parts,.02,.47,.71,[dye,CREAM,RED,GOLD][i%4],center-Vector3.UP*.35,Vector3(0,PI/4.,0),4).scale.z=.085
			last=next
	prop("round_mat",Vector3(0,.008,-8),1.45)

func flag(at,size):
	Art._tube(parts,.095,.065,5.*size,OAK,at+Vector3.UP*2.5*size)
	var cloth=Coast.ensign(host,false)
	cloth.position=at+Vector3(1.48,4.1,0)*size
	cloth.scale*=size

func convoy():
	prop("donkey",Vector3(0,0,-20.85))
	for side in [-1,1]:
		prop("lookout",Vector3(side*14,0,-63),2.2)
		prop("gatepost_l" if side<0 else "gatepost_r",Vector3(side*6,0,-55),1.55)
		flag(Vector3(side*6,6.9,-55),1.25)
		for i in 5:
			prop("crate_stack_a",Vector3(side*(23+i*3),0,-56),1.4)
			flora("palm_1_0",Vector3(side*(23+i*4),0,-59),1.5)
		# A telegraph line running along the depot perimeter.
		for i in 8:
			var p=Vector3(side*58,0,-56+i*16)
			box(p+Vector3.UP*4,Vector3(.24,8,.24),OAK)
			box(p+Vector3.UP*7.6,Vector3(2.5,.18,.18),OAK)
			if i>0:Coast.rope(parts,p+Vector3.UP*7.7,p+Vector3(0,7.7,-16),1.1)
	box(Vector3(0,7.2,-55),Vector3(13,.93,.43),RED)
	for i in 12:box(Vector3(i-5.5,7.2,-54.76),Vector3(.44,.96,.06),CREAM).rotation.z=-.35

func cover(p,index):
	var palace=host.kind=="palace"
	var side=signf(p.x)
	for j in 3:
		var paint=["b98b54","98633f","cb9958"][j] if not palace else ["c78c64","efcc94",CREAM][j]
		box(p+Vector3.UP*(.17+j*.33),Vector3(4.,.31,.65),paint)
	for dx in [-1.66,1.66]:
		box(p+Vector3(dx,.54,0),Vector3(.25,1.08,.71),GOLD if palace else OAK)
		box(p+Vector3(dx,1.12,0),Vector3(.29,.09,.76),CREAM if palace else BLUE)
	var end=p+Vector3(side*1.67,1.17,0)
	if host.kind=="cart":
		if index==0:flag(end,.89)
		elif index==1:prop("crate_stack_b",p+Vector3.UP,.72)
		else:prop("coffee_sacks",p+Vector3.UP,.74)
	elif palace:
		prop("urn",end,.78)
	else:
		prop("lamp",end,.85,-side*PI/2.)
	for i in 5:
		flora("croton_0" if i%2 else "fern_0",p+Vector3(-1.65+i*.8,0,.43),.46)

func palace():
	box(Vector3(0,6,-56),Vector3(52,12,16),"d28d5c")
	box(Vector3(0,12,-55),Vector3(40,1,23),RED)
	box(Vector3(0,11.4,-55),Vector3(39,.45,22.6),CREAM)
	box(Vector3(0,4,-47),Vector3(6,8,2),OAK)
	for x in [-1.44,1.44]:
		for y in [2.55,5.86]:
			box(Vector3(x,y,-45.94),Vector3(2.46,2.95,.15),"583227")
			box(Vector3(x,y,-45.82),Vector3(2.14,2.64,.14),OAK)
		box(Vector3(signf(x)*.36,3,-45.66),Vector3(.19,1.23,.19),GOLD)
	for x in [-14,-10,-6,6,10,14]:
		for y in [3.1,7.7]:
			box(Vector3(x,y,-47.89),Vector3(2.32,3.2,.24),CREAM)
			box(Vector3(x,y,-47.72),Vector3(1.93,2.85,.15),BLUE)
			box(Vector3(x,y,-47.62),Vector3(.11,2.86,.13),GOLD)
	for i in 4:
		box(Vector3(0,i*.25,-42-i),Vector3(32,.45,2),"ebc289")
		box(Vector3(0,i*.25+.23,-42-i),Vector3(5,.026,2),RED)
	for x in [-16,-12,-8,-4,4,8,12,16]:
		Art._tube(parts,.72,.56,10.5,CREAM,Vector3(x,6,-45))
		for y in [1.,10.88]:box(Vector3(x,y,-45),Vector3(1.78,.66,1.78),GOLD)
	for side in [-1,1]:
		var x=side*23.
		box(Vector3(x,9,-54),Vector3(10,18,18),"ce7853")
		for y in [1,6,11,17]:
			box(Vector3(x,y,-54),Vector3(10.66,.44,18.58),CREAM)
		for y in [2,7,12]:
			for j in [-2,2]:
				var p=Vector3(x+j,y,-44.87)
				for k in 2:
					var tint=CREAM if k==0 else BLUE
					var base=p+Vector3(0,0,k*.15)
					box(base+Vector3.UP*1.2,Vector3(2.66-k*.4,2.4,.16),tint)
					Art._tube(parts,1.33-k*.2,1.33-k*.2,.16,tint,base+Vector3.UP*2.4,Vector3(PI*.5,0,0),16)
				box(p+Vector3(0,1.7,.3),Vector3(.11,3.46,.12),GOLD)
				box(p+Vector3(0,2.36,.3),Vector3(2.4,.11,.12),GOLD)
				box(p+Vector3(0,0,.3),Vector3(3,.32,.74),CREAM)
		box(Vector3(x,18.2,-54),Vector3(11,.6,19),RED)
		Art._tube(parts,7.75,3.42,3.2,RED,Vector3(x,20,-53),Vector3(0,PI*.25,0),4)
		flag(Vector3(x,21.4,-53),1.28)
		for dx in [-7,7]:
			var pillar=Vector3(side*38+dx,0,-55)
			box(pillar+Vector3.UP*3.87,Vector3(2.12,7.8,2.65),"db8a5e")
			for y in [.45,7.8]:box(pillar+Vector3.UP*y,Vector3(2.55,.9,3),CREAM)
			Art._tube(parts,1.79,.21,1.48,RED,pillar+Vector3.UP*8.97,Vector3(0,PI*.25,0),4)
			flag(pillar+Vector3.UP*9.6,.86)
		box(Vector3(side*38,7,-55),Vector3(14,1.37,2.18),CREAM)
		box(Vector3(side*38,7.77,-55),Vector3(14,.28,2.22),GOLD)
		prop("sentry_box",Vector3(side*44,0,-53.5),1.4)
		for j in 4:
			flora("palm_1_0",Vector3(side*(18.8+j*2.8),0,-44.4),.86)
		for j in 6:
			flora("bougain_0",Vector3(side*(17.5+j*1.8),0,-44.15),1.1)
	Art._tube(parts,8.,8.,4.,CREAM,Vector3(0,14,-54),Vector3.ZERO,24)
	Art._tube(parts,8.45,8.45,.85,GOLD,Vector3(0,16,-54),Vector3.ZERO,24)
	var dome=SphereMesh.new()
	dome.radius=7.76
	dome.height=13.
	Art._part(parts,dome,"30938c",Vector3(0,16,-54))
	Art._tube(parts,1.55,.08,4.,GOLD,Vector3(0,24,-54))
	box(Vector3(0,10,-44.38),Vector3(17,2.3,.65),BLUE)
	for y in [8.9,11.1]:box(Vector3(0,y,-44),Vector3(17.35,.16,.12),GOLD)
