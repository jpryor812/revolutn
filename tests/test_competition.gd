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
	check(league.active and league.markers.size()==5,"Three recruiting posts and two councils")
	for role in league.ROLES:
		var count:int=league.s.heroes.filter(func(h):return h.role==role).size()
		check(count in [1,2,3],role+" pool")
	var player:Node3D=main.survivor
	player.global_position=c.scene.point(league.place(0))
	league.interact(0)
	check(card.choose("Open public auction"),"Discovery into public auction")
	var h:Dictionary=league.s.heroes[0]
	check(h.by==0 and league.score(h,0)==0,"Finder must bid")
	check(league.ui.hero_tab=="Overview" and card.choose("Tab: Selling Points"),"Dossier opens on Overview; Selling Points tab")
	check(card.choose(": +5"),"Set live salary")
	var original_traits:Array=h.traits
	h.traits=[6]
	h.rates[6]=1
	league.s.kos=200
	league.offer(h,3)
	check(league.score(h,0)==39.5,"$8 contributes 12, plus 20 for 200 knockouts and 7.5 for discovery")
	h.found-=league.DAY
	check(league.score(h,0)==39.5,"Salary and standing do not accumulate")
	league.offer(h,8)
	league.s.kos=240
	check(league.score(h,0)==55.5,"$16 replaces $8 and 240 knockouts contribute 24")
	h.rates[6]=2
	check(league.score(h,0)==79.5,"Individual rates are uncapped")
	h.found+=league.DAY
	league.offer(h,-11)
	h.traits=original_traits
	league.s.kos=0
	var initial:float=league.score(h,0)
	var cash:int=t.money
	check(card.choose("Letter") and not card.choose("Private hut"),"One commitment per round")
	check(t.money==cash-2 and league.score(h,0)==initial+4,"Immediate cost and action effect")
	await shot("auction")
	card.close()
	player.global_position=c.scene.point(league.place(1))
	league.interact(1)
	check(card.choose("Sign privately") and card.choose("Confirm signing"),"Direct premium deal")
	check(league.research_points()==12 and league.due()==0,"Botanist hero works before first payday")
	for tab in ["Heroes","Map"]:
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
	check(league.s.tender.is_empty(),"Hotel tenders are switched off")
	main.save_settlement("Competition")
	main.load_settlement()
	h=league.s.heroes[0]
	v=league.s.villages[0]
	check(h.acts[0]==0 and h.spent==2 and v.reserve==22 and league.Lab.state(league.s).target=="Plantain","Save and restore auction, council and lab")
	# Buy the village, then beat off the troops the General sends.
	var paid_from:int=t.money
	check(league.village_price()==50 and league.buy_village(v) and t.money==paid_from-50,"Pay $50 for the first village")
	v.defense_at=league.now()
	league.last_tick=-1
	league.tick()
	check(league._fights.has(0) and not league.defending(0).is_empty(),"Troops come to punish the village")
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
		if i==1:
			cash=t.money
			league.action(h,0)
			check(t.money==cash and h.points[0]==4 and h.acts[0]==0,"Used letter stays unavailable next round after saving")
			check(league.due()>0 and league.Lab.progress(league.s,"Plantain")==12,"Next payroll and a morning of research")
		if i==3: check(league.Lab.known(league.s,"Plantain") and league.Lab.state(league.s).target=="Cavendish","Bred Plantain, then aims at the next variety")
		if i==4:
			check(league.open(h) and h.bids.slice(1).max()>0 and h.points.slice(1).max()>0,"Still contested in round five")
			league.action(h,4)
			league.offer(h,40)
			check(h.points[0]==39,"Last-day private hut plus letter")
		league.payday()
	check(h.owner==0 and not league.open(h) and t.specialist("Mercenary")==1,"Late high bid wins at five days")
	league.offer(h,-10)
	check(h.bids[0]==45,"Salary locked after signing")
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
	check(league.Lab.known(league.s,"Blue Java") and league.s.patents[0].owner==0 and league.s.strain=="Blue Java","Breeding Blue Java wins the hotel market")
	var rare:Array=t.trade.offers.filter(func(o):return o.get("strain","")=="Blue Java")
	check(not rare.is_empty(),"Exclusive order generated")
	var o:Dictionary=rare[0]
	t.trade.accept(o.id,"ridge")
	var q:Dictionary=t.plants()[0]
	q.growth=1.
	t._restage(q)
	var crate:Dictionary=t.crate(t.harvest(q.i))
	check(crate.get("strain","")=="Blue Java" and t.premium(crate)==league.Lab.price("Blue Java"),"Research changes real harvest")
	var regular:Dictionary=t._new_crate("ship",VL.DOCK)
	var rotten:Dictionary=t._new_crate("ship",VL.DOCK)
	rotten.strain="Blue Java"
	rotten.rot=true
	t._sell(crate)
	for i in 5:
		var extra:Dictionary=t._new_crate("ship",VL.DOCK)
		extra.strain="Blue Java"
	t.trade._sail()
	check(t.count("sea")==6 and regular.at=="ship" and rotten.at=="ship" and o.source=="port","Load only fresh matching fruit from the correct village")
	t.trade._land(t.trade.voyages[0])
	check(league.s.sales==84 and league.s.orders==1,"Real delivered contract income counts")
	c.s.signed=true
	player.global_position=VL.at(VL.ELDER)
	check(league.barrier().contains("$300"),"Earnings gate blocks early victory")
	league.s.sales=300
	league.liberate()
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
	league.action(late,0)
	var remaining:int=t.money
	late.bids[2]=25
	late.found=league.now()-5*league.DAY
	league.tick()
	check(late.owner>0 and remaining==t.money,"Losing company forfeits gift but pays no salary")
	var p:Dictionary=league.s.patents[1]
	p.owner=1
	p.until=clock.day+2
	t.day=clock.day
	league.refresh()
	check(t.premium({"strain":"Purple Majesty"})==0,"Rival patent blocks premium")
	t.day+=2
	check(t.premium({"strain":"Purple Majesty"})==league.Lab.price("Purple Majesty"),"Market reopens when patent expires")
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
