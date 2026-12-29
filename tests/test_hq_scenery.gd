extends SceneTree
## Reproducible visual checks for the live land, village and encounter renderers.
var g
func _initialize():run.call_deferred()
func photo(label,where,target,hour):
	g.s.hour=hour
	g.evening.hour(hour,where.y if where.y>40 else 0.)
	g.wildlife.update(g)
	g.evening.sync(g)
	g.camera.position=where
	g.camera.look_at(target)
	g.camera.fov=56
	for i in 6:await process_frame
	await RenderingServer.frame_post_draw
	var path="user://hq-"+label+".png"
	root.get_texture().get_image().save_png(path)
	print("PHOTO ",label," ",ProjectSettings.globalize_path(path))
func run():
	seed(212)
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	for i in 12:await process_frame
	g.set_process(false)
	g.ui.hide()
	for shot in [
		["Vista",Vector3(-91,69,126),Vector3(-11,3,33),8.25],
		["Homes",Vector3(4,4,24),Vector3(22,3,6),10.],
		["Dusk",Vector3(-14,5,32),Vector3(7,4,6),18.75],
		["Night",Vector3(18,18,46),Vector3(0,2,10),22.],
		["Port",Vector3(6,8,69),Vector3(-8,3,92),16.],
		["Grove",Vector3(-33,5,26),Vector3(-53,3,9),9.],
		["VillageRoad",Vector3(8,3,35),Vector3(-4,4,3),7.5],
		["Harbor",Vector3(-55,20,116),Vector3(-9,2,74),15.],
		["Inland",Vector3(117,63,-196),Vector3(188,4,-262),10.]
	]:
		await photo(shot[0],shot[1],shot[2],shot[3])
	for row in [["school","clinic","duplex","apartment","embassy","station"],["auto","gatling","mortar","tower","barracks","armory"]]:
		var z=-48 if row[0]=="school" else -83
		for i in row.size():
			g.place(row[i],Vector2(i*18.-43.,z))
		g.land.refresh()
		await photo(row[0],Vector3(-39,10,z+27),Vector3(-10,3,z),15.)
	g.s.council.selected=g.s.villages.find_custom(func(v):return v.kind=="fish")
	for mission in ["village","cart","palace"]:
		g.visit(mission)
		await photo(mission,Vector3(4,5,10),Vector3(0,3,-28),9.)
		g.leave_site()
	g.s.council.selected=g.s.villages.find_custom(func(v):return v.kind=="mine")
	g.visit("village")
	await photo("Mining",Vector3(-9,8,10),Vector3(0,2,-16),16.)
	quit()
