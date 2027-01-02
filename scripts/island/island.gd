extends Node3D
## Cinco Puertos. Five flat construction terraces share a raised rim. Only the
## rim and the timber quays are walkable. The lower caldera is scenery.
const Timber=preload("res://scripts/world/pier_timber.gd")
const Bake=preload("res://scripts/build/component_mesh.gd")
const Art=preload("res://scripts/town/town_art.gd")
const SHORE=11.
const TOP=14.
const TEXTURES="res://assets/textures/terrain/village_"
const GREENHOUSE="res://assets/models/nature/plants/"
var g
var land
var axes=[]
var paths=[]
var rng=RandomNumberGenerator.new()
var relief=FastNoiseLite.new()
var crops={}
var wild=[]
var vegetation
var grass
var revision=-1
var surf
var lanterns=[]
var stakes={}
var woodland=preload("res://scripts/island/woodland.gd").new()

func setup(game):
	g=game
	land=game.land
	name="CincoPuertos"
	rng.seed=191005
	relief.seed=401
	relief.frequency=.091
	vegetation=load("res://assets/models/village/foliage.tres").duplicate()
	grass=vegetation.duplicate()
	grass.set_shader_parameter("ground_cover",true)
	for i in 5:
		var basis=Basis(Vector3.UP,land.yaw(i))
		axes.append(Transform3D(basis,land.center(i)))
		paths.append(axes[i].affine_inverse())
		# Flat colliders let the player walk across the joins without snagging.
		_floor(axes[i],Vector3(0,0,-6),Vector3(96,1,60))
		_floor(axes[i],Vector3(0,0,6),Vector3(120,1,36))
		_floor(axes[i],Vector3(0,0,31.5),Vector3(8,1,15))
		_quay(i)
	_contours()
	_ocean()
	_citadel()
	_plant()
	woodland.setup(self)
	_clear_titles()

func refresh_woodland():
	woodland.refresh()
	_clear_titles()

func wood_problem(f,tile): return woodland.problem(f,tile)
func wood_yield(f,parcel): return woodland.parcel_yield(f,parcel)
func clear_for_rival(f,b): woodland.clear_site(f,b)
func wood_prompt(): return woodland.prompt()
func chop(): return woodland.chop()
func log_trees(dt): woodland.log_trees(dt)
func logger_target(f): return woodland.logger_target(f)

func allowed(pos:Vector3)->bool:
	for inverse in paths:
		var q:Vector3=inverse*pos
		var x=absf(q.x)
		if x<=4. and q.z>=24. and q.z<=39.: return true
		if x<=60. and q.z<=24. and q.z>=(-36. if x<=48. else -12.): return true
	return false

func ground_height(x:float,z:float)->float:
	var radius=sqrt(x*x+z*z)
	var field=INF
	var coast=INF
	var p=Vector3(x,0,z)
	for inverse in paths:
		var q:Vector3=inverse*p
		coast=minf(coast,absf(q.x+57.)+absf(q.z-10.)*.55)
		field=minf(field,minf(maxf(absf(q.x)-48.,absf(q.z+6.)-30.),maxf(absf(q.x)-60.,absf(q.z-6.)-18.)))
	if field<1.6:return TOP
	var noise=relief.get_noise_2d(x,z)
	if radius>75.:
		# Bronze sand spits taper the joins of neighbouring properties.
		var spit=(1.-smoothstep(4.,25.,coast))*8.
		return TOP-(11.+noise*2.)*smoothstep(1.6,15.+noise*11.+spit,field)
	var basin=4.+noise*4.
	var mountain=smoothstep(12.,33.+4.*noise,radius)
	return lerpf(TOP,lerpf(32.,basin,mountain),smoothstep(1.6,10.,field))

func _floor(xf,offset,dimensions):
	var body=StaticBody3D.new()
	var hit=CollisionShape3D.new()
	hit.shape=BoxShape3D.new()
	hit.shape.size=dimensions
	body.transform=xf*Transform3D(Basis.IDENTITY,offset-Vector3.UP*.5)
	body.add_child(hit)
	add_child(body)

