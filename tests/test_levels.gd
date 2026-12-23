extends SceneTree
## What each job level does, up to level 10, and the hiring page that explains it.
var fails:=0
func check(ok:bool,what:String) -> void:
	print(("PASS " if ok else "FAIL ")+what)
	if not ok: fails+=1
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/levels_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	m.survivor.use_device_input=false
	m.story._accept()
	var t=m.town_world.town
	var g=m.campaign.community
	t.buy_plot()
	t.money=900
	for p in t.people:
		p.arrives=1
		p.talent=""
		if p.hired: t.dismiss(p.id)
	var ids:=["chencho","tomas","lupe"]
	var put:=func(job:String,levels:Array):
		for id in ids: if t.person(id).hired: t.dismiss(id,true)   # reset the fixture between independent roles
		for i in levels.size():
			t.person(ids[i]).talent=""
			t.civic.xp[ids[i]+job]=16*(levels[i]-1)
			t.hire(ids[i],job)
		if job=="shipper": t.minute+=15    # bonuses begin when the correction window closes
	put.call("farmer",[4])
	check(t.grow_minutes()==320.,"A level 4 farmer: 40 minutes off every tree")
	put.call("farmer",[4,4])
	check(t.grow_minutes()==280.,"Two of them: 80 minutes")
	t._mind()
	check(t.minded_plants().size()==t.plants().size(),"No limit on trees")
	put.call("farmer",[10])
	check(t.level(t.person("chencho"),"farmer")==10 and t.grow_minutes()==260.,"Level 10 is the highest")
	t.civic.xp["chenchofarmer"]=9999
	check(t.level(t.person("chencho"),"farmer")==10,"and it stops there")
	put.call("shipper",[3,2,5])
	check(t.sales_bonus()==20,"Salespeople at 3, 2 and 5: +20%")
	put.call("shipper",[10,10,10])
	check(t.sales_bonus()==60,"No limit on the team")
	put.call("guard",[1,3,5])
	check(ids.map(func(id):return roundi(100*t.guard_accuracy(t.person(id))))==[20,30,40],"Aim 20%, 30%, 40% at levels 1, 3, 5")
	check(ids.map(func(id):return t.guard_defense(t.person(id)))==[1,2,3],"Defense +1, +2, +3")
	g.structures["radio_post"]=[null,null,null]
	for id in ids: t.dismiss(id)
	var crew:=[]
	for i in 3:
		t.civic.xp[ids[i]+"recruiter"]=16*([2,4,5][i]-1)
		crew.append(t.person(ids[i]))
	check(crew.reduce(func(n,p):return n-t.radio_hours(p),72)==28,"Recruiters at 2, 4 and 5: a settler every 28 hours")
	g.structures.erase("radio_post")
	var V:Dictionary=m.company.competition.Lab.VARIETIES
	check([V.Cavendish.cost,V.Plantain.cost,V["Red Dacca"].cost,V["Blue Java"].cost]==[30,30,50,75],"Research: 30, 30, 50 and 75")
	put.call("botanist",[4,4,4])
	var league=m.company.competition
	check(league.research_points()==12,"Three level 4 botanists: 12 points")
	put.call("botanist",[6])
	check(league.research_points()==6,"A level 6 botanist: 6 points")
	for role in ["Botanist","Scientist"]:
		t.dismiss("chencho")
		var h:Dictionary={"role":role,"name":"Test "+role,"rate":8,"bids":[4,0,0,0],"bonus":"savings","deals":[[],[],[],[]],"levels":league.Rules.levels(role,8)}
		league.move_in(h)
		check(league.research_points()==10 and league.Rules.expert(4)==4 and league.Rules.expert(9)==10,"A %s specialist makes their level, not more (%d)"%[role,league.research_points()])
		t.dismiss(h.uid)
	put.call("farmer",[4])
	m.management.enter()
	var panel=m.management.panel
	panel.open("Hiring")
	for i in 5: await process_frame
	var words:=[]
	for l in panel.find_children("*","Label",true,false): words.append(l.text)
	for b in panel.find_children("*","Button",true,false): words.append(b.text+"|"+b.tooltip_text)
	check(words.any(func(w):return "Farmers add up" in w) and words.any(func(w):return "−40 min" in w and "Level 4" in w),"The page says what it does")
	m.management.desk.refresh()
	var chart=panel.find_children("*","Button",true,false)
	var who=chart.filter(func(b):return b.text.begins_with("Don Chencho"))
	var cell=chart.filter(func(b):return "−40 min" in b.text)
	check(who.size()==1 and not cell.is_empty() and absf(who[0].global_position.y-cell[0].global_position.y)<2.,"Names line up with their rows (%s / %s)"%[who.map(func(b):return b.global_position.y),cell.map(func(b):return b.global_position.y)])
	var area:Rect2=panel.get_rect()
	var whole:Vector2=m.management.desk.size
	check(absf(area.size.x/whole.x-.65)<.02 and area.position.x<20.,"The journal uses the left 65% of the map")
	panel.field(0)
	for i in 5: await process_frame
	check(panel.size.x<=m.management.desk.size.x*.6,"A mound's sheet stays beside the map (%d of %d)"%[panel.size.x,m.management.desk.size.x])
	panel.hide()
	m.management.desk.refresh()
	check(m.management.desk.status.visible,"Close it and the map's signs come back")
	m.management.leave(true)
	# Work never changes a level.
	var before:Dictionary=t.civic.xp.duplicate()
	for job in ["logger","botanist","shipper"]:
		t.dismiss("chencho",true)
		check(t.hire("chencho",job),"Start a fresh "+job+" shift")
		for i in 60: t.tick(.1,10.)
	check(t.civic.xp==before,"Ten hours in three jobs and no level moved")
	# The radio brings someone, and the Hiring page lets them in.
	g.c.newcomers=3
	g.c.broadcast=4320.
	g.c.erase("caller")
	var seen:={}
	for i in 60:
		g.c.erase("caller")
		seen[int(g.caller().level)]=true
	check(seen.keys().min()==1 and seen.keys().max()==5,"Settlers come at 1 to 5 "+str(seen.keys()))
	g.c.caller={"talent":"miner","level":5}
	var people:int=t.present().size()
	m.campaign.open_tab("Hiring")
	for i in 3: await process_frame
	var hello=m.story.card.find_children("*","Button",true,false).filter(func(b):return b.text.begins_with("Welcome "))
	check(hello.size()==1,"The Hiring page offers to welcome them")
	if hello.size()==1: hello[0].pressed.emit()
	await process_frame
	var fresh:Dictionary=t.people[-1]
	check(t.present().size()==people+1 and t.level(fresh,"miner")==5 and t.level(fresh,"farmer")==1 and g.arrival()=="","In they come, a level 5 miner")
	t.arrive_with(fresh,"miner",1)
	check(t.level(fresh,"miner")==1,"A level 1 is a level 1")
	t.arrive_with(fresh,"miner",5)
	m.story.card.close()
	# The Leader skill.
	var raid=m.town_world.raid
	check(raid.carry_after()==30.,"Thirty seconds before anyone's taken")
	t.civic.skills={"Leader":1}
	check(raid.carry_after()==60.,"Leader 1: a minute")
	g.structures["coop"]=[null]
	g.structures["well_house"]=[null]
	g.structures["park"]=[null]
	var plain:Array=g.levels().map(func(r):return int(r[1]))
	t.civic.skills.Leader=2
	var more:Array=g.levels().map(func(r):return int(r[1]))
	check(more[1]==plain[1]+1 and more[2]==plain[2]+1 and more[4]==plain[4]+1,"Leader 2: coop, well and park give one more each %s → %s"%[plain,more])
	g.scan()
	check(m.SettlementStats.defense(m.build_grid,t)>=0 and load("res://scripts/ui/settlement_board.gd").gain(m.build_mode.Catalog.get_def("coop"))=="+5 food","The build menu says +5 food")
	t.hire(fresh.id,"miner")
	var pay:float=t.wage_exact(fresh)
	t.civic.skills.Leader=3
	g.scan()
	check(t.level(fresh,"miner")==6 and t.wage_exact(fresh)==pay and pay==3.,"Leader 3: a level higher, same pay")
	check(m.company.north.lead()==3,"San Plátano too")
	t.arrive_with(fresh,"miner",10)
	check(t.level(fresh,"miner")==10,"Still 10 at most")
	print("LEVELS FAILURES ",fails)
	DirAccess.remove_absolute(m.save_path)
	quit(fails)
