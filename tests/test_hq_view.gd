extends SceneTree
var g
func _initialize():run.call_deferred()
func snap(key):
	for i in 8:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://hq-"+key+".png")
	print("SAVED ",key," ",ProjectSettings.globalize_path("user://hq-"+key+".png"))
func measure(key,moving=false):
	var frames=[]
	var start=Time.get_ticks_usec()
	var last=start
	while last<start+5000000:
		if moving:g.yaw+=.027
		await process_frame
		var now=Time.get_ticks_usec()
		frames.append((now-last)/1000.)
		last=now
	frames.sort()
	print("PROFILE ",key," ",root.size," ",frames.size()*1000000./(last-start)," fps, p95 ",frames[int(frames.size()*.95)],"ms")
func run():
	g=load("res://scenes/hq.tscn").instantiate()
	g.auto_path="user://test-only-auto.save"
	g.save_path="user://test-only.save"
	root.add_child(g)
	current_scene=g
	await snap("Welcome")
	g.ui.choose(g.quick_start)
	await snap("Ledger")
	g.show_page("Skills")
	await snap("Skills")
	g.ui.close_skills()
	for page in ["Production","Shipping","Hiring","Build","Villages","Republic"]:
		g.show_page(page)
		await snap(page)
	g.close_page()
	await snap("Estate")
	await measure("overhead")
	g.center=Vector2(0,-140)
	g.zoom=650
	await snap("Survey")
	await measure("maximum zoom out")
	g.zoom=162
	g.center=Vector2(-12,40)
	g.set_third(true)
	await snap("Third")
	var old_position=g.combat.player.position
	g.combat.player.position=g.land.ground(Vector2(0,80))
	await measure("turning on foot",true)
	g.yaw=0.
	g.combat.player.position=old_position
	g.start_home("infantry",25)
	await snap("Raid")
	await measure("raid")
	# Late-game stress fixture. The engine meters attacking reinforcements.
	g.combat.resolve(true)
	g.pending.clear()
	g.ui.pop.hide()
	g.paused=false
	for i in 28:
		g.add_worker("Stress "+str(i),"guard" if i%3==0 else "farmer",5)
	for i in 20:
		g.place("farm",Vector2(60+18*(i%5),-75+18*int(i/5)))
	for i in 10:
		g.place("cottage",Vector2(-110+i*12,-45))
	for i in 80:
		g.place("paved",Vector2(44,36-i*4))
	for ship in ["schooner","coaster","freighter","liner","coaster"]:
		g.s.econ.fleet.append({"kind":ship,"at":0.,"load":0})
	g.land.refresh()
	g.economy.recompute()
	g.center=Vector2(0,15)
	g.zoom=226
	g.s.hour=20
	g.time_of_day()
	await snap("Late")
	await measure("estate 40 residents, 240 trees, six ships")
	g.s.hour=10
	g.time_of_day()
	g.start_home("pincer",100)
	await measure("100-troop raid, 40 residents")
	await snap("Pincer")
	quit()
