extends Node3D
## The mountain market, mill, nursery, trail and two horses.
const Road = preload("res://scripts/world/north_road.gd")
const Art = preload("res://scripts/town/town_art.gd")
const Rig = preload("res://scripts/anim/horse_rig.gd")
const VL = preload("res://scripts/world/village_layout.gd")
var co: Node
var village: Node
var land: Node
var flag: MeshInstance3D
var signboard: Label3D
var clinic: Node3D
var bridge: Node3D
var wheel: Node3D
var mill_text: Label3D
var plants := []
var stages := []
var wagon := Node3D.new()
var pony: Node3D
var harness: Node
var ride_rig: Node
var load_box: Node3D
var path := Curve3D.new()
var axles := []
var seat := Vector3(0,.45,.78)
var run_pos := Vector3.ZERO

func point(pos: Vector2) -> Vector3:
	return Vector3(pos.x,land.ground_height(pos.x,pos.y),pos.y)

func loc(p: Vector2) -> Vector3:
	return point(Road.CENTER+p)

func node(at: Vector3) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.position=at
	return n

func words(host: Node3D,txt: String,y: float,reach:=32.) -> Label3D:
	var label := Label3D.new()
	host.add_child(label)
	label.text=txt
	label.position.y=y
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate=Color("fff6bf")
	label.pixel_size=.005
	label.font_size=34
	label.outline_size=10
	label.visibility_range_end=reach
	return label

func setup(company: Node) -> void:
	co=company
	village=co.main.world.village
	land=co.world._terrain
	for i in Road.HOMES.size():
		var pos: Vector2=Road.HOMES[i]
		var hut: Node3D=village._place("hut_a" if i%2 else "hut_b",loc(pos),atan2(-pos.x,-pos.y)*.56,240.)
		hut.set_instance_shader_parameter("tint", Color(["f7956b","f5ce68","68cbbb","ce7790","78accc","c7db75"][i]))
		village._solid(hut,Vector3(0,1.6,-.45),Vector3(4.9,3.2,4.2))
		for dx in [-3.,3.]:
			village._place("pot",loc(pos+Vector2(dx,1.)),pos.x,85.)
	for p in [Vector2(-5,-4),Vector2(5,-4),Vector2(-5,6),Vector2(5,6),Vector2(4,25),Vector2(-4,25),Vector2(-12,-10)]:
		village._place("lamp",loc(p),p.x,140.)
		village._light(loc(p)+Vector3.UP*2.77)
	for q in [[Vector2(-7,-1),"stall_a",1.57],[Vector2(6,-1),"stall_b",-1.57],[Road.DEPOT,"stall_b",0.],[Vector2(5,12),"bench",3.14]]:
		var stall: Node3D=village._place(q[1],loc(q[0]),q[2],165.)
		village._solid(stall,Vector3(0,.45,.3),Vector3(2.45,.9,.95))
	var mast:=node(loc(Vector2(-3,-1)))
	Art._tube(mast,.09,.06,6.2,"b87b44",Vector3.UP*3.1)
	flag=Art._box(mast,Vector3(2.5,1.45,.06),"b94333",Vector3(1.25,5.25,0))
	Art._tube(mast,.15,.15,.2,"ffcd54",Vector3.UP*6.3)
	signboard=words(mast,"SAN PLÁTANO",7.,85.)
	var leader:=preload("res://scripts/town/bystander.gd").new()
	add_child(leader)
	leader.setup("Doña Luz  •  Council chair","elder","dd7238",loc(Road.LEADER),.65,co.main.survivor,1.)
	mill()
	clinic=node(loc(Vector2(22,-26)))
	Art._box(clinic,Vector3(7,3,5),"f5e6ba",Vector3.UP*1.5)
	village._solid(clinic,Vector3.UP*1.5,Vector3(7,3,5))
	for side in [-1.,1.]:
		Art._box(clinic,Vector3(7.6,.2,3.2),"268577",Vector3(0,3.55,1.45*side),Vector3(.32*side,0,0))
		Art._box(clinic,Vector3(1.25,1,.15),"71adba",Vector3(2*side,1.6,2.5))
	Art._box(clinic,Vector3(1.35,2.1,.2),"774729",Vector3(0,1.05,2.5))
	for size in [Vector3(1.,.3,.17),Vector3(.3,1.,.17)]: Art._box(clinic,size,"c13e32",Vector3(0,2.8,2.73))
	for i in 12:
		plants.append(node(loc(Road.plot(i))))
		stages.append(-2)
	for i in 4:
		var at:=loc(Road.plot(i+4))
		Art._box(self,Vector3(2.8,.06,14.8),"875534",at)
	roadside()
	transport()
	refresh()

