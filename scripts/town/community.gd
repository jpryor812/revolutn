extends Node
const Milestones=preload("res://scripts/estate/milestones.gd")
const Paper = preload("res://scripts/ui/paper.gd")
const VL=preload("res://scripts/world/village_layout.gd")
const Road=preload("res://scripts/world/north_road.gd")
const Board=preload("res://scripts/ui/settlement_board.gd")
const Stats=preload("res://scripts/core/settlement_stats.gd")
const Names=["Inés Caldera","Paloma Quiñones","Sol Ortega","Raúl Costa","Maya Vega","Tomé Lara","Iris Montoya","Rosa Vidal","Julián Soto","Lila Ramos","Marco Cano","Elena Cruz"]
const Founder=preload("res://scripts/town/founder.gd")
var g:Node
var t:RefCounted
var c:Dictionary:
	get:return t.civic
var structures:Dictionary={}
var elapsed:=0.
var cooldown:=0.
var manual:=false
var badge:=Label.new()
var recent:=0.
var flash:=Label.new()
var progress_queue:Dictionary={}
var progress_before:Dictionary={}
var next_flash:=0
var flash_key:=""
var sample_at:=0
var shipment_key:=""
var shipment_line:=""

func watch_goals(league):
	if not league or not league.s.has("kos"): return
	var race=league.race
	var stats=[]
	var goals=race.GOALS
	if league.active:
		stats=race.metrics(0)
	else:
		stats.resize(goals.size())
		stats[5]=league.s.kos
		stats[0]=t.present().size()
		stats[15]=int(c.get("bay","")=="home")
		stats[20]=t.plants().size()
		stats[22]=t.crates_grown()
	var raid=g.world.raid
	if raid.active:
		stats[5]+=raid.report.get("knocked_out",0)
		if c.get("charter",false): stats[7]=stats[5]
		elif stats[9]!=null: stats[9]+=raid.report.get("guard_kos",0)
	var seen={}
	for i in goals.size():
		if stats[i]==null: continue
		var label=goals[i][0]
		var limit=goals[i][1]
		var value=int(stats[i])
		var prior=progress_before.get(i,value)
		progress_before[i]=value
		if seen.has(label) or value<=prior or prior>=limit: continue
		seen[label]=true
		var category=["Politician","Revolutionary","Capitalist","Explorer","Botanist","Industrialist"][i/5]
		var heading=category+(" achievement earned" if value>=limit else " achievement progress")
		progress_queue[label]=heading+"\n%d / %d   •   %s"%[mini(value,limit),limit,label]

func show_progress():
	var stamp=Time.get_ticks_msec()
	if stamp>=sample_at:
		sample_at=stamp+450
		watch_goals(g.main.company.competition)
	# Keep queued notices readable after the right-hand contracts ledger closes.
	var field=g.main.management.field
	if field and ((field.visible and field.boards[2]) or (field.pins.visible and field.walking[2])):
		flash.hide()
		return
	if stamp>=next_flash or progress_queue.has(flash_key) and progress_queue.size()==1:
		if progress_queue:
			flash_key=progress_queue.keys()[0]
			flash.text=progress_queue[flash_key]
			progress_queue.erase(flash_key)
			flash.reset_size()
			next_flash=stamp+2200
		else: flash.hide()
	if stamp<next_flash:
		flash.show()
		flash.position=Vector2(g.main.get_viewport().get_visible_rect().size.x-flash.size.x-16,64)
		flash.modulate.a=clampf((next_flash-stamp)/300.,0.,1.)

func shipment_summary():
	var tr=t.trade
	var key=str(t.day,"/",int(t.minute/5),"/",t.crates.size(),"/",tr.loading,"/",tr.contracts.size(),"/",tr.voyages.size())
	if shipment_key==key:return shipment_line
	shipment_key=key
	var loads=[]
	var orders=tr.open_contracts()
	var plan=tr.capacity_plan({},tr.fleet(),[],1,loads) if orders else {}
	var expected=0
	var next_total=0
	var gross=0
	var remaining=0
	var destinations={}
	for order in orders:
		var balance=maxi(0,tr.total(order)-int(order.get("paid",0)))
		gross+=balance
		if plan[order.id].reason=="" and plan[order.id].eta>0: expected+=balance
		remaining+=maxi(0,int(order.crates)-int(order.landed))
	for batch in loads:
		next_total+=int(batch.count)
		var label=batch.order.city+" • "+(batch.order.get("strain","") if batch.order.get("strain","")!="" else "mixed")
		destinations[label]=int(destinations.get(label,0))+batch.count
	var lines=[]
	for city in destinations:lines.append("%s × %d"%[city,destinations[city]])
	shipment_line=("%d crates • "%next_total+", ".join(lines.slice(0,3)) if lines else "No cargo scheduled")
	if lines.size()>3: shipment_line+=" +%d more"%(lines.size()-3)
	shipment_line+="\nAll orders • %d crates left\n$%d expected gross"%[remaining,expected]
	if gross>expected: shipment_line+=" • $%d at risk"%(gross-expected)
	return shipment_line
var until:=0

