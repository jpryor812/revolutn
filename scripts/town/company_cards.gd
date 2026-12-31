extends RefCounted
const R = preload("res://scripts/world/north_road.gd")
const VL = preload("res://scripts/town/town.gd").VL
var co: Node
var s: Dictionary:
	get: return co.s

func show(provider: Callable) -> void:
	co.main.day.stop_waiting()
	co.card.open(provider)

func button(label: String,action: Callable,off:=false,on:=false,w:=98.) -> Dictionary:
	return {"text":label,"do":action,"off":off,"on":on,"width":w}

func link(label: String,provider: Callable,w:=112.) -> Dictionary:
	return button(label,show.bind(provider),false,false,w)

func sheet(title: String,items: Array) -> Dictionary:
	var nav := [link("Company",hub),link("Supplies",stores)]
	if s.discovered: nav.append(link("Council",council))
	if s.signed: nav.append_array([link("Crew",crew),link("Freight",route)])
	items.push_front({"row":"K   /   Offices","buttons":nav})
	return {"title":title,"who":co.home.civic.company+"   /   Day "+str(int(co.clock.day)),"corner":"$%d company cash"%co.home.money,"width":880.,"items":items,"close":"Return"}

func focus(north: bool) -> void:
	co.card.close()
	var m: Node=co.main.management
	if not m.active: m.enter()
	m.focus_at(co.scene.loc(Vector2.ZERO) if north else VL.at(VL.PLAZA))

func hub() -> Dictionary:
	var h: RefCounted=co.home
	var items := [{"say":co.objective()[2]},
		{"row":"Capital","note":"%d hired   •   %d happy   •   %d crates   •   $%d wages"%[h.hired().size(),h.happiness(),h.count("store"),h.wages_due()],"buttons":[button("View",focus.bind(false)),button("Crew",co.main.story.open_crew)]}]
	if co.competition.active:
		var wire:Node=co.competition
		items.insert(0,{"row":"The Banana Republic","note":"%d specialists choosing   •   %s"%[wire.s.heroes.filter(wire.open).size(),wire.s.news[0]],"buttons":[button("Specialists   K",wire.ui.show.bind("Specialists")),button("Map   M",wire.ui.show.bind("Map"))]})
	if not s.invited:
		items.append({"say":"Restore the grove, house your hires and open Chapter 2 in L. Staff your business and visit Remedios."})
	elif not s.discovered:
		items.append({"say":"G calls Canela. Explore beyond the farm. Visit gold flags and village councils with E. Discover villages before your rivals do."})
	else:
		items.append({"row":"San Plátano","note":"%d hired   •   %d happy   •   %d red crates   •   $%d wages"%[co.north.hired().size(),s.happy,s.fruit,co.payroll_due()],"buttons":[button("View",focus.bind(true)),link("Council",council)]})
		items.append({"line":"San Plátano","value":"Trust %d   •   Regime influence %d"%[s.trust,s.influence]})
	items.append({"text":"Settlement   •   Village status and raid forecast","do":func(): co.main.campaign.open_book(); co.main.campaign.switch_tab("Settlement")})
	if s.signed:
		items.append({"say":"Northern watch   •   %d guards, %d towers. The General divides each day's force between your villages."%[co.count_job("guard"),co.north.towers.size()]})
		items.append({"line":"Red banana sales","value":"$%d today   /   $%d lifetime   •   %d trips"%[s.today,s.revenue,s.trips]})
		if s.report!="": items.append({"say":s.report})
	if co.last_notice!="": items.append({"say":co.last_notice})
	return sheet("Company overview",items)

func track(key: String) -> void:
	s.track=key
	co.card.close()