func mill() -> void:
	var n:=node(loc(Road.MILL))
	for x in [-4.,4.]:
		for z in [-3.,3.]:
			Art._box(n,Vector3(.33,4.,.33),"935637",Vector3(x,2.,z))
			village._solid(n,Vector3(x,2,z),Vector3(.33,4,.33))
		Art._box(n,Vector3(.4,.3,7.),"bd7952",Vector3(x,3.95,0))
	for z in [-1.,1.]:
		Art._box(n,Vector3(9.35,.2,3.9),"347975",Vector3(0,4.4,z*1.8),Vector3(.28*z,0,0))
	Art._box(n,Vector3(8,.5,.12),"854f38",Vector3(0,3.6,3.15))
	mill_text=words(n,"",5.45)
	wheel=node(loc(Road.MILL)+Vector3(2,1.68,3.1))
	for i in 12:
		var a:=TAU*i/12.
		Art._box(wheel,Vector3(.68,.18,.66),"92532e",Vector3(-sin(a),cos(a),0)*1.28,Vector3(0,0,a))
		if i%2==0: Art._box(wheel,Vector3(.13,2.6,.17),"c68345",Vector3.ZERO,Vector3(0,0,a))
	for i in 6:
		Art._tube(n,.33,.33,4.8,"ac6b3b",Vector3(-1.8,.38+.64*(i/3),1.5+.68*(i%3)),Vector3(0,0,PI/2))
	village._solid(n,Vector3(0,.68,2.25),Vector3(7.7,1.35,2.25))
	for pos in Road.LOGS:
		var tree:=MeshInstance3D.new()
		tree.mesh=preload("res://assets/models/nature/plants/mango_0.res")
		tree.material_override=land.foliage_material
		tree.scale*=7./tree.get_aabb().size.y
		tree.position=loc(pos)
		add_child(tree)

func roadside() -> void:
	var pos:=Road.trail(Road.CUT)
	bridge=node(Vector3(pos.x,6.,pos.y))
	Art._box(bridge,Vector3(5,.18,14.),"8d5631",Vector3(0,-.075,0))
	village._solid(bridge,Vector3(0,-.075,0),Vector3(5,.18,14))
	for x in [-2.4,2.4]:
		Art._box(bridge,Vector3(.12,.14,14.),"cc8b52",Vector3(x,1.,0))
		for z in [-6.,-3.,0.,3.,6.]: Art._box(bridge,Vector3(.17,2.6,.17),"764123",Vector3(x,-.25,z))
	for i in 22: Art._box(bridge,Vector3(4.8,.05,.57),"b78350" if i%2 else "c08b5b",Vector3(0,.005,i*.62-6.5))
	for z in [-218.,-290.,-369.,-438.]:
		var board:=node(point(Road.trail(z)+Vector2(-3.7,0)))
		Art._tube(board,.09,.09,2.7,"8f5129",Vector3.UP*1.35)
		Art._box(board,Vector3(2.5,.52,.15),"206353",Vector3.UP*2.3)
		words(board,"↑  San Plátano     •     Port  ↓",2.82,52.)

func refresh() -> void:
	bridge.visible=co.s.quests.has("bridge")
	bridge.get_node("Solid").collision_layer=1 if bridge.visible else 0
	clinic.visible=co.s.built_clinic
	clinic.get_node("Solid").collision_layer=1 if clinic.visible else 0
	flag.material_override=Art.mat("1c8961" if co.s.signed else "b94333")
	signboard.text="SAN PLÁTANO\n"+(str(co.home.civic.company) if co.s.signed else "Independent council")
	mill_text.text="San Plátano Sawmill" if co.s.quests.has("mill") else "Sawmill  •  Closed"
	display(0.)

func crop(i: int) -> void:
	var stage:= -1 if co.s.grove[i]<0 else 3 if co.ripe(i) else 0 if co.s.grove[i]-co.now()>240 else 2
	if stages[i]==stage: return
	stages[i]=stage
	var n: Node3D=plants[i]
	for child in n.get_children(): child.queue_free()
	for part in (Art.mound_parts() if stage<0 else Art.plant_parts(stage)):
		var mi:=MeshInstance3D.new()
		mi.mesh=part[0]
		mi.transform=part[1]
		mi.material_override=part[2]
		n.add_child(mi)
	if stage==3:
		for j in 10:
			Art._part(n,preload("res://scripts/fx/banana_fx.gd").banana(),"c93335",Vector3(.44+.13*(j%3),1.38+.11*(j/3),.48),Vector3(.3,.5*(j%4),.3),Vector3.ONE*1.65)

var post_trees: Dictionary={}

