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
	m._enter_settlement(true)
	var game=m.estate
	var t=game.t
	var panel=m.management.panel
	var start=game.clock.minute
	for p in t.with_job("logger")+t.with_job("miner"):
		check(p.state=="chopping" and p.pos.y< -22,"Opening shift already in the woods")
	# Recall the crew, then exercise their real routes out of the plaza.
	t.set_alarm(true)
	for p in t.with_job("logger")+t.with_job("miner"):
		p.pos=t.VL.PLAZA
	t.set_alarm(false)
	check(not game.can_send() and not game.assign_search("chencho","Village"),"No discovery before hiring a scout")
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
	check(panel.tabs.Scouts.text.contains("●") and panel.sections.Republic.text.contains("●"),"Free scout highlights Scouts and Republic")
	game.open_desk()
	check(panel.page=="Scouts" and not panel.tabs.has("Today"),"M goes directly to Scouts")
	var choose=panel.body.find_children("*","Button",true,false).filter(func(b):return b.text.begins_with("Find village"))
	if choose: choose[0].pressed.emit()
	check(game.search(first).get("kind","")=="Village" and not game.league.s.villages[0].seen[0],"Choose a village from the scout menu")
	check(not panel.tabs.Scouts.text.contains("●"),"Choosing a search clears its dot immediately")
	var second=t.with_job("shipper")[0]
	check(t.assign(second.id,"scout") and game.assign_search(second.id,"Specialist"),"Different scout can seek specialists")
	panel.refresh()
	check(not panel.tabs.Scouts.text.contains("●"),"Dot clears after assigning both targets")
	check(not game.can_send() and t.money==cash,"No extra dispatch or guide fee")
	check(t.job_output(first,"scout",1)=="9.5 days" and t.job_output(first,"scout",4)=="8.0 days","Each level saves half a day")
	var before=t.crates_grown()
	for i in 300: t.tick(1.,0.)
	check(before==t.crates_grown() and game.search(first).worked==0,"Planning produces no passive progress")
	game.resolve_searches(2)
	check(game.league.s.heroes.any(game.league.open) and not game.league.s.villages[0].seen[0],"Only the specialist found on Day 2")
	game.resolve_searches(2)
	check(game.search(first).worked==2,"Cannot advance twice per day")
	var saved=t.save_state().duplicate(true)
	t.load_state(saved)
	check(game.search(first).worked==2 and game.search(second).kind=="Specialist","Search progress and targets survive reload")
	game.resolve_searches(3)
	check(game.league.s.villages[0].seen[0] and game.search(first).worked==0,"First council on Day 3")
	check(game.duration(first,"Village")==19,"Later village searches take the normal time")
	for day in range(4,13): game.resolve_searches(day)
	check(game.search(first).worked==18,"Nine days do not complete a 9.5 day search")
	game.resolve_searches(13)
	check(game.search(first).worked==1,"Carry the half-day remainder to the next search")
	check(t.assign(first.id,"farmer") and not game.search(first),"Reassigning cancels only that scout's search")
	var workers=t.with_job("logger")+t.with_job("miner")
	var timber=t.civic.timber.duplicate()
	for i in 180: t.tick(.5,0.)
	var occupied=[]
	for p in workers:
		check(p.pos.y< -22 and absf(p.pos.x)>12 and p.state=="chopping" and p.pos not in occupied and m.town_world.nav.is_open(p.pos),p.job+" reaches a distinct wooded work site at "+str(p.pos))
		check(t.woodland[p.job].any(func(site):return p.pos.is_equal_approx(site[0]) and p.facing.is_equal_approx(p.pos.direction_to(site[1]))),"Faces the actual resource")
		occupied.append(p.pos)
	check(timber==t.civic.timber,"No free materials from walking in planning")
	print("SCOUT FAILURES ",failures)
	quit(failures)
