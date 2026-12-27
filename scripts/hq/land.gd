extends Node3D
## Home is a continuous height field, sampled at the same triangles for cursor,
## actor and road placement. Vegetation can be removed without rebuilding a forest.
const Art=preload("res://scripts/town/town_art.gd")
const Rig=preload("res://scripts/anim/frontier_rig.gd")
const PLANTS="res://assets/models/nature/plants/"
const GroundShader=preload("res://scripts/hq/land_ground.gdshader")
const WaterShader=preload("res://scripts/hq/land_water.gdshader")
const Houses=preload("res://scripts/hq/land_houses.gd")
const NW=Vector2(-440,-720)
const STEP=2.
const SIDE=441
var g
var terrain=Node3D.new()
var town=Node3D.new()
var residents=Node3D.new()
var materials=Houses.new()
var bodies={}
var structures={}
var revision=0
var heights=PackedFloat32Array()
var flora={}
var gardens=[]
var garden_revision=-1
var noise=FastNoiseLite.new()
var seed_used=-1
var last_sync=0.
var clock=0.
var crossings=[]
var disabled=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.0001),Vector3(0,-10,0))

func setup(game):
	g=game
	add_child(terrain)
	add_child(town)
	add_child(residents)
	restore()

func restore():
	crossings.clear()
	if seed_used!=int(g.s.seed) or heights.is_empty():
		seed_used=int(g.s.seed)
		for c in terrain.get_children(): c.free()
		flora.clear()
		gardens.clear()
		garden_revision=-1
		noise.seed=seed_used
		noise.frequency=.012
		noise.fractal_octaves=3
		surface()
		jungle()
	for key in flora: _apply_clear(key)
	for store in [town,residents]:
		for c in store.get_children(): c.free()
	structures.clear()
	bodies.clear()
	refresh()

func river(z:float)->float:
	return 171.+cos(z*.016)*33.+sin(z*.046)*11.+sin(seed_used*.01)*18.

func elevation(x:float,z:float,bank:float)->float:
	var n=noise.get_noise_2d(x,z)
	var shore=80.+smoothstep(56.,210.,absf(x))*(4.+sin(x*.047)*9.+n*14.)
	var radius=Vector2(x,z).length()
	var inland=smoothstep(105.,230.,radius)
	var foothills=smoothstep(135.,360.,-z)*smoothstep(25.,115.,absf(x))
	var mountains=foothills*(15.+36.*n+13.*sin(x*.033-z*.02))
	var ridge=smoothstep(475.,690.,-z)*(29.+48.*n+10.*cos(.042*x))
	var h=1.85+inland*maxf(-.4,2.+3.*n+mountains+ridge)
	# A gradual approach to the river valley and raised pasture.
	var dx=absf(x-bank)
	h=lerpf(.93,h,smoothstep(14.,90.,dx))
	h=lerpf(-1.5,h,smoothstep(5.,11.,dx))
	return minf(h,lerpf(-2.,1.88,smoothstep(-13.,16.,shore-z))+maxf(0.,h-1.88)*smoothstep(16.,42.,shore-z))

func height_at(p:Vector2)->float:
	if heights.is_empty():return elevation(p.x,p.y,river(p.y))
	var v=(p-NW)/STEP
	var i=clampi(floori(v.x),0,SIDE-2)
	var j=clampi(floori(v.y),0,SIDE-2)
	var k=i+j*SIDE
	var a=heights[k]
	var b=heights[k+1]
	var c=heights[k+SIDE]
	var d=heights[k+SIDE+1]
	var x=clampf(v.x-i,0.,1.)
	var y=clampf(v.y-j,0.,1.)
	if x+y<=1.:return a+(b-a)*x+(c-a)*y
	return d+(c-d)*(1.-x)+(b-d)*(1.-y)

func ground(p:Vector2)->Vector3:
	var h=height_at(p)
	if h<1.:
		for deck in crossings:
			if deck[0].has_point(p): h=maxf(h,deck[1])
	return Vector3(p.x,h,p.y)

func _tile(p:Vector2)->String:
	return "%d,%d"%[roundi(p.x*.1),roundi(p.y*.1)]

func zone(p:Vector2)->String:
	if absf(p.x)>400. or p.y< -680. or p.y>120. or height_at(p)<.08:return "water"
	if g.s.cleared.has(_tile(p)):return "plain"
	var tile=Vector2(roundi(p.x*.1),roundi(p.y*.1))*10.
	if height_at(tile)<.35: return "plain"
	return _wild(tile)

