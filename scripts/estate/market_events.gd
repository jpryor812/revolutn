extends RefCounted
## One saved edition per morning. A warning is information, never a port closure.
## The wire has its own random stream so opening a newspaper cannot affect combat.
const US=preload("res://scripts/town/us_network.gd")
const P=preload("res://scripts/overhead/production.gd")
const Print=preload("res://scripts/estate/company_print.gd")
const COSTS=[90,160,260,400,650]
const STATIONS=["Public wire","Barometer","Coastal station","Regional observers","Telegraph network","Weather institute"]
const HORIZON=[3,4,5,6,7,8]
const CREW_COST=45
const PORTS=["havana","new_orleans","miami","houston","new_york","boston","liverpool"]
const STORMS=[
	[["new_orleans","houston"],"Hurricane heads for the Gulf","Pilots may suspend traffic as the storm crosses the shipping lanes."],
	[["havana","miami"],"Gale off the Florida Straits","Tug captains warn that strong crosswinds could halt unloading."],
	[["new_orleans"],"Mississippi rising","High water could keep pilots from meeting ships at the river mouth."],
	[["boston","new_york"],"Northeaster gathers strength","Harbormasters are preparing to close exposed berths."],
	[["liverpool"],"Fog on the Mersey","Pilots may suspend sailings if visibility drops further."]]
const STORIES=[
	[["new_york","boston"],"Apple growers predict a bumper crop","Cheap local fruit could push imported bananas off grocers’ shelves.",0.70],
	[["liverpool"],"War fears shake British trade","Importers may trim fresh fruit orders to reserve funds for grain.",0.65],
	[["havana","miami"],"Hotel kitchens expect a full house","A new passenger service could bring more diners to the waterfront.",1.25],
	[["houston","new_orleans"],"Railway kitchens seek fresh fruit","A proposed dining car menu would bring new orders from inland depots.",1.30],
	[["boston","new_york"],"Cold snap threatens orchards","If the frost holds, fruit merchants will need a substitute for local pears.",1.35],
	[["havana"],"Mango harvest ahead of schedule","A glut at the wholesale market could cut demand for imported bananas.",0.75]]

static func _wire(t)->Dictionary:
	return t.civic.get("market_wire",{}) if t.civic.has("estate") else {}

static func _tier(t,firm:int)->int:
	if firm<0: return 0
	if firm>0:
		return clampi(int(t.firms[firm].get("meteorology",0)),0,5) if firm<t.firms.size() else 0
	return clampi(int(_wire(t).get("tier",0)),0,COSTS.size())

static func _plan(w,rng,start:int,kind:String,opening=false):
	var story
	if kind=="weather":
		story=STORMS[0 if opening else rng.randi_range(0,STORMS.size()-1)]
	elif kind=="strike":
		story=[["havana" if opening else PORTS[rng.randi_range(0,PORTS.size()-1)]],"Dockworkers call a strike vote","If talks fail, dock crews will stop unloading ships."]
	else:
		story=STORIES[rng.randi_range(0,STORIES.size()-1)]
	var length=rng.randi_range(2,4) if kind=="demand" else rng.randi_range(1,2)
	w.events.append({"kind":kind,"ports":story[0].duplicate(),"title":story[1],"story":story[2],
		"start":start,"end":start+length-1,"chance":rng.randi_range(25,85),
		"impact":story[3] if kind=="demand" else 1.0,"passes":{}})

static func daily(t,day:int):
	if not t.civic.has("estate"): return
	var w=_wire(t)
	if w.get("day",0)>=day: return
	var rng=RandomNumberGenerator.new()
	if w.is_empty():
		if t.civic.has("market_seed"): rng.seed=hash([int(t.civic.market_seed),day,"wire"])
		else: rng.randomize()
		w={"day":day-1,"edition":day,"tier":0,"events":[]}
		t.civic.market_wire=w
		_plan(w,rng,day+2,"demand")
		_plan(w,rng,day+3,"weather",true)
		_plan(w,rng,day+6,"strike",true)
	else:
		# RNG state is a 64-bit integer. Keep all digits through JSON saves.
		rng.state=int(w.rng)
	for d in range(int(w.day)+1,day+1):
		if (d-int(w.edition))%2==1:
			_plan(w,rng,d+HORIZON.back(),["weather","strike","demand","weather","demand"][rng.randi_range(0,4)])
		w.day=d
		w.events=w.events.filter(func(e):return e.end>=d-6)
		for e in w.events:
			if d==e.start: e.hit=rng.randi_range(1,100)<=e.chance
			if not e.has("printed") and _visible(w,e,_tier(t,0)): e.printed=d
	w.rng=str(rng.state)

static func _visible(w,e,tier)->bool:
	var lead=HORIZON[tier] if e.kind=="weather" else 4
	return e.start<=w.day+lead

static func _applies(e,port,day)->bool:
	return day>=e.start and day<=e.end and US.gateway(port) in e.ports

