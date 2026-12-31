extends RefCounted
## Parts are built in mount-local space. Bake rigid ornaments once, leaving
## the gun carriages, recoiling barrels, funnels and crew independently animated.
const D=preload("res://scripts/town/district_art.gd")
const A=preload("res://scripts/town/town_art.gd")
const C=preload("res://scripts/town/coastal_art.gd")
const Rig=preload("res://scripts/anim/frontier_rig.gd")
const GUNNERS=[preload("res://assets/models/characters/cast/soldier_b.scn"),preload("res://assets/models/characters/cast/soldier_c.scn")]
const INK="243845"
const DARK="35464f"
const STEEL="657d82"
const PALE="9fbdba"
const WHITE="d8e6df"
const BRASS="d7a341"
const RED="ae3b32"
const OAK="985d39"

static func badge(piece,height):
	var text=Label3D.new()
	piece.add_child(text)
	text.position=Vector3.UP*height
	text.pixel_size=.00079
	text.fixed_size=true
	text.font_size=30
	text.outline_size=7
	text.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	text.modulate=Color("ffcb84")
	text.visibility_range_end=225.
	return text

static func crew(piece,side):
	var ashore=GUNNERS[int(side>0)].instantiate()
	piece.add_child(ashore)
	ashore.get_node("Tailored").set_instance_shader_parameter("plume", Color("f19b37"))
	ashore.scale=Vector3.ONE*1.12
	ashore.rotation.y=-side*.82
	piece.rig=Rig.new()
	piece.add_child(piece.rig)
	piece.rig.setup(ashore,true)
	piece.rig.set_gun("")
	piece.rig.idles=false
	piece.rig.set_mood("stern")
	piece.rig.play_gesture("point" if side<0 else "hip",true)

static func smoke(body,at,size):
	var p=CPUParticles3D.new()
	p.amount=14
	p.mesh=QuadMesh.new()
	p.mesh.size=Vector2.ONE*size*1.95
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.albedo_texture=preload("res://scripts/fx/fx.gd")._glow()
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color=Color("39444b")
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	p.mesh.material=mat
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.color_ramp=Gradient.new()
	p.color_ramp.colors=PackedColorArray([Color(1,1,1,.84),Color(1,1,1,0)])
	p.lifetime=6.
	p.preprocess=4.
	p.scale_amount_curve=Curve.new()
	p.scale_amount_curve.add_point(Vector2(0,.45))
	p.scale_amount_curve.add_point(Vector2(1,1.))
	p.scale_amount_min=2.
	p.scale_amount_max=2.5
	p.gravity=Vector3(-.5,.12,.16)
	p.spread=12.
	p.direction=Vector3(.27,1.,0.)
	p.initial_velocity_min=1.
	p.initial_velocity_max=1.45
	p.position=at
	body.add_child(p)

# A timber gun platform bridges the rounded crest of the raised guard post.
# The gun can traverse on it while its two loaders keep their footing.
static func platform(stage,deck):
	var base=D.node(stage,deck)
	D.hit(base,Vector3(0,-.18,-.8),Vector3(5.2,.36,4.76))
	for j in 12:
		D.block(base,Vector3(0,-.115,1.4-.4*j),Vector3(5.2,.23,.384),OAK if j%2 else "b77a47")
	for side in [-1,1]:
		var x=side*2.23
		D.block(base,Vector3(x,-.35,-.8),Vector3(.29,.3,4.8),D.WOOD)
		for z in [-2.8,-.6,1.34]:
			D.block(base,Vector3(x,-2.,z),Vector3(.27,3.75,.27),D.WOOD)
			D.block(base,Vector3(x,-.35,z),Vector3(.3,.18,.34),DARK)
		C.beam(base,Vector3(x,-1.98,-2.8),Vector3(x,-.32,-.6),.16,OAK)
		C.beam(base,Vector3(x,-.32,-.6),Vector3(x,-1.98,1.34),.16,OAK)
		D.lamp(base,Vector3(x,.34,-2.6))
	D.bake(base,245.)

