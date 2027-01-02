extends SceneTree
var errors=0
func check(ok,label):
	if not ok:
		errors+=1
		print("FAIL ",label)
func _initialize():
	var g=preload("res://scripts/island/game.gd").new()
	g.land=preload("res://scripts/island/land.gd").new()
	g.land.setup(g)
	g.preview_names=g.names.duplicate()
	g.economy=preload("res://scripts/island/economy.gd").new()
	g.economy.setup(g)
	var o=preload("res://scripts/island/outreach.gd").new()
	o.setup(g)
	for i in 5:
		var f=g.make_firm(i)
		g.economy.prepare(f)
		o.prepare(f)
		g.firms.append(f)
	var f=g.firms[0]
	check(o.eta(f,"village")==2880,"First village")
	o.tick(1440.)
	check(f.specialists.size()==1 and not f.villages,"First specialist")
	g.economy.assign(f,f.workers[0],"scout")
	check(o.eta(f,"village")<1440,"Focused search")
	f.workers[0].down=g.now+1.
	check(o.eta(f,"village")==1440,"Recovering scout cannot search")
	f.workers[0].down=g.now
	f.workers[0].focus="specialist"
	check(o.eta(f,"village")==1440,"Switch keeps accrued progress")
	o.tick(1440.)
	var c=f.villages[0]
	check(not o.sign(g.firms[1],c) and not o.sign(f,c.duplicate()),"Cannot sign another firm's report or a copy")
	check(o.sign(f,c) and not o.sign(f,c),"Exclusive contact")
	o.midnight(f)
	check(f.crates==0,"No magic storage")
	g.land.build(f,"warehouse",Vector2i(4,7))
	o.midnight(f)
	check(f.crates==c.supply,"Incoming partner crates")
	f.dock_crates=g.economy.capacity(f)-f.crates-1
	o.midnight(f)
	check(f.crates==c.supply+1 and c.accepted==1,"Partners report partial deliveries and respect dock reservations")
	check(not o.sign(f,f.specialists[0]),"Beacon required")
	for pair in [["generator",0],["radio_post",2],["well",3],["cottage",4],["coop",6],["research_bench",8]]:
		var built=g.land.build(f,pair[0],Vector2i(pair[1],1))
		if pair[0]=="cottage":
			for bit in g.land.HOUSE_PARTS: g.land.add_piece(f,built,bit)
	var cash=f.cash
	check(o.sign(f,f.specialists[0]) and not o.sign(f,f.specialists[0]),"Specialist hired once")
	var botanist=f.workers.back()
	check(f.cash==cash-135 and botanist.specialist and botanist.levels.botanist==5,"Named specialist and fee")
	check(not o.research(f,4),"Cavendish prerequisite")
	check(o.research(f,0) and not o.research(f,3),"One project at a time")
	check(o.research_eta(f)==2700,"Active botanist accelerates research")
	botanist.down=g.now+1.
	check(o.research_eta(f)==7200,"Recovering botanist adds no levels")
	botanist.down=g.now
	g.economy.assign(f,botanist,"guard")
	check(o.research_eta(f)==7200 and g.skill(f,"guard")==2,"Only assigned skill counts")
	g.economy.assign(f,botanist,"botanist")
	var lab=g.land.get_at(f,Vector2i(8,1))
	lab.hp=lab.max_hp*.5
	check(o.research_eta(f)==5400,"Damaged lab slows research")
	lab.hp=0
	o.tick(720.)
	check(f.progress==0. and o.research_eta(f)==-1,"Damaged lab suspends research")
	lab.hp=lab.max_hp
	o.tick(o.research_eta(f))
	check(f.yield_bonus==0 and o.grow(f,"Cavendish") and 0 in f.completed and not o.research(f,0),"Bonus applied once")
	o.midnight(g.firms[1])
	check(g.firms[1].villages[0].signed,"AI signs real deals")
	f.cash=2500
	for i in range(1,8):
		check(o.research(f,i),"Start "+o.projects[i])
		o.tick(o.research_eta(f))
	check(f.tree.known.size()==9 and o.grow(f,"Golden Emperor") and not f.bonus,"All nine varieties without job research")
	check(g.firms[1].yield_bonus==0 and not g.firms[1].bonus,"Research is company specific")
	f.workers[0].down=g.now+60.
	var search_time=(1.-f.search.specialist)*9.5*o.DAY
	check(o.eta(f,"specialist")==ceili(search_time-0.000001),"Founder skill still apply while scout recovers")
	f.workers[0].down=g.now
	check(o.eta(f,"specialist")<search_time,"Recovered scout resumes assigned search")
	o.tick(20.*o.DAY)
	for kind in o.KINDS:
		var initial={}
		for firm in g.firms:
			for report in firm[kind+"s"].slice(0,3): initial[report.name]=true
		check(initial.size()==15,"Each coast starts with distinct "+kind+" reports")
	# One large tick should report every remaining opportunity exactly once.
	o.tick(200.*o.DAY)
	for firm in g.firms:
		for kind in o.KINDS:
			var found={}
			for report in firm[kind+"s"]:
				check(not found.has(report.name),"No repeated reports")
				found[report.name]=true
				check(report.signed or not o.data.owners.has(report.name),"Skip previously claimed contacts")
			var expected=14+int(firm.id==0) if kind=="specialist" else 13+int(firm.id<=1)
			check(found.size()==expected,"All available "+kind+" contacts for "+firm.name)
			check(o.eta(firm,kind)==0,"No timer after final report")
	for kind in o.KINDS:
		var shared=g.firms[2][kind+"s"][0]
		var rival=g.firms[2]
		if kind=="specialist":
			for pair in [["generator",0],["radio_post",2],["well",3],["cottage",4],["coop",6]]:
				var built=g.land.build(rival,pair[0],Vector2i(pair[1],1))
				if pair[0]=="cottage":
					for bit in g.land.HOUSE_PARTS: g.land.add_piece(rival,built,bit)
		check(o.sign(rival,shared),"Rival signs shared "+kind)
		for firm in g.firms:
			if firm.id==rival.id: continue
			var lost=firm[kind+"s"].filter(func(report):return report.name==shared.name).front()
			check(o.problem(firm,lost)=="Signed by "+rival.name and not o.sign(firm,lost),"Exclusive across all firms")
	if is_instance_valid(g.panorama) and not g.panorama.get_parent(): g.panorama.free()
	g.free()
	print("OUTREACH FAILURES ",errors)
	quit(errors)