static func _chance(e,tier:int)->float:
	if e.has("hit"): return 1.0 if e.hit else 0.0
	# Untrained readers see a broad risk band. Observations narrow that estimate.
	var coarse=snappedf(e.chance,25)
	var confidence=tier/5.0 if e.kind=="weather" else 0.0
	return roundf(lerpf(coarse,e.chance,confidence))/100.0

static func risk(t,port:String,day:int,firm:int=0)->float:
	var w=_wire(t)
	if w.is_empty(): return 0.0
	var tier=_tier(t,firm)
	var clear=1.0
	for e in w.events:
		if e.kind=="demand" or e.passes.get(str(firm),day+1)<=day: continue
		if _applies(e,port,day) and _visible(w,e,tier):
			clear*=1.0-_chance(e,tier)
	return 1.0-clear

static func public_risk(t,port:String,day:int)->float:
	return risk(t,port,day,-1)

static func closed(t,port:String,day:int,firm:int=0)->bool:
	var w=_wire(t)
	if day>w.get("day",0): return false
	for e in w.get("events",[]):
		if e.kind!="demand" and e.get("hit",false) and _applies(e,port,day):
			if day<e.passes.get(str(firm),day+1): return true
	return false

static func demand(t,port:String,day:int)->float:
	var scale=1.0
	for e in _wire(t).get("events",[]):
		if e.kind=="demand" and e.get("hit",false) and _applies(e,port,day):
			scale*=e.impact
	return scale

static func _places(e)->String:
	var names=PackedStringArray()
	for port in e.ports: names.append(US.city_name(port))
	return " & ".join(names)

static func _window(e)->String:
	return "Day %d"%e.start if e.start==e.end else "Days %d–%d"%[e.start,e.end]

static func _outcome(w,e)->String:
	if e.has("hit") and not e.hit:
		return "Day %d   •   "%e.start+{"weather":"All clear","strike":"Strike averted","demand":"Demand unchanged"}[e.kind]
	if e.end<w.day:
		# Another disruption may still be in force at the same port.
		return "Day %d   •   "%[e.end+1]+{"weather":"Storm passed","strike":"Strike ended","demand":"Demand shift ended"}[e.kind]
	var odds=("~" if e.kind!="weather" or w.tier<5 else "")+"%d%%"%roundi(100*_chance(e,w.tier))
	if e.kind=="demand":
		var shift="%+d%%"%roundi((e.impact-1.0)*100)
		return _window(e)+"   •   "+("New quotes "+shift if e.has("hit") else odds+" chance of "+shift+" demand")
	if e.passes.has("0"):
		return _window(e)+"   •   "+("Strike active" if e.has("hit") else odds+" strike risk")+" • Crew secured"
	if e.has("hit"): return _window(e)+"   •   Closed to arrivals"
	return _window(e)+"   •   "+odds+(" strike risk" if e.kind=="strike" else " closure risk")

static func news(t,port:String)->String:
	var w=_wire(t)
	var lines=PackedStringArray()
	for e in w.get("events",[]):
		if e.has("printed") and US.gateway(port) in e.ports and e.end>=w.day-2:
			lines.append("Day %d  •  %s\n%s"%[e.printed,e.title,_outcome(w,e)])
	lines.reverse()
	return "\n\n".join(lines)

static func dispatches(t,day:int)->Array[String]:
	var headlines:Array[String]=[]
	var w=_wire(t)
	for e in w.get("events",[]):
		if e.get("printed",-1)==day or e.start==day or (e.end+1==day and e.get("hit",false)):
			headlines.append("%s   •   %s   •   %s"%[_places(e),e.title,_outcome(w,e)])
	return headlines

static func _blocked(panel,tier):
	var t=panel.office.town
	var w=_wire(t)
	if w.is_empty() or not panel.office.main.estate.planning(): return "Resume planning first"
	if tier!=w.tier or tier>=COSTS.size(): return "Already installed"
	if w.get("installed",0)==w.day: return "Next upgrade tomorrow"
	if not t.facility("research_bench"): return "Build or repair a research bench"
	if not t.with_job("botanist"): return "Assign a resident to Botany in Hiring"
	if not t.can_pay(COSTS[tier]): return "Insufficient cash"
	return ""

static func _research(panel,tier):
	if _blocked(panel,tier)!="": return
	var t=panel.office.town
	var w=_wire(t)
	if not t.book(-COSTS[tier],"civic","Meteorology • "+STATIONS[tier+1],"weather/"+str(int(tier+1))): return
	w.installed=w.day
	w.tier+=1
	for e in w.events:
		if not e.has("printed") and _visible(w,e,w.tier): e.printed=w.day
	panel.office.main.campaign.refresh_journal()