static func howitzer(piece):
	piece.rotation.y=PI
	var axle=Vector3(0,.92,0)
	A._tube(piece,.155,.155,2.5,INK,axle,Vector3(0,0,PI*.5))
	for side in [-1,1]:
		var c=axle+Vector3.RIGHT*1.03*side
		for r in [[.93,.19,INK],[.85,.205,OAK],[.78,.22,DARK],[.21,.41,BRASS]]:
			A._tube(piece,r[0],r[0],r[1],r[2],c,Vector3(0,0,PI*.5),16)
		for j in 6:
			D.block(piece,c+Vector3.RIGHT*.13*side,Vector3(.09,.115,1.61),"bd8348").rotation.x=j*PI/6.
		C.beam(piece,Vector3(.4*side,.8,0),Vector3(1.1*side,.17,2.8),.27,DARK)
		D.block(piece,Vector3(1.1*side,.15,2.8),Vector3(.54,.32,.37),INK)
		D.block(piece,Vector3(.74*side,1.8,-.3),Vector3(.72,1.12,.14),STEEL).rotation.z=-.18*side
		D.block(piece,Vector3(.75*side,2.27,-.392),Vector3(.7,.18,.07),RED)
		for i in 3: A._tube(piece,.045,.045,.18,BRASS,Vector3(.78*side,1.47+i*.28,-.32),Vector3(PI*.5,0,0))
	D.block(piece,Vector3(0,.97,0),Vector3(1.68,.62,1.2),STEEL)
	piece.pivot=D.node(piece,Vector3(0,1.5,0))
	piece.pivot.rotation.x=.55
	_barrel(piece.pivot,0.,.32,3.56)
	piece.muzzle=D.node(piece.pivot,Vector3(0,0,-3.56))
	D.bake(piece.pivot,245.)
	D.bake(piece,245.)

static func _barrel(n,x,r,length):
	var axis=Vector3(-PI*.5,0,0)
	A._tube(n,r*1.56,r,length+.6,STEEL,Vector3(x,0,.3-length*.5),axis,16)
	for ring in [[-.65,1.7,.41,DARK],[.08,1.66,.17,BRASS],[.54,1.48,.18,INK],[.65,1.45,.14,DARK],[.87,1.33,.17,BRASS],[.97,1.32,.35,INK]]:
		A._tube(n,r*ring[1],r*ring[1],ring[2],ring[3],Vector3(x,0,-(ring[0]*length if ring[0]>0 else ring[0])),axis,16)
	A._tube(n,r*.84,r*.84,.035,"0e1419",Vector3(x,0,-length-.08),axis,16)

static func naval_mount(piece):
	A._tube(piece,3.11,2.84,1.12,DARK,Vector3.UP*.42,Vector3.ZERO,16)
	A._tube(piece,2.87,2.87,.23,BRASS,Vector3.UP*.97,Vector3.ZERO,16)
	A._tube(piece,3.01,2.52,2.,STEEL,Vector3.UP*1.94,Vector3.ZERO,8)
	A._tube(piece,2.62,2.42,.28,WHITE,Vector3.UP*2.98,Vector3.ZERO,8)
	for side in [-1,1]:
		D.block(piece,Vector3(side*1.1,1.98,-2.15),Vector3(1.66,1.6,1.4),DARK)
		D.block(piece,Vector3(side*1.08,2.88,-2.5),Vector3(1.38,.2,.43),RED)
	D.block(piece,Vector3(0,3.33,.75),Vector3(2.8,.54,.76),DARK)
	piece.pivot=D.node(piece,Vector3.UP*1.93)
	piece.pivot.rotation.x=.33
	for x in [-1.06,1.06]: _barrel(piece.pivot,x,.41,8.65)
	piece.muzzle=D.node(piece.pivot,Vector3(-1.06,0,-8.65))
	D.bake(piece.pivot,290.)
	D.bake(piece,290.)

# Cross-sections follow the armoured belt from the rounded stern to the
# long, upswept bow. The hull is watertight even when the sea is choppy.
static func _hull(n):
	var mesh=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last=[]
	for station in [[-29.,.2],[-28.,2.4],[-25.,3.55],[-20.,4.52],[-11.,4.85],[12.,4.85],[20.,4.47],[26.,2.89],[31.,.09]]:
		var width=station[1]
		var x=station[0]
		var sheer=maxf(0.,(x-19.)*.1)
		var row=[]
		for d in [[-.64,-3.6],[-.91,.43],[-1.,1.04],[-1.,3.76+sheer],[-.98,4.1+sheer],[.98,4.1+sheer],[1.,3.76+sheer],[1.,1.04],[.91,.43],[.64,-3.6]]:
			row.append(Vector3(x,d[1],width*d[0]))
		if last:
			var colors=[RED,INK,DARK,PALE,"9c7353",PALE,DARK,INK,RED]
			for j in colors.size():
				mesh.set_color(Color(colors[j]))
				for v in [last[j],row[j],row[j+1],last[j],row[j+1],last[j+1]]: mesh.add_vertex(v)
		last=row
	mesh.generate_normals()
	var body=MeshInstance3D.new()
	body.mesh=mesh.commit()
	var paint=StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo=true
	paint.cull_mode=BaseMaterial3D.CULL_DISABLED
	body.mesh.surface_set_material(0,paint)
	n.add_child(body)