func setup(owner_game:Node) -> void:
	g=owner_game
	t=g.town
	t.happened.connect(event)
	g.world.raid.knockout.connect(gain.bind(1.))
	g.main.build_mode.constructed.connect(gain.bind(3.))
	t.trade.news.connect(func(kind,info):
		if kind=="landed": gain(.5*info.crates))
	g.main.hud.add_child(flash)
	flash.add_theme_stylebox_override("normal",Paper.sheet(Color("124a3dfa"),Color("ffda65"),2,10,6))
	flash.add_theme_color_override("font_color",Color("ffe397"))
	flash.add_theme_font_size_override("font_size",15)
	flash.mouse_filter=Control.MOUSE_FILTER_IGNORE
	flash.z_index=12
	flash.hide()
	t.trade.changed.connect(func():shipment_key="")
	g.main.hud.add_child(badge)
	badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	badge.grow_horizontal=Control.GROW_DIRECTION_BEGIN
	badge.position=Vector2(g.main.get_viewport().get_visible_rect().size.x-238,15)
	badge.custom_minimum_size.x=220
	badge.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size",15)
	badge.add_theme_stylebox_override("normal",preload("res://scripts/ui/paper.gd").sheet(Color("103e35ed"),Color("ffda65"),1,8,4))
	badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	g.main.hud.add_child(clocks)
	clocks.bind_day(g.main.day)

var clocks=preload("res://scripts/ui/countdowns.gd").new()

## What's counting down right now: troops coming here or to a village you promised to defend, and
## how long before somebody gives up on the town.
func next_export_event():
	var tr=t.trade
	var earliest=INF
	var row={}
	for o in tr.open_contracts():
		var sent=o.has("return_at")
		var at=float(o.return_at) if sent else tr.last_sailing(o)
		if not sent and at<=tr.now(): at=float(o.due)
		if at>=earliest or at<=tr.now(): continue
		earliest=at
		var title="Payment in" if sent else "Last sailing in" if at<o.due else "Deadline in"
		var detail="%s • %d crates"%[o.city,o.crates]
		if sent: detail+="\n$%d gross"%tr.total(o)
		else: detail+="\n%d staged at pier"%t.count("ship")
		row={"title":title,"left":ceili(at-tr.now()),"why":detail,"red":not sent and at-tr.now()<240}
	return row

func timers() -> Array:
	if g.main.standalone: return []
	var out:=[]
	var day=g.main.day
	if day.first_due>=0 and not day.raided:
		out.append({"title":"Collectors arrive in","left":ceili(day.first_due-day.clock.minute),"red":true})

	var due:Dictionary=day.troops_due()
	if day.prologue() and c.get("bay","")=="home": out.append({"title":"Next raid","left":0,"pending":true,"why":"Starts after your first export pays."})
	if not due.is_empty(): out.append({"title":due.title,"left":due.left,"red":due.left<=240})
	var league=g.main.company.competition
	if league.active:
		for v in league.s.villages:
			if v.owner==-1 and v.get("paid",false) and league.now()<int(v.get("defense_at",0)):
				out.append({"title":"Village attack in","left":int(v.defense_at)-league.now(),"red":true,"why":v.name+(" • Check in at the flag" if v.get("contested",false) and not v.get("checked_in",false) else " • B builds")})
	if c.get("shipping",false):
		if t.trade.charter():
			var next=next_export_event()
			if next: out.append(next)
		else:
			out.append({"title":"Next shipment in","left":ceili(t.trade.next_sailing()-t.trade.now()),"why":shipment_summary()})
	if watching() and c.has("leave_by"):
		var short:=shortages()
		if not short.is_empty(): out.append({"title":"Someone leaves in","left":ceili(float(c.leave_by)-now()),"red":true,"why":"Not enough "+" or ".join(short).to_lower()})
	return out

func progress() -> Dictionary:
	var xp=float(c.get("xp_total",0))
	var level=1
	var goal=xp_goal(level)
	while xp>=goal:
		xp-=goal
		level+=1
		goal=xp_goal(level)
	return {"level":level,"xp":xp,"goal":goal}

func xp_goal(level:int)->int:
	if c.has("estate") and level<=3: return [0,12,20,30][level]
	return (level+1)*10

func gain(n:float) -> void:
	var before=progress()
	var previous=Milestones.available(self) if c.has("estate") and before.xp+n>=before.goal else []
	c.xp_total=float(c.get("xp_total",0))+n
	recent=n+(recent if Time.get_ticks_msec()<until else 0.)
	until=Time.get_ticks_msec()+2100
	if progress().level>before.level:
		if c.has("estate"):
			c.estate.level_pending=true
			Milestones.enqueue(self,previous)
		g.main.hud.toast("Level up!   U  •  Choose a perk")

## Shown after a level up: spend the new point now, or later in L → Skills.
func level_card() -> Dictionary:
	if c.has("estate"):
		c.estate.erase("level_pending")
		g.main.estate.Turn.visited(g.main.estate,"Skills")
	var tree=g.skill_tree(Callable())
	return {"screen":tree,"keys":tree.keys,"founder":true}

func badge_text() -> String:
	var p=progress()
	var bonus="   +%s"%str(recent).trim_suffix(".0") if Time.get_ticks_msec()<until else ""
	if points()>0: bonus+="\n%d pts   •   U  Skills"%points()
	if g.player.tired: bonus+="\n"+("Exhausted" if g.player.exhausted else "Tired")
	return "Lv %d   •   %s / %d XP%s"%[p.level,str(p.xp).trim_suffix(".0"),p.goal,bonus]

