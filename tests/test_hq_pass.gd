extends SceneTree
## Check the patrol against the same terrain triangles used in the live estate.
## A windowed run also records the approach from the founder's perspective.
const Pass=preload("res://scripts/hq/north_pass.gd")
var g
var failures=0
func _initialize():run.call_deferred()
func check(ok,title):
	print("PASS " if ok else "FAIL ",title)
	if not ok:failures+=1

func shot(label):
	if DisplayServer.get_name()=="headless":return
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://hq-"+label+".png")

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	seed(140)
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.set_process(false)
	g.s.defense.tutorial=true
	g.start_home("infantry",6)
	g.evening.sync(g)
	g.time_of_day()
	var c=g.combat
	var hidden=true
	var on_road=true
	var first=-1
	var last=-1
	var emerged=false
	check(c.obstructed(c.player.position,c.foes[0].position,true),"High weapons cannot shoot through the ridge")
	check(c.player.position.y-c.foes[0].position.y>1.,"Defenders hold the high ground")
	for i in 480:
		c.frame(1./30.)
		var seen=0
		for a in c.foes:
			if a.position.z>=Pass.MOUTH:emerged=true
			if a.column_lane!=0.:
				on_road=on_road and absf(Pass.distance_from_road(c.planar(a.position)))<2.
			if not c.terrain_blocks(g.camera.position,a.position+Vector3.UP*1.9):seen+=1
		if seen:
			if first<0:first=i
			if seen==6 and last<0:last=i
		if i<60 and seen:hidden=false
		if i==0 or i in [119,179,239,329,419]:
			print(i,"  visible ",seen,"  lead ",c.foes[0].position)
			if i>=140:g.ui.flash_time=0.
			g.ui.frame(.033)
			await shot("Bend%d"%i)
	print("Reveal frames ",first," to ",last)
	check(hidden,"Hill conceals the entire column at the opening")
	check(first>60 and first<255 and last>first+35,"Staggered reveal around the bend")
	check(on_road and emerged,"Marchers follow the painted road to the settlement")
	g.ui.hide()
	c.overlay.hide()
	g.camera.fov=49
	g.camera.position=Vector3(-18,84,26)
	g.camera.look_at(Vector3(2,2,-26))
	g.evening.hour(10.,71.)
	await shot("BendHigh")
	print("SUMMARY ",failures," errors")
	quit(failures)
