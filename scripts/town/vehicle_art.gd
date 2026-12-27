extends Node3D
## Freight dispatch models. Origin at ground level midway between bumpers, facing +Z.
## Each unique wheel, chassis and load is baked once per session. Animation never
## advances business time or mutates the contents of the consignment.
const Art=preload("res://scripts/town/town_art.gd")
const Bake=preload("res://scripts/build/component_mesh.gd")
const HorseRig=preload("res://scripts/anim/horse_rig.gd")
const Brass="d99e37"
const Steel="66787c"
const Iron="243845"
const Coal="18222a"
const Jade="156455"
const Surf="26857a"
const Ochre="e8aa40"
const Rice="ffdf97"
const Red="ac3929"
const Oak="75402c"
const Honey="bd7241"
const Driver=preload("res://scripts/town/freight_driver.gd")
const Sides=[-1,1]
static var molds={}
var mold:Node3D
var wheels=[]
var crates:MultiMeshInstance3D
var rigs=[]
var steam:MultiMesh
var _draft:=0.
var rods:MeshInstance3D
var distance:=0.
var clock:=0.

var operator:Driver
var driver_id:=""
var vehicle:=""
var controls:Array[MeshInstance3D]=[]

# Only the lead vehicle carries a driver. The dispatch record stays with Freight.
func set_driver(who:Dictionary):
	var key=String(who.get("id",""))
	if key==driver_id or vehicle in ["car",""]:return
	if operator:
		operator.free()
		operator=null
	driver_id=key
	if key.is_empty():return
	operator=Driver.new()
	add_child(operator)
	operator.mount(who,vehicle,rigs,controls)

func setup(kind:String):
	vehicle=kind
	name=kind.capitalize()
	match kind:
		"pack":
			donkey(0.,0.)
			unit("saddle",saddle)
			load_boxes([Vector3(-.49,1.,-.45),Vector3(.49,1.,-.45)],Vector3(.66,.88,1.))
		"small","large":
			var big=kind=="large"
			var center=-.94
			var length=3.48 if big else 2.55
			var count=4 if big else 3
			for side in (Sides if big else [0]):
				donkey(side*.49,center+length*.5+1.25)
			unit(kind,cart.bind(length,big),Vector3(0,0,center))
			for axle in ([-1.04,1.07] if big else [.05]):
				axle_pair(1.,center+axle,.55 if big else .62,kind)
			fruit_stack(count,center-.32,.87)
		"truck":
			unit(kind,truck)
			controls.append(unit("steering",steering,Vector3(.35,1.67,.918)))
			for axle in [-1.61,1.78]:axle_pair(.97,axle,.468,kind)
			fruit_stack(4,-1.15,1.03)
		"car":
			unit(kind,wagon)
			for axle in [-1.96,-1.12,1.12,1.96]:axle_pair(.675,axle,.35,kind)
			fruit_stack(6,0.,1.01,3)
		"train":
			unit(kind,engine)
			for side in Sides:
				controls.append(unit("regulator",regulator,Vector3(.48+side*.204,1.85,-1.56)))
			for axle in [-1.62,-.39,.84]:axle_pair(.675,axle,.59,kind)
			axle_pair(.675,1.98,.361,"car")
			rods=unit("crank",crank)
			vapor()
	animate(0.,0.,0.)

func animate(dt:float,speed:float,fill:float):
	distance+=dt*speed
	clock+=dt
	for rig in rigs:rig.update(clampf(speed,0.,4.6),dt)
	if operator:operator.travel(dt,speed)
	for p in wheels:p[0].rotation.x=fposmod(distance/p[1],TAU)
	if crates:
		var count=ceili(clampf(fill,0.,1.)*crates.multimesh.instance_count)
		if crates.multimesh.visible_instance_count!=count: crates.multimesh.visible_instance_count=count
	if rods:
		var phase=distance/.59
		rods.position=Vector3(0,.59+.285*cos(phase),.285*sin(phase))
		_draft=lerpf(_draft,clampf(speed*.26,-3.65,3.65),1.-exp(-3.*dt))
		for i in steam.instance_count:
			var age=fposmod(clock*.65+float(i)/steam.instance_count,1.)
			var width=.37+age*1.17
			var pos=Vector3(.19*age*sin(clock*2.+age*5.),3.28+age*2.74,1.35-age*(.46+_draft))
			steam.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(width,width*1.2,1.)),pos))
			var opacity=(.62+.12*sin(i*2.7))*smoothstep(0.,.09,age)*(1.-smoothstep(.24,1.,age))
			steam.set_instance_color(i,Color(.97,.94,.86,opacity))