func _model(mesh,mat=null):
	var instance=MeshInstance3D.new()
	instance.mesh=mesh
	if mat: instance.material_override=mat
	add_child(instance)
	return instance

func _contours():
	# Regular samples keep the cliff edges sealed even where terraces meet.
	var points=PackedVector3Array()
	var normals=PackedVector3Array()
	var indices=PackedInt32Array()
	const N=231
	for j in N:
		for i in N:
			var x=(i-115)*1.35
			var z=(j-115)*1.35
			points.push_back(Vector3(x,ground_height(x,z)-.007,z))
	for j in N:
		for i in N:
			var a=i+j*N
			var v=points[a+N if j<N-1 else a]-points[a-N if j else a]
			var u=points[a+1 if i<N-1 else a]-points[a-1 if i else a]
			normals.append(v.cross(u).normalized())
			if i<N-1 and j<N-1: indices.append_array(PackedInt32Array([a,a+1,a+N,a+1,a+N+1,a+N]))
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat=ShaderMaterial.new()
	mat.shader=load("res://scripts/island/bluffs.gdshader")
	for key in ["grass","rock","sand","earth","height_b"]:
		mat.set_shader_parameter(key+"_map",load(TEXTURES+key+".jpg"))
	_model(mesh,mat).name="Bluffs"

func _ocean():
	# Annular mesh keeps the sea out of the valley. The village water shader
	# reads vertex red as depth and blue as offshore distance.
	surf=ShaderMaterial.new()
	surf.shader=load("res://assets/shaders/village_water.gdshader")
	for key in ["ripples","broad"]:
		surf.set_shader_parameter(key,load(TEXTURES+"height_b.jpg"))
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radii=[85.,100.,112.,117.,121.,126.,131.,137.,150.,165.,180.,200.,240.,330.,500.,800.,1300.]
	const DIV=192
	for i in radii.size():
		var radius=radii[i]
		for j in DIV:
			var a=TAU*j/DIV
			var p=Vector3(radius*sin(a),SHORE,radius*cos(a))
			var depth=clampf((SHORE-ground_height(p.x,p.z))/9.,0.,1.) if radius<150 else 1.
			st.set_color(Color(depth,0,clampf((radius-118.)/120.,0.,1.)))
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
			if i>0:
				var id=i*DIV+j
				var other=i*DIV+(j+1)%DIV
				for k in [id-DIV,other-DIV,id,id,other-DIV,other]: st.add_index(k)
	var ocean=_model(st.commit(),surf)
	ocean.name="Caribbean"
	ocean.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _install(temp:Node3D,xf:Transform3D,title:String):
	var out=_model(Bake.bake(temp.get_children()))
	out.name=title
	out.transform=xf
	temp.free()

func _quay(i):
	var frame=axes[i]
	var boards=Timber.deck(self,Vector3(0,-.1,31.5),Vector3(8,.2,15),48)
	# The island survey camera is above the timber kit's normal draw range.
	boards.visibility_range_end=0.
	boards.name="Deck"+str(i)
	boards.transform=frame*boards.transform
	var temp=Node3D.new()
	var color=g.firms[i].color.to_html(false) if g.firms.size()>i else "356252"
	for side in [-1,1]:
		var x=side*3.84
		Art._box(temp,Vector3(.24,.42,15.3),"613924",Vector3(x,-.31,31.5))
		for k in 6:
			var z=24.+3.*k
			var point=Vector3(x,0,z)
			Art._tube(temp,.21,.17,5.3,"704027",point-Vector3.UP*2.1)
			for band in [.08,.37]:
				Art._tube(temp,.19,.19,.125,"d9b06b",point+Vector3.UP*band)
			Art._tube(temp,.185,.18,.045,"bd8c56",point+Vector3.UP*.56)
			if k in [0,5]:
				Art._tube(temp,.115,.08,2.3,"384850",point+Vector3.UP*1.56)
				Art._tube(temp,.27,.21,.48,"ffdc7f",point+Vector3.UP*2.85)
				Art._tube(temp,.34,.03,.24,"1d4443",point+Vector3.UP*3.21)
				if k==0:
					var lamp=OmniLight3D.new()
					lamp.position=frame*(point+Vector3.UP*2.84)
					lamp.omni_range=7.
					lamp.light_color=Color("ffc477")
					lamp.distance_fade_enabled=true
					lamp.distance_fade_begin=40.
					add_child(lamp)
					lanterns.append(lamp)
		var pole=Vector3(side*4.8,0,23.)
		Art._tube(temp,.09,.06,6.2,"965a32",pole+Vector3.UP*3.)
		Art._box(temp,Vector3(1.95,1.12,.065),color,pole+Vector3(side,5.35,0))
		for y in [4.89,5.81]:
			Art._box(temp,Vector3(1.97,.07,.09),"ffcc45",pole+Vector3(side,y,0))
		Art._box(temp,Vector3(.52,.52,.09),"ffdc7f",pole+Vector3(side,5.35,0),Vector3(0,0,PI*.25))
	_install(temp,frame,"Quay"+str(i))

