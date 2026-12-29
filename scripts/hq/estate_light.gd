extends Node3D
## Coastal sky, gas lamps and light spilling out of the village in the evening.
## The posts, bulbs and halos are three batches for the whole estate. A small
## pool of unshadowed lights illuminates passing characters and nearby walls.
const Evening=preload("res://scripts/world/ranch_evening.gd")
const Catalog=preload("res://scripts/hq/catalog.gd")
const LIT=["office","cottage","duplex","apartment","warehouse","small_warehouse","church","school","market","clinic","barracks","packing","stand","restaurant","rum","garage","station","embassy","scout","radio","lab","stable","dock","depot","shipyard","light"]
var sky=Evening.new()
var posts=MultiMeshInstance3D.new()
var bulbs=MultiMeshInstance3D.new()
var glow=MultiMeshInstance3D.new()
var glass=StandardMaterial3D.new()
var flare=ShaderMaterial.new()
var lamps=[]
var positions=[]
var fade=0.
var revision=-1
var view_height=-1.
var last_focus=Vector3.INF

func setup(game):
	sky.env=game.env
	sky.sun=game.sun
	sky.clock=game
	sky.sky=sky.env.sky.sky_material
	sky.clouds=ShaderMaterial.new()
	sky.clouds.shader=preload("res://assets/shaders/ranch_sky.gdshader")
	sky.clouds.set_shader_parameter("weather",preload("res://assets/models/ranch/weather.res"))
	sky.clouds.render_priority=-104
	var layer=MeshInstance3D.new()
	layer.mesh=QuadMesh.new()
	layer.mesh.size=Vector2(2.,2.)
	layer.material_override=sky.clouds
	layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.custom_aabb=AABB(Vector3.ONE*-2500.,Vector3.ONE*5000.)
	add_child(layer)
	# The sky applies to away scenes as well. Street lights belong only to home.
	for batch in [posts,bulbs,glow]:
		game.land.add_child(batch)
		batch.multimesh=MultiMesh.new()
		batch.multimesh.transform_format=MultiMesh.TRANSFORM_3D
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	posts.multimesh.mesh=game.land.materials.kit.lamp
	posts.visibility_range_end=260.
	bulbs.multimesh.mesh=BoxMesh.new()
	bulbs.multimesh.mesh.size=Vector3(.19,.26,.19)
	glass.albedo_color=Color("f9dfa0")
	glass.emission_enabled=true
	glass.emission=Color("ffcc7a")
	bulbs.material_override=glass
	glow.multimesh.use_custom_data=true
	glow.multimesh.mesh=QuadMesh.new()
	glow.multimesh.mesh.size=Vector2.ONE
	flare.shader=preload("res://assets/shaders/village_glow.gdshader")
	glow.material_override=flare
	for i in 12:
		var light=OmniLight3D.new()
		light.omni_range=9.
		light.light_color=Color("ffad52")
		light.omni_attenuation=1.
		light.shadow_enabled=false
		game.land.add_child(light)
		lamps.append(light)
	sync(game)

func hour(h,height=0.):
	view_height=height
	sky.show_hour(h)
	# The settlement palette uses bright sand, limewash and light roof tiles.
	sky.sun.light_energy*=.81
	sky.env.adjustment_enabled=true
	# Fog is tuned for looking across the island on foot. From the survey
	# camera the empty column of air above the town must not obscure the land.
	var aerial=smoothstep(0.,65.,height)
	sky.env.fog_density*=.74*lerpf(1.,8./maxf(height,8.),aerial)
	sky.env.fog_aerial_perspective*=1.-aerial
	sky.env.adjustment_contrast+=.035*aerial
	sky.env.adjustment_saturation+=.09*aerial
	sky.env.ambient_light_energy*=1.+aerial*(.12+.26*(1.-smoothstep(0.,.74,sky.sun.light_energy)))
	sky.sun.directional_shadow_max_distance=maxf(240.,height*1.84)
	sky.sun.shadow_bias=lerpf(.06,.023,smoothstep(120.,450.,height))
	sky.env.tonemap_exposure*=.98-.105*aerial*smoothstep(.65,1.25,sky.sun.light_energy)
	fade=1.-smoothstep(5.1,6.65,h)*(1.-smoothstep(17.6,19.6,h))
	glass.emission_energy_multiplier=3.6*fade
	flare.set_shader_parameter("level",fade)
	glow.visible=fade>.01
	for i in lamps.size():
		lamps[i].light_energy=4.*fade
		lamps[i].visible=i<positions.size() and fade>.01

func sync(game):
	if revision!=game.land.revision:
		revision=game.land.revision
		last_focus=Vector3.INF
		positions.clear()
		for b in game.s.buildings:
			if b.progress<1 or b.hp<=0 or b.kind not in LIT:continue
			var d=Catalog.ITEMS[b.kind].size
			var xf=game.land.structures[int(b.id)].node.transform
			var loc=xf*Vector3(d.x*.43,0,d.y*.44)
			if b.kind=="dock" or b.kind=="shipyard":
				loc=xf*Vector3(-2.7,0,7)
				loc.y=.95
			else:loc.y=game.land.height_at(Vector2(loc.x,loc.z))
			positions.append(loc)
		var count=positions.size()
		posts.multimesh.instance_count=count
		bulbs.multimesh.instance_count=count
		glow.multimesh.instance_count=count*2
		for i in count:
			var loc=positions[i]
			var top=loc+Vector3.UP*2.77
			posts.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,loc))
			bulbs.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,top))
			glow.multimesh.set_instance_transform(2*i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*2.3),top))
			glow.multimesh.set_instance_custom_data(2*i,Color(1.,.72,.36,1.))
			glow.multimesh.set_instance_transform(2*i+1,Transform3D(Basis(Vector3.RIGHT,-PI/2).scaled_local(Vector3(8.,8.,1.)),loc+Vector3.UP*.15))
			glow.multimesh.set_instance_custom_data(2*i+1,Color(1.,.57,.19,2.))
	if game.mission or not positions:return
	var focus=game.combat.player.position if game.third else game.land.ground(game.center)
	if last_focus.distance_squared_to(focus)<16.:return
	last_focus=focus
	var points=positions.duplicate()
	points.sort_custom(func(a,b):return a.distance_squared_to(focus)<b.distance_squared_to(focus))
	for i in lamps.size():
		lamps[i].visible=i<points.size() and fade>.01
		if i<points.size():lamps[i].position=points[i]+Vector3.UP*2.77
