extends RefCounted
## The timber road bridges share their datum with the river height field.
const Island=preload("res://scripts/world/island.gd")
const Road=preload("res://scripts/world/north_road.gd")
const D=preload("res://scripts/town/district_art.gd")
const WOODS=["805239","a8734a","986341","aa744e","926142"]
# Lowland ferry, plantation, ore road, high pass and spring footings.
const PAINT=["23877d","c36b30","9a4231","35566b","52644a"]

static func build(water):
	var land=water.land
	# Short sections keep the transparent water out of distant draw lists.
	for z in range(int(Island.SOURCE)-9,246,96):
		var verts=PackedVector3Array()
		var colors=PackedColorArray()
		var ids=PackedInt32Array()
		for row in 97:
			var at=z+row
			if at>246:break
			var start=maxf(at,Island.SOURCE)
			var x=Island.river_x(start)
			var y=Island.river_y(start)+.035
			var span=sqrt(maxf(0.,100.-pow(minf(0.,at-Island.SOURCE),2.)))
			for i in 5:
				verts.append(Vector3(x+(i-2)*span*.5,y,at))
				# Alpha marks the river, blue tracks the bend for downstream flow.
				colors.append(Color(.09 if i in [0,4] else .24,.88,i*.25,0.))
				if row and i:
					var k=row*5+i
					ids.append_array(PackedInt32Array([k-6,k-5,k-1,k-5,k,k-1]))
		water._mesh("RioCobre",verts,colors,ids)
	_spray(land)
	_banks(land,-1100.,1.8)
	for index in Road.BRIDGES.size():
		var z=Road.BRIDGES[index]
		var paint=PAINT[index]
		_banks(land,z,.55+.15*index)
		var n=D.node(land,Vector3(Island.river_x(z),Island.river_y(z)+1.03,z))
		n.name="Bridge"+str(abs(z))
		for i in 80:
			var x=(i-39.5)*.4
			D.block(n,Vector3(x,-.12,0),Vector3(.39,.24,5.+.05*sin(i)),WOODS[(i*13+i/4)%5])
		D.hit(n,Vector3(0,-.17,0),Vector3(32.,.34,5.))
		for side in [-1,1]:
			var edge=side*2.38
			# Tie the cross planks together along the inside of the guardrail.
			D.block(n,Vector3(0,.018,side*2.11),Vector3(30.,.04,.13),"64412c")
			D.block(n,Vector3(0,-.34,edge),Vector3(32.,.39,.24),"593823")
			D.block(n,Vector3(0,.88,edge),Vector3(30.,.13,.16),paint)
			D.block(n,Vector3(0,.39,edge),Vector3(30.,.13,.12),"845134")
			D.hit(n,Vector3(0,.48,edge),Vector3(30.,.96,.18))
			for j in range(-15,16,3):
				D.block(n,Vector3(j,.043,side*2.11),Vector3(.17,.018,.15),D.IRON)
				D.block(n,Vector3(j,-1.45,edge),Vector3(.27,5.1,.27),"633e2b")
				D.block(n,Vector3(j,.82,edge),Vector3(.29,.19,.29),D.IRON)
				D.block(n,Vector3(j,1.09,edge),Vector3(.32,.08,.32),D.IVORY)
				if j<15:
					D.block(n,Vector3(j+1.5,-1.05,edge),Vector3(3.34,.22,.22),D.WOOD).rotation.z=.43 if side>0 else -.43
			_side_detail(n,index,edge+side*.17,paint)
		D.bake(n,290.)