func _process(_delta:float) -> void:
	if not g or not g.main.exploring: return
	show_progress()
	var words=badge_text()
	if words!=badge.text:
		badge.text=words
		badge.add_theme_color_override("font_color",Color("97ffa3") if "+" in words else Color("ffda65"))
	clocks.visible=badge.visible and not g.main.management.active
	clocks.show_rows(timers(),g.main.day)
	badge.position.x=g.main.get_viewport().get_visible_rect().size.x-badge.size.x-18   # stays in the corner when the window changes
	clocks.position=Vector2(badge.position.x+badge.size.x-clocks.size.x,badge.position.y+badge.size.y+8+(flash.size.y+12 if flash.visible else 0))
	if c.has("estate") and (c.estate.get("level_pending",false) or c.estate.get("unlocks",[])) and quiet():
		Milestones.offer(g.main.estate)
	if c.get("needs_card",false) and quiet():
		c.erase("needs_card")
		
		g.main.day.stop_waiting()
		g.main.story.card.open(needs_card)

func quiet() -> bool:
	return DisplayServer.get_name()!="headless" and not g.main.story.card.is_open and not g.main.town_world.raid.active and not g.main.management.active and not g.main.day.imminent() and not g.main.survivor.dead and not g.main.build_mode.enabled

## The first time the town falls short: what's missing, what it takes, and what happens if you don't.
func needs_card() -> Dictionary:
	var items:=[{"say":"Everyone here needs food, water, safety, a bed and something to smile about: one of each and two happiness per person."}]
	var fixes:={"Food":"B → Food   •   Chicken coop, +%d"%(4+extra()),"Water":"B → Water   •   Well, +%d"%(4+extra()),"Defense":"L → Hiring → Guard, or B → Defense   •   Guard tower, +%d"%(3+extra()),
		"Happiness":"B → Happiness   •   Park, +%d"%next_amenity("park"),"Beds":"B → Homes   •   Village Cottage, %d beds"%(3+extra())}
	for r in levels():
		if r[2]>0 and r[1]<r[2]: items.append({"line":"%s   •   %s"%[r[0],fixes.get(r[0],"")],"value":"%d of %d"%[r[1],r[2]],"color":Paper.LABEL_RED,"size":16})
	items.append({"say":"One resident leaves every 24 hours while needs go unmet. Restoring all services clears the timer."})
	return {"title":"Your people need more","who":"%d PEOPLE IN TOWN"%t.present().size(),"items":items,"close":"I'll fix it"}

func event(kind:String,_info:Dictionary) -> void:
	if kind=="sold" and _info.get("went","")=="sold": gain(.5)
	if kind=="morning":
		request_tick()
		c.meals=0
		feed_peelers()
	if kind=="grove": earn("grove",2)

# Requests are dated once, so reopening the journal cannot reroll the cost.
func request_tick() -> void:
	if not c.get("briefed",false) or t.day<3: return
	var pending:Dictionary=c.get("resident_request",{})
	if not pending.is_empty() and t.day>pending.due:
		c.resident_response="Missed • −2 happiness for two days"
		c.resident_mood=-2
		c.mood_until=t.day+2
		c.erase("resident_request")
		c.next_request=t.day+1
		if g: g.main.hud.toast("Resident request expired • −2 happiness for two days")
	if c.has("resident_request") or t.day<c.get("next_request",0): return
	var people:Array=t.present()
	if people.is_empty(): return
	var kind:=int(c.get("requests_issued",0))
	var entry:Array=[["School repairs","wood",4],["Community lunch","crates",2],["Well maintenance","scrap_metal",2]][kind%3]
	c.requests_issued=kind+1
	c.resident_request={"id":kind+1,"by":people[kind%people.size()].name,"title":entry[0],"item":entry[1],"amount":entry[2],"due":t.day+1}
	if g: g.main.hud.toast(entry[0]+" • New request in Settlement")

func request_stock(r:Dictionary) -> Array:
	if r.item!="crates": return []
	var stock:Array=t.crates_at("store").filter(func(x):return not t.trade.rotten(x))
	stock.sort_custom(func(a,b):return t.trade.expiry(a)<t.trade.expiry(b))
	return stock.slice(0,maxi(0,stock.size()-t.reserve))

func can_help(r:Dictionary) -> bool:
	if r.is_empty() or t.day>r.due: return false
	if r.item=="crates": return request_stock(r).size()>=r.amount
	return t.stock!=null and t.stock.count(r.item)>=r.amount

func help_resident(id:int) -> bool:
	var r:Dictionary=c.get("resident_request",{})
	if r.get("id",-1)!=id or not can_help(r): return false
	c.erase("resident_request")
	if r.item=="crates":
		for x in request_stock(r).slice(0,int(r.amount)): t._move(x,"donated")
	else: t.stock.spend({r.item:int(r.amount)})
	c.resident_response="Fulfilled • +4 happiness for two days"
	c.resident_mood=4
	c.mood_until=t.day+2
	c.next_request=t.day+3
	c.requests_done=int(c.get("requests_done",0))+1
	if g:
		g.main.hud.toast(r.title+" • +4 happiness for two days")
		g.main.story.card.refresh()
	return true