func council() -> Dictionary:
	if co.front.occupied: return co.front.board()
	var items := [{"line":"Doña Luz   /   San Plátano","value":"Trust %d   •   Regime influence %d"%[s.trust,s.influence]}]
	if not s.met:
		items.append({"say":"Find Luz at the flag in the plaza and press E to introduce yourself."})
		return sheet("Village council",items)
	if not s.signed:
		items.append({"say":"“My sister says you paid her people. Show us what we can build together. At 60 trust, we’ll hear your offer.”"})
		items.append({"text":"Negotiate the charter","do":show.bind(offer),"off":"Earn 60 trust" if s.trust<60 else ""})
	else:
		var o: Dictionary=s.offer
		items.append({"say":"$%d grant paid   •   $%d per worker per day   •   %d of %d jobs guaranteed   •   %d%% of red banana sales"%[o.cash,o.wage,co.north.hired().size(),o.jobs,o.share]})
		items.append({"text":"Settle arrears & pay $24 in dividends","note":"%s$%d owed. Restores trust and happiness."%["On strike   •   " if s.strike else "",s.owed],"do":co.settle,"off":"Insufficient funds" if co.home.money<24+s.owed else ""})
		items.append({"text":"Open a clinic","note":("Promised by Day %d, 6 pm   •   "%s.deadline if s.deadline else "")+"14 wood, 6 metal, 4 cloth. Faster recovery and +12 happiness.","do":co.finish.bind("clinic"),"off":co.problem("clinic")})
	items.append({"say":"Local supplies   •   %d wood, %d metal, %d cloth. Unload saddlebags in Supplies."%[co.stock.count("wood"),co.stock.count("scrap_metal"),co.stock.count("cloth")]})
	var names:={"bridge":"Repair the crossing","mill":"Reopen the sawmill","food":"Donate three crates","beds":"Shelter two families"}
	var notes:={"bridge":"8 wood, 2 metal. Opens the cart road.","mill":"10 wood, 4 metal. Loggers produce 15 wood every 4h.","food":"Pack at the capital warehouse. %d/3 loaded."%s.food,"beds":"B to build here. %d/2 sheltered beds."%co.beds()}
	for key in names:
		if s.quests.has(key):
			items.append({"line":names[key],"value":"Complete"})
			continue
		var off: String=co.problem(key)
		items.append({"row":names[key]+"   +%d"%co.TRUST[key],"note":notes[key]+("   "+off if off.begins_with("Local") else ""),"buttons":[button("Track",track.bind(key),false,s.track==key),button("Complete",co.finish.bind(key),off!="")]})
	return sheet("Village council",items)

func adjust(dict: Dictionary,key: String,n: int) -> void:
	dict[key]+=n

func stepper(d: Dictionary,key: String,title: String,lo: int,hi: int,n:=1) -> Dictionary:
	return {"row":title+"     %d"%d[key],"buttons":[button("−",adjust.bind(d,key,-n),d[key]<=lo),button("+",adjust.bind(d,key,n),d[key]>=hi)]}

func toggle(d: Dictionary,key: String) -> void:
	d[key]=not d[key]

func switch(d: Dictionary,key: String,title: String,note: String) -> Dictionary:
	return {"row":title,"note":note,"buttons":[button("Yes" if d[key] else "No",toggle.bind(d,key),false,d[key])]}

func offer() -> Dictionary:
	var o: Dictionary=s.offer
	return sheet("A charter for San Plátano",[
		{"say":"“Keep the jobs here. Our council wants 85 points of support. Trust helps, the General’s influence hurts.”"},
		{"line":"Council support","value":"%d / 85    •    $%d daily minimum"%[co.score(),o.wage*o.jobs]},
		stepper(o,"cash","Signing grant ($)",0,150,5),stepper(o,"wage","Daily wage ($)",1,5),stepper(o,"jobs","Guaranteed jobs",1,6),stepper(o,"share","Share of red sales (%)",0,30,5),
		switch(o,"clinic","Promise a clinic within five days","14 wood, 6 metal, 4 cloth. Missing the deadline costs 25 trust."),
		{"text":"Sign with Luz and hire the first %d workers"%o.jobs,"note":"Terms are permanent. Missed wages trigger a strike.","do":co.sign,"off":co.sign_problem()}])

func stores(view_north:=false) -> Dictionary:
	var local: bool=view_north or (co.main.management.center.z < -400. and s.discovered if co.main.management.active else co.at_north())
	var here: bool=not co.main.management.active and (co.at_north() if local else co.near(VL.RL.CENTER+VL.STOREHOUSE,5))
	var wh: Node=co.stock if local else Inventory
	var items := [{"say":"Pack and unload on foot beside the capital warehouse or in San Plátano. Use the bags to supply local construction."}]
	if s.discovered:
		items.append({"line":"San Plátano","value":"%d wood   •   %d metal   •   %d cloth"%[co.stock.count("wood"),co.stock.count("scrap_metal"),co.stock.count("cloth")]})
	for id in co.PACK:
		items.append({"row":id.capitalize()+"   •   %d in stock   /   %d packed"%[wh.count(id),s.pack[id]],"buttons":[button("Pack",co.pack_item.bind(id,false),not here or not s.invited or wh.count(id)==0 or s.pack[id]>=co.PACK[id]),button("Unload",co.pack_item.bind(id,true),not here or s.pack[id]==0)]})
	var off: bool=local or not here or not s.invited or s.quests.has("food")
	items.append({"row":"Relief crates   •   %d / 3"%s.food,"note":"%d stored at the capital. Reserve three before the cart departs for the dock."%co.home.count("store"),"buttons":[button("Pack",co.food.bind(true),off),button("Return",co.food.bind(false),off)]})
	items.append({"row":"Capital reserve   •   %d"%co.home.reserve,"buttons":[button("Keep 3",co.home.set_reserve.bind(3)),button("Ship all",co.home.set_reserve.bind(0))]})
	return sheet("Saddlebags   /   "+("San Plátano" if local else "Capital"),items)