func _wild(p:Vector2)->String:
	if absf(p.x)<10. or p.length()<108. or p.y>68.:return "plain"
	var patch=noise.get_noise_2d(p.x*1.64+47,p.y*1.64)
	if p.distance_to(Vector2(-126,-52))<26. or p.distance_to(Vector2(100,-117))<32.: return "rock"
	if p.distance_to(Vector2(113,5))<32. or p.distance_to(Vector2(-61,-123))<30.: return "forest"
	if height_at(p)>14. and patch>-.12 or patch>.54:return "rock"
	if patch<-.03 and absf(p.x-river(p.y))>12.:return "forest"
	return "plain"

func set_cleared(p:Vector2):
	var key=_tile(p)
	g.s.cleared[key]=true
	_apply_clear(key)

func _apply_clear(key):
	for ref in flora.get(key,[]):
		ref[0].set_instance_transform(ref[1],disabled if g.s.cleared.has(key) else ref[2])

func surface():
	var vs=PackedVector3Array()
	var ns=PackedVector3Array()
	var ind=PackedInt32Array()
	vs.resize(SIDE*SIDE)
	ns.resize(vs.size())
	heights.resize(vs.size())
	ind.resize((SIDE-1)*(SIDE-1)*6)
	for j in SIDE:
		var z=NW.y+j*STEP
		var bank=river(z)
		for i in SIDE:
			var x=NW.x+i*STEP
			var k=j*SIDE+i
			heights[k]=elevation(x,z,bank)
			vs[k]=Vector3(x,heights[k],z)
	for j in SIDE:
		for i in SIDE:
			var k=i+j*SIDE
			ns[k]=Vector3(heights[maxi(0,k-1)]-heights[mini(k+1,vs.size()-1)],STEP*2.,heights[maxi(k-SIDE,0)]-heights[mini(k+SIDE,vs.size()-1)]).normalized()
			if i==SIDE-1 or j==SIDE-1:continue
			var o=(j*(SIDE-1)+i)*6
			ind[o]=k
			ind[o+1]=k+1
			ind[o+2]=k+SIDE
			ind[o+3]=k+1
			ind[o+4]=k+SIDE+1
			ind[o+5]=k+SIDE
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=vs
	arr[Mesh.ARRAY_NORMAL]=ns
	arr[Mesh.ARRAY_INDEX]=ind
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var mat=ShaderMaterial.new()
	mat.shader=GroundShader
	var noise_tex=load("res://assets/textures/terrain/village_height_b.jpg")
	mat.set_shader_parameter("noise_tex",noise_tex)
	for id in ["grass","rock","sand","earth"]:
		mat.set_shader_parameter(id,load("res://assets/textures/terrain/village_"+id+".jpg"))
	var base=MeshInstance3D.new()
	base.mesh=mesh
	base.material_override=mat
	terrain.add_child(base)
	var water=MeshInstance3D.new()
	var sea=PlaneMesh.new()
	sea.size=Vector2(2200,2200)
	water.mesh=sea
	var foam=ShaderMaterial.new()
	foam.shader=WaterShader
	foam.set_shader_parameter("noise_tex",noise_tex)
	water.material_override=foam
	water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.add_child(water)