func request_rows(items:Array) -> void:
	items.append({"band":"Residents and labor"})
	var r:Dictionary=c.get("resident_request",{})
	if c.has("departure"): items.append({"say":"Day %d • %s left due to low %s"%[c.departure.day,c.departure.name,c.departure.reason]})
	if not r.is_empty():
		items.append({"text":"%s • Give %d %s"%[r.title,r.amount,String(r.item).replace("_"," ")],"note":"%s asks by end of Day %d • +4 happiness for two days, −2 if missed"%[r.by,r.due],"off":"" if can_help(r) else "Need supplies above reserve","do":help_resident.bind(int(r.id))})
	elif c.get("mood_until",0)>t.day: items.append({"say":c.resident_response})
	else: items.append({"say":"Next resident request from Day %d"%int(c.get("next_request",3))})
	items.append({"say":"Each completed park or pitch adds happiness. Next park +%d • Next pitch +%d"%[next_amenity("park"),next_amenity("pitch")]})
	match c.get("union",""):
		"pending":
			items.append({"text":"Union • Agree to a permanent 3% of completed exports","do":g.main.expedition.union_choice.bind(true)})
			items.append({"text":"Decline • Lose two worker levels","note":"One level returns per five paid working days.","do":g.main.expedition.union_choice.bind(false)})
		"arriving": items.append({"say":"Union organizer arriving at the pier."})
		"training": items.append({"say":"Workers regain one level per five paid working days."})
		"dividends": items.append({"say":"Union receives 3% of each completed export."})
		_: items.append({"say":"At 25 citizens, the dockworkers will ask for a share of exports."})

func earn(key:String,n:int) -> void:
	if not c.has("awards"): c.awards={}
	if c.awards.has(key): return
	c.awards[key]=n
	gain(n)

func rank(key:String) -> int:
	return int(c.get("skills",{}).get(key,0))

func points() -> int:
	return maxi(0,Founder.budget(progress().level,int(c.get("founder_marks",0)))-c.get("founder",{}).size())

func improve(key:String) -> void:
	if not key.is_valid_int() or points()<1:return
	var i:=int(key)
	if not Founder.ready(c,i):return
	var previous=Milestones.available(self) if c.has("estate") else []
	if not c.has("founder"):c.founder={}
	c.founder[str(i)]=true
	if i==4 and c.get("charter",false): t.book(2000,"finance","Founder capital grant","founder:capital")
	if not c.has("skills"):c.skills={}
	if i in [10,11,12]:c.skills.Builder=maxi(rank("Builder"),i-9)
	if i==6:c.skills.Gunsmith=maxi(rank("Gunsmith"),1)
	if c.has("estate"): Milestones.enqueue(self,previous)
	scan()
	t.trade.changed.emit()

func production_sign(obj,words:String) -> void:
	var sign=obj.get_node_or_null("ProductionSign")
	if not sign:
		sign=Label3D.new()
		sign.name="ProductionSign"
		sign.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		sign.visibility_range_end=14.
		sign.pixel_size=.005
		sign.font_size=30
		sign.outline_size=8
		obj.add_child(sign)
		sign.position.y=3.16
	var lines=words.replace("   •   ","\n").replace(" • ","\n").replace("   ","\n")
	if sign.text!=lines: sign.text=lines

func scan() -> void:
	structures.clear()
	for obj in g.main.build_grid.furniture.values():
		if Road.north(obj.global_position): continue
		var id:String=obj.def.base_id
		if not structures.has(id): structures[id]=[]
		structures[id].append(obj)
	if c.has("estate"):
		# Saves sort pieces by grid key. Use the same tie-break before and
		# after a reload when damaged generators cannot run every machine.
		for id in POWERED+["generator"]:
			if structures.has(id): structures[id].sort_custom(func(a,b):return a.key<b.key)
	wire_up()
	var facilities:Dictionary={}
	for id in preload("res://scripts/build/piece_catalog.gd").STORAGE:
		if count(id): facilities[id]=units(id)
	t.set_facilities(facilities)
	t.research_spots.clear()
	for obj in structures.get("research_bench",[]):
		if obj.track_damage and not obj.efficiency(): continue
		var front=obj.global_basis.z.normalized()
		var point=obj.global_position+front*1.19
		t.research_spots.append([Vector2(point.x,point.z)-VL.RL.CENTER,-Vector2(front.x,front.z)])
	t.storage_sites.clear()
	t.storage_faces.clear()
	for id in ["warehouse","extension","depot","rack"]:
		for obj in structures.get(id,[]):
			if obj.track_damage and not obj.efficiency(): continue
			var sizes=preload("res://scripts/build/piece_catalog.gd").STORE_SIZES
			var depth=sizes[id].z*.5 if sizes.has(id) else .95
			var front=obj.global_basis.z.normalized()
			var pt=obj.global_position+front*(depth+1.)
			var door=Vector2(pt.x,pt.z)-VL.RL.CENTER
			t.storage_sites.append(door)
			t.storage_faces[door]=-Vector2(front.x,front.z)
			production_sign(obj,"Storage   %d / %d"%[t.storage_used(),t.storage_limit()])
	for id in POWERED:
		for obj in structures.get(id,[]):
			production_sign(obj,"%s   •   %s %d power"%[obj.def.name,"Using" if live.has(obj) else "Needs",power_cost(id)])
	for id in ["research_bench","generator"]:
		for obj in structures.get(id,[]):
			production_sign(obj,"Research bench • %d botanist%s"%[t.with_job("botanist").size(),"" if t.with_job("botanist").size()==1 else "s"] if id=="research_bench" else "Generator • %d / %d power"%[used_power(obj),output(obj)])
	for obj in structures.get("compost",[]):
		production_sign(obj,"Compost   %d / 4"%t.count("spoiled"))
	c.shops={}
	if c.has("estate"): c.shop_rates={}
	c.owner_level=progress().level
	for id in t.Shops.LIST:
		if not count(id): continue
		var shop=structures[id].filter(func(obj):return obj.efficiency()>0).front()
		if c.has("estate"):
			for candidate in structures[id]:
				if candidate.efficiency()>shop.efficiency(): shop=candidate
			c.shop_rates[id]=shop.efficiency()
		var pt=shop.global_position
		var local=Vector2(pt.x,pt.z)-VL.RL.CENTER
		c.shops[id]=[local.x,local.y]
		var sales=c.get("shop_sales",{}).get(id,{})
		var today=int(sales.get("income",0)) if sales.get("day",0)==t.day else 0
		var staff=t.with_job(id)
		production_sign(shop,t.Shops.LIST[id][0]+"   •   "+("Needs seller" if staff.is_empty() else "$%d today"%today))
	for id in structures:
		for obj in structures[id]:
			if obj.track_damage:
				var sign=obj.get_node_or_null("ProductionSign")
				if sign: sign.visible=obj.efficiency()>0
			elif obj.health<=0: production_sign(obj,"Broken • B to repair")
	c.radios=count("radio_post")
	c.known_customers=0
	if g.main.company and g.main.company.competition and g.main.company.competition.active:
		for v in g.main.company.competition.s.villages:
			if v.seen[0] and v.owner!=0: c.known_customers+=int(v.get("population",12))
	var co=g.main.company
	if co and co.north: co.north.civic.lead=rank("Leader")
	c.civic_parks=mini(3,count("park"))
	Board.extra=extra()
	c.amenities=amenity_total()
	c.studio=[]
	for node in structures.get("radio_post",[]):
		if not live.has(node): continue
		c.studio.append([node.position.x-VL.RL.CENTER.x,node.position.z-VL.RL.CENTER.y+1.6])

