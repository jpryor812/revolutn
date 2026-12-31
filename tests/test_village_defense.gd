extends SceneTree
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
	var main = load("res://scenes/standalone.tscn").instantiate()
	main.save_path = "user://standalone_test.json"
	root.add_child(main)
	current_scene=main
	for i in 8: await physics_frame
	main._enter_settlement()
	var t = main.town_world.town
	var game = main.estate
	var panel = main.management.panel
	var league = game.league
	check(main.management.active and paused and panel.visible and panel.page=="Missions","Opens on the paused village desk")
	check(t.money==900 and t.hired().size()==12 and t.wages_due()==96,"Starting cash and payroll")
	check(t.plants().size()==14 and t.storage_limit()==0 and t.stock.count("wood")==5 and t.stock.count("scrap_metal")==5 and t.stock.count("stone")==5,"Starting stock")
	check(main.survivor.has_weapon("38_revolver") and main.survivor.mag+main.survivor.reserve>=60,"Revolver ready")
	check(t.civic.shipping and not main.campaign.bay.busy() and not main.campaign.bay.prepared and league.active and not main.expedition.camps,"No fishing errand or expedition")
	for tab in ["Scouts","Partners","Watch","Accounts","Today"]:
		game.desk.show(tab)
		panel.refresh()
		check(panel.body.get_child_count()>1,tab)
	main.management.leave(true)
	for i in 15: await physics_frame
	game.send("Village")
	game.send("Specialist")
	check(t.money==875,"Scout charged once")
	main.day.clock.advance(240)
	check(league.s.villages[0].seen[0],"Scout finds a council")
	game.pledge(league.s.villages[0])
	check(game.state.pact==0,"Pledge reserved")
	main.day.clock.skip_to(22)
	check(main.day.warned and not main.town_world.raid.active,"One hour warning")
	main.day.toggle_sim()
	check(main.day.simulating(),"T can end preparations early")
	main.day.clock.skip_to(23)
	check(not main.day.simulating() and Engine.time_scale==1.,"Combat begins at normal speed")
	var raid=main.town_world.raid
	check(raid.active and not raid.river and not raid.opening and raid.sent==8,"Pledge raises the first road defense to eight")
	for i in 180:
		if not raid.active: break
		for s in raid.soldiers.duplicate():
			if is_instance_valid(s.who) and s.who.is_alive(): s.who.take_damage(10000.)
		await physics_frame
	check(not raid.active and game.state.streak==1,"Win counted once")
	var v=league.s.villages[0]
	check(v.owner==0 and t.Freight.active(t).has(v.site),"Defense secures a working estate")
	game.open_desk("Partners")
	panel.refresh()
	main.management.leave(true)
	main.day.clock.advance(61)
	check(main.day.clock.day==2 and t.paid_day==1 and game.state.closed==1,"Midnight books")
	main.save_settlement()
	main.load_settlement()
	check(game.state.streak==1 and league.s.villages[0].owner==0,"Reload preserves night log and partner")
	main.day.clock.skip_to(6)
	game.send("Specialist")
	main.save_settlement()
	main.load_settlement()
	main.day.clock.advance(240)
	check(league.s.heroes[0].found>=0 and league.open(league.s.heroes[0]),"A saved scouting trip enters the live recruiting market")
	var worker_count = t.present().size()
	v=league.s.villages[0]
	game.recruit(v,0)
	game.recruit(v,0)
	check(t.present().size()==worker_count+1,"Invite a volunteer once")
	game.open_desk()
	for title in ["Shipping","Sealed bids","Lab","Specialists","Logistics","Production","Settlement","Competition","Revolution","Missions"]:
		panel.open(title)
		check(panel.body.get_child_count()>0,title)
	main.day.clock.skip_to(22)
	check(not main.management.active and main.survivor.active,"Warning returns control on foot")
	main.day.clock.skip_to(23)
	check(raid.active and raid.river and raid.garrison,"Second night comes from the dock")
	main.save_settlement()
	main.load_settlement()
	check(raid.active and raid.river and game.state.night==2,"Live dock defense survives reload")
	main.company.front.fall("port")
	check(game.state.failed and raid.retreating,"Flag loss withdraws soldiers")
	main.day.clock.advance(65)
	for i in 40: await physics_frame
	check(main.day.clock.day==3 and main.day.garrison_day()==3 and game.strength(3)>game.strength(2),"Major third night scheduled after defeat")
	# Trigger the actual third assault after the loss, including the role mix.
	for i in 120:
		if not raid.active: break
		main.day.clock.advance(1.)
		await physics_frame
	check(not raid.active and game.state.streak==0 and game.state.history.size()==2,"Defeat recorded and regrouped")
	main.day.clock.skip_to(23)
	check(raid.active and not raid.river and raid.soldiers.any(func(row):return row.kind=="fast"),"Fast infantry arrives in third assault")
	# A thief escapes without taking the plaza. Both the local watch and
	# company milestones must count this as a defense, with the loss recorded.
	var victories=league.s.get("defended",0)
	raid.report.stolen=1
	raid.retreat()
	for i in 180:
		if not raid.active: break
		main.day.clock.advance(1.)
		await physics_frame
	check(not raid.active and game.state.streak==1 and league.s.defended==victories+1 and game.state.history[0][1].contains("Crates lost  1"),"Escaping soldiers cost cargo, not the flag")
	print("VILLAGE DEFENSE FAILURES ",errors)
	quit(errors)