# Keep the full carriageway and both sight lines open. All ornament is
# mounted on the outer faces and gets batched with the existing timbers.
static func _side_detail(n,index,edge,paint):
	for end in [-1,1]:
		var x=end*14.95
		var top=1.85 if index<2 else 2.32
		D.block(n,Vector3(x,top*.5,edge),Vector3(.36,top,.36),paint)
		for y in [.22,top-.2]:
			D.block(n,Vector3(x,y,edge),Vector3(.4,.12,.4),D.IVORY)
		D.lamp(n,Vector3(x,top+.25,edge),false)
		D.block(n,Vector3(x,top+.53,edge),Vector3(.49,.065,.49),D.IRON)
		D.block(n,Vector3(x,top+.6,edge),Vector3(.31,.08,.31),paint)
		if index==0:
			D.C.ring(n,Vector3(x,1.22,edge+signf(edge)*.23),.37,"e47736")
		elif index==1:
			for i in 3:
				D.block(n,Vector3(x,.65+i*.24,edge),Vector3(.4,.1,.4),D.GOLD)
			D.truss(n,Vector3(x,1.64,edge),Vector3(x-end*2.94,.85,edge),.14,paint)
		elif index==3:
			D.truss(n,Vector3(x,2.27,edge),Vector3(end*15.91,.04,edge),.095,D.IRON)
	if index==0:
		for j in range(-15,15,3):
			D.C.rope(n,Vector3(j,1.075,edge),Vector3(j+3,1.075,edge),.39)
	if index==2:
		# Riveted ore-road truss with sloping end spans.
		for j in range(-15,15,3):
			var left=Vector3(j,.21 if j==-15 else 2.,edge)
			var right=Vector3(j+3,.21 if j==12 else 2.,edge)
			D.truss(n,left,right,.18,paint)
			if j>-15 and j<12:
				D.truss(n,left,Vector3(j+3,.21,edge),.13,D.IRON)
				D.truss(n,right,Vector3(j,.21,edge),.13,D.IRON)
				D.block(n,left,Vector3(.29,.28,.24),D.IRON)
				D.block(n,left+Vector3(0,0,-signf(edge)*.13),Vector3(.095,.095,.045),D.GOLD)
	elif index==3:
		for j in range(-15,15,3):
			var a=Vector3(j,1.16+.005*j*j,edge)
			var b=Vector3(j+3,1.16+.005*(j+3)*(j+3),edge)
			D.truss(n,a,b,.09,D.IRON)
			D.truss(n,a,Vector3(j,.87,edge),.06,D.IRON)
	elif index==4:
		for j in range(-15,15,3):
			D.truss(n,Vector3(j,.13,edge),Vector3(j+3,.87,edge),.1,D.WOOD)
			D.truss(n,Vector3(j,.87,edge),Vector3(j+3,.13,edge),.1,D.WOOD)
			D.block(n,Vector3(j+1.5,.5,edge),Vector3(.22,.22,.15),paint).rotation.z=PI*.25

static func _banks(land,z,size):
	var rng=RandomNumberGenerator.new()
	rng.seed=int(-z)
	var stones=[]
	for side in [-1.,1.]:
		for offset in [-19.,-9.,8.,17.]:
			var center=z+offset+rng.randf_range(-1.,1.)
			for i in 7:
				var at=center+rng.randf_range(-2.6,2.6)
				var x=Island.river_x(at)+side*rng.randf_range(5.7,8.7)
				var scale_by=Vector3(1.,.64,1.5)*size*rng.randf_range(.36,1.)
				var basis=Basis(Vector3.UP,rng.randf_range(-.65,.65)).scaled_local(scale_by)
				stones.append(Transform3D(basis,Vector3(x,land.ground_height(x,at)-.12,at)))
	land._make_multimesh("CobreBank",land.WORN[0],land.stone_material,stones,0,155)

static func _spray(land):
	var spray=GPUParticles3D.new()
	spray.name="PlungeMist"
	spray.position=Vector3(Island.river_x(-1092.),Island.river_y(-1092.)+.24,-1092.)
	spray.visibility_aabb=AABB(Vector3(-10,-3,-5),Vector3(20,11,14))
	spray.visibility_range_end=185.
	spray.amount=42
	spray.lifetime=2.1
	spray.fixed_fps=24
	spray.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mist=ParticleProcessMaterial.new()
	mist.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mist.emission_box_extents=Vector3(5.,.15,.7)
	mist.direction=Vector3(0,1,.65)
	mist.spread=34.
	mist.initial_velocity_min=1.6
	mist.initial_velocity_max=3.4
	mist.gravity=Vector3(0,-1.6,.35)
	var fade=GradientTexture1D.new()
	fade.gradient=Gradient.new()
	fade.gradient.colors=PackedColorArray([Color(1,1,1,0),Color(1,1,1,.33),Color(1,1,1,0)])
	fade.gradient.offsets=PackedFloat32Array([0,.2,1])
	mist.color_ramp=fade
	spray.process_material=mist
	var mat=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo=true
	mat.albedo_color=Color("cfefea")
	var soft=GradientTexture2D.new()
	soft.width=64
	soft.height=64
	soft.fill=GradientTexture2D.FILL_RADIAL
	soft.fill_from=Vector2(.5,.5)
	soft.fill_to=Vector2(.5,0)
	soft.gradient=Gradient.new()
	soft.gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	mat.albedo_texture=soft
	var quad=QuadMesh.new()
	quad.size=Vector2(3.6,3.6)
	quad.material=mat
	spray.draw_pass_1=quad
	land.add_child(spray)