func update_posts() -> void:
	for key in post_trees.keys():
		if not co.north.towers.has(key) or post_trees[key].ripe!=(co.s.tower_crop.get(str(key),0.)<=co.now()):
			post_trees[key].node.queue_free()
			post_trees.erase(key)
	for key in co.north.towers:
		if post_trees.has(key): continue
		var ripe: bool=co.s.tower_crop.get(str(key),0.)<=co.now()
		var tree:=node(point(VL.RL.CENTER+co.north.towers[key].tree))
		for part in Art.plant_parts(3 if ripe else 2):
			var mesh:=MeshInstance3D.new()
			mesh.mesh=part[0]
			mesh.transform=part[1]
			mesh.material_override=part[2]
			tree.add_child(mesh)
		tree.scale*=.8
		post_trees[key]={"node":tree,"ripe":ripe}

func display(dt: float) -> void:
	update_posts()
	for i in plants.size(): crop(i)
	if co.s.quests.has("mill"): wheel.rotate_z(dt*.92)
	if dt==0: freight(0.)

func transport() -> void:
	add_child(wagon)
	var cart:=Art.cart()
	wagon.add_child(cart)
	for marker in cart.find_children("*","Node3D",true,false):
		if String(marker.name).to_lower()=="seat": seat=marker.global_position-Vector3.UP*.62
		if "heel" in marker.name and not "heel" in marker.get_parent().name: axles.append(marker)
	var horse:=Art.horse()
	wagon.add_child(horse)
	horse.position.z=co.world.horse_ahead
	harness=Rig.new()
	horse.add_child(harness)
	harness.setup(horse)
	load_box=Node3D.new()
	wagon.add_child(load_box)
	for i in 4: Art._box(load_box,Vector3(.65,.44,.68),"ac6937",Vector3((i%2-.5)*.66,1.05,-.75+i/2*.72))
	pony=Art.horse()
	pony.scale=Vector3(.85,.9,.88)
	for side in ["ear_l","ear_r"]:
		var ear:=pony.find_child(side,true,false) as Node3D
		if ear: ear.scale*=Vector3(1.35,2.3,1.3)
	for mesh in pony.find_children("*","MeshInstance3D",true,false):
		if "mane" in mesh.name: mesh.hide()
		for surface in mesh.mesh.get_surface_count():
			var mat:Material=mesh.mesh.surface_get_material(surface)
			if mat and mat.resource_name=="skin": mesh.set_surface_override_material(surface,Art.mat("887969"))
	add_child(pony)
	ride_rig=Rig.new()
	pony.add_child(ride_rig)
	ride_rig.setup(pony)
	pony.hide()
	path.bake_interval=.6
	path.add_point(loc(co.STOP))
	for z in range(-464,-19,2): path.add_point(point(Road.trail(z)))
	for q in [Vector2(-2,5),Vector2(-4,24),Vector2(-10,35),VL.CART_YARD]: path.add_point(point(q+VL.RL.CENTER))

func route_at() -> Vector2:
	var t: float=1.-clampf(co.s.cart.left/co.s.cart.duration,0.,1.)
	var p:=path.sample_baked((t if co.s.cart.out else 1.-t)*path.get_baked_length())
	return Vector2(p.x,p.z)

func freight(dt: float) -> void:
	wagon.visible=co.s.signed
	if not wagon.visible: return
	var pos: Vector2=Road.CENTER+co.STOP
	var dir:=Vector3.BACK
	var speed:=0.
	if not co.s.cart.is_empty():
		pos=route_at()
		var t: float=clampf(co.s.cart.left/co.s.cart.duration,0.,1.)
		var ratio: float=1.-t if co.s.cart.out else t
		var along:=ratio*path.get_baked_length()
		dir=path.sample_baked(along+1.)-path.sample_baked(along-1.)
		if not co.s.cart.out: dir=-dir
		speed=path.get_baked_length()/(co.s.cart.duration*2.)
	wagon.position=point(pos)
	if bridge.visible and absf(pos.y-Road.CUT)<7.: wagon.position.y=6.05
	if dir.length()>.001: wagon.basis=Basis.looking_at(dir,Vector3.UP,true)
	harness.update(speed,dt)
	for axle in axles: axle.rotate_object_local(Vector3.RIGHT,speed*dt/.6)
	load_box.visible=not co.s.cart.is_empty() and (co.s.cart.out or co.s.cart.cloth+co.s.cart.scrap_metal>0)

func mount(on: bool) -> void:
	pony.visible=on
	var p: Node=co.main.survivor
	if on:
		p.rig.play_gesture("ride",true)
		ride(0.)
	else:
		p.rig.stop_gesture()
		p.visual.position.y=0.

func ride(dt: float) -> void:
	var p: Node=co.main.survivor
	pony.global_position=p.global_position
	pony.rotation.y=p.visual.rotation.y+PI
	ride_rig.update(Vector2(p.velocity.x,p.velocity.z).length(),dt)

func _physics_process(dt: float) -> void:
	if co and co.s.signed and not co.s.cart.is_empty(): freight(dt)