func jungle():
	var r=RandomNumberGenerator.new()
	r.seed=seed_used
	var batches={}
	for j in range(-68,9):
		for i in range(-40,41):
			var p=Vector2(i*10,j*10)
			var h=height_at(p)
			if h<.35:continue
			var region=_wild(p)
			var points=[]
			if region=="forest":
				for n in 3:points.append(["mango","ceiba","flametree","raintree","mango","jacaranda"][r.randi()%6])
				points.append("fern")
			elif region=="rock":
				for n in 1+(r.randi()%3):points.append("ore")
			elif h<1.52 and absf(p.x)>16. and r.randf()<.6:
				points.append("palm_1")
			elif absf(p.x)>8.:
				points.append("grass")
				if p.length()>100 and r.randf()<.36:points.append("hibiscus" if r.randf()<.4 else "fern")
			for n in points.size():
				var q=p+Vector2.from_angle(n*TAU/3.+.34+r.randf()*.65)*r.randf_range(1.9,4.35)
				var pos=ground(q)
				if pos.y<.1:continue
				var id=points[n]
				var size=r.randf_range(.62,1.2)
				var basis=Basis(Vector3.UP,TAU*r.randf()).scaled(Vector3.ONE*size)
				if id=="ore":
					basis=basis.rotated(Vector3.RIGHT,r.randf_range(-.52,.52)).scaled(Vector3(r.randf_range(1.85,3.2),r.randf_range(1.15,3.),r.randf_range(1.4,2.95)))
				pos.y-=.17 if id!="grass" else .01
				var xf=Transform3D(basis,pos)
				var label="%s:%d:%d"%[id,floori(q.x/120.),floori(q.y/120.)]
				if not batches.has(label):batches[label]=[]
				batches[label].append([_tile(p),xf])
	# Small groves and planted borders give the central clearing a recognizable
	# waterfront. Kept separate from harvestable forest so expansion stays free.
	var anchors=[[-79,16],[-75,-12],[-62,-19],[-42,33],[-31,44],[-39,-15],[-16,-12],[-15,17],
		[-9,5],[8,9],[20,-8],[36,6],[38,17],[23,28],[10,34],[28,46],[8,51],[-11,47]]
	for x in range(-105,106,14):
		if abs(x)>9:anchors.append([x,64+r.randf_range(-5,4)])
	for i in 48:
		var angle=r.randf_range(PI,TAU+.55)
		var p=Vector2.from_angle(angle)*r.randf_range(62,104)
		if absf(p.x)>10 and (p.x>8 or p.y< -26 or p.x< -80):anchors.append([p.x,p.y])
	for a in anchors:
		var anchor=Vector2(a[0],a[1])
		for i in 7:
			var p=anchor+Vector2.from_angle(r.randf()*TAU)*r.randf_range(.2,3.8)
			var id=["hibiscus","croton","fern","bougain"][i%4]
			if i==0:
				p=anchor
				id="palm_1" if p.y>36 or p.length()<44 else ["mango","jacaranda","flametree","palm_0"][r.randi()%4]
			if height_at(p)<.55:continue
			var label=id+":garden"
			if not batches.has(label):batches[label]=[]
			var scale_factor=r.randf_range(.76,1.15) if i>0 or p.length()>44 else .72
			var basis=Basis(Vector3.UP,TAU*r.randf()).scaled(Vector3.ONE*scale_factor)
			batches[label].append(["garden",Transform3D(basis,ground(p)-Vector3.UP*.07)])
	var shape=SphereMesh.new()
	shape.radial_segments=6
	shape.rings=3
	shape.radius=1.
	shape.height=2.
	var data_rock=shape.surface_get_arrays(0)
	var pts=data_rock[Mesh.ARRAY_VERTEX]
	for i in pts.size():
		var v=pts[i]
		v.y=minf(v.y,.74+v.x*.08)
		v.x+=v.y*.28
		pts[i]=v*(1.+.21*sin(9.*v.z+v.y))
	data_rock[Mesh.ARRAY_VERTEX]=pts
	var stone=ArrayMesh.new()
	stone.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data_rock)
	var mineral=StandardMaterial3D.new()
	mineral.albedo_texture=preload("res://assets/textures/terrain/village_rock.jpg")
	mineral.albedo_color=Color("c9b6a7")
	stone.surface_set_material(0,mineral)
	for key in batches:
		var id=key.get_slice(":",0)
		var trees=id not in ["grass","ore","fern","hibiscus","bougain","croton"]
		var data=batches[key]
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=stone if id=="ore" else load(PLANTS+id+("_2" if trees and data[0][1].origin.length()>255 else "_1")+".res")
		mm.instance_count=data.size()
		for i in data.size():
			var tile=data[i][0]
			mm.set_instance_transform(i,data[i][1])
			if tile=="garden":
				var point=data[i][1].origin
				gardens.append([mm,i,data[i][1],Vector2(point.x,point.z)])
				continue
			if not flora.has(tile):flora[tile]=[]
			flora[tile].append([mm,i,data[i][1]])
		var stand=MultiMeshInstance3D.new()
		stand.multimesh=mm
		if id!="ore":stand.material_override=preload("res://assets/models/village/foliage.tres")
		if not trees and id!="ore":
			stand.visibility_range_end=180.
			stand.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		terrain.add_child(stand)

