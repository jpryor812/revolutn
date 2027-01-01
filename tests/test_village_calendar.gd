extends SceneTree
## Exercise a whole week with the actual start screen, midnight settlement and
## nightly dispatch. Resolve each fighting wave quickly, without changing AI.
var errors = 0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	# Accelerated waves can end before the audio thread plays their effects.
	if DisplayServer.get_name()=="headless":
		load("res://scripts/fx/sfx.gd").muted = true
	play.call_deferred()

func play():
	var path = ProjectSettings.get_setting("application/run/main_scene")
	var main = load(path).instantiate()
	root.add_child(main)
	current_scene = main
	for i in 6: await physics_frame
	check(main.standalone and main.save_path=="user://saves/village_defense.json" and main.morning_path()=="user://saves/village_defense_morning.json","Default launcher and independent save names")
	main.save_path = "user://village_calendar_test.json"
	main._enter_settlement(true)
	var game = main.estate
	var t = game.t
	var league = game.league
	var clock = game.clock
	var raid = main.town_world.raid
	t.assign(t.with_job("shipper")[0].id,"scout")
	game.assign_search(t.with_job("scout")[0].id,"Village")
	var load_key = InputEventKey.new()
	load_key.pressed = true
	load_key.physical_keycode = KEY_F8
	main.management._input(load_key)
	check(not game.state.scout and not game.can_send() and t.money==900 and not main.management.active,"F8 from management reverses an unsaved scouting order")
	check(not t.civic.get("bay","") and t.civic.partners==0 and t.civic.dividend_pct==0,"No automatic fishing partner or export charge")
	t.book(5000,"finds","Cover payroll for the calendar test")
	var scouts=t.with_job("shipper")
	for p in scouts: t.assign(p.id,"scout")
	check(game.assign_search(scouts[0].id,"Specialist") and game.assign_search(scouts[1].id,"Village"),"Two concurrent searches")
	for day in range(1,10):
		check(game.planning() and clock.day==day,"Fresh decisions each morning")
		main.day.toggle_sim()
		var builder=main.management.field
		check(builder.visible and builder.choices[builder.index].key=="warehouse","T selects the missing warehouse on foot")
		main.day.toggle_sim()
		check(not builder.visible and main.management.panel.page!="Build" and main.management.panel.page!="Missions","T skips ahead to another action")
		if day<=3:
			check(league.s.heroes.any(func(h):return h.found>=0 and h.get("by",-1)==0)==(day>=2),"First specialist on Day 2")
			check(league.s.villages[0].seen[0]==(day>=3),"First village on Day 3")
		if day==3:
			var v=league.s.villages[0]
			v.gift="intel"
			for j in 3: t._new_crate("ship",Vector2.ZERO)
			main.management.panel.open("Ledger")
			var visits=main.management.panel.body.find_children("*","Button",true,false).filter(func(b):return b.text=="Visit "+v.name)
			check(visits.size()==1,"Day 3 ledger links straight to the scout discovery")
			if visits.is_empty():
				quit(1)
				return
			visits[0].pressed.emit()
			check(main.story.card.choose("Blight relief") and main.story.card.choose("Defend "),"Help the council before the night's home raid")
			for actor in league.defending(0): actor.take_damage(10000.)
			for j in 5: await process_frame
			check(v.owner==0 and main.story.card.choose("Return to Platanera"),"Day 3 visit earns a pact")
			if game.visits.active():
				quit(1)
				return
		if day==4:
			check(game.warning_minutes()>=180 and league.force_size()==10 and t.civic.dividend_pct>0,"Pact adds early warning and a harder next defense")
		var expected=main.day.approach(day)
		var before=Time.get_ticks_msec()
		game.end_day()
		print("Day ",day," resolved to raid in ",Time.get_ticks_msec()-before," ms")
		check(raid.active and not game.can_send(),"Watch closes scouting on day %d"%day)
		game.lanterns.update(main,0.)
		var red = game.lanterns.lamps.filter(func(lamp):return lamp.light.light_color==game.lanterns.RED)
		var fronts=game.fronts(day)
		check(fronts.size()==(2 if day==5 else 1) and red.size()==fronts.size()*2 and red.all(func(lamp):return lamp.route in fronts),"Each threatened approach lights red")
		check(raid.active and t.threat==expected and raid.river==(expected=="dock") and raid.forest==(expected=="forest"),"Correct route on night %d"%day)
		if day==4: check(raid.soldiers.any(func(row):return row.kind=="thief"),"A thief joins the fourth assault")
		for i in 360:
			if not raid.active: break
			for row in raid.soldiers.duplicate():
				if is_instance_valid(row.who) and row.who.is_alive():
					row.who.take_damage(10000.)
			await physics_frame
		if raid.active:
			check(false,"Defense still active after knockouts")
			quit(1)
			return
		for i in 3: await process_frame
		check(game.clock.day==day and game.cleared(),"Loot before advancing")
		game.end_day()
		main.story.card.close()
		check(t.paid_day==day and game.state.closed==day and game.state.streak==day,"Close and credit night %d exactly once"%day)
	check(league.s.villages.any(func(v):return v.has("last_visit")),"Rival envoys negotiate without a player expedition")
	check(game.state.history.size()==7 and not main.expedition.camps and not main.campaign.bay.prepared,"Seven recent nights at home with no outside missions")
	var partner=league.s.villages[0]
	check(partner.trouble!="" and not t.Freight.active(t).has(partner.site),"Partner problems suspend freight")
	if partner.trouble:
		league.resolve(partner)
		check(t.Freight.active(t).has(partner.site),"Remote help restarts shipments")
	game.open_desk("Accounts")
	main.management.set_speed(0)
	for section in ["Scouts","Watch","Partners"]:
		game.open_desk(section)
		main.management.panel.refresh()
	for page in ["Hiring","Trade","Lab","Fleet","Markets","Tasks in progress","Settlement","Ledger","Revolution"]:
		main.management.panel.open(page)
	main.management.leave(true)
	main.save_settlement()
	main.load_settlement()
	check(clock.day==10 and game.state.streak==9 and game.state.closed==9 and game.state.searches.size()==2,"The next week is playable after reload")
	print("VILLAGE CALENDAR FAILURES ",errors)
	quit(errors)