func _citadel():
	# Five colonnades, one facing each company, around a gold-crowned rotunda.
	var temp=Node3D.new()
	for ring in [[15.,14.,3.,"504445",-.6],[13.9,13.9,.5,"c09869",1.],[12.8,12.5,1.1,"ede2be",1.8],
				[10.,10.,6.,"d0944e",5.],[10.8,10.8,.5,"f8eac7",7.8],[9.,8.,1.,"a9422d",8.5],
				[6.,6.,1.1,"fff3cc",9.],[5.5,5.5,4.,"f2bf70",11.],[5.9,5.9,.55,"ffeac3",13.1]]:
		Art._tube(temp,ring[0],ring[1],ring[2],ring[3],Vector3.UP*ring[4],Vector3.ZERO,30)
	for i in 5:
		var a=land.yaw(i)
		var axis=Vector3(0,a,0)
		for j in range(-3,4):
			var wall=Vector3(j*1.52,2.1,9.98).rotated(Vector3.UP,a)
			var outer=Vector3(j*1.52,2.1,10.55).rotated(Vector3.UP,a)
			Art._box(temp,Vector3(1.2,4.4,.35),"46343a",wall+Vector3.UP*2.2,axis)
			Art._box(temp,Vector3(.7,1.5,.39),"fadd95",wall+Vector3.UP*3.,axis)
			Art._tube(temp,.28,.21,5.6,"fff3cb",outer+Vector3.UP*2.8)
			for level in [.4,5.1]:
				Art._tube(temp,.38,.38,.45,"e0b36d",outer+Vector3.UP*level)
		Art._box(temp,Vector3(11.8,.65,2.),"f7d79f",Vector3(0,7.7,10.).rotated(Vector3.UP,a),axis)
		var turret=Vector3(0,2.,11.).rotated(Vector3.UP,a+PI*.2)
		Art._tube(temp,1.72,1.62,7.,"fff0ce",turret+Vector3.UP*3.5)
		Art._tube(temp,1.9,1.9,.45,"daa35e",turret+Vector3.UP*6.75)
		_dome(temp,turret+Vector3.UP*7.,1.97)
	for j in 20:
		var a=j*TAU/20.
		var frame=Vector3(0,11.,5.45).rotated(Vector3.UP,a)
		Art._box(temp,Vector3(.79,2.7,.29),"433337",frame,Vector3(0,a,0))
		Art._box(temp,Vector3(.5,2.3,.4),"ffe295",frame,Vector3(0,a,0))
	_dome(temp,Vector3.UP*13.3,5.5)
	Art._tube(temp,.12,.08,6.,"ffc449",Vector3.UP*21.)
	Art._box(temp,Vector3(4.5,2.,.16),"b72e22",Vector3(2.24,22.95,0))
	Art._box(temp,Vector3(4.55,.31,.19),"ffc640",Vector3(2.24,22.95,0))
	_install(temp,Transform3D(Basis.IDENTITY,Vector3.UP*32.),"PresidentialPalace")