static func ship(n):
	_hull(n)
	var windows=D.node(n)
	# Casemates, broadside gallery, telegraph deck and chart room.
	D.block(n,Vector3(0,4.68,0),Vector3(21,1.36,6.8),STEEL)
	D.block(n,Vector3(0,5.38,0),Vector3(21.25,.21,7.26),PALE)
	D.block(n,Vector3(0,5.92,0),Vector3(18.1,1.07,5.5),STEEL)
	D.block(n,Vector3(0,6.6,0),Vector3(18.46,.37,5.7),WHITE)
	for side in [-1,1]:
		for i in range(-9,10):
			var x=i*2.18
			var porthole=Vector3(x,2.64,side*(4.88-maxf(0.,absf(x)-11.)*.039))
			A._tube(n,.26,.26,.13,INK,porthole,Vector3(PI/2,0,0))
			A._tube(windows,.165,.165,.16,"f7b653",porthole,Vector3(PI/2,0,0))
			var stanchion=Vector3(x,4.57,side*4.27)
			D.block(n,stanchion,Vector3(.09,1,.09),DARK)
		for h in [4.6,5.04]:
			D.block(n,Vector3(0,h,side*4.27),Vector3(39.4,.068,.068),PALE)
		for x in [-7.,-3.4,0.,3.4,7.]:
			D.block(n,Vector3(x,4.8,side*3.61),Vector3(2.,.86,1.18),DARK)
			A._tube(n,.15,.15,1.87,INK,Vector3(x,4.88,side*4.63),Vector3(1.5,0,0))
			D.block(n,Vector3(x,5.95,side*2.81),Vector3(2.55,.46,.23),INK)
		var tower_x=7.7*side
		A._tube(n,1.96,1.61,2.26,PALE,Vector3(tower_x,7.68,0))
		D.block(n,Vector3(tower_x,8.6,0),Vector3(3.6,.38,5.84),DARK)
		D.block(n,Vector3(tower_x,9.31,0),Vector3(3.04,1.1,4.42),STEEL)
		for z in [-1,1]:
			for j in range(-1,2):
				D.block(windows,Vector3(tower_x+j*.91,9.39,z*2.24),Vector3(.74,.52,.15),"ffd886")
			C.beam(n,Vector3(tower_x-2,6.71,z*2),Vector3(tower_x,13,0),.19,DARK)
			C.beam(n,Vector3(tower_x,13,0),Vector3(side*23.,4.3,z*2),.047,INK)
		D.block(n,Vector3(tower_x,10,0),Vector3(3.48,.32,5),WHITE)
		A._tube(n,.21,.11,7.4,DARK,Vector3(tower_x,12.6,0))
		A._tube(n,1.26,1.3,.46,PALE,Vector3(tower_x,12.5,0))
		D.block(n,Vector3(tower_x,14.17,0),Vector3(.18,.2,6.8),DARK)
		C.beam(n,Vector3(tower_x,15.86,0),Vector3(-4*side,11.,0),.045,INK)
	# Three black-capped funnels with ochre identification bands.
	for i in range(-1,2):
		var x=3.4*i
		A._tube(n,1.34,1.02,5.2,STEEL,Vector3(x,8.99,0),Vector3.ZERO,14)
		for band in [[11.14,1.19,.98,INK],[10.32,1.16,.68,BRASS],[9.86,1.15,.21,RED]]:
			A._tube(n,band[1],band[1],band[2],band[3],Vector3(x,band[0],0),Vector3.ZERO,14)
		smoke(n,Vector3(x,11.63,0),1.25)
	# Stern ensign and bow anchor.
	A._tube(n,.086,.086,5.,DARK,Vector3(-26.,6.7,0))
	for j in 3:
		D.block(n,Vector3(-27.7,8.9-.59*j,0),Vector3(3.4,.61,.13),[RED,WHITE,RED][j])
	D.block(n,Vector3(-26.7,8.62,-.08),Vector3(1.45,1.21,.14),INK)
	C.beam(n,Vector3(24.9,4.53,-2.5),Vector3(24.9,1.67,-3.74),.17,INK)
	for i in [-1,1]:
		C.beam(n,Vector3(24.9,1.67,-3.74),Vector3(24.9+i,2.43,-3.89+i*.33),.23,INK)
	D.bake(n,290.)
	D.bake(windows,290.)
	var glow=StandardMaterial3D.new()
	glow.albedo_color=Color("ffdb99")
	glow.emission_enabled=true
	glow.emission=Color("ffba57")
	for batch in windows.get_children(): batch.material_override=glow
	for x in [-15,15]:
		var lamp=OmniLight3D.new()
		lamp.light_color=Color("ffcb88")
		lamp.light_energy=1.1
		lamp.omni_range=8.
		lamp.position=Vector3(x,7.4,-4.2)
		n.add_child(lamp)