func unit(key,author,at=Vector3.ZERO)->MeshInstance3D:
	if not molds.has(key):
		mold=Node3D.new()
		author.call()
		molds[key]=Bake.bake(mold.get_children())
		mold.free()
	var part=MeshInstance3D.new()
	part.mesh=molds[key]
	part.position=at
	add_child(part)
	return part

func box(c,x,y,z,w,h,d,rx=0.,rz=0.):
	return Art._box(mold,Vector3(w,h,d),c,Vector3(x,y,z),Vector3(rx,0,rz))
func drum(c,x,y,z,r,h,axis=0,sides=12):
	return Art._tube(mold,r,r,h,c,Vector3(x,y,z),[Vector3.ZERO,Vector3(0,0,PI/2),Vector3(PI/2,0,0)][axis],sides)
func link(c,a:Vector3,b:Vector3,r):
	var bar=Art._tube(mold,r,r,a.distance_to(b),c,(a+b)*.5,Vector3.ZERO,7)
	bar.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
func round_part(c,at,size):
	var m=SphereMesh.new()
	m.radius=.5
	m.height=1.
	m.radial_segments=10
	m.rings=5
	Art._part(mold,m,c,at,Vector3.ZERO,size)

func axle_pair(half,z,r,kind):
	for side in Sides:
		var w=unit("wheel"+kind,wheel.bind(kind,r),Vector3(side*half,r,z))
		wheels.append([w,r])

func wheel(kind,r):
	var rail=kind in ["car","train"]
	var tire=TorusMesh.new()
	tire.rings=24
	tire.ring_segments=6
	tire.outer_radius=r
	tire.inner_radius=r-(.176 if kind=="truck" else .108)
	Art._part(mold,tire,Steel if rail else Coal,Vector3.ZERO,Vector3(0,0,PI/2))
	var paint=Red if rail else Ochre
	for i in 6:
		box(paint,0,0,0,.078,.066,2.*(r-.074),i*PI/6.)
	drum(Iron,0,0,0,.16,.19,1)
	drum(Brass,0,0,0,.107,.23,1)
	if rail:
		drum(Red,0,r*.48,0,.086,.22,1)
		drum(Steel,0,r*.48,0,.05,.25,1)

func donkey(x,z):
	var pony=Art.horse()
	add_child(pony)
	pony.position=Vector3(x,0,z)
	pony.scale=Vector3(.85,.9,.88)
	for key in ["ear_l","ear_r"]:
		var ear=pony.find_child(key,true,false)
		if ear:ear.scale*=Vector3(1.35,2.3,1.3)
	for mesh in pony.find_children("*","MeshInstance3D",true,false):
		if "mane" in mesh.name:mesh.hide()
		for surface in mesh.mesh.get_surface_count():
			var mat=mesh.mesh.surface_get_material(surface)
			if mat and mat.resource_name=="skin": mesh.set_surface_override_material(surface,Art.mat("887969"))
	var rig=HorseRig.new()
	pony.add_child(rig)
	rig.setup(pony)
	rig.cycle=.25 if x>0 else 0.
	rigs.append(rig)

func saddle():
	box(Jade,0,1.27,-.16,.68,.14,.71)
	box(Red,0,1.36,-.12,.53,.08,.55)
	for side in Sides:
		box(Oak,.43*side,.96,-.28,.43,.085,.62)
		link(Oak,Vector3(.56*side,.96,-.21),Vector3(0,1.33,-.23),.046)

func steering():
	var rim=TorusMesh.new()
	rim.outer_radius=.207
	rim.inner_radius=.171
	rim.rings=24
	rim.ring_segments=6
	Art._part(mold,rim,Coal,Vector3.ZERO,Vector3(PI*.5,0,0))
	for j in 3:
		var a=j*TAU/3.
		link(Brass,Vector3.ZERO,Vector3(.184*sin(a),-.184*cos(a),0),.012)
	drum(Brass,0,0,0,.049,.063,2)
	drum(Red,0,0,-.035,.037,.016,2)

