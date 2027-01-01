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
	main._enter_settlement(true)
	var t = main.town_world.town
	var game = main.estate
	var panel = main.management.panel
	var league = game.league
	# Choose a reproducible example of each approach in the opening assaults.
	for seed in 1024:
		main.day.river_seed=seed
		if main.day.approach(1)=="road" and main.day.approach(2)=="dock" and main.day.approach(3)=="forest": break
	check(main.management.active and paused and panel.visible and panel.page=="Ledger","Opens on the ledger")
	game.open_desk()
	check(t.money==900 and t.hired().size()==12 and t.wages_due()==96,"Starting cash and payroll")
	check(t.plants().size()==14 and t.storage_limit()==0 and t.stock.count("wood")==5 and t.stock.count("scrap_metal")==5 and t.stock.count("stone")==5,"Starting stock")
	check(main.survivor.has_weapon("38_revolver") and main.survivor.mag+main.survivor.reserve>=60,"Revolver ready")
	check(t.civic.shipping and not main.campaign.bay.busy() and not main.campaign.bay.prepared and league.active and not main.expedition.camps,"No fishing errand or expedition")
	for tab in ["Scouts","Partners","Watch","Accounts"]:
		game.open_desk(tab)
		panel.refresh()
		check(panel.body.get_child_count()>1,tab)
	main.management.leave(true)
	for i in 15: await physics_frame
	check(not game.clock.running and t.crates_grown()==0,"No autonomous economy on foot")
	t.assign(t.with_job("shipper")[0].id,"scout")
	game.report("Village","Test scout")
	check(t.money==900,"Council available on payroll")
	check(league.s.villages[0].seen[0],"Scout finds a council")
	# Honor an outstanding pledge made in a pre-visit save.
	game.state.pact=0
	game.state.pact_day=t.day
	league.s.villages[0].mandate=true
	game.end_day()
	check(not main.day.simulating() and Engine.time_scale==1.,"Combat begins at normal speed")
	var raid=main.town_world.raid
	check(raid.active and not raid.river and not raid.opening and raid.sent==10 and raid.soldiers.all(func(s):return s.kind=="rifle"),"Ten regulars on the road")
	var saved_at_knockout=false
	for i in 180:
		if not raid.active: break
		for s in raid.soldiers.duplicate():
			if is_instance_valid(s.who) and s.who.is_alive(): s.who.take_damage(10000.)
		if raid.standing()==0 and not saved_at_knockout:
			saved_at_knockout=true
			main.save_settlement()
			main.load_settlement()
		await physics_frame
	check(saved_at_knockout,"Reloaded between last knockout and defense result")
	check(not raid.active and game.state.streak==1,"Win counted once")
	check(game.clock.day==1 and game.cleared(),"Remain on the field before settling")
	game.end_day()
	main.story.card.close()
	check(not main.management.active and game.clock.minute==game.DAWN,"Morning opens on foot")
	var v=league.s.villages[0]
	check(v.owner==0 and t.Freight.active(t).has(v.site),"Defense secures a working estate")
	game.open_desk("Partners")
	panel.refresh()
	main.management.leave(true)
	for i in 3: await process_frame
	check(main.day.clock.day==2 and t.paid_day==1 and game.state.closed==1,"Midnight books")
	main.save_settlement()
	main.load_settlement()
	check(game.state.streak==1 and league.s.villages[0].owner==0,"Reload preserves night log and partner")
	game.report("Specialist","Test scout")
	main.save_settlement()
	main.load_settlement()
	check(league.s.heroes[0].found>=0 and league.open(league.s.heroes[0]),"A saved scouting trip enters the live recruiting market")
	var worker_count = t.present().size()
	v=league.s.villages[0]
	game.recruit(v,0)
	game.recruit(v,0)
	check(t.present().size()==worker_count+1,"Invite a volunteer once")
	game.open_desk()
	for title in ["Shipping","Sealed bids","Lab","Specialists","Logistics","Production","Settlement","Competition","Revolution","Scouts"]:
		panel.open(title)
		check(panel.body.get_child_count()>0,title)
	game.end_day()
	check(not main.management.active and main.survivor.active and raid.sent==12 and raid.soldiers.all(func(s):return s.kind=="rifle"),"End Day launches twelve regulars")
	check(raid.active and raid.river and raid.garrison,"Second night comes from the dock")
	main.save_settlement()
	main.load_settlement()
	check(raid.active and raid.river and game.state.night==2,"Live dock defense survives reload")
	main.company.front.fall("port")
	check(game.state.failed and raid.retreating,"Flag loss withdraws soldiers")
	raid.combat_minutes+=raid.TROOP_OFF+1
	for i in 40: await physics_frame
	game.end_day()
	main.story.card.close()
	check(main.day.clock.day==3 and main.day.garrison_day()==3 and game.strength(3)==12,"Third night scheduled after defeat")
	check(not raid.active and game.state.streak==0 and game.state.history.size()==2,"Defeat recorded and regrouped")
	game.end_day()
	check(raid.active and raid.forest and not raid.river and raid.soldiers.any(func(row):return row.kind=="fast"),"Fast infantry arrives in third assault")
	# A thief escapes without taking the plaza. Both the local watch and
	# company milestones must count this as a defense, with the loss recorded.
	var victories=league.s.get("defended",0)
	raid.report.stolen=1
	raid.retreat()
	for i in 180:
		if not raid.active: break
		raid.combat_minutes+=1.
		await physics_frame
	check(not raid.active and game.state.streak==1 and league.s.defended==victories+1 and game.state.history[0][1].contains("Crates lost  1"),"Escaping soldiers cost cargo, not the flag")
	game.end_day()
	main.story.card.close()
	# Older continuous saves could reach midnight with a fight underway.
	game.end_day()
	game.clock.advance(1445.-game.clock.minute)
	main.save_settlement()
	main.load_settlement()
	check(raid.active and game.state.night==4 and game.clock.day==5 and t.paid_day==4,"Loaded legacy raid after payroll")
	raid.retreat()
	raid.combat_minutes+=raid.TROOP_OFF+1
	for i in 40: await physics_frame
	check(game.planning() and game.clock.day==5 and game.clock.minute==game.DAWN and t.paid_day==4 and game.state.history.size()==4,"Legacy raid returns to planning without a second settlement")
	var old_rack=game.VL.STOREHOUSE
	var doorway=old_rack+Vector2(15,7)
	check(raid._rocket_target(old_rack).is_empty(),"An empty yard is not a rocket target")
	t.set_facilities({"warehouse":2})
	t.storage_sites=[doorway+Vector2(11,0),doorway]
	for i in 8: t._new_crate("store",old_rack)
	check(raid._rocket_target(doorway).get("pos")==doorway and raid._pick(doorway).get("pos")==doorway,"Soldiers target the nearest built warehouse instead of the old rack")
	print("VILLAGE DEFENSE FAILURES ",errors)
	quit(errors)
