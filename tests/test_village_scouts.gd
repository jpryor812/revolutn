extends SceneTree
var failures=0

func _initialize():
	if DisplayServer.get_name()=="headless": load("res://scripts/fx/sfx.gd").muted=true
	play.call_deferred()

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func play():
	var m=load("res://scenes/standalone.tscn").instantiate()
	m.save_path="user://village_scout_test.json"
	root.add_child(m)
	current_scene=m
	for i in 8: await physics_frame
	m._enter_settlement()
	var game=m.estate
	var t=game.t
	var panel=m.management.panel
	var start=game.clock.minute
	check(not game.can_send() and not game.send("Village"),"No discovery before hiring a scout")
	panel.open("Hiring")
	for i in 4: await process_frame
	var jobs=panel.body.find_children("*","Button",true,false)
	var scouts=jobs.filter(func(b):return b.get_meta("job","")=="scout")
	check(scouts.size()==12 and panel.scroll.get_h_scroll_bar().max_value<=panel.scroll.size.x+1,"All resident scout cells fit in the journal")
	if not scouts:
		quit(1)
		return
	var first=t.person(scouts[0].get_meta("person"))
	var cash=t.money
	scouts[0].pressed.emit()
	check(first.job=="scout" and game.ready_scouts().size()==1 and t.wage(first)==6,"Assign scout from the same wage grid")
	t.bonk(first.id)
	check(not game.can_send(),"An unconscious scout cannot report")
	m.interactions.revive(first)
	t.tick(1./60.,0.)
	check(game.can_send() and game.clock.minute==start,"Manual aid restores scout readiness without advancing planning")
	check(game.send("Village") and game.league.s.villages[0].seen[0],"Village contact appears immediately")
	check(not game.send("Specialist") and not t.assign(first.id,"idle"),"One mission per resident, locked after work")
	check(game.clock.minute==start and t.money==cash,"No guide fee or elapsed time")
	var second=t.with_job("shipper")[0]
	check(t.assign(second.id,"scout") and game.send("Specialist"),"An additional scout can locate a specialist")
	check(game.league.s.heroes.any(game.league.open),"Specialist can be pitched today")
	check(not game.can_send() and not t.assign(second.id,"guard"),"Cannot reuse a scout as a guard")
	var v=game.league.s.villages[0]
	game.pledge(v)
	check(game.state.pact==0 and v.mandate,"A discovered village accepts a mission before the raid")
	var before=t.crates_grown()
	for i in 300: t.tick(1.,0.)
	check(before==t.crates_grown() and t.minute==start,"Planning produces no passive harvest")
	var saved=t.save_state().duplicate(true)
	t.load_state(saved)
	check(t.with_job("scout").size()==2 and not game.can_send(),"Scout assignments and daily limits survive a save")
	t.day+=1
	check(game.ready_scouts().size()==2 and t.assign(first.id,"farmer"),"New day restores missions and allows reassignment")
	quit(1 if failures else 0)