func regulator():
	drum(Brass,0,0,0,.062,.1,1)
	drum(Steel,0,.26,0,.021,.52)
	drum(Red,0,.52,0,.035,.17,1)
	for side in Sides:drum(Brass,side*.082,.52,0,.04,.015,1)

func produce():
	box(Honey,0,.22,0,.72,.43,.62)
	for s in Sides:
		for j in 3:
			box("dda260",s*.365,.09+j*.15,0,.03,.128,.61)
			box("d28b44",0,.09+j*.15,s*.31,.75,.123,.04)
		for d in Sides:box("e3b464",s*.321,.24,d*.32,.062,.474,.06)
		box(Jade,s*.386,.22,0,.024,.19,.28)
		box(Ochre,s*.404,.22,0,.017,.104,.104,.785)
	for s in Sides:
		box(Jade,0,.22,s*.344,.25,.176,.012)
		box(Ochre,0,.22,s*.355,.095,.095,.012,0,.785)
	# A shallow curved bunch nestles below the next layer. Share this
	# low-sided silhouette across railcars, road loads, hoist and porter.
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 4:
		var prev=[]
		for point in [[-.303,.537,.013],[-.222,.506,.052],[-.016,.454,.069],[.191,.488,.056],[.297,.536,.016]]:
			var ring=[]
			for k in 5:
				var angle=k*TAU/5.
				ring.append(Vector3((j-1.5)*.149+point[2]*sin(angle),point[1]+point[2]*cos(angle),point[0]))
			if prev:
				for k in 5:
					var k2=(k+1)%5
					for pt in [prev[k],prev[k2],ring[k2],prev[k],ring[k2],ring[k]]:st.add_vertex(pt)
			prev=ring
	st.generate_normals()
	Art._part(mold,st.commit(),"ffc328",Vector3.ZERO)
func load_boxes(slots,scale_by):
	if not molds.has("crate"):
		var preview=unit("crate",produce)
		preview.free()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=molds.crate
	mm.instance_count=slots.size()
	for i in slots.size():mm.set_instance_transform(i,Transform3D(Basis.from_scale(scale_by),slots[i]))
	crates=MultiMeshInstance3D.new()
	crates.multimesh=mm
	add_child(crates)
func fruit_stack(rows,z,y,layers=2):
	var slots=[]
	for level in layers:
		for i in rows:
			for side in Sides:
				slots.append(Vector3(side*.39,y+level*.565,z+(.5*(rows-1)-i)*.675))
	load_boxes(slots,Vector3.ONE)

func cart(length,big):
	var nose=length*.5
	box(Oak,0,.77,0,1.77,.2,length)
	box(Honey,0,1.,nose-.26,1.76,.29,.55)
	for s in Sides:
		for j in 3:
			box(Honey if j<2 else Jade,.84*s,.939+j*.176,-.31,.076,.147,length-.59)
			if s==1:box(Honey,0,.94+j*.176,-nose,1.71,.142,.09)
		for j in 4:box(Oak,s*.904,1.166,-nose+j*(length-.59)/3.,.091,.7,.082)
		for j in 4:
			var z=-nose+j*(length-.59)/3.
			box(Iron,s*.904,1.455,z,.106,.112,.095)
			drum(Brass,s*.965,1.455,z,.036,.036,1,6)
		box(Brass,.883*s,1.355,-.31,.017,.041,length-.59)
		var x=.911 if big else .437
		link(Oak,Vector3(x*s,.75,nose-.27),Vector3(x*s,1.185,nose+1.85),.056)
	for ax in ([-1.04,1.07] if big else [.05]):
		drum(Iron,0,.55 if big else .62,ax,.095,2.,1)

