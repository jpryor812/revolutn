extends SceneTree
## Geometry, worker-scale circulation and projectiles through open windows.
const Home=preload("res://scripts/island/home_art.gd")
const Player=preload("res://scripts/player.gd")
const GOLD=Color("ffe05b")
const RED=Color("fe704d")
var failures=0

func _initialize():
	run.call_deferred()

func check(ok,what):
	if not ok:
		failures+=1
		print("FAIL ",what)

func bounds(host):
	var box=AABB()
	for part in host.get_children():
		if part is MeshInstance3D:
			var mesh=part.transform*part.get_aabb()
			box=box.merge(mesh) if box.has_volume() else mesh
	return box

func sample(walls,roof):
	var art=Node3D.new()
	var size=Home.build(art,GOLD,walls,roof)
	var visual=bounds(art)
	check(size.is_equal_approx(visual.size),"Returned dimensions match "+str(walls))
	check(size.x<=5.54 and size.z<=5.54 and absf(visual.position.y)<.005,"Contained within plot")
	if not walls: check(size.y<.25,"Foundation on its own has no walls or roof")
	if roof: check(size.y>4.,"Ridge above the wall plate")
	var site=StaticBody3D.new()
	Home.collisions(site,walls,roof)
	var solid_sides=0
	for part in site.get_children():
		var box=part.transform*AABB(-part.shape.size*.5,part.shape.size)
		check(visual.grow(.01).encloses(box),"No invisible barrier "+str(box)+" outside "+str(visual))
		for bit in [1,2,4,8]:
			if box.has_point(Vector3(0.,2.62,Home.EDGE).rotated(Vector3.UP,Home.TURN[bit])):
				solid_sides|=bit
	check(solid_sides==walls,"Open sides have no collision "+str(walls))
	site.free()
	art.free()

func preview():
	var house=Node3D.new()
	var parts=Node3D.new()
	Home.build(house,RED,15,true)
	for bit in [0,1,2,4,8,16]: Home.piece(parts,GOLD,bit)
	check(parts.get_child_count()==house.get_child_count(),"Preview has every piece")
	var painted=0
	for i in house.get_child_count():
		var placed=house.get_child(i)
		var guide=parts.get_child(i)
		check(placed.mesh==guide.mesh and placed.transform.is_equal_approx(guide.transform),"Preview matches finished mesh")
		if placed.material_override:
			painted+=1
			check(placed.material_override.albedo_color.is_equal_approx(RED) and guide.material_override.albedo_color.is_equal_approx(GOLD),"Independent company paint")
	check(painted>0,"Trim present")
	house.free()
	parts.free()

func cross(at,bit):
	var from=at.rotated(Vector3.UP,Home.TURN[bit])
	var to=(at+Vector3.BACK*3.).rotated(Vector3.UP,Home.TURN[bit])
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to))

func run():
	for mask in 16: sample(mask,false)
	sample(15,true)
	preview()
	var site=StaticBody3D.new()
	root.add_child(site)
	Home.collisions(site,15,true)
	var ground=StaticBody3D.new()
	root.add_child(ground)
	var slab=CollisionShape3D.new()
	slab.shape=BoxShape3D.new()
	slab.shape.size=Vector3(25.,1.,25.)
	slab.position.y=-.5
	ground.add_child(slab)
	preload("res://scripts/fx/sfx.gd").muted=true
	var player=Player.new()
	player.use_device_input=false
	player.position=Vector3(0,.04,4.5)
	root.add_child(player)
	for i in 6: await physics_frame
	for bit in [1,2,4,8]:
		var window_x=1.54 if bit==1 else 1.04
		check(cross(Vector3(window_x,1.7,0),bit).is_empty(),"Open window "+str(bit))
		check(not cross(Vector3(window_x,.8,0),bit).is_empty(),"Solid wall under window "+str(bit))
		check(cross(Vector3(0,1.5,0),bit).is_empty()==(bit==1),"Only the front has a doorway "+str(bit))
	player.intent.move=Vector2.UP
	for i in 51: await physics_frame
	check(absf(player.position.z)<.8 and absf(player.position.y-Home.DECK)<.04,"Walk through door without jumping "+str(player.position))
	for i in 30: await physics_frame
	check(player.position.z < -1.6 and player.position.z > -2.2,"Back wall blocks movement")
	player.intent.move=Vector2.DOWN
	for i in 94: await physics_frame
	check(player.position.z>3. and player.position.y<.05,"Walk out of the home")
	print("ISLAND HOME ART FAILURES ",failures)
	quit(failures)
