extends SceneTree
## Exercise swept movement and the player's cart layer with a real physics world.
const Freight=preload("res://scripts/town/freight.gd")
var misses=0
func check(ok,label):
	if not ok:misses+=1
	print("PASS " if ok else "FAIL ",label)

func _initialize():
	call_deferred("run")

func run():
	var t=preload("res://scripts/town/town.gd").new()
	var terrain=preload("res://scripts/world/ranch_terrain.gd").new()
	var traffic=preload("res://scripts/town/freight_scene.gd").new()
	root.add_child(traffic)
	var cam=Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var actor=CharacterBody3D.new()
	var hull=CollisionShape3D.new()
	hull.shape=BoxShape3D.new()
	hull.shape.size=Vector3(.64,1.8,.64)
	hull.position.y=.9
	actor.add_child(hull)
	actor.collision_layer=2
	actor.collision_mask=8
	root.add_child(actor)
	traffic.setup({"live":true,"_terrain":terrain,"town":t,"player":actor})
	traffic.set_process(false)
	t.civic.estates.bay={"name":"bay","xy":[146,68],"distance":600,"capacity":800,"trees":0,"next":360.,"stock":[]}
	var r={"stops":["bay"],"kind":"truck","cars":1,"driver":"chencho","cargo":[],"step":0,"next":t.trade.now()+60.,"duration":100.}
	Freight.routes(t).truck=r
	traffic._process(.033)
	var scene=traffic.rigs.truck
	var offset=scene.meters
	var truck=scene.units.front()
	var front=scene.path.sample_baked(offset+10.)
	actor.global_position=front
	cam.position=front+Vector3.UP*3.
	await physics_frame
	await physics_frame
	r.next-=10.
	var schedule=r.duplicate(true)
	traffic._process(.033)
	var stop=scene.meters
	check(stop>offset and stop<offset+7.,"Truck yields before player even across a fast-forward step")
	for j in 12:traffic._process(.033)
	stop=scene.meters
	await physics_frame
	await physics_frame
	traffic._process(.033)
	check(scene.meters==stop and stop<offset+7. and r==schedule,"Blocked rig holds without changing its manifest")
	check(scene.solids[0].collision_layer==8 and actor.test_move(actor.transform,truck.position-front),"Player cannot walk through chassis")
	actor.global_position+=Vector3.RIGHT*20.
	await physics_frame
	await physics_frame
	traffic._process(.033)
	check(scene.meters>stop and scene.meters<stop+.4,"Clear road resumes smoothly without teleporting")
	actor.collision_layer=1
	actor.global_position=scene.path.sample_baked(scene.meters+6.)
	await physics_frame
	await physics_frame
	var obstacle=scene.meters+6.
	for j in 70:traffic._process(.033)
	check(scene.meters<obstacle-3.,"Buildings stop passing rigs")
	cam.position=Vector3(501,9,-300)
	traffic._process(.033)
	check(not truck.visible and scene.solids[0].collision_layer==0,"Culled rigs leave no ghost obstacles")
	# Recreate synchronized departures on the far side of the bay.
	actor.position=Vector3(-90.,0.,12.)
	cam.position=Vector3(140.,7.,59.)
	r.next=t.trade.now()+100.
	r.step=1
	var second=r.duplicate(true)
	second.kind="large"
	Freight.routes(t).wagon=second
	traffic._process(.033)
	var wagon=traffic.rigs.wagon
	check(truck.visible and not wagon.units[0].visible,"Second departure waits for an open lane even far from player")
	r.next-=10.
	second.next=r.next
	traffic._process(.033)
	check(truck.visible and wagon.units[0].visible and truck.position.distance_to(wagon.units[0].position)>6.,"Following cart emerges with clear headway")
	second.step=0
	second.next=t.trade.now()+44.
	traffic._process(.033)
	check(truck.visible and not wagon.units[0].visible,"Opposing convoy yields before entering narrow coastal road")
	r.driver=""
	traffic._process(.033)
	traffic._process(.033)
	check(wagon.units[0].visible,"Opposing convoy can leave once the coastal road clears")
	terrain.free()
	quit(int(misses>0))