func truck():
	# Brass radiator, flared fenders and painted stakes on a long export bed.
	box(Iron,0,.59,0,1.28,.24,4.94)
	box(Oak,0,.961,-1.15,1.84,.13,2.84)
	box(Jade,0,1.218,1.86,1.147,.83,1.32)
	drum(Jade,0,1.617,1.86,.58,1.29,2).scale.z=.36
	box(Brass,0,1.347,2.52,1.19,.995,.121)
	box(Coal,0,1.347,2.6,.95,.8,.05)
	for i in range(-5,6):box(Steel,i*.078,1.346,2.64,.028,.74,.04)
	drum(Brass,0,1.774,2.65,.099,.061,2)
	drum(Jade,0,1.774,2.687,.078,.024,2)
	box(Ochre,0,1.774,2.705,.078,.078,.014,0,.785)
	drum(Brass,0,1.845,2.353,.065,.143)
	box(Coal,0,.664,2.614,2.03,.155,.168)
	box(Jade,0,.675,2.706,.476,.164,.024)
	for i in 5:box(Rice,.077*(i-2),.675,2.724,.04,.082,.015)
	box(Jade,0,.78,.746,1.745,.13,1.04)
	box(Jade,0,.987,.42,1.60,.415,.34)
	box(Oak,0,1.19,.42,1.61,.14,.36)
	box(Jade,0,1.779,.236,1.71,1.29,.09)
	box(Ochre,0,2.49,.764,1.955,.136,1.434)
	box(Jade,0,2.575,.76,1.819,.07,1.285)
	box(Brass,0,1.66,1.313,1.715,.043,.052)
	link(Iron,Vector3(.35,1.67,.918),Vector3(.35,1.42,1.24),.031)
	for ax in [-1.61,1.78]:drum(Iron,0,.468,ax,.064,1.97,1)
	for s in Sides:
		for i in 5:
			drum(Brass,s*.542,1.003+i*.175,2.59,.026,.028,2,6)
		drum(Steel,s*.844,.663,2.704,.046,.046,2,6)
		for j in 3:
			box(Surf if j else Jade,.876*s,1.106+.19*j,-1.15,.106,.157,2.85)
			if s==1:box(Jade,0,1.106+.19*j,-2.566,1.85,.157,.09)
		for i in 5:box(Honey,.944*s,1.349,-2.507+i*.674,.071,.748,.089)
		box(Brass,s*.86,1.639,.836,.06,.058,1.123)
		box(Jade,s*.836,1.338,.751,.096,.374,1.108)
		box(Ochre,s*.9,1.35,.705,.033,.194,.194,.785)
		# Coach trim, a brass latch and wing mirror above the cab.
		box(Brass,s*.898,1.472,.399,.049,.04,.139)
		box(Brass,s*.898,1.175,.737,.048,.028,1.1)
		link(Iron,Vector3(.835*s,1.92,1.293),Vector3(1.052*s,1.993,1.293),.02)
		drum(Iron,1.089*s,2.011,1.293,.089,.054,2)
		drum("a5c3cb",1.089*s,2.011,1.261,.071,.015,2)
		for j in 5:
			for h in [1.133,1.544]:drum(Brass,s*.99,h,-2.507+j*.674,.029,.03,1,6)
		for z in [.268,1.317]:box(Jade,s*.815,1.976,z,.074,.984,.067)
		box(Coal,s*.96,.663,.562,.35,.09,1.28)
		box(Coal,s*.957,1.022,1.81,.505,.093,1.302)
		box(Coal,s*.957,.83,1.092,.498,.09,.562,-1.04)
		for j in 6:box(Iron,s*.579,1.35,1.56+j*.116,.038,.362,.045,.25)
		drum(Brass,.772*s,1.302,2.384,.178,.284,2)
		drum("ffefb9",.772*s,1.302,2.54,.128,.044,2)
		drum(Red,.697*s,.84,-2.594,.084,.079,2)

func couplers():
	for side in Sides:
		box(Coal,0,.654,2.62*side,.16,.14,.4)
		for x in Sides:drum(Iron,x*.565,.683,side*2.566,.118,.207,2)

func wagon():
	couplers()
	box(Iron,0,.754,0,1.67,.188,4.976)
	box(Honey,0,.945,0,1.986,.129,4.989)
	for z in [-1.96,-1.12,1.12,1.96]:drum(Coal,0,.35,z,.071,1.75,1)
	for s in Sides:
		for j in 4:
			box("a34e32",.938*s,1.12+j*.195,0,.119,.172,4.95)
			box("91432a",0,1.12+j*.195,2.429*s,1.89,.172,.096)
		for i in 6:
			box(Iron,1.029*s,1.351,-2.4+.96*i,.061,.976,.088)
			for y in [1.015,1.721]:
				drum(Brass,1.065*s,y,-2.4+.96*i,.03,.035,1,6)
		box(Ochre,1.014*s,1.811,0,.087,.07,4.96)
		box(Jade,1.025*s,1.379,0,.09,.58,1.06)
		box(Ochre,1.074*s,1.379,0,.025,.34,.34,.785)
		for z in [-1.54,1.54]:
			box(Iron,.873*s,.434,z,.117,.26,1.19)
			for a in [-.423,.423]:drum(Brass,.94*s,.363,z+a,.074,.029,1)