static func _crew_blocked(panel,e):
	var t=panel.office.town
	var w=_wire(t)
	if w.is_empty() or not panel.office.main.estate.planning(): return "Resume planning first"
	if e.kind!="strike" or not e.has("printed") or e not in w.events or e.start<=w.day or e.passes.has("0"):
		return "Negotiations closed"
	if not t.learned(21): return "Learn Word of Mouth (Politician II) to unlock Universal Language."
	if not t.can_pay(CREW_COST): return "Insufficient cash"
	return ""

static func _negotiate(panel,e):
	if _crew_blocked(panel,e)!="": return
	var t=panel.office.town
	if not t.book(-CREW_COST,"civic","Private dock crew • "+_places(e),"strike/%d/%s"%[int(e.start),e.ports[0]]): return
	e.passes["0"]=int(t.day)
	panel.refresh()

static func research_rows(panel)->Array:
	var w=_wire(panel.office.town)
	if w.is_empty(): return []
	var tier=int(w.tier)
	var items=[{"band":"METEOROLOGY    /    %d of 5    •    %s"%[tier,STATIONS[tier]]},
		{"say":"Storm watches arrive up to %d days ahead. Better instruments refine the closure odds shown in your paper and contracts."%HORIZON[tier]}]
	var actions=[]
	if tier<COSTS.size():
		var why=_blocked(panel,tier)
		var title="%s  •  %d days  •  $%d"%[STATIONS[tier+1],HORIZON[tier+1],COSTS[tier]]
		actions.push_front(P.action(title,_research.bind(panel,tier),false,why!="",why))
		if why!="": items.append({"say":why,"size":13,"color":Print.MUTED})
		if panel.office.town.facility("research_bench") and not panel.office.town.with_job("botanist"):
			actions.append(P.action("Hiring",panel.open.bind("Hiring")))
	if actions: items.append({"buttons":actions})
	var forecast=[]
	for rank in STATIONS.size():
		var status="Installed" if rank<=tier else "$%d"%COSTS[rank-1]
		forecast.append([STATIONS[rank],"%d days"%HORIZON[rank],status])
	items.append(P.table(["Weather station","Warning","Cost"],forecast))
	return items

static func _masthead(_activate,day:int):
	var cover=Print.box(null,true,1)
	var paper=Print.box(Print.pad(cover,Print.FOREST,8),true,0)
	var title=Print.text(paper,"The Platanera Gazette",25,Print.LIGHT,Print.Paper.money())
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var sub=Print.text(paper,"MORNING EDITION    •    DAY %d    •    PORTS & TRADE"%day,12,Print.GOLD,Print.Paper.plate())
	sub.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return cover

static func rows(panel)->Array:
	var t=panel.office.town
	var w=_wire(t)
	if w.is_empty(): return [{"say":"Waiting for the morning edition."}]
	var items=[{"custom":_masthead.bind(int(w.day))},
		{"line":"Weather   •   "+STATIONS[w.tier],"value":"Up to %d days ahead"%HORIZON[w.tier]}]
	var current=[]
	var recent=[]
	for e in w.events:
		if not e.has("printed"): continue
		if e.end<w.day or not e.get("hit",true): recent.push_front(e)
		else: current.append(e)
	if current.is_empty(): items.append({"say":"No active alerts. Check the markets for arrivals and prices."})
	for e in current:
		var closed_now=e.get("hit",false) and e.kind!="demand" and not e.passes.has("0")
		items.append({"band":"%s    /    %s"%[_places(e).to_upper(),e.title],"alert":closed_now})
		items.append({"line":"Reported Day %d"%e.printed,"value":_outcome(w,e),"color":Print.RED if closed_now else Print.FOREST})
		if not e.has("hit"):
			items.append({"say":e.story})
		if e.kind=="demand":
			items.append({"say":"Only new offers change. Signed price ranges stay fixed.","size":13})
		elif closed_now:
			items.append({"say":"Payment moves to the next open day. The seller count on that day sets the price.","size":13})
		elif e.passes.has("0"):
			items.append({"say":"Your private crew covers this strike. Storms can still delay payment.","size":13})
		elif e.kind=="weather":
			items.append({"say":"A closure delays payment until the next open day.","size":13})
		if e.kind=="strike" and not e.has("hit") and not e.passes.has("0"):
			var why=_crew_blocked(panel,e)
			var button=P.action("Hire private crew   •   $%d"%CREW_COST,_negotiate.bind(panel,e),false,why!="",why)
			var controls=[button]
			if not t.learned(21): controls.append(P.action("Skills   U",panel.open.bind("Skills")))
			items.append({"row":"Universal Language   /   Hire by Day %d to unload during this strike."%[e.start-1],"note":"The crew fee is nonrefundable, even if the strike is called off.","buttons":controls})
			if why!="": items.append({"say":why,"size":13,"color":Print.MUTED})
	if recent:
		items.append({"band":"RECENT REPORTS    /    RESOLVED"})
		for e in recent:
			items.append({"line":"%s  •  %s"%[_places(e),e.title],"value":_outcome(w,e)})
	return items
