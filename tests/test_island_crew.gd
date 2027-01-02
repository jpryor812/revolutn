extends SceneTree

var firms=[]
var now=360.
var land=preload("res://scripts/island/land.gd").new()
var economy=preload("res://scripts/island/economy.gd").new()
var survivor=Node3D.new()

func _initialize(): run.call_deferred()

func run():
	economy.setup(self)
	land.setup(self)
	root.add_child(survivor)
	survivor.position=land.dock(0)
	var f=land.create(1)
	var driver={"name":"Test driver","id":1,"job":"farmer"}
	var ship={"kind":"schooner","back":0.}
	f.merge({"id":1,"workers":[driver,{"name":"Ana","id":2,"job":"farmer"}],"color":Color.WHITE,
		"founder_unit":{"id":0,"job":"guard","name":"Rival"},"ships":[ship],"cart":1,
		"cart_load":0,"cart_progress":0.,"dock_crates":0})
	var home=f.duplicate(true)
	home.id=0
	home.cart=0
	firms=[home,f]
	var crew=preload("res://scripts/island/crew.gd").new()
	root.add_child(crew)
	crew.setup(self)
	var rival=crew.actor(1,0)
	assert(rival and rival.is_visible_in_tree() and not crew.actor(0,0))
	for id in [1,2]:
		var offset=crew.actor(0,id).position-survivor.position
		assert(offset.z<0. and offset.length()<2.5)
		assert(offset.x<0. if id==1 else offset.x>0.)
	survivor.position=land.dock(1)
	var p=rival.position
	var home_grid=crew.ports[0].grid
	f.buildings.append({"id":1,"x":8,"z":10,"w":1,"h":1,"key":"dirt","hp":10.,"ripe":1})
	var warehouse={"id":2,"x":6,"z":11,"w":3,"h":3,"key":"warehouse","hp":350.,"max_hp":350.}
	f.buildings.append(warehouse)
	var road={"id":3,"x":7,"z":14,"w":1,"h":1,"key":"road","hp":100.}
	f.buildings.append(road)
	f.buildings.append({"id":4,"x":7,"z":15,"w":1,"h":1,"key":"road","hp":100.})
	land.revision+=1
	for i in 370:
		now+=.1
		crew.tick(.1)
		assert(not Rect2i(6,11,3,3).has_point(land.cell(1,crew.actor(1,2).position)))
	assert(rival.position.distance_to(p)>5.)
	assert(crew.actor(1,2).position.distance_to(land.at(1,Vector2i(8,10)))<1.5)
	assert(crew.ports[1].carts[0].position.distance_to(land.at(1,Vector2i(7,14)))<.2)
	assert(is_same(home_grid,crew.ports[0].grid))
	var grid=crew.ports[1].grid
	var farmer=crew.crews[Vector2i(1,2)]
	var trip=farmer.trip
	f.buildings[0].ripe=0
	land.revision+=1
	crew.tick(0.)
	assert(is_same(grid,crew.ports[1].grid) and farmer.trip==trip)
	assert(farmer.stop=="hoe")
	var saved_pose=rival.transform
	var farmer_pose=crew.actor(1,2).transform
	crew.free()
	crew=preload("res://scripts/island/crew.gd").new()
	root.add_child(crew)
	crew.setup(self)
	assert(crew.actor(1,0).transform.is_equal_approx(saved_pose))
	assert(crew.actor(1,2).transform.is_equal_approx(farmer_pose))
	f.founder_unit.aim_at=survivor.position
	f.founder_unit.ready_at=now+2.1
	f.cart_progress=.4
	f.cart_route=economy.route(f)
	f.cart_load=12
	crew.tick(.1)
	assert(crew.ports[1].carts[0].driver_id=="1")
	assert(not crew.crews[Vector2i(1,1)].body.visible)
	var cart=crew.ports[1].carts[0]
	assert(cart.global_position.is_equal_approx(crew.actor(1,1).global_position))
	assert((cart.global_basis.z.normalized()).dot(Vector3.BACK.rotated(Vector3.UP,land.yaw(1)))>.99)
	road.hp=0.
	crew.tick(.1)
	assert(not crew.ports[1].carts[0].driver_id and crew.crews[Vector2i(1,1)].body.visible)
	# A reachable replacement road must not inherit a trip on a broken one.
	f.buildings.append({"id":5,"x":8,"z":15,"w":1,"h":1,"key":"road","hp":100.})
	f.buildings.append({"id":6,"x":8,"z":14,"w":1,"h":1,"key":"road","hp":100.})
	land.revision+=1
	crew.tick(.1)
	assert(economy.route(f) and not crew.ports[1].carts[0].driver_id)
	road.hp=100.
	crew.tick(.1)
	assert(crew.ports[1].carts[0].driver_id=="1")
	f.cart_progress=.5
	f.dock_crates=12
	ship.left=now
	ship.back=now+500
	now+=50
	driver.down=now+4
	f.workers[1].down=now+4
	crew.tick(.1)
	assert(not crew.ports[1].ships[0].visible and crew.ports[1].cargo[0].visible_instance_count==12)
	assert(not crew.ports[1].carts[0].driver_id)
	now+=5
	crew.tick(.1)
	assert(crew.ports[1].carts[0].driver_id=="1")
	f.workers.clear()
	f.cart=100
	crew.tick(.1)
	assert(crew.actor(1,1)==null)
	assert(crew.ports[1].carts.size()==3)
	print("Island crew, cart assignment, dock stock and departures OK")
	quit()
