extends "res://tests/test_hq_controls.gd"

func dismiss():
	g.ui.pop.hide()
	g.pending.clear()

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	seed(35)
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	await process_frame
	var s=g.s
	g.town.desk.next=1e6 # Isolate the scheduled raid from unrelated requests.
	var e=s.econ
	verify("Year 3" in g.turns.date(105) and "Week 105" in g.turns.date(105),"Year rolls after 52 turns")
	var first=e.offers.front().id
	for i in 50:g._process(.2)
	verify(g.now()==0 and not e.picked,"Planning freezes the economy")
	await click(g.ui.turn_button)
	verify(g.page=="Shipping" and s.week==1,"Review shipping before advancing")
	g.economy.buy_rig("small")
	g.economy.sign(first)
	verify(e.signed.size()==1,"Starter contract")
	g.ui.turn_refresh=0.
	g.ui.frame(0.)
	await click(g.ui.skip_button)
	verify(g.now()==0 and g.ui.pop.visible,"End week asks about unfinished business")
	await click(button(g.ui.pop,"End week anyway"))
	verify(g.now()==24 and s.week==2 and s.books.size()==1,"One click settles exactly one week")
	verify(e.offers_day==1 and e.offers.front().id!=first and e.picked>0,"Harvest and new offers")
	verify(e.offers.all(func(o):return o.city in ["Havana","New Orleans"]),"Starter ports")
	verify(e.auctions.any(func(o):return o.source==0) and not e.auctions.any(func(o):return o.id==first),"Only unsigned orders reach the sealed market")
	verify(e.auctions.any(func(o):return o.source!=0),"Buyers declined by rivals open to bids")
	dismiss()
	s.cash=100000
	s.level=8
	g.turns.review.clear()
	dismiss()
	verify(g.turns.task(g)[0]=="Skills","Level-up goes to the weekly action queue")
	g.turns.act(g)
	verify(g.ui.skills!=null,"Upgrade character opens the skill tree")
	g.ui.close_skills()
	g.economy.buy_ship("coaster")
	verify(e.fleet.size()==1,"Locked hull")
	s.orders=6
	s.built=25
	verify(not g.office.ready(g),"Road segments alone cannot qualify an upgrade")
	s.projects=4
	g.office.improve(g)
	verify(s.era==1 and s.cash==92500,"Upgrade consumes capital")
	g.economy.buy_ship("coaster")
	verify(e.fleet.size()==2,"Unlock steamer")
	g.place("tower",Vector2(32,29))
	g.town.stats()
	verify(g.combat.warning_hours()==2,"Guard lookout gives two hours")
	g.place("radio",Vector2(32,40))
	s.defense.due=g.now()+1
	g.turns.advance(g)
	verify(e.offers.any(func(o):return o.city=="Houston"),"Regional route available")
	dismiss()
	g.turns.frame(g,0.)
	verify(g.third and g.turns.preparing(g) and s.prep==6,"Radio alert on foot")
	dismiss()
	g.turns.frame(g,24.)
	verify(is_equal_approx(s.prep,5.) and g.now()==48,"Preparation leaves calendar frozen")
	g.turns.fight(g)
	verify(g.battle,"Start combat early")
	if g.battle:g.combat.resolve(true)
	dismiss()
	verify(not g.battle and not g.turns.preparing(g),"Return to planning")
	s.cash=200000
	s.projects=18
	s.orders=60
	g.office.improve(g)
	verify(s.era==1,"Industrial office requires research")
	for variety in ["Cavendish","Plantain"]:
		s.varieties.append(variety)
		g.office.improve(g)
		g.economy.offers()
		verify(e.offers.any(func(o):return o.city==("Boston" if s.era==2 else "Liverpool")),"New long-distance port")
	verify(s.era==3 and s.cash==70000,"Final office unlocks after two research projects")
	g.save_path="user://test_hq_weekly.save"
	verify(g.save_game() and g.load_game() and g.s.era==3 and g.s.week==3,"Campaign resumes on same week and office tier")
	s=g.s
	g.s.defense.due=g.now()+1.
	g.turns.advance(g)
	dismiss()
	g.turns.frame(g,0.)
	dismiss()
	g.turns.frame(g,6*g.turns.SECONDS_PER_HOUR)
	verify(g.battle and g.s.week==4,"Preparation expires into combat without spending another turn")
	if g.battle:g.combat.resolve(true)
	dismiss()
	for i in range(5,181):
		s.week=i
		g.race.daily()
		if g.now()>=g.council.c.next_bid:g.council.rival_bid()
		dismiss()
		if s.race.win:break
	print("Rival finish ",s.week," ",s.race.win)
	verify(s.week>=100 and s.week<=150,"Rival campaign length")
	quit(1 if failures else 0)