func _dome(temp,base,r):
	for j in 7:
		var a=PI*.5*j/7.
		var b=PI*.5*(j+1)/7.
		Art._tube(temp,cos(a)*r,maxf(.001,cos(b)*r),(sin(b)-sin(a))*r,
			"d99e37" if j in [0,5] else "247f78",base+Vector3.UP*r*(sin(a)+sin(b))*.5,Vector3.ZERO,24)
	Art._tube(temp,r*.16,r*.045,r*.3,"ffbf32",base+Vector3.UP*r*1.15)

func _sprout(id,point,amount,tended=false):
	var xf=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*amount),point)
	if tended:
		wild.append([id,xf])
		return
	if not crops.has(id): crops[id]=[]
	crops[id].append(xf)

func _plant():
	var trees=["mango_1","jacaranda_1","flametree_1","palm_1_1","raintree_1","ceiba_1","mango_1"]
	var scrub=["elephant_1","hibiscus_1","bougain_1","fern_1","wildbanana_1","heliconia_1"]
	# The deep tropical valley is beyond the playable rim. Its tall crowns
	# frame the palace without obstructing the view between neighbours.
	for n in 1940:
		var angle=rng.randf()*TAU
		var radius=sqrt(rng.randf_range(16.*16.,65.*65.))
		var p=Vector3(radius*sin(angle),0,radius*cos(angle))
		if allowed(p): continue
		p.y=ground_height(p.x,p.z)-.27
		if n<460: _sprout(trees[rng.randi()%trees.size()],p,rng.randf_range(.72,1.27))
		else: _sprout(scrub[rng.randi()%scrub.size()],p,rng.randf_range(.7,2.6))
	for i in 5:
		var frame=axes[i]
		for side in [-1,1]:
			for x in [9.,18.,31.,47.,56.]:
				var root=frame*Vector3(x*side,0,25.25)
				_sprout("palm_%d_1"%(rng.randi()%3),root-Vector3.UP*.11,rng.randf_range(.81,1.23))
				for j in 8:
					var p=root+Vector3(rng.randf_range(-1.9,1.9),0,rng.randf_range(-1.4,1.4))
					p.y=ground_height(p.x,p.z)-.09
					_sprout(scrub[rng.randi()%scrub.size()],p,rng.randf_range(.65,1.4))
			# Clearing a deed removes the undergrowth, but trunks remain
			# timber until the owner or an assigned logger fells them.
			for n in 74:
				var at=frame*Vector3(side*rng.randf_range(26.,46.),-.06,rng.randf_range(-30.,22.))
				# Protect sight lines across the two neighboring plateaus.
				var neighbor=(i+side+5)%5
				var closest=Geometry3D.get_closest_point_to_segment(at,land.center(i),land.center(neighbor))
				if at.distance_to(closest)<7.: continue
				if Geometry3D.get_closest_point_to_segment(at,land.dock(i),land.center(neighbor)).distance_to(at)<3.5: continue
				_sprout(scrub[n%scrub.size()],at,rng.randf_range(.5,1.18),true)
			for n in 35:
				var at=frame*Vector3(side*rng.randf_range(0.,24.),-.08,rng.randf_range(-35.,-27.))
				_sprout(scrub[n%scrub.size()],at,rng.randf_range(.6,1.35),true)
		for j in 1250:
			var at=frame*Vector3(rng.randf_range(-47.,47.),-.03,rng.randf_range(-35.,23.))
			_sprout("grass_0" if j%15 else "flowers_0",at,rng.randf_range(.48,.85))
	for key in crops: _batch(self,key,crops[key])
	crops.clear()

func _batch(host,id,transforms):
	var m=MultiMesh.new()
	m.transform_format=MultiMesh.TRANSFORM_3D
	m.mesh=load(GREENHOUSE+id+".res")
	m.instance_count=transforms.size()
	for j in transforms.size(): m.set_instance_transform(j,transforms[j])
	var shrubs=MultiMeshInstance3D.new()
	shrubs.multimesh=m
	shrubs.name=id
	var low=id in ["grass_0","flowers_0"]
	shrubs.material_override=grass if low else vegetation
	if low: shrubs.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(shrubs)
	return m