func promote(i: int) -> void:
	s.manager=-1 if s.manager==i else i

func person(i: int) -> Dictionary:
	var p: Dictionary=co.north.people[i]
	if i>=co.PEOPLE.size(): return sheet(p.name,[{"say":"Arrived by radio. Permanent resident of San Plátano."},jobs(i)])
	var items := [{"say":"“"+co.PEOPLE[i][3]+"”"},{"line":"Talent   /   "+p.talent.capitalize(),"value":"Leadership %d / 5"%co.PEOPLE[i][2]}]
	if s.signed and not p.has("away"):
		items.append({"text":"Step down" if s.manager==i else "Appoint as village manager","note":"Leadership saves five minutes per point on each cart journey. Managers keep their job.","do":promote.bind(i),"off":"Hire first" if not p.hired else ""})
		items.append(jobs(i))
	return sheet(p.name,items)

func jobs(i: int) -> Dictionary:
	var p: Dictionary=co.north.people[i]
	var buttons := [button(p.name.split(" ")[0]+"  ★" if s.manager==i else p.name.split(" ")[0],show.bind(person.bind(i)),false,false,103.)]
	for j in co.JOBS:
		var choice=button("Release" if j=="idle" else j.capitalize()+" "+str(co.north.level(p,j)),co.assign.bind(i,j),i==s.driver,p.job==j,103.)
		match j:
			"farmer": choice.tip="One red crate per ripe tree. Each tree regrows in four hours, regardless of level."
			"logger": choice.tip="%d wood every four working hours at all levels. Repairing the mill raises output to 15."%co.mill_yield()
			"shipper": choice.tip="%d minutes each way with the current manager. Each level saves two minutes."%co.leg_minutes(p)
			"guard": choice.tip="%s within 25 m. Effective level 3 cuts the wait between throws by 20%%."%co.north.job_output(p,j)
		buttons.append(choice)
	return {"row":"En route" if i==s.driver else "","buttons":buttons}

func crew() -> Dictionary:
	if co.front.occupied: return co.front.board()
	var items := [{"say":"%d of %d jobs guaranteed. Hover over a role to compare output. Click to assign, or click a name to appoint a manager."%[co.north.hired().size(),s.offer.jobs]}]
	items.append({"say":"$%d per worker per day under the agreement. $%d due from shared cash. Farmers harvest red fruit. A local cart driver moves surplus across the repaired bridge. Capital shippers finish delivery for $3 extra per crate."%[s.offer.wage,co.payroll_due()]})
	items.append({"text":"Compare export orders and capital wages","do":co.main.story.crew_book.open.bind(co.main.story,"Sales & profit")})
	for i in co.north.people.size():
		if not co.north.people[i].has("away"): items.append(jobs(i))
	items.append({"say":"Guards take available northern towers automatically, then patrol. A tower tree yields 10 bananas every four hours. Guards can also use stored red fruit."})
	if s.manager>=0:
		items.append(switch(s,"auto","Delegate to "+co.PEOPLE[s.manager][0],"At dawn, fill guaranteed jobs and buy metal up to 6 in stock at $2 each."))
		items.append(stepper(s,"budget","Daily purchase limit ($)",0,30))
	return sheet("San Plátano crew",items)

func route() -> Dictionary:
	if co.front.occupied: return co.front.board()
	var c: Dictionary=s.cart
	var status: String="Waiting for surplus" if co.count_job("shipper") else "Hire a local shipper"
	if not s.quests.has("bridge"): status="Repair the crossing"
	if s.strike: status="Strike"
	if not c.is_empty(): status=("To capital" if c.out else "Returning")+"   •   %d min"%ceili(c.left)
	return sheet("Mountain freight",[
		{"line":status,"value":"Depot   •   %d red crates, %d wood"%[s.fruit,co.stock.count("wood")]},
		{"say":"Trees produce one crate every six hours, ten minutes faster per farmer level. E at an open plot plants the charter’s free cutting or one reserved crate. New trees use the same cycle. The capital sells red fruit at the dock for $3 extra."},
		switch(s,"route","Automatic dispatch","Up to 12 crates or 120 wood per trip. Current journeys always finish."),
		stepper(s,"keep","Keep this much wood",0,100,5),stepper(s,"hold","Keep this many red crates",0,12),
		switch(s,"supplies","Return with cloth and metal","Top up to 4 cloth and 6 metal, leaving at least 2 cloth and 4 metal in the capital."),
		{"text":"Send surplus now","do":co.dispatch,"off":status if not c.is_empty() or not s.quests.has("bridge") or co.count_job("shipper")==0 or s.strike else ""}])