## Machines that only work with power: each needs a wire to a generator within WIRE_RANGE.
const POWERED:=["icehouse","industrial","auto_peel","radio_post","purifier","peeler"]

static func power_cost(id:String) -> int:
	return 3 if id in ["industrial","auto_peel"] else 1

func used_power(generator) -> int:
	var total:=0
	for device in live:
		if live[device]==generator: total+=power_cost(device.def.base_id)
	return total
const WIRE_RANGE:=14.0
const PER_GENERATOR:=4
var live:Dictionary={}      # machine -> the generator wired to it
var wires:Node3D
var _wired:=""

## Working structures: powered machines count only while wired to a generator.
func count(id:String) -> int:
	if id in POWERED: return structures.get(id,[]).filter(func(n): return live.has(n)).size()
	return structures.get(id,[]).filter(func(obj):return obj.efficiency()>0).size()

# Fractional capacity for scalable goods. Keep counts integral for slots,
# prerequisites and other actions that require a physical structure.
func units(id:String) -> float:
	if not c.has("estate"): return count(id)
	var total=0.
	for obj in structures.get(id,[]):
		if id not in POWERED or live.has(obj): total+=obj.efficiency()
	return total

func output(generator) -> int:
	return floori(PER_GENERATOR*generator.efficiency())

## Everything built of that kind, powered or not.
func built(id:String) -> int:
	return structures.get(id,[]).size()

## Wires each machine to the nearest generator in reach that still has a free socket.
func wire_up() -> void:
	live.clear()
	var gens:Array=structures.get("generator",[])
	var used:={}
	for id in POWERED:
		for m in structures.get(id,[]):
			var best:Node3D=null
			m.set_meta("powered",false)
			if not m.efficiency(): continue
			for gen in gens:
				if not output(gen): continue
				var d:float=gen.global_position.distance_to(m.global_position)
				if d<=WIRE_RANGE and int(used.get(gen,0))+power_cost(id)<=output(gen) and (best==null or d<best.global_position.distance_to(m.global_position)): best=gen
			m.set_meta("powered",best!=null)
			if best:
				live[m]=best
				used[best]=int(used.get(best,0))+power_cost(id)
	var sig:=str(live.keys().map(func(n):return [n.global_position,live[n].global_position]))
	if sig!=_wired or wires==null or not is_instance_valid(wires):
		_wired=sig
		draw_wires()

## "" if a powered machine placed at `at` would reach a generator with a free socket.
func wire_problem(at:Vector3,id:="",moving=null) -> String:
	var gens:Array=structures.get("generator",[])
	if gens.is_empty(): return "Needs power: build a generator first (B → Utilities)"
	var near:=false
	for gen in gens:
		if not gen.efficiency() or gen.global_position.distance_to(at)>WIRE_RANGE: continue
		near=true
		if used_power(gen)+(0 if moving and live.get(moving)==gen else power_cost(id))<=output(gen): return ""
	return "Needs %d free power from one generator"%power_cost(id) if near else "Too far from a generator: the wire reaches %d m"%int(WIRE_RANGE)

## A drooping black cable from each generator to each machine it powers.
func draw_wires() -> void:
	if wires==null or not is_instance_valid(wires):
		wires=Node3D.new()
		wires.name="PowerWires"
		wires.top_level=true
		g.main.build_grid.add_child(wires)
		wires.global_transform=Transform3D.IDENTITY
	for child in wires.get_children(): child.queue_free()
	var mesh:=CylinderMesh.new()
	mesh.top_radius=.03
	mesh.bottom_radius=.03
	mesh.height=1.
	mesh.radial_segments=5
	var rubber:=StandardMaterial3D.new()
	rubber.albedo_color=Color("1d1a17")
	rubber.roughness=.7
	mesh.material=rubber
	for m in live:
		var a:Vector3=live[m].global_position+Vector3.UP*1.55
		var b:Vector3=m.global_position+Vector3.UP*1.1
		var sag:=.15+.03*a.distance_to(b)
		var prev:=a
		for i in range(1,11):
			var f:=float(i)/10.
			var p:=a.lerp(b,f)+Vector3.DOWN*sag*4.*f*(1.-f)
			var seg:=MeshInstance3D.new()
			seg.mesh=mesh
			var dir:=p-prev
			seg.transform=Transform3D(Basis(Quaternion(Vector3.UP,dir.normalized())).scaled(Vector3(1,dir.length(),1)),(p+prev)*.5)
			seg.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wires.add_child(seg)
			prev=p

