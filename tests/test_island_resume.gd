extends SceneTree
## This test replaces the island slot only in the disposable harness.
var failures=0
var g

func _initialize():
	run.call_deferred()

func expect(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func scene():
	g=load("res://scenes/island.tscn").instantiate()
	root.add_child(g)
	current_scene=g

func write_save(data):
	var file=FileAccess.open(g.SLOT,FileAccess.WRITE)
	file.store_var(data,false)
	file.close()

func run():
	if not ProjectSettings.get_setting("application/config/name").begins_with("BananaTest-"):
		print("FAIL Run with tools/check_charter.zsh island_resume")
		quit(1)
		return
	scene()
	g.start(["sales","farmer","scout","farmer"],"Sierra","Lola")
	var f=g.firms[0]
	var home=g.land.build(f,"cottage",Vector2i(4,3),2)
	for bit in [1,8]: g.land.add_piece(f,home,bit)
	g.land.build(f,"research_bench",Vector2i(0,0))
	g.outreach.research(f,1)
	g.outreach._report(f,"village",0)
	g.outreach.sign(f,f.villages[0])
	g.add_worker(f,"botanist","Luisa")
	f.dock_crates=12
	g.market.sign(f,f.offers[0])
	g.market.pass_offer(f,f.offers[0])
	g.advance(32.5)
	g.crew.tick(0.)
	g.turns.step=3
	var actor=f.workers.back().world_pose
	var progress=f.progress
	var pos=g.land.center(3)+Vector3.UP*.2
	g.survivor.position=pos
	g.survivor.first_person=true
	g.survivor.orbit.rotation=Vector3(-.15,1.,0.)
	g.survivor.health.apply(13.)
	var hp=g.survivor.health.health
	g.survivor.mag=2
	g.survivor.add_ammo("bananas",7)
	var kit=g.survivor.kit_state()
	expect(g.save_game(),"Save live island")
	var original=g._read_save()
	if not original:
		expect(false,"Saved data passes preflight")
		quit(1)
		return
	f.research=500
	expect(not g.save_game() and g._read_save().firms[0].research==1,"Invalid state cannot replace a good save")
	var file=FileAccess.open(g.SLOT,FileAccess.WRITE)
	file.store_32(99999)
	file.close()
	g.reload_save()
	expect(not has_meta("resume_island") and g.started,"Truncated file cannot discard current game")
	await process_frame
	g.free()
	scene()
	for key in ["kit","market","combat","day","outreach"]:
		var copy=original.duplicate(true)
		copy.erase(key)
		write_save(copy)
		expect(not g.restore() and not g.started,"Reject missing "+key)
	var broken=original.duplicate(true)
	broken.firms[0].buildings[0].parts=16
	write_save(broken)
	expect(not g.restore(),"Reject roof without a doorway and three walls")
	broken=original.duplicate(true)
	broken.firms[0].orders[0].ship=50
	write_save(broken)
	expect(not g.restore(),"Reject invalid vessel")
	broken=original.duplicate(true)
	broken.minute=1440.
	write_save(broken)
	expect(not g.restore(),"Reject invalid clock")
	write_save(original)
	expect(g.restore(),"Resume complete save after failed attempts")
	f=g.firms[0]
	home=g.land.get_at(f,Vector2i(5,4))
	expect(home.parts==9 and home.rot==2 and not g.count(f,"cottage") and g.land.next_piece(home)==2,"Resume unfinished house with the same doorway and wall")
	expect(g.founder=="Lola" and f.name=="Sierra" and g.now==32.5,"Founder and clock")
	expect(g.survivor.position.is_equal_approx(pos) and g.survivor.first_person and g.survivor.health.health==hp and g.survivor.kit_state()==kit,"Position, health and equipment")
	expect(f.orders[0].state=="sailing" and f.dock_crates==0 and f.ships[0].back>g.now and f.bids,"Voyage and pending auction survive")
	expect(g.turns.phase=="Planning" and g.turns.step==3,"Saved planning step")
	expect(g.crew.actor(0,3).transform.is_equal_approx(actor) and f.research==1 and f.progress==progress and g.outreach.data.owners[f.villages[0].name]==0,"Crew, research and contact ownership")
	g.outreach.tick(g.outreach.research_eta(f))
	expect(1 in f.completed and "Plantain" in f.tree.known and f.stats.shipped==12,"Finish research without dispatching twice")
	expect(g.save_game() and g._read_save(),"Re-save developed rival estates")
	g.turns.launch()
	g.turns.tick(5.)
	expect(g.combat.waves.has(0) and not g.combat.data.raids.has(0),"Attack starts exactly once after loading")
	# Settle the restored voyage on its original due day without simulating
	# several nights of battles in this save test.
	g.day=f.orders[0].due
	g.minute=1439.
	g.now=g.day*1440.-1.
	for i in g.combat.waves.keys(): g.combat.finish(i,g.combat.waves[i])
	g.turns.tick(.5)
	g.combat.next_tick=g.now+10.
	g.advance(1.)
	expect(not f.orders and f.stats.paid_orders==1 and f.history[0].paid>0,"Midnight settles the restored cargo exactly once")
	expect(g.save_game() and g._read_save(),"Post-midnight books and weather survive preflight")
	g.reload_save()
	await scene_changed
	g=current_scene
	expect(g.started and g.firms[0].stats.paid_orders==1 and g.firms[0].orders.is_empty(),"F9 restores closed orders without duplicating receipts")
	await process_frame
	g.free()
	scene()
	original.position=Vector3(0,-10,0)
	original.erase("last_safe")
	original.erase("first_person")
	original.erase("armor")
	write_save(original)
	expect(g.restore() and g.island.allowed(g.survivor.position) and g.survivor.position==g.last_safe,"Older save recovers unsafe position at dock")
	quit(failures)
