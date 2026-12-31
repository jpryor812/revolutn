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
	main._enter_settlement()
	var game = main.estate
	var t = game.t
	var league = game.league
	var clock = game.clock
	var raid = main.town_world.raid
	t.assign(t.with_job("shipper")[0].id,"scout")
	game.send("Village")
	var load_key = InputEventKey.new()
	load_key.pressed = true
	load_key.physical_keycode = KEY_F8
	main.management._input(load_key)
	check(not game.state.scout and not game.can_send() and t.money==900 and not main.management.active,"F8 from management reverses an unsaved scouting order")
	check(not t.civic.get("bay","") and t.civic.partners==0 and t.civic.dividend_pct==0,"No automatic fishing partner or export charge")
	t.book(5000,"finds","Cover payroll for the calendar test")
	t.assign(t.with_job("shipper")[0].id,"scout")
	for day in range(1,8):
		check(not game.state.get("reviewed",[]) and game.planning(),"Fresh decisions each morning")
		main.day.toggle_sim()
		check(main.management.panel.page=="Build","T opens the first daily decision")
		main.day.toggle_sim()
		check(main.management.panel.page=="Hiring","Skip to hiring without building")
		var kind = "Village" if day%2 else "Specialist"
		var available = game.options(kind).size()
		game.send(kind)
		check(clock.day==day and not game.state.scout and game.options(kind).size()<available,"Scout returns on day %d"%day)
		if day==1:
			var v = league.s.villages[0]
			v.gift="intel"
			game.pledge(v)
		if day==2:
			check(game.warning_minutes()>=180 and league.force_size()==10 and t.civic.dividend_pct>0,"A working pact adds early warning, export share and a harder next pledge")
		var before=Time.get_ticks_msec()
		game.end_day()
		print("Day ",day," resolved to raid in ",Time.get_ticks_msec()-before," ms")
		check(raid.active and not game.can_send(),"Watch closes scouting on day %d"%day)
		game.lanterns.update(main,0.)
		var red = game.lanterns.lamps.filter(func(lamp):return lamp.light.light_color==game.lanterns.RED)
		check(red.size()==2 and red.all(func(lamp):return lamp.route==("road" if day%2 else "dock")),"Only the threatened approach lights red")
		check(raid.active and raid.river==(day%2==0),"Correct route on night %d"%day)
		if day==4: check(raid.soldiers.any(func(row):return row.kind=="thief"),"A thief joins the dock attack")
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
		check(t.paid_day==day and game.state.closed==day and game.state.streak==day,"Close and credit night %d exactly once"%day)
	check(league.s.villages.any(func(v):return v.has("last_visit")),"Rival envoys negotiate without a player expedition")
	check(game.state.history.size()==7 and not main.expedition.camps and not main.campaign.bay.prepared,"Seven nights at home with no outside missions")
	var partner=league.s.villages[0]
	check(partner.trouble!="" and not t.Freight.active(t).has(partner.site),"Partner problems suspend freight")
	if partner.trouble:
		league.resolve(partner)
		check(t.Freight.active(t).has(partner.site),"Remote help restarts shipments")
	game.open_desk("Accounts")
	main.management.set_speed(0)
	for section in ["Scouts","Watch","Partners","Today"]:
		game.desk.show(section)
		main.management.panel.refresh()
	for page in ["Hiring","Trade","Lab","Fleet","Markets","Tasks in progress","Settlement","Ledger","Revolution"]:
		main.management.panel.open(page)
	main.management.leave(true)
	main.save_settlement()
	main.load_settlement()
	check(clock.day==8 and game.state.streak==7 and game.state.closed==7 and game.can_send(),"The next week is playable after reload")
	print("VILLAGE CALENDAR FAILURES ",errors)
	quit(errors)
