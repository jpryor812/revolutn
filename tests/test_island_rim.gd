extends SceneTree
## Exercise the same five rotated plots and floor bodies used by the live game.
var errors=0
var g
var island
var land

func _initialize():
	run.call_deferred()

func check(ok,label):
	if not ok:
		print("FAIL ",label)
		errors+=1

func floor_at(p):
	var ray=PhysicsRayQueryParameters3D.create(p+Vector3.UP,p-Vector3.UP)
	var hit=root.world_3d.direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and hit.collider.get_parent()==island and absf(hit.position.y-island.TOP)<.01

func flat_path(p):
	return island.allowed(p) and floor_at(p) and is_equal_approx(island.ground_height(p.x,p.z),island.TOP)

func check_port(i):
	var a=land.center(i)
	var b=land.center((i+1)%5)
	var deck=island.get_node("Deck"+str(i))
	check(deck.visibility_range_end==0. and island.has_node("Quay"+str(i)),"Survey shows port %d with its deck"%i)
	check(island.allowed(land.dock(i)) and floor_at(land.dock(i)),"Safe landing at port %d"%i)
	for z in range(39):
		for x in [-3.,0.,3.]:
			var point=island.axes[i]*Vector3(x,0,z)
			check(island.allowed(point) and floor_at(point),"Walk from dock to lot at %s"%point)
	check(not island.allowed(island.axes[i]*Vector3(0,0,40)),"Stop at pier end %d"%i)
	for n in 121:
		var p=a.lerp(b,n/120.)
		check(flat_path(p),"Level crossing between founders at %s"%p)
	for item in island.wild:
		var p=item[1].origin
		check(Geometry3D.get_closest_point_to_segment(p,a,b).distance_to(p)>=7.,"Clear view to adjacent owner %d"%i)
		var local=island.paths[i]*p
		check(absf(local.x)>6. or local.z<0.,"Clear camera approach at pier %d"%i)
	for x in range(-12,28):
		for z in range(-4,16):
			var cell=Vector2i(x,z)
			if land.available(i,cell):
				check(flat_path(land.at(i,cell)),"Walkable build tile %s at port %d"%[cell,i])

func plants(group):
	var count=0
	for child in group.get_children():
		if child is MultiMeshInstance3D and child.material_override==island.vegetation:
			count+=child.multimesh.instance_count
	return count

func run():
	g=load("res://scenes/island.tscn").instantiate()
	root.add_child(g)
	island=g.island
	land=g.land
	await physics_frame
	await physics_frame
	for i in 5: check_port(i)
	for n in 720:
		var outward=Vector3.BACK.rotated(Vector3.UP,n*TAU/720.)
		for radius in [98.,99.5,101.]:
			var p=outward*radius+Vector3.UP*island.TOP
			check(flat_path(p),"Continuous coastal path at %s"%p)
		var basin=outward*40.
		check(not island.allowed(basin) and not floor_at(basin+Vector3.UP*island.TOP) and island.ground_height(basin.x,basin.z)<10.,"Basin below the rim at %s"%basin)
	check(not island.allowed(Vector3.ZERO) and island.ground_height(0.,0.)>30. and island.has_node("PresidentialPalace"),"Palace on inaccessible peak")
	check(plants(island)>1500,"Dense permanent forest")
	var before=plants(island.get_node("EdgePlants"))
	g.firms[0].plots["16,8"]=180
	g.survivor.player_camera.current=true
	await process_frame
	await process_frame
	check(plants(island.get_node("EdgePlants"))<before,"New parcels clear their undergrowth")
	for m in [island.vegetation,island.grass]:
		check(m.get_shader_parameter("clear_view")==1. and m.get_shader_parameter("hero").is_equal_approx(g.survivor.global_position+Vector3.UP*1.1),"Plants part around the founder and dock camera")
	g.panorama.current=true
	await process_frame
	await process_frame
	check(island.vegetation.get_shader_parameter("clear_view")==0.,"Full canopy in panorama")
	print("ISLAND RIM FAILURES ",errors)
	quit(int(errors>0))
