extends Node3D
## The quay handles crates staged for export. These models only mirror the
## ledger. Trade remains authoritative for sailing, cargo and payment.
const VL=preload("res://scripts/world/village_layout.gd")
const Ships=preload("res://scripts/world/industrial_ships.gd")
const Village=preload("res://scripts/world/village.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Bake=preload("res://scripts/build/component_mesh.gd")
const FreightModel=preload("res://scripts/town/vehicle_art.gd")
const Brass="d99e37"
const Iron="243845"
const Red="b93726"
const Jade="176c5f"
const Deck={"schooner":1.84,"coaster":1.84,"freighter":3.32,"liner":3.72}
var w
var base:Vector3
var stack:MultiMeshInstance3D
var crate_mesh:Mesh
var gantry:MeshInstance3D
var trolley:MeshInstance3D
var hook:MeshInstance3D
var cable:MeshInstance3D
var crate:MeshInstance3D
var boats={}
var clock:=0.
var staged:=0
var scheduled={}
var loaded={}
var schedule_in=0.
var loading_day=-1
var refresh_in:=0.
var model:Node3D

func setup(world):
	w=world
	name="ExportQuay"
	# Two separate trusses keep the pier passage beneath the traveling block clear.
	base=VL.at(VL.SHIP)+Vector3(6.8,0,-9.6)
	base.y=Village.DECK
	var tool=FreightModel.new()
	var sample=tool.unit("crate",tool.produce)
	crate_mesh=sample.mesh
	tool.free()
	stack=cargo(self,Vector3(-1.17,.025,.33),3,4,3,1.)
	crane()
	set_process(true)

func part(mesh,host):
	var node=MeshInstance3D.new()
	host.add_child(node)
	node.mesh=mesh
	return node

func cargo(host,origin,across,deep,layers,factor):
	var inst=MultiMeshInstance3D.new()
	host.add_child(inst)
	inst.multimesh=MultiMesh.new()
	var mm=inst.multimesh
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=crate_mesh
	mm.instance_count=across*deep*layers
	mm.visible_instance_count=0
	for i in mm.instance_count:
		var idx=i%(across*deep)
		var rel=Vector3((idx%across-(across-1)*.5)*.8,.57*floori(i/float(deep*across)),(floori(idx/float(across))-(deep-1)*.5)*.705)
		mm.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*factor),origin+rel*factor))
	return inst

func box(x,y,z,a,b,c,color):
	Art._box(model,Vector3(a,b,c),color,Vector3(x,y,z))
func rod(a,b,r,tint):
	var item=Art._tube(model,r,r,a.distance_to(b),tint,(a+b)*.5,Vector3.ZERO,6)
	item.quaternion=Quaternion(Vector3.UP,a.direction_to(b))
func assemble():
	var m=part(Bake.bake(model.get_children()),self)
	model.free()
	m.visibility_range_end=170.
	model=Node3D.new()
	return m

func crane():
	model=Node3D.new()
	for side in [-1,1]:
		var x=side*.765
		for z in [1.5,4.81]:
			box(x,3.23,z,.205,6.46,.222,Jade)
			box(x,.34,z,.412,.68,.37,Iron)
			box(x,.79,z,.26,.17,.28,Brass)
			rod(Vector3(x,5,z),Vector3(x,6.41,z+side*1.15),.078,Iron)
		box(x,6.46,3.19,.18,.185,10.7,Jade)
		box(x,7.28,3.19,.162,.127,10.7,Brass)
		for j in 14:
			var z=-2.16+.762*j
			rod(Vector3(x,6.47,z),Vector3(x,7.28,z+.381),.063,Iron)
			rod(Vector3(x,7.28,z+.381),Vector3(x,6.47,z+.762),.063,Iron)
	for j in 8:box(0,7.26,-2.06+j*1.5,1.65,.143,.16,Jade)
	for z in [1.5,4.81]:
		box(0,6.29,z,1.73,.159,.187,Iron)
		box(0,5.99,z,1.66,.26,.18,Brass)
	gantry=assemble()
	gantry.global_position=base
	box(0,0,0,1.39,.36,.724,Red)
	for s in [-1,1]:
		for z in [-.26,.26]:
			Art._tube(model,.174,.174,.18,Iron,Vector3(.715*s,.13,z),Vector3(0,0,PI/2))
	box(0,-.204,0,.68,.23,.48,Brass)
	trolley=assemble()
	box(0,0,0,1.04,.09,.89,"794732")
	for s in [-1,1]:
		for z in [-.407,.407]:
			rod(Vector3(.483*s,.03,z),Vector3(0,1.04,0),.028,"d4af7d")
	box(0,1.06,0,.18,.18,.16,Brass)
	hook=assemble()
	model.free()
	cable=Art._tube(self,.027,.027,1.,Iron,Vector3.ZERO)
	crate=part(crate_mesh,hook)
	crate.position.y=.046
	crate.scale=Vector3.ONE*1.14
	stage(0.)


# Use the same manifest as the dispatcher. Only the visual load counters
# change here. A cancelled or redirected order releases its deck space.
func plan_load():
	var t=w.town
	var tr=t.trade
	var stock=t.crates_at("ship")
	staged=stock.size()
	scheduled.clear()
	if loading_day!=t.day or staged==0:
		loaded.clear()
		loading_day=t.day
		clock=0.
	if staged==0:return
	var queue=tr.open_contracts()
	var first=tr.contract(tr.loading)
	if first in queue:
		queue.erase(first)
		queue.push_front(first)
	var rows={}
	for order in queue:rows[order.id]={"left":tr.still_needed(order)}
	for batch in tr.manifests(queue,stock,tr.next_sailing(),rows,tr.fleet()):
		scheduled[batch.hull]=scheduled.get(batch.hull,0)+batch.count
	for i in loaded.keys(): loaded[i]=mini(loaded[i],scheduled.get(i,0))

