extends RefCounted
## The first defense belongs to Day 1. Every objective reads actual world
## state so that building early and loading mid-tutorial are both safe.
const VL=preload("res://scripts/world/village_layout.gd")

static func prepare(g):
	var t=g.t
	g.state.intro=true
	t.civic.accepted=false
	g.state.arrivals=[]
	for p in t.with_job("shipper"):
		g.state.arrivals.append(p.id)
		p.merge({"hired":false,"job":"idle","worked":false,"arrives":999999},true)
	for id in ["lupe","beto"]:
		var p=t.person(id)
		p.merge({"hired":false,"job":"idle","worked":false,"pos":VL.ELDER+(Vector2(-3,1) if id=="lupe" else Vector2(1.4,4.6))},true)

static func arrive(g):
	if g.state.get("landed",false): return
	g.state.landed=true
	var t=g.t
	for i in g.state.arrivals.size():
		var p=t.person(g.state.arrivals[i])
		p.arrives=t.day
		p.pos=VL.DOCK+Vector2(1.6*i-1,-7)
		p.spot=p.pos
		p.task={}
		p.path=PackedVector2Array()
	g.m.town_world.sync()
	g.m.story.say("A boat has landed. Meet the new families on the pier.",6.)

static func goal(page,text,at=Vector2.INF):
	return [page,false,text,VL.at(at) if at.is_finite() else Vector3.INF]

static func step(g):
	var t=g.t
	if not t.plot_owned: return goal("Walk","Meet Doña Remedios • E to buy the village for $100",VL.ELDER)
	if not g.state.get("landed",false):
		for id in ["lupe","beto"]:
			var p=t.person(id)
			if p.job!="guard": return goal("Guard","Hire "+p.name+" as a guard • E",p.pos)
		if not t.crafted.has("38_revolver"): return goal("Bench","Build a Banana Revolver • E at the workbench",VL.WORKBENCH)
		return goal("Raid","Defend the plaza • T to begin",VL.PLAZA)
	if not g.state.get("met_boat",false): return goal("Dock","Greet the arrivals on the dock • E",t.person(g.state.arrivals[0]).pos)
	var cm=g.m.campaign.community
	if not cm.built("cottage") and not cm.homes(): return goal("House","Build a cottage for the arrivals • B")
	for id in g.state.arrivals:
		var p=t.person(id)
		if not p.hired: return goal("Hire","Hire "+p.name+" as a scout • E",p.pos)
	if not g.state.get("assigned",false):
		var kinds=[]
		for p in t.with_job("scout"): kinds.append(g.search(p).get("kind",""))
		if not ("Village" in kinds and "Specialist" in kinds): return goal("Hiring","Assign two scouts • click names to switch targets")
	if t.plants().size()<16: return goal("Plant","B → Shipping → Production • Plant %d more trees"%(16-t.plants().size()))
	if not t.storage_limit(): return goal("Storage","Build a warehouse for your harvest • B")
	if not t.Freight.home_cart(t): return goal("Logistics","Buy a donkey cart • Move crates to the dock")
	if not t.trade.contracts and not t.civic.get("first_signed",false): return goal("Shipping","Sign your first export contract • T to skip")
	return goal("Done","Loot and finish business • T to end Day 1")

static func talk(g,id):
	if not g.state.get("intro",false): return false
	var p=g.t.person(id)
	var card=g.m.story.card
	if id in ["lupe","beto"] and p.job!="guard" and g.t.plot_owned and not g.state.get("landed",false):
		card.open(func():return {"title":p.name,"text":"I'll hold the plaza with you.","items":[{"text":"Hire guard   •   $%d/day"%g.t.wage_at(g.t.own_level(p,"guard")),"do":employ.bind(g,id,"guard")} ],"close":"Maybe later"})
	elif id in g.state.arrivals and not g.state.get("met_boat",false):
		card.open(func():return {"title":"New arrivals","who":p.name,"text":"We've brought timber, cloth and two banana seedlings. Build us a home and we'll scout for you.","items":[{"text":"Welcome them ashore","do":welcome.bind(g)}],"close":"I'll come back"})
	elif id in g.state.arrivals and not p.hired and step(g)[0]=="House":
		card.open(func():return {
			"title":p.name,
			"text":"We need a place to live before we can start scouting. Build one cottage for both of us, then come back to hire us.",
			"items":[{"text":"Build a cottage   •   B","do":build_home.bind(g)}],
			"shortcut":KEY_B,"shortcut_action":guide.bind(g),
			"close":"I'll come back"})
	elif id in g.state.arrivals and not p.hired:
		var kind=["Specialist","Village"][g.state.arrivals.find(id)]
		card.open(func():return {"title":p.name,"text":"I'll search for a "+kind.to_lower()+". Click my name in Hiring to change my assignment.","items":[{"text":"Hire scout   •   $%d/day"%g.t.wage_at(g.t.own_level(p,"scout")),"do":employ.bind(g,id,"scout")}],"close":"Maybe later"})
	else: return false
	return true

static func build_home(g):
	g.m.story.card.close()
	guide(g)

static func welcome(g):
	g.m.story.card.close()
	if g.state.get("met_boat",false): return
	g.state.met_boat=true
	for item in [["wood",16],["cloth",2],["stone",3],["scrap_metal",3]]: g.t.stock.add(item[0],item[1])
	g.t.suckers+=2
	g.t.civic.seed.append_array([false,false])
	g.m.story.say(g.hint(),5.)

static func employ(g,id,role):
	g.m.story.card.close()
	if g.t.person(id).hired: g.t.assign(id,role)
	else: g.t.hire(id,role)
	if role=="scout":
		g.assign_search(id,["Specialist","Village"][g.state.arrivals.find(id)])
		if step(g)[0]=="Plant": g.state.assigned=true
	g.m.story.say(g.hint(),5.)

static func guide(g):
	if not g.state.get("intro",false): return false
	var target=step(g)
	if target[0]=="Shipping" and "Shipping" in g.state.get("reviewed",[]):
		g.state.intro=false
		return false
	match target[0]:
		"Done":
			g.state.intro=false
			return false
		"Raid": return false
		"House","Storage":
			if g.m.management.active: g.m.management.leave(true)
			if target[0]=="House": g.m.management.field.open("Shelter","cottage")
			else: g.m.management.field.open("Storage","warehouse")
		"Plant": g.m.management.field.open("Production")
		"Logistics": g.m.management.field.open("Vehicles","small")
		"Hiring","Shipping": g.m.campaign.open_tab(target[0])
		_:
			if g.m.management.active: g.m.management.leave(true)
			g.m.story.say(target[2],4.)
	return true