## What every building you put up gives on top: one more of its food, water, happiness, defense or
## beds with the Leader skill at rank 2.
func extra() -> int:
	return 1 if t.lead()>=2 else 0

func homes() -> Array:
	return g.main.build_grid.homes.filter(func(at):return not Road.north(at))

func levels() -> Array:
	var n:int=t.present().size()
	var e:=extra()
	c.productivity=t.productivity_for(happy()-2*n)
	var base=t.Economy.services(c.get("founding_crew",false),c.has("estate"))
	var food:int=floori(base.food+(3 if c.get("bread_day",0)==t.day else 0)+t.Freight.food_bonus(t)+(t.Economy.COOP+e)*units("coop")+(6+e)*units("dairy")+(8+e)*units("butcher")+(2+e)*minf(peelers_fed(),units("peeler")))
	var water:int=floori(base.water+(t.Economy.WELL+e)*units("well_house")+(t.Economy.PUMP+e)*units("water_pump")+(t.Economy.PURIFIER+e)*units("purifier"))
	var defense:int=base.defense+Stats.defense(g.main.build_grid,t)
	if c.get("profession_perks",{}).has("guard") and Stats.guard_points(t)>0: defense+=1
	return [
		["Citizens",n,0,"%d employed   /   %d available"%[t.hired().size(),n-t.hired().size()]],
		["Food",food,n,"Chicken coop +%d   •   Another coop $60 + 4 wood, +%d   •   Dairy cow $80 + 6 wood, +%d   •   Banana peeler +%d"%[t.Economy.COOP+e,t.Economy.COOP+e,6+e,2+e]],
		["Water",water,n,"Well +%d   •   Pump +%d   •   Purifier +%d"%[t.Economy.WELL+e,t.Economy.PUMP+e,t.Economy.PURIFIER+e]],
		["Defense",defense,t.Economy.security_minimum(n) if c.has("estate") else n,"Guards +1 to +5 by level   •   Tower +%d / staffed +%d   •   Peel +%d / staffed +%d   •   Auto +%d"%[3+e,5+e,4+e,6+e,10+e]],
		["Happiness",happy(),2*n,"+%d%% productivity • Church +8 • Park +%d • Soccer field +%d"%[t.productivity(),next_amenity("park"),next_amenity("pitch")]],
		["Beds",base.beds*(VL.HUTS.size()-int(c.get("burned_huts",0)))+homes().size()+extra_beds(),n,"%d per cottage"%(3+e)]]

## Banana peelers that got their crate this morning (each eats one crate a day for +2 food).
func peelers_fed() -> int:
	return mini(count("peeler"),int(c.get("peeled",0)))

## Each morning every banana peeler takes one crate from the storehouse.
func feed_peelers() -> void:
	var fed:=0
	for k in count("peeler"):
		var crate:Dictionary=t.crates_at("store").front() if not t.crates_at("store").is_empty() else {}
		if crate.is_empty(): break
		t._move(crate,"eaten")
		fed+=1
	c.peeled=fed
	if fed<count("peeler"): g.main.hud.toast("Banana peeler idle: no crate in the storehouse")
	elif built("peeler")>count("peeler"): g.main.hud.toast("Banana peeler idle: no power. Wire it to a generator.")

func amenity_points(id:String,n:int) -> int:
	if n<=0: return 0
	return n*((4 if id=="park" else 6)+extra())

func next_amenity(id:String) -> int:
	var n:=count(id)
	return amenity_points(id,n+1)-amenity_points(id,n)

# BuildGrid maps at most two physical beds. Include only the unallocated
# portion of the scaled total, including any Leader bonus.
func cottage_extra(cottage) -> int:
	var rate=cottage.efficiency()
	var mapped=mini(2,floori(3.*rate))
	return floori((3+extra())*rate)-mapped

func extra_beds() -> int:
	var extra_places=0
	for cottage in structures.get("cottage",[]):
		extra_places+=cottage_extra(cottage)
	return extra_places

func amenity_total() -> int:
	return floori(amenity_points("park",1)*units("park")+amenity_points("pitch",1)*units("pitch"))+(int(c.get("resident_mood",0)) if c.get("mood_until",0)>t.day else 0)

func happy() -> int:
	return t.Economy.services(c.get("founding_crew",false)).happy+(8 if g.quests.done("remedios") else 0)+5*t.perk("festival")+amenity_total()+(4 if int(t.civic.get("bonus_until",0))>=t.day else 0)-(4 if t.owed>0 else 0)

func shortages() -> Array:
	return levels().filter(func(row):return row[1]<row[2]).map(func(row):return row[0])

func now() -> float:
	return t.day*1440.+t.minute

func allocate() -> void:
	var slots:Array=homes()
	for cottage in structures.get("cottage",[]):
		for j in cottage_extra(cottage):
			slots.append(cottage.global_position)
	slots.sort_custom(func(a,b):return a.distance_to(VL.at(VL.LOT))<b.distance_to(VL.at(VL.LOT)))
	var i:=0
	for p in t.people:
		if p.arrives>t.day or p.has("away"): continue
		var lost=int(c.get("burned_huts",0))
		var per_hut=t.Economy.services(c.get("founding_crew",false)).beds
		var beds=per_hut*(VL.HUTS.size()-lost)
		if i<beds: p.home=VL.HUTS[lost+i/per_hut]+Vector2(3.2,0)
		elif i-beds<slots.size():
			var at:Vector3=slots[i-beds]
			p.home=Vector2(at.x,at.z)-VL.RL.CENTER
		else: p.home=VL.PLAZA
		i+=1