func _survey_post(f):
	var parts=Node3D.new()
	var paint=f.color.to_html(false)
	Art._tube(parts,.097,.086,.92,"72402a",Vector3.UP*.44,Vector3.ZERO,6)
	Art._tube(parts,.101,.101,.29,paint,Vector3.UP*.745,Vector3.ZERO,6)
	Art._tube(parts,.105,.105,.045,"ffedbe",Vector3.UP*.61,Vector3.ZERO,6)
	Art._tube(parts,.111,.024,.12,"d99e37",Vector3.UP*.95,Vector3.ZERO,6)
	Art._box(parts,Vector3(.09,.15,.78),paint,Vector3(0,.77,.39))
	var post=Bake.bake(parts.get_children())
	parts.free()
	return post

func _stakes(group):
	# One batch per company. Leave a gap at the dock entrance and shift
	# the passable markers to the new boundary as parcels change hands.
	for f in g.firms:
		if not stakes.has(f.id): stakes[f.id]=_survey_post(f)
		var poses=[]
		for key in f.plots:
			if not key is String: continue
			var pair=key.split(",")
			if pair.size()!=2 or not pair[0].is_valid_int() or not pair[1].is_valid_int(): continue
			var parcel=Vector2i(int(pair[0]),int(pair[1]))
			for d in land.STEPS:
				if land.owned(f,parcel+d*land.PARCEL): continue
				var center=land._parcel_center(f.id,parcel)
				var normal=Vector3(d.x,0,d.y).rotated(Vector3.UP,land.yaw(f.id))
				var at=center+normal*land.PARCEL_HALF
				for side in [-1.,1.]:
					var cross=normal.cross(Vector3.UP)*side
					var p=at+cross*4.9
					var local=paths[f.id]*p
					if local.z>23.5 and absf(local.x)<4.: continue
					poses.append(Transform3D(Basis(Vector3.UP,atan2(cross.x,cross.z)),p))
		var borders=MultiMeshInstance3D.new()
		borders.name="SurveyStakes"+str(f.id)
		var batch=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=stakes[f.id]
		batch.instance_count=poses.size()
		for j in poses.size(): batch.set_instance_transform(j,poses[j])
		borders.multimesh=batch
		group.add_child(borders)

func _clear_titles():
	var prev=get_node_or_null("EdgePlants")
	if prev:
		remove_child(prev)
		prev.queue_free()
	var group=Node3D.new()
	group.name="EdgePlants"
	add_child(group)
	_stakes(group)
	var bins={}
	for item in wild:
		var planted=false
		for f in g.firms:
			if land.owned(f,land.cell(f.id,item[1].origin)):
				planted=true
				break
		if planted: continue
		if not bins.has(item[0]): bins[item[0]]=[]
		bins[item[0]].append(item[1])
	for id in bins: _batch(group,id,bins[id])
	revision=_parcels()

func _parcels():
	var count=0
	for f in g.firms: count+=f.plots.size()
	return count

func _process(_delta):
	if not surf:return
	if _parcels()!=revision: _clear_titles()
	if not get_tree().paused: woodland.animate(_delta)
	# Part foliage around the founder and between them and the chase camera.
	# Keep the whole canopy in the title flyover and the island survey.
	if g.survivor:
		var chest=g.survivor.global_position+Vector3.UP*1.1
		var follow=float(g.survivor.player_camera.current)
		for mat in [vegetation,grass]:
			mat.set_shader_parameter("hero",chest)
			mat.set_shader_parameter("clear_view",follow)
	if g.sun:
		surf.set_shader_parameter("to_sun",g.sun.global_basis.z)
		surf.set_shader_parameter("sun_colour",Vector3.ONE*g.sun.light_energy*.8)
	for lamp in lanterns: lamp.visible=g.night