func stage(dt):
	var berth=VL.at(VL.SHIP)
	var moored=w.ship.visible and absf(w.ship.global_position.x-berth.x)<.1 and absf(w.ship.global_position.z-berth.z)<.1
	var hoist=moored and loaded.get(0,0)<scheduled.get(0,0)
	var working=hoist and w.live and not w._moored.is_empty()
	var prior=clock
	if working or clock>=3.65:clock+=dt
	else:clock=0.
	if prior<3.65 and clock>=3.65 and working:
		loaded[0]=mini(scheduled[0],loaded.get(0,0)+ceili(scheduled[0]/12.))
	if clock>=6.:clock=0.
	# Offshore berths use lighters. Show their lots accumulating as well.
	for i in scheduled:
		if i!=0:loaded[i]=minf(scheduled[i],loaded.get(i,0.)+dt*maxf(.5,scheduled[i]/30.))
	var t=clock
	var along=smoothstep(1.3,2.85,t)-smoothstep(4.4,5.99,t)
	var end=0.
	if t>0. and not w._moored.is_empty():
		end=Deck[w._moored[0]]+VL.RL.SEA-base.y+.65
	# Hook parks high with no staged fruit.
	var high=4.57
	var bottom=high-(high-.11)*(smoothstep(0.,.48,t)-smoothstep(.56,1.28,t))-(high-end)*(smoothstep(2.86,3.51,t)-smoothstep(3.68,4.39,t))
	trolley.global_position=base+Vector3(0,6.22,-1.27+9.23*along)
	hook.global_position=Vector3(trolley.global_position.x,base.y+bottom,trolley.global_position.z)
	cable.scale.y=maxf(.05,6.-bottom-1.04)
	cable.global_position=hook.global_position+Vector3.UP*(1.04+cable.scale.y*.5)
	crate.visible=working and t>.47 and t<3.65
	stack.global_position=base
	var waiting=staged-int(crate.visible)
	for aboard in loaded.values():waiting-=int(aboard)
	stack.multimesh.visible_instance_count=clampi(waiting,0,36)

func equip(hull,kind):
	var host=Node3D.new()
	host.name="SailingDetail"
	hull.add_child(host)
	var size:Vector3=Ships.DIMENSIONS[kind]
	var freight=kind=="freighter"
	var aboard=cargo(host,Vector3(0,Deck[kind]+(.72 if freight else 0),{"schooner":-6.84,"coaster":-7.54,"freighter":-8.78,"liner":-14.89}[kind]),4 if freight else 3,5 if freight else 2,3,1.16)
	var wake=Node3D.new()
	host.add_child(wake)
	preload("res://scripts/town/bow_wave.gd").attach(wake,size.x,size.z,.083)
	var smoke=[]
	if kind!="schooner":
		# Shared low-poly template with the locomotive exhaust.
		var tool=FreightModel.new()
		var shape=tool.unit("steam",tool.vapor).mesh
		tool.free()
		for i in 6:
			var puff=part(shape,wake)
			puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			smoke.append(puff)
	return {"host":host,"cargo":aboard,"wake":wake,"kind":kind,"smoke":smoke}

func _process(dt):
	if not w:return
	var eye=get_viewport().get_camera_3d()
	if not is_instance_valid(w.ship) or w._moored.is_empty() or not eye or eye.global_position.distance_squared_to(base)>265.*265.:
		if visible:
			# Hull details are parented to moving ships, outside this subtree.
			for art in boats.values():
				if is_instance_valid(art.host): art.host.hide()
		visible=false
		return
	visible=true
	refresh_in-=dt
	schedule_in-=dt
	if refresh_in<=0:
		if w.town.count("ship")!=staged or schedule_in<=0:
			plan_load()
			schedule_in=1.5
		refresh_in=.36
	stage(dt)
	for old in boats.keys():
		if not is_instance_valid(old):boats.erase(old)
	var stamp=w.town.trade.now()
	for i in w._moored.size():
		var hull=w.ship if i==0 else w._fleet[i-1]
		var kind=w._moored[i]
		if boats.has(hull) and boats[hull].kind!=kind:
			boats[hull].host.queue_free()
			boats.erase(hull)
		if not boats.has(hull):boats[hull]=equip(hull,kind)
		var art=boats[hull]
		art.host.show()
		var departing=false
		var total=0
		var elapsed=0.
		if hull.visible:
			for voyage in w.town.trade.voyages:
				if voyage.get("hull",-1)!=i or stamp<voyage.sail or stamp>voyage.arrive:continue
				if stamp-voyage.sail<30.:
					departing=true
					elapsed=stamp-voyage.sail
					total+=int(voyage.good)+int(voyage.bad)
		if not departing and hull.visible:total=int(loaded.get(i,0))
		art.cargo.multimesh.visible_instance_count=mini(total,art.cargo.multimesh.instance_count)
		art.wake.visible=departing
		if not departing:continue
		art.wake.position.y=.025*sin(elapsed*2.)
		for j in art.smoke.size():
			var a=fposmod(elapsed*.42+j/6.,1.)
			art.smoke[j].position=Vector3(0,{"coaster":9.,"freighter":10.7,"liner":12.8}[kind]+a*3.6,1.27+a*5.)
			art.smoke[j].scale=Vector3.ONE*maxf(.005,(.7+a)*sin(a*PI))
