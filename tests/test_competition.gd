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
	main.save_path="/tmp/auction_%d.json"%OS.get_process_id()
	root.add_child(main)
	current_scene=main
	for i in 10: await physics_frame
	main._enter_settlement()
	var c:Node=main.company
	var league:Node=c.competition
	var t:RefCounted=c.home
	var card:Node=main.story.card
	var clock:Node=c.clock
	main.story._accept()
	check(not league.active and league.markers.is_empty(),"Chapter one protected")
	c.s.invited=true
	t.civic.shipping=true
	t.money=1000
	league.launch()
	check(league.active and league.markers.size()==30,"Ten recruiting posts and twenty councils")
	for role in league.ROLES:
		var count:int=league.s.heroes.filter(func(h):return h.role==role).size()
		check(count in [1,2,3],role+" pool")
	var player:Node3D=main.survivor
	player.global_position=c.scene.point(league.place(0))
	league.interact(0)
	check(card.choose("Start talking"),"Meeting a specialist starts the race")
	var h:Dictionary=league.s.heroes[0]
	var cash:int
	check(h.by==0 and league.score(h,0)==10 and league.score(h,1)==0,"Discovery counts before salary")
	league.promise(h,"statue")
	await shot("race")
	card.close()
	main.build_mode.spawn_by_id("research_bench","furniture",Vector3i(0,-17,0))
	main.campaign.community.scan()
	league.hire(league.s.heroes[1],0)
	check(league.research_points()==t.level(t.person(league.s.heroes[1].uid),"botanist") and league.due()==0,"A botanist works before the first payday")
	for tab in ["Specialists","Map"]:
		league.ui.show(tab)
		check(card.is_open and card.spec.items.size()>0,tab)
		await shot(tab)
	check(main.campaign.lab_rows().size()>2,"Lab rows in the journal")
	league.ui.show("Lab")
	check(main.campaign.section=="Lab","K → Lab opens the journal's Lab tab")
	main.story.card.close()
	main.management.panel.hide()
	card.close()
	player.global_position=c.scene.point(league.place(3))
	league.interact(3)
	var v:Dictionary=league.s.villages[0]
	league.village_bid(v,10)
	league.project(v,0,false)
	league.project(v,1,true)
	check(v.built==[0] and v.pledged==[1] and league.favor(v,0)==128,"On-site build and conditional project")
	await shot("vote")
	card.close()
	league.Lab.choose(league.s,"Plantain")
	check(league.s.race.deals.is_empty(),"No bids before Day 3")
	main.save_settlement("Competition")
	main.load_settlement()
	h=league.s.heroes[0]
	v=league.s.villages[0]
	v.entry="military"
	league.draw_tasks(v)
	check(h.deals[0].size()==1 and v.reserve==22 and league.Lab.state(league.s).target=="Plantain","Save and restore auction, council and lab")
	# Buy the village, then beat off the troops the General sends.
	var paid_from:int=t.money
	check(not league.buy_village(v),"A request required before defense")
	for task in v.tasks: league.finish_task(v,task,true)
	check(league.village_price()==50 and league.buy_village(v) and t.money==paid_from-50,"One $50 request for the first village")
	v.defense_at=league.now()
	league.last_tick=-1
	league.tick()
	check(league._fights.has(0) and not league.defending(0).is_empty(),"Troops come to punish the village")
	check(league.defending(0).size()==8 and league.defending(0).all(func(a):return not a.follow_pass and a.goal.distance_to(c.scene.point(league.place(3)))<15.),"Eight attackers march toward the village, bypassing the capital pass")
	for a in league.defending(0): a.take_damage(10000.)
	await create_timer(.3).timeout
	league.last_tick=-1
	league.tick()
	check(v.owner==0 and v.built.size()==2 and v.reserve==0,"Beat the troops: the village joins and the pledged repair is built")
	check(league.village_price()==75,"The next village costs $75")
	league.ui.show("Offer",0)
	card.close()
	for i in range(1,6):
		clock.minute+=240
		league.tick()
		clock.minute-=240
		clock.day+=1
		league.morning(clock.day)
		league.tick()
		if i==2: league.Lab.state(league.s).progress["Plantain"]=league.Lab.VARIETIES.Plantain.cost-1
		if i==1: check(league.Lab.progress(league.s,"Plantain")==league.research_points(),"A morning of research")
		if i==3: check(league.Lab.known(league.s,"Plantain") and league.Lab.state(league.s).target=="Cavendish","Bred Plantain, then aims at the next variety")
		if i==3:
			check(league.open(h) and h.bids.slice(1).max()>0,"Still contested on the last day")
			league.offer(h,90)
		league.payday()
	check(h.owner==0 and not league.open(h) and t.specialist("Mercenary")==1,"Late high salary wins at four days")
	var locked:int=h.bids[0]
	league.offer(h,-10)
	check(h.bids[0]==locked,"Salary locked after signing")
	check(v.owner==0 and v.built.size()==2 and v.reserve==0,"Charter installs pledged tower")
	var other:Dictionary=league.s.villages[1]
	league.find_village(other,0)
	cash=t.money
	league.project(other,0,true)
	league.settle_village(other)
	check(t.money==cash and other.owner!=0 and other.built.is_empty(),"Loss refunds reserved funds")
	var tree:Dictionary=league.Lab.state(league.s)
	tree.known.append_array(["Cavendish","Lady Finger","Red Dacca"])
	tree.target="Blue Java"
	tree.progress["Blue Java"]=109
	clock.day+=1
	league.morning(clock.day)
	check(league.Lab.known(league.s,"Blue Java") and t.civic.seed_packages.get("Blue Java",false),"Breeding Blue Java unlocks its seed")
	var race=league.race
	check(not race.state.deals.any(func(b):return b.order.strain=="Blue Java"),"No same-day discovery contract")
	race.trade_day(clock.day+1)
	race.open_market(clock.day+1)
	var rare:Array=race.state.deals.filter(func(b):return b.order.strain=="Blue Java")
	check(not rare.is_empty(),"Next-day bidding opens")
	var o:Dictionary=t.trade.variety_offer("Blue Java",6,14,false)
	o.exclusive=true
	t.money+=1500
	t.trade.buy_boat("coaster")
	check(t.trade.accept(o.id,"ridge"),"Coaster opens the hotel route")
	var empty=t.plots.filter(func(plot):return t.available(plot.i,"Blue Java"))[0]
	main.interactions.collect_seed("Blue Java")
	t.plant_at(empty.i)
	var q:Dictionary=empty
	q.due=0
	q.growth=1.
	t._restage(q)
	var crate:Dictionary=t.crate(t.harvest(q.i))
	check(crate.get("strain","")=="Blue Java" and t.premium(crate)==0,"Research changes real harvest")
	var regular:Dictionary=t._new_crate("ship",VL.DOCK)
	var rotten:Dictionary=t._new_crate("ship",VL.DOCK)
	rotten.strain="Blue Java"
	rotten.rot=true
	t.minute=1200
	t._sell(crate)
	for i in 5:
		var extra:Dictionary=t._new_crate("ship",VL.DOCK)
		extra.strain="Blue Java"
	t.day+=1
	t.minute=0
	t.trade._sail()
	check(t.count("sea")==6 and regular.at=="store" and rotten.at=="spoiled" and o.source=="port","Load only fresh matching fruit from the correct village")
	t.trade._land(t.trade.voyages[0])
	check(league.s.sales==84 and league.s.orders==1,"Real delivered contract income counts")
	c.s.signed=true
	player.global_position=VL.at(VL.ELDER)
	check(league.barrier().contains("20 achievements"),"Achievements gate early victory")
	league.s.sales=300
	for j in 25: race.state.marks[0].append(j)
	t.money=5500000
	for v2 in league.s.villages.slice(3,6): v2.owner=0
	league.refresh()
	league.liberate()
	check(not league.won and t.money==5000000,"The declaration spends the fund without ending play")
	race.action("exports")
	race.action("gate")
	race.state.attempt.end=league.now()
	race.tick()
	check(league.won and c.front.plan(clock.day+1).is_empty() and c.front.plan(clock.day+1,true).is_empty(),"Victory ends collections")
	card.close()
	main.save_settlement("Victory")
	main.load_settlement()
	check(league.won and league.active and league.s.sales==300,"Post-victory save")
	clock.day+=1
	var balance:int=t.money
	t.money=0
	league.payday()
	check(league.s.back>0 and t.specialist("Mercenary")==0,"Unpaid specialists suspend their perks")
	t.money=balance
	league.settle_back()
	check(league.s.back==0 and t.specialist("Mercenary")==1,"Back pay restores perks")
	var late:Dictionary=league.s.heroes.back()
	if late.found==-1: league.discover(late,1)
	league.offer(late,1)
	league.promise(late,"statue")
	var remaining:int=t.money
	late.bids[2]=95
	clock.minute=league.ANSWER+1
	late.found=league.now()-league.Rules.RACE_DAYS*league.DAY
	league.last_tick=-1
	league.tick()
	check(late.owner>0 and remaining==t.money,"Losing company forfeits gift but pays no salary")
	league.race.discovered("Purple Majesty",1,clock.day)
	league.refresh()
	check(t.premium({"strain":"Purple Majesty"})==0,"Premium paid on matching orders only")
	var old:Dictionary=c.save_state()
	old.erase("league")
	c.restore(old)
	league.ledger_loaded()
	check(league.active and league.s.sales==84 and league.s.orders==1 and not league.won,"Legacy Chapter 2 save credits actual deliveries")
	print("COMPETITION FAILURES ",errors)
	quit(errors)

func shot(id:String) -> void:
	if DisplayServer.get_name()=="headless": return
	for i in 8: await process_frame
	var img:=root.get_texture().get_image()
	img.resize(1280,800)
	img.save_jpg("res://.godot/look/"+id+".jpg",.92)