## People start counting what they haven't got once the grove is replanted, well before the first export.
func watching() -> bool:
	return c.get("accepted",false) or c.get("briefed",false)

func grace_days() -> int:
	return 1

func check_needs() -> void:
	if not watching(): return
	if shortages().is_empty():
		c.erase("leave_by")
		c.erase("needs_card")
		return
	if c.has("leave_by"): c.leave_by=minf(c.leave_by,now()+1440.)
	if not c.has("leave_by"):
		c.leave_by=now()+1440.*grace_days()
		if not c.get("needs_told",false):
			c.needs_told=true
			c.needs_card=true
		g.main.hud.toast("Shortage • L → Settlement • Resolve by tomorrow" if g.main.standalone else "Shortage!   L → Settlement   •   24 hours to fix it")
	if now()<float(c.leave_by): return
	var residents:Array=t.present()
	var reason:=", ".join(shortages())
	residents.reverse()
	for p in residents:
		if p.state in ["driving","bonked"] or not p.carrying.is_empty() or p.get("special",false) or t.Freight.assigned(t,p): continue
		if p.hired and t.hired().size()<=1: continue
		if not c.get("briefed",false) and p.id in ["chencho","tomas","nico","nena"]: continue   # the lessons need them
		t.dismiss(p.id,true)
		p.arrives=999999
		p.task={}
		allocate()
		g.world.sync()
		c.leave_by=now()+1440.
		c.departure={"name":p.name,"reason":reason,"day":t.day}
		g.main.story.say(p.name+" left because of low "+reason+". Check Settlement.",8.)
		return

func staff() -> Array:
	return t.with_job("recruiter").filter(func(p):return p.arrives<=t.day and p.state not in ["bonked","driving"]).slice(0,count("radio_post"))

## Each powered tower retains its own fraction when staff or power changes.
func broadcasts() -> Array:
	var channels=[]
	var people=staff()
	for tower in structures.get("radio_post",[]):
		if not live.has(tower) or channels.size()>=people.size(): continue
		var p=people[channels.size()]
		var key=str(tower.key)
		var period:float=radio_period(t,p)/tower.efficiency()
		var worked=float(c.get("radio_progress",{}).get(key,0.))
		channels.append({"key":key,"period":period,"person":p.name,"left":maxf(0.,1.-worked)*period})
	return channels

static func radio_period(town,p) -> float:
	var hours:float=168.-8.*(town.level(p,"recruiter")-1)
	if town.learned(21): hours*=.8
	if town.civic.get("profession_perks",{}).has("recruiter"): hours*=.85
	return maxf(24.,hours)*60.

func broadcast_for(minutes:float) -> void:
	if minutes<=0. or arrival()!="" or t.alarm: return
	if not c.has("radio_progress"): c.radio_progress={}
	for ch in broadcasts():
		var ratio:=float(c.radio_progress.get(ch.key,0.))+minutes/float(ch.period)
		if ratio>=1.-.0000001 and arrival()=="":
			c.broadcast=4320.
			ratio=maxf(0.,ratio-1.)
		c.radio_progress[ch.key]=minf(1.,ratio)

func minutes_to_settler() -> float:
	if arrival()!="": return 0.
	if int(c.get("newcomers",0))>=Names.size(): return -1.
	var wait:=INF
	for ch in broadcasts(): wait=minf(wait,ch.left)
	return -1. if is_inf(wait) else wait

## The radio tower's sheet (click it in the overhead view): who broadcasts, their recruiter
## level, and when the next settler should turn up.
func radio_rows() -> Array:
	var rows:Array=[{"band":"Radio tower   •   %d built   •   %d powered"%[built("radio_post"),count("radio_post")]}]
	if built("radio_post")==0:
		rows.append({"say":"Build a radio tower (B → Utilities) to call new settlers. It needs a generator nearby."})
		return rows
	if count("radio_post")==0:
		rows.append({"say":"No power. Build a generator within %d m and the wire connects itself."%int(WIRE_RANGE),"color":Paper.LABEL_RED})
	var left:=minutes_to_settler()
	if arrival()!="": rows.append({"say":"%s is waiting to be welcomed. The next settler sets out after that."%arrival()})
	elif int(c.get("newcomers",0))>=Names.size(): rows.append({"say":"Nobody else is listening. Everyone who could come has come."})
	elif left<0.: rows.append({"say":"Silent. Assign a resident below to start broadcasting.","color":Paper.LABEL_RED})
	else:
		var hours:=left/60.
		rows.append({"say":"Next settler in about %s   •   one every %d hours"%[("%d h %02d min"%[int(hours),int(left)%60]) if hours>=1. else "%d min"%int(left),gap()]})
	rows.append({"say":"Each powered tower works independently. Seven days at level 1, eight hours less per additional level. Progress survives power loss.","color":Paper.PENCIL})
	for channel in broadcasts(): rows.append({"line":channel.person,"value":"%.2f days remaining"%(channel.left/1440.)})
	rows.append_array(caller_rows())
	rows.append({"band":"Residents   •   recruiter level"})
	for p in t.present():
		if not p.hired: continue
		var on:bool=p.job=="recruiter"
		var lv:int=t.level(p,"recruiter")
		var full:bool=not on and t.with_job("recruiter").size()>=count("radio_post")
		var job_now:String="on the radio" if on else String(p.job)
		rows.append({"row":"%s   •   Recruiter level %d"%[p.name,lv],"note":"Now: %s   •   one arrival per %.1f days"%[job_now,radio_period(t,p)/1440.],
			"buttons":[{"text":"Take off the radio" if on else "Put on the radio","on":on,"off":"Every tower is staffed. Take someone off first." if full else t.lock_reason(p),"do":(t.assign.bind(p.id,"idle") if on else t.assign.bind(p.id,"recruiter"))}]})
	return rows

