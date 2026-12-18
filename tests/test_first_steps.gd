extends SceneTree
const VL=preload("res://scripts/world/village_layout.gd")
var errors:=0
func check(ok:bool,title:String) -> void:
	print("PASS " if ok else "FAIL ",title)
	if not ok: errors+=1

func _initialize() -> void:
	play.call_deferred()

func play() -> void:
	var main:Node=load("res://scenes/main.tscn").instantiate()
	main.save_path="/tmp/first_steps_%d.json"%OS.get_process_id()
	root.add_child(main)
	current_scene=main
	for i in 10: await physics_frame
	main._enter_settlement()
	var p:Node3D=main.survivor
	var world:Node=main.town_world
	var t:RefCounted=world.town
	var clock:Node=main.day.clock
	var g:Node=main.campaign
	var hints:Node
	for child in g.get_children():
		if child.has_method("label"): hints=child
	main.story._accept()
	check(is_equal_approx(main.day.first_due+main.day.FIRST_WALK,clock.minute+60.),"Soldiers arrive one hour after accepting")
	await create_timer(.4).timeout
	check(not t.civic.shipping and world.captain.visible and g.quests.room.visible and g.quests.has_water(),"Captain Hale is on the pier; the chapel and well are intact")
	main.story.open_dock()
	check(main.story.card.is_open and main.story.card.choose("Aye aye"),"...and she only says come back later")
	var ids:Array=t.present().map(func(x):return x.id)
	ids.sort()
	check(ids==["beto","chencho","lupe","tomas"],"Four villagers to hire before the raid (%s)"%[ids])
	p.global_position=VL.at(VL.ELDER)
	main.story.talk_elder()
	check(main.story.card.choose("Buy Canela") and main.company.s.horse and t.money==38 and not main.company.s.invited,"Buy donkey without starting Chapter 2")
	p.global_position=world._on_ground(VL.BOULDER+Vector2(0,1.6))
	p.orbit.rotation=Vector3.ZERO
	await physics_frame
	p._enter_cover()
	check(p.cover!=null,"Boulder cover")
	p._leave_cover()
	var cash_before:int=t.money
	for id in ["lupe","beto"]: t.hire(id,"guard")
	check(cash_before-t.money==t.wage(t.person("lupe"))+t.wage(t.person("beto")) and t.wage(t.person("lupe"))==2 and t.wages_due()==0,"Hiring pays a dollar per level up front ($%d)"%(cash_before-t.money))
	clock.advance(60.)
	await create_timer(.4).timeout
	var raid:Node=world.raid
	check(raid.opening and raid.soldiers[0].who.priority_guard==world.bodies.lupe and raid.soldiers[1].who.priority_guard==world.bodies.beto,"One collector per guard")
	p.health.health=49
	await process_frame
	await process_frame
	check(paused and main.story.card.is_open and main.story.has("healing"),"Healing pauses first raid")
	var event:=InputEventKey.new()
	event.physical_keycode=KEY_H
	event.pressed=true
	await create_timer(.23,true).timeout
	Input.parse_input_event(event)
	await process_frame
	event=event.duplicate()
	event.pressed=false
	Input.parse_input_event(event)
	await process_frame
	check(not paused,"H resumes play")
	if paused: main.story.card.close()
	check(p.health.health==59,"Ten health")
	for i in 5: raid.soldiers[i].who.take_damage(1000.)
	await create_timer(.5).timeout
	check(raid.active and not raid.retreating and raid.standing()==1,"Last one stays")
	raid.soldiers[5].who.take_damage(1000.)
	await create_timer(.5).timeout
	check(not raid.active and raid.report.knocked_out==6,"Six knockdowns")
	var q:Node=g.quests
	main.story.craft("38_revolver")
	await create_timer(.4).timeout
	check(main.objectives.text().begins_with("E • Loot the knocked-out soldiers"),"After the raid: loot the soldiers (%s)"%main.objectives.text())
	check(t.civic.drops.all(func(b):return b.loot in ["watch","necklace"] and b.wood<=1 and b.stone<=1 and b.scrap_metal<=1),"Only valuables and single resource units")
	var cash_loot:int=t.money
	for bag in t.civic.drops.duplicate(): g.collect(bag)
	await create_timer(.3).timeout
	check(t.civic.drops.is_empty() and t.money>cash_loot and t.civic.looted,"Looted every soldier (+$%d)"%(t.money-cash_loot))
	check(q.current()=="chencho" and not q.heard("chencho"),"First request: the grove")
	check(main.objectives.text().begins_with("Don Chencho needs your help with the banana grove"),"Go and talk to him (%s)"%main.objectives.text())
	main.story.talk_person("chencho")
	check(main.story.card.is_open and main.story.card.choose("I'll do it") and q.heard("chencho"),"Chencho asks for two trees and two farmers")
	main.story.card.close()
	for i in 2:
		var crate:Dictionary=t._new_crate("store",VL.STOREHOUSE)
		main.story.pick_up(crate.id)
		await process_frame
		if i==0:
			await create_timer(.3).timeout
			check(main.objectives.text().begins_with("Plant now, sell later"),"Plant now, sell later (%s)"%main.objectives.text())
		main.interactions.plant_carried(t.next_free_plot())
	check(q.planted()==2,"Two new trees")
	for id in ["chencho","tomas"]: t.hire(id,"farmer")
	await create_timer(.5).timeout
	check(q.done("chencho") and t.civic.shipping and world.captain.visible,"Grove done: Captain Hale docks")
	check(q.current()=="alcazar" and t.capacity()==8,"Eight plots and the family request")
	q.talk("alcazar")
	check(main.story.card.choose("I'll do it"),"Agree to house refugees")
	main.story.card.close()
	t.money=80
	t.stock.spend({"stone":t.stock.count("stone")})
	var fee:int=q.bill()
	check(fee>0,"Dock has missing cottage supplies")
	main.story.open_dock()
	check(main.story.card.choose("Buy cottage supplies") and t.money==80-fee,"Buy only missing supplies")
	main.story.open_dock()
	var sale:int=t.civic.watch*2+t.civic.get("necklace",0)*3
	check(main.story.card.choose("Sell valuables") and t.money==80-fee+sale and not main.story.card.choose("Sell valuables"),"Sell each find once")
	p.global_position=VL.at(VL.LOT)
	main.story.card.close()
	main.build_mode.set_enabled(true)
	var mode=main.build_mode
	check(mode.current_def().id=="cottage","B suggests Village Cottage")
	mode._compute_target({"position":VL.at(VL.LOT),"normal":Vector3.UP},null,Vector3.FORWARD)
	check(mode.target.reason=="","Plot ready "+mode.target.reason)
	mode.place()
	await create_timer(.4).timeout
	check(g.capital_beds().size()==2,"Cottage provides two sheltered beds")
	q.talk("alcazar")
	check(main.story.card.choose("Your house is ready") and q.done("alcazar"),"Family settles")
	check(t.person("nico").hired and t.person("nena").hired,"Family employed")
	for id in ["lupe","beto"]:
		if not t.person(id).hired: t.hire(id,"guard")
		else: t.assign(id,"guard")
	g.open_book()
	for section in ["Hiring","Settlement","Shipping","Ledger"]:
		check(main.story.card.choose(section) and g.section==section,"Journal tab "+section)
	check(main.story.card.choose("Chapter 2") and t.forecast()<=24,"Business forecast")
	check(main.story.card.choose("Sign and load") and t.trade.loading!=0,"Sign and load first export")
	main.story.card.close()
	check(main.company.competition.active and not main.company.s.discovered,"Rivals active without travel")
	var prior:int=t.money
	for i in 6: t._sell(t._new_crate("store",VL.STOREHOUSE))
	t.trade._sail()
	g.open_book()
	check(main.story.card.choose("Shipping") and main.story.card.find_children("*","Label",true,false).any(func(l):return "6 at sea" in l.text),"Shipping page shows the cargo at sea")
	main.story.card.close()
	var before_xp=g.c.get("xp_total",0)
	t.trade._land(t.trade.voyages[0])
	check(g.c.xp_total==before_xp+3,"Six delivered crates award 3 XP")
	check(t.money==prior+36 and not g.graduated(),"First delivery pays $36 before reinvestment")
	main.story.open_dock()
	check(main.story.card.choose("Buy planting crate"),"Hale sells planting stock")
	main.story.card.close()
	check(t.suckers==1,"Purchase planting stock")
	g.open_book()
	main.story.card.close()
	t.route_harvest(true)
	check(t.replanting(),"Enable replant")
	t._new_crate("store",VL.STOREHOUSE)
	t.tick(.01,.02)
	check(t.suckers==2 and t.count("store")==0,"Replant routes warehouse fruit to farmers")
	t.route_harvest(false)
	check(not t.replanting(),"Resume dock delivery")
	main.story.card.close()
	t.expand()
	check(t.capacity()==16 and g.graduated(),"First expansion and graduation")
	main.save_settlement()
	main.load_settlement()
	await create_timer(.3).timeout
	check(g.capital_beds().size()==2 and g.graduated() and t.capacity()==16,"Tutorial, home and field survive save")
	print("FIRST STEPS FAILURES ",errors)
	quit(errors)