func engine():
	couplers()
	box(Red,0,.827,0,1.173,.267,4.974)
	box(Iron,0,1.211,0,1.991,.131,4.943)
	for ax in [-1.62,-.39,.84,1.98]:
		drum(Coal,0,.36 if ax>1. else .59,ax,.078,1.582,1)
	drum(Jade,0,1.853,.423,.642,3.52,2,24)
	for j in [-.719,-.112,.57,1.282,1.894]:
		drum(Brass,0,1.853,j,.663,.069,2,24)
	drum(Coal,0,1.853,1.901,.657,.658,2,24)
	drum(Brass,0,1.853,2.248,.588,.073,2,24)
	drum(Iron,0,1.853,2.31,.514,.108,2,24)
	drum(Brass,0,1.853,2.384,.18,.072,2)
	for i in 12:
		var a=TAU*i/12
		drum(Steel,.419*cos(a),1.853+.419*sin(a),2.378,.035,.056,2,6)
	# Flared spark arrestor, safety bonnet and headlamp.
	drum(Coal,0,2.666,1.35,.206,.54)
	Art._tube(mold,.212,.352,.352,Iron,Vector3(0,3.067,1.35))
	drum(Brass,0,3.239,1.35,.358,.07)
	drum(Coal,0,3.284,1.35,.325,.059)
	drum(Brass,0,2.605,.135,.266,.319)
	round_part(Brass,Vector3(0,2.762,.135),Vector3(.532,.298,.532))
	drum(Brass,0,2.578,2.02,.197,.286,2)
	drum("ffefb9",0,2.578,2.174,.154,.047,2)
	box(Jade,0,1.38,-1.692,1.94,.206,1.608)
	box(Jade,0,1.664,-2.,1.652,.33,.54)
	for side in Sides:box(Jade,.91*side,1.696,-1.692,.12,.878,1.608)
	box(Red,0,3.254,-1.7,2.21,.135,1.938)
	box(Oak,0,3.345,-1.7,1.998,.064,1.795)
	box(Oak,0,1.919,-2.,1.685,.204,.56)
	for s in Sides:
		for j in 3:
			box(Iron,s*1.008,.672+.185*j,-2.12,.154,.063,.497)
		link(Brass,Vector3(s*.919,1.058,-2.44),Vector3(s*.919,2.433,-2.44),.038)
		for j in 6:
			drum(Brass,.978*s,1.361,-2.35+.264*j,.031,.04,1,6)
		box(Brass,1.004*s,2.15,-1.695,.063,.085,1.611)
		for z in [-2.437,-.943]:box(Jade,s*.894,2.644,z,.131,1.181,.126)
		box(Ochre,.981*s,1.715,-1.71,.093,.446,.446,.785)
		link(Brass,Vector3(.748*s,1.841,-.9),Vector3(.748*s,1.841,1.937),.042)
		drum(Steel,s*.874,.78,1.69,.193,.713,2)
		for j in 6:
			link(Red,Vector3(.165*j*s,.876,2.33),Vector3(.19*j*s,.327,2.77-.066*j),.043)
func crank():
	for s in Sides:
		box(Steel,.848*s,0,-.39,.085,.128,2.61)
		for z in [-1.62,-.39,.84]:drum(Brass,.889*s,0,z,.087,.068,1)
func vapor():
	# Share the same soft particles as the rest of the world. A single
	# instanced quad batch keeps the plume cheap even with several trains.
	if not molds.has("vapor"):
		var mat=StandardMaterial3D.new()
		mat.albedo_texture=preload("res://scripts/fx/fx.gd")._glow()
		mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale=true
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo=true
		var quad=QuadMesh.new()
		quad.material=mat
		molds.vapor=quad
	steam=MultiMesh.new()
	steam.transform_format=MultiMesh.TRANSFORM_3D
	steam.use_colors=true
	steam.mesh=molds.vapor
	steam.instance_count=11
	var plume=MultiMeshInstance3D.new()
	plume.multimesh=steam
	plume.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plume)
