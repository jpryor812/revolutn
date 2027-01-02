extends SceneTree
## Full scene physics exercise. Fast-forward the economy, then let the army,
## residents, colliders and weapons run on the regular physics clock.
var errors=0
var g
func _initialize():
	seed(701)
	run.call_deferred()
func expect(ok,msg):
	print("PASS " if ok else "FAIL ",msg)
	if not ok: errors+=1

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/island.tscn").instantiate()
	root.add_child(g)
	current_scene=g
	await process_frame
	g.start()
	var f=g.firms[0]
	for b in [["cottage",0,0],["well",2,3],["coop",1,4],["warehouse",6,8],["tower",8,5],["hand_peel",2,8]]:
		var built=g.land.build(f,b[0],Vector2i(b[1],b[2]))
		if b[0]=="cottage":
			for bit in g.land.HOUSE_PARTS: g.land.add_piece(f,built,bit)
	g.economy.assign(f,f.workers.front(),"guard")
	g.turns.launch()
	g.turns.tick(5.)
	g.builder.sync()
	var rival=g.firms[1]
	expect(g.firms.slice(1).all(func(r): return r.stats.shipped>=12 and r.crates+r.dock_crates>0),"Rivals grow and export real inventory")
	var c=g.combat
	expect(c.waves.has(1) and not c.can_hit(rival),"Home defense comes before an offensive")
	g.survivor.position=g.land.center(0)+Vector3(-8,.15,0)
	if not c.waves.has(0):c.raid(0)
	g.speed=1.
	var origin=g.now
	for n in 1080:
		await physics_frame
		if n==120:
			expect(c.remaining(0)>0 and c.waves[0].soldiers.size()>0 and c.waves[1].soldiers.size()>0,"Both raids exist on the same island")
			expect(not g.save_game() and g.turns.busy(),"Combat blocks safe saves and acceleration")
			expect(g.survivor.player_camera.current and not paused,"Combat keeps control")
	expect(g.now==origin and g.turns.elapsed>10.,"Combat runs without advancing the economy")
	expect(f.workers.size()==2 and f.cash>0,"Crew persists under fire")
	print("RUNTIME   HP ",g.survivor.health.health,"   active ",c.remaining(0),"   time ",g.now-origin,"   shots ",f.stats.kills)
	print("FRONT FAILURES ",errors)
	quit(errors)