func refresh():
	var live={}
	crossings.clear()
	for b in g.s.buildings:
		if b.hp>0 and b.progress>=1:
			if b.kind=="bridge":
				crossings.append([Rect2(b.x-2,b.z-2,4,4),.98])
			elif b.kind in ["dock","shipyard"]:
				var half=Vector2(3,14) if int(b.get("turn",0))%2==0 else Vector2(14,3)
				var center=Vector2(b.x,b.z)+Vector2.DOWN.rotated(-b.get("turn",0)*PI*.5)*14.
				crossings.append([Rect2(center-half,half*2),.95])
		var id=int(b.id)
		var code=hash([b.kind,b.x,b.z,b.get("turn",0),b.get("strain",""),floori(b.progress*10),b.hp<=0])
		live[id]=true
		if structures.has(id):
			if structures[id].code==code:continue
			structures[id].node.free()
		revision+=1
		var model=materials.make(b,self)
		model.name=b.kind+"_"+str(id)
		town.add_child(model)
		structures[id]={"node":model,"code":code}
	for id in structures.keys():
		if live.has(id):continue
		structures[id].node.free()
		structures.erase(id)
		revision+=1
	if garden_revision!=revision:
		garden_revision=revision
		var boxes=[]
		for b in g.s.buildings:
			var size=Site.size_of(b)
			var at=Vector2(b.x,b.z)
			if at.length()<130.:boxes.append(Rect2(at-size*.5,size).grow(.45))
		for plant in gardens:
			var hidden=false
			for box in boxes:
				if box.has_point(plant[3]):
					hidden=true
					break
			plant[0].set_instance_transform(plant[1],disabled if hidden else plant[2])
	_populate()

const JOBS={"farmer":"farm","lumberjack":"lumber","miner":"mine","recruiter":"radio","scout":"scout","salesperson":"dock","botanist":"lab","guard":"tower","builder":"mill","idle":"well"}
const Site=preload("res://scripts/hq/catalog.gd")
func _populate():
	var stations={}
	for b in g.s.buildings:
		if b.hp<=0: continue
		var kind="construction" if b.progress<1 else b.kind
		if not stations.has(kind):stations[kind]=[]
		stations[kind].append(b)
	var assigned={}
	var live={}
	var drivers=[]
	if g.get("economy") and g.economy.has_method("driver_ids") and g.economy.get("g"):drivers=g.economy.driver_ids()
	for person in g.s.people:
		if person.status!="active" or person.id in drivers:continue
		var id=int(person.id)
		var job=person.role
		var kind=JOBS.get(job,"well")
		if job=="builder" and stations.has("construction"):kind="construction"
		if not stations.has(kind):kind="office"
		if not stations.has(kind):continue
		if live.size()>=48:break
		live[id]=true
		var slot=assigned.get(kind,0)
		var b=stations[kind][slot%stations[kind].size()]
		assigned[kind]=slot+1
		if not bodies.has(id):
			var host=Node3D.new()
			residents.add_child(host)
			var actor=Art.person("villager_"+"abcd"[id%4],"")
			host.add_child(actor)
			var rig=Rig.new()
			host.add_child(rig)
			rig.setup(actor)
			bodies[id]={"body":host,"rig":rig,"wait":.09*float(id%5),"gesture":""}
		var data=bodies[id]
		data.center=Vector2(b.x,b.z)
		data.radius=Site.size_of(b).y*.5+.9
		data.side=1 if (id%2==0 or kind in ["farm","dock"]) else -1
		data.width=minf(5.,Site.size_of(b).x*.42)
		data.role=job
		data.line=1 if kind=="construction" else 0
	for id in bodies.keys():
		if live.has(id): continue
		bodies[id].body.free()
		bodies.erase(id)

func frame(dt):
	residents.visible=not g.battle
	if not residents.visible or not visible:return
	clock+=dt
	for id in bodies:
		var info=bodies[id]
		info.wait+=dt
		var obj=info.body
		var far=g.camera and g.camera.global_position.distance_squared_to(obj.position)>1500.
		if info.wait<(.15 if far else .03):continue
		var duration=info.wait
		info.wait=0.
		var phase=fmod(id*3.21+clock,17.)
		var walk=phase<5. or (phase>=9. and phase<14.)
		var u=clampf(phase/5.,0.,1.)-clampf((phase-9.)/5.,0.,1.)
		var pos=info.center+Vector2((2*u-1.)*info.width,info.side*info.radius)
		var gesture=""
		if not walk:
			gesture={"farmer":"pick","builder":"hoe" if info.line else "wipe_brow","lumberjack":"wipe_brow","miner":"hoe","salesperson":"count_coins","guard":"salute","scout":"point","botanist":"plant"}.get(info.role,"talk")
		if info.gesture!=gesture:
			if gesture=="":info.rig.stop_gesture()
			else:info.rig.play_gesture(gesture,true)
			info.gesture=gesture
		obj.position=ground(pos)
		obj.rotation.y=(PI*.5 if phase<5. else -PI*.5) if walk else (PI if info.side>0 else 0.)
		var v=obj.basis.z*info.width*.4 if walk else Vector3.ZERO
		info.rig.update({"velocity":v},minf(.15,duration))

func tick(hours):
	last_sync+=hours
	if last_sync>=1.:
		last_sync=0.
		refresh()