const SOONEST:=24
func gap() -> int:
	var hours:=INF
	for p in staff(): hours=minf(hours,radio_period(t,p)/60.)
	return 0 if is_inf(hours) else ceili(hours)

## Compatibility with the old staffing comparison. One unit is three days.
func rate() -> float:
	var total:=0.
	for ch in broadcasts(): total+=4320./float(ch.period)
	return total

func arrival() -> String:
	var i:=int(c.get("newcomers",0))
	return Names[i] if i<Names.size() and float(c.get("broadcast",0))>=4320. else ""

## Who's waiting to be welcomed: their best job and their level in it, 1 to 5.
func caller() -> Dictionary:
	if not c.has("caller"): c.caller={"talent":["farmer","shipper","guard","logger","miner","botanist","recruiter"].pick_random(),"level":randi_range(1,5)}
	return c.caller

const Training=preload("res://scripts/town/job_training.gd")
const SCHOOL={"wood":18,"stone":10,"scrap_metal":6}
func open_school() -> void:
	if c.get("school",false) or progress().level<5 or t.money<245 or not t.stock or not t.stock.spend(SCHOOL): return
	c.school=true
	t.book(-245,"civic","Village school","charter:school")

func training_rows() -> Array:
	if not c.get("briefed",false): return []
	var rows=[]
	var first:=INF
	var candidate=""
	for p in Training.active(t):
		var left:=Training.remaining(t,p,p.job)
		if left>0 and left<first:
			first=left
			candidate="%s   •   %s level %d"%[p.name,t.JOB_NAMES[p.job],t.own_level(p,p.job)+1]
	if candidate!="": rows.append({"line":candidate,"value":"%.2f more days on the job"%(first/1440.)})
	if c.get("school",false):
		rows.append({"say":"Village school   •   Training runs 50% faster. Reassigning a worker preserves progress in each craft."})
	elif progress().level>=5:
		rows.append({"row":"Village school   •   +50% training speed","buttons":[{"text":"Open school   $245 • 18 wood, 10 stone, 6 metal","do":open_school,"off":t.money<245 or not t.stock or not t.stock.can_afford(SCHOOL)}]})
	return rows

## Top of the Hiring page while someone from the radio waits. The next one only sets out once they're in.
func caller_rows() -> Array:
	if arrival()=="": return training_rows()
	var co=g.main.company
	var first:String=arrival().get_slice(" ",0)
	var rows:=[{"band":"%s heard your radio   •   %s, level %d"%[arrival(),t.JOB_NAMES[caller().talent],caller().level]},
		{"text":"Welcome %s to Puerto Platanera"%first,"do":welcome.bind(false)}]
	if co.s.signed and not co.front.occupied: rows.append({"text":"Send %s to San Plátano"%first,"do":welcome.bind(true)})
	return rows

func welcome(north:bool) -> void:
	var who:=arrival()
	if who=="": return
	var co=g.main.company
	if north:
		if not co.s.signed or co.front.occupied: return
		# San Plátano only has work for some trades.
		var talent:String=caller().talent if caller().talent in ["farmer","shipper","guard","logger"] else ["farmer","guard"].pick_random()
		co.add_arrival(who,talent)
		co.north.arrive_with(co.north.people[-1],talent,int(caller().level))
	else:
		var p:Dictionary=t.add_resident(who,VL.PLAZA)
		t.arrive_with(p,caller().talent,int(caller().level))
		g.world.spawn_worker(p)
		allocate()
		g.world.sync()
	c.newcomers=int(c.get("newcomers",0))+1
	c.broadcast=0.
	c.erase("caller")
	earn("resident"+who,2)

func _physics_process(dt:float) -> void:
	if not g.world.live: return
	elapsed+=dt
	if elapsed<.45: return
	cooldown-=elapsed
	elapsed=0.
	scan()
	var minutes:=now()-float(c.get("survey_at",now()))
	c.survey_at=now()
	check_needs()
	if not c.get("briefed",false): return
	if arrival()=="" and int(c.get("newcomers",0))<Names.size() and minutes>0 and not t.alarm:
		broadcast_for(minutes)
		if arrival()!="":
			g.main.story.say("%s arrived: %s, level %d! Welcome them in L → Hiring."%[arrival(),t.JOB_NAMES[caller().talent],caller().level],8.)
	if cooldown<=0 and g.world.raid.active:
		for node in structures.get("auto_peel",[]):
			if not live.has(node): continue
			if node.track_damage:
				# Accumulate partial firing cycles without spending ammunition
				# until the turret can take a shot.
				var charge:float=minf(1.75,float(node.get_meta("charge",0.))+node.efficiency())
				node.set_meta("charge",charge if charge<1. else charge-1.)
				if charge<1.: continue
			for s in g.world.raid.soldiers:
				if g.turrets.automatic(node,s.who): break
		cooldown=1.8
