extends Node
const Paper = preload("res://scripts/ui/paper.gd")
const VL=preload("res://scripts/world/village_layout.gd")
const Road=preload("res://scripts/world/north_road.gd")
const Board=preload("res://scripts/ui/settlement_board.gd")
const Stats=preload("res://scripts/core/settlement_stats.gd")
const Names=["Inés Caldera","Paloma Quiñones","Sol Ortega","Raúl Costa","Maya Vega","Tomé Lara","Iris Montoya","Rosa Vidal","Julián Soto","Lila Ramos","Marco Cano","Elena Cruz"]
const Skills={"Builder":"Unlock dairies and manual turrets, then utilities and soccer fields. Rank 3 unlocks auto turrets.","Negotiation":"Earn $1 more per crate on new contracts per rank.","Recruiting":"Add 3 points per rank to active specialist bids.","Strength":"Reduce incoming damage by 8% per rank.","Leader":"Downed citizens last a minute before they're taken, then every building gives 1 more, then everyone works a level higher for the same pay.","Gunsmith":"Improve banana burst damage by 15% per rank. Higher ranks will open black-market guns."}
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
var until:=0

func setup(owner_game:Node) -> void:
	g=owner_game
	t=g.town
	t.happened.connect(event)
	g.world.raid.knockout.connect(gain.bind(1.))
	g.main.build_mode.constructed.connect(gain.bind(3.))
	t.trade.news.connect(func(kind,info):
		if kind=="landed": gain(.5*info.crates))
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
func timers() -> Array:
	var out:=[]
	var day=g.main.day
	if day.first_due>=0 and not day.raided:
		out.append({"title":"Collectors arrive in","left":ceili(day.first_due-day.clock.minute),"red":true})
	elif day.is_river() and day.warned and not day.raided:
		out.append({"title":"River attack in","left":ceili(day.raid_minute()-day.clock.minute),"red":true})
	var due:Dictionary=day.troops_due()
	if not due.is_empty(): out.append({"title":due.title,"left":due.left,"red":due.left<=240})
	var league=g.main.company.competition
	if league.active:
		for v in league.s.villages:
			if v.owner==-1 and v.get("paid",false) and league.now()<int(v.get("defense_at",0)):
				out.append({"title":"Village attack in","left":int(v.defense_at)-league.now(),"red":true,"why":"%s   •   B builds"%v.name})
	if watching() and c.has("leave_by"):
		var short:=shortages()
		if not short.is_empty(): out.append({"title":"Someone leaves in","left":ceili(float(c.leave_by)-now()),"red":true,"why":"Not enough "+" or ".join(short).to_lower()})
	return out

func progress() -> Dictionary:
	var xp=float(c.get("xp_total",0))
	var level=1
	while xp>=(level+1)*10:
		xp-=(level+1)*10
		level+=1
	return {"level":level,"xp":xp,"goal":(level+1)*10}

func gain(n:float) -> void:
	var before=progress().level
	c.xp_total=float(c.get("xp_total",0))+n
	recent=n+(recent if Time.get_ticks_msec()<until else 0.)
	until=Time.get_ticks_msec()+2100
	if progress().level>before:
		g.main.hud.toast("Level up!   U  •  Choose a perk")

## Shown after a level up: spend the new point now, or later in L → Skills.
func level_card() -> Dictionary:
	var lv:int=progress().level
	return {"title":"Level %d"%lv,"who":"%d skill point%s to spend"%[points(),"" if points()==1 else "s"],
		"items":[{"custom":g.skill_tree}],"close":"Later"}

func badge_text() -> String:
	var p=progress()
	var bonus="   +%s"%str(recent).trim_suffix(".0") if Time.get_ticks_msec()<until else ""
	if points()>0: bonus+="\nLevel up   •   U  Skills"
	if g.player.tired: bonus+="\n"+("Exhausted" if g.player.exhausted else "Tired")
	return "Lv %d   •   %s / %d XP%s"%[p.level,str(p.xp).trim_suffix(".0"),p.goal,bonus]

func _process(_delta:float) -> void:
	if not g or not g.main.exploring: return
	var words=badge_text()
	if words!=badge.text:
		badge.text=words
		badge.add_theme_color_override("font_color",Color("97ffa3") if "+" in words else Color("ffda65"))
	clocks.visible=badge.visible and not g.main.management.active
	clocks.show_rows(timers(),g.main.day)
	badge.position.x=g.main.get_viewport().get_visible_rect().size.x-badge.size.x-18   # stays in the corner when the window changes
	clocks.position=Vector2(badge.position.x+badge.size.x-clocks.size.x,badge.position.y+badge.size.y+8)
	if c.get("needs_card",false) and quiet():
		c.erase("needs_card")
		c.leave_by=now()+2880.   # the two days start when you've been told
		g.main.day.stop_waiting()
		g.main.story.card.open(needs_card)

func quiet() -> bool:
	return DisplayServer.get_name()!="headless" and not g.main.story.card.is_open and not g.main.town_world.raid.active and not g.main.management.active and not g.main.day.imminent() and not g.main.survivor.dead and not g.main.build_mode.enabled

## The first time the town falls short: what's missing, what it takes, and what happens if you don't.
func needs_card() -> Dictionary:
	var items:=[{"say":"Everyone here needs food, water, safety, a bed and something to smile about: one point of each per person. You're behind."}]
	var fixes:={"Food":"B → Food   •   Chicken coop, +%d"%(4+extra()),"Water":"B → Water   •   Well, +%d"%(6+extra()),"Defense":"L → Hiring → Guard, or B → Defense   •   Guard tower, +%d"%(3+extra()),
		"Happiness":"B → Happiness   •   Park, +%d"%(5+extra()),"Beds":"B → Homes   •   Village Cottage, %d beds"%(2+extra())}
	for r in levels():
		if r[2]>0 and r[1]<r[2]: items.append({"line":"%s   •   %s"%[r[0],fixes.get(r[0],"")],"value":"%d of %d"%[r[1],r[2]],"color":Paper.LABEL_RED,"size":16})
	items.append({"say":"If it isn't fixed in two days, somebody packs up and leaves. The countdown is top right."})
	return {"title":"Your people need more","who":"%d PEOPLE IN TOWN"%t.present().size(),"items":items,"close":"I'll fix it"}

func event(kind:String,_info:Dictionary) -> void:
	if kind=="sold" and _info.get("went","")=="sold": gain(.5)
	if kind=="morning":
		c.meals=0
		feed_peelers()
	if kind=="grove": earn("grove",2)

func earn(key:String,n:int) -> void:
	if not c.has("awards"): c.awards={}
	if c.awards.has(key): return
	c.awards[key]=n
	gain(n)

func rank(key:String) -> int:
	return int(c.get("skills",{}).get(key,0))

func points() -> int:
	var free:int=progress().level-1
	for key in Skills: free-=rank(key)
	return maxi(0,free)

func improve(key:String) -> void:
	if points()<1 or rank(key)>=3: return
	if not c.has("skills"): c.skills={}
	c.skills[key]=rank(key)+1
	scan()

func production_sign(obj,words:String) -> void:
	var sign=obj.get_node_or_null("ProductionSign")
	if not sign:
		sign=Label3D.new()
		sign.name="ProductionSign"
		sign.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		sign.visibility_range_end=25.
		sign.pixel_size=.012
		sign.font_size=30
		sign.outline_size=8
		obj.add_child(sign)
		sign.position.y=3.6
	if sign.text!=words: sign.text=words

func scan() -> void:
	structures.clear()
	for obj in g.main.build_grid.furniture.values():
		if Road.north(obj.global_position): continue
		var id:String=obj.def.base_id
		if not structures.has(id): structures[id]=[]
		structures[id].append(obj)
	var facilities:Dictionary={}
	for id in preload("res://scripts/build/piece_catalog.gd").STORAGE:
		if count(id): facilities[id]=true
	t.set_facilities(facilities)
	t.storage_sites.clear()
	for id in ["warehouse","extension","depot"]:
		for obj in structures.get(id,[]):
			var pt=obj.global_position
			t.storage_sites.append(Vector2(pt.x,pt.z)-VL.RL.CENTER)
			production_sign(obj,"Storage   %d / %d"%[t.count("store"),t.storage_limit()])
	for obj in structures.get("compost",[]):
		production_sign(obj,"Compost   %d / 4"%t.count("spoiled"))
	c.shops={}
	c.owner_level=progress().level
	for id in t.Shops.LIST:
		if not structures.has(id): continue
		var pt=structures[id][0].global_position
		var local=Vector2(pt.x,pt.z)-VL.RL.CENTER
		c.shops[id]=[local.x,local.y]
		var sales=c.get("shop_sales",{}).get(id,{})
		var today=int(sales.get("income",0)) if sales.get("day",0)==t.day else 0
		var staff=t.with_job(id)
		production_sign(structures[id][0],t.Shops.LIST[id][0]+"   •   "+("Needs seller" if staff.is_empty() else "$%d today"%today))
	wire_up()
	c.radios=count("radio_post")
	var co=g.main.company
	if co and co.north: co.north.civic.lead=rank("Leader")
	Board.extra=extra()
	c.amenities=count("park")*(3+extra())+count("pitch")*(7+extra())
	c.studio=[]
	for node in structures.get("radio_post",[]):
		c.studio.append([node.position.x-VL.RL.CENTER.x,node.position.z-VL.RL.CENTER.y+1.6])

## Machines that only work with power: each needs a wire to a generator within WIRE_RANGE.
const POWERED:=["radio_post","auto_peel","purifier","peeler"]
const WIRE_RANGE:=14.0
const PER_GENERATOR:=4
var live:Dictionary={}      # machine -> the generator wired to it
var wires:Node3D
var _wired:=""

## Working structures: powered machines count only while wired to a generator.
func count(id:String) -> int:
	if id in POWERED: return structures.get(id,[]).filter(func(n): return live.has(n)).size()
	return structures.get(id,[]).size()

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
			for gen in gens:
				var d:float=gen.global_position.distance_to(m.global_position)
				if d<=WIRE_RANGE and int(used.get(gen,0))<PER_GENERATOR and (best==null or d<best.global_position.distance_to(m.global_position)): best=gen
			m.set_meta("powered",best!=null)
			if best:
				live[m]=best
				used[best]=int(used.get(best,0))+1
	var sig:=str(live.keys().map(func(n): return n.get_instance_id()))+str(live.values().map(func(n): return n.get_instance_id()))
	if sig!=_wired or wires==null or not is_instance_valid(wires):
		_wired=sig
		draw_wires()

## "" if a powered machine placed at `at` would reach a generator with a free socket.
func wire_problem(at:Vector3) -> String:
	var gens:Array=structures.get("generator",[])
	if gens.is_empty(): return "Needs power: build a generator first (B → Utilities)"
	var near:=false
	for gen in gens:
		if gen.global_position.distance_to(at)>WIRE_RANGE: continue
		near=true
		if live.values().count(gen)<PER_GENERATOR: return ""
	return "That generator already powers %d machines"%PER_GENERATOR if near else "Too far from a generator: the wire reaches %d m"%int(WIRE_RANGE)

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
	c.productivity=t.productivity_for(happy()-n)
	var food:int=4+(3 if c.get("bread_day",0)==t.day else 0)+6*t.perk("fish")+(4+e)*count("coop")+(6+e)*count("dairy")+(8+e)*count("butcher")+(2+e)*peelers_fed()
	var water:int=6+(6+e)*(count("well_house")+count("water_pump"))+(12+e)*count("purifier")
	var defense:=Stats.defense(g.main.build_grid,t)
	return [
		["Citizens",n,0,"%d employed   /   %d available"%[t.hired().size(),n-t.hired().size()]],
		["Food",food,n,"Chicken coop +%d   •   Another coop $30 + 4 wood, +%d   •   Dairy cow $40 + 6 wood, +%d   •   Banana peeler +%d"%[4+e,4+e,6+e,2+e]],
		["Water",water,n,"Well +%d   •   Pump +%d   •   Purifier +%d"%[6+e,6+e,12+e]],
		["Defense",defense,n,"Guards +1 to +5 by level   •   Tower +%d / staffed +%d   •   Peel +%d / staffed +%d   •   Auto +%d"%[3+e,5+e,4+e,6+e,10+e]],
		["Happiness",happy(),n,"+%d%% productivity • Church +8 • Park +%d • Soccer field +%d"%[t.productivity(),5+e,10+e]],
		["Beds",2*(VL.HUTS.size()-int(c.get("burned_huts",0)))+homes().size()+e*built("cottage"),n,"%d per cottage"%(2+e)]]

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

## One point a citizen is enough. The church gives 8; parks and soccer fields add more.
func happy() -> int:
	return 8+5*t.perk("festival")+count("park")*(3+extra())+count("pitch")*(7+extra())+(4 if int(t.civic.get("bonus_until",0))>=t.day else 0)-(4 if t.owed>0 else 0)

func shortages() -> Array:
	return levels().filter(func(row):return row[1]<row[2]).map(func(row):return row[0])

func now() -> float:
	return t.day*1440.+t.minute

func allocate() -> void:
	var slots:Array=homes()
	if extra()>0:   # a third person fits in each cottage
		for cottage in structures.get("cottage",[]): slots.append(cottage.global_position)
	slots.sort_custom(func(a,b):return a.distance_to(VL.at(VL.LOT))<b.distance_to(VL.at(VL.LOT)))
	var i:=0
	for p in t.people:
		if p.arrives>t.day or p.has("away"): continue
		var lost=int(c.get("burned_huts",0))
		var beds=2*(VL.HUTS.size()-lost)
		if i<beds: p.home=VL.HUTS[lost+i/2]+Vector2(3.2,0)
		elif i-beds<slots.size():
			var at:Vector3=slots[i-beds]
			p.home=Vector2(at.x,at.z)-VL.RL.CENTER
		else: p.home=VL.PLAZA
		i+=1

## People start counting what they haven't got once the grove is replanted, well before the first export.
func watching() -> bool:
	if c.get("briefed",false): return true
	return g.main.story.has("raid_1") and g.quests.current()!="chencho"

func check_needs() -> void:
	if not watching(): return
	if shortages().is_empty():
		c.erase("leave_by")
		return
	if not c.has("leave_by"):
		c.leave_by=now()+2880.
		if not c.get("needs_told",false):
			c.needs_told=true
			c.needs_card=true
		g.main.hud.toast("Shortage!   L → Settlement   •   Two days to fix it")
	if now()<float(c.leave_by): return
	var residents:Array=t.present()
	var reason:=", ".join(shortages())
	residents.reverse()
	for p in residents:
		if p.state in ["driving","bonked"] or not p.carrying.is_empty() or p.get("special",false): continue
		if not c.get("briefed",false) and p.id in ["chencho","nico","nena"]: continue   # the lessons need them
		t.dismiss(p.id,true)
		p.arrives=999999
		p.task={}
		allocate()
		g.world.sync()
		c.leave_by=now()+2880.
		g.main.story.say(p.name+" left because of low "+reason+". Check Settlement.",8.)
		return

func staff() -> Array:
	return t.with_job("recruiter").filter(func(p):return p.state!="bonked").slice(0,count("radio_post"))

## Game minutes until the radio brings the next settler, or -1 when nobody is broadcasting.
func minutes_to_settler() -> float:
	if rate()<=0 or int(c.get("newcomers",0))>=Names.size(): return -1.
	return maxf(0.,(4320.-float(c.get("broadcast",0)))/rate())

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
		rows.append({"say":"Next settler in about %s   •   one every %d hours"%[("%d h %02d min"%[int(hours),int(left)%60]) if hours>=1. else "%d min"%int(left),roundi(72./rate())]})
	rows.append({"say":"Settlers come every 72 hours, 4 hours sooner for every level of every recruiter. One recruiter per tower.","color":Paper.PENCIL})
	rows.append_array(caller_rows())
	rows.append({"band":"Residents   •   recruiter level"})
	for p in t.present():
		if not p.hired: continue
		var on:bool=p.job=="recruiter"
		var lv:int=t.level(p,"recruiter")
		var full:bool=not on and t.with_job("recruiter").size()>=count("radio_post")
		var job_now:String="on the radio" if on else String(p.job)
		rows.append({"row":"%s   •   Recruiter level %d"%[p.name,lv],"note":"Now: %s   •   would bring settlers %d hours sooner"%[job_now,t.radio_hours(p)],
			"buttons":[{"text":"Take off the radio" if on else "Put on the radio","on":on,"off":"Every tower is staffed. Take someone off first." if full else t.lock_reason(p),"do":(t.assign.bind(p.id,"idle") if on else t.assign.bind(p.id,"recruiter"))}]})
	return rows

## Hours between settlers: 72, less four for every level of every recruiter on the air. 0 when it's silent.
const SOONEST:=12
func gap() -> int:
	var hours:=72
	var on_air:=staff()
	if on_air.is_empty(): return 0
	for p in on_air: hours-=t.radio_hours(p)
	return maxi(SOONEST,hours-8*t.specialist("Recruiter"))

## How fast `broadcast` fills up to 4320, the minutes in three days.
func rate() -> float:
	return 72.*(1.+t.productivity()*.01)/gap() if gap()>0 else 0.

func arrival() -> String:
	var i:=int(c.get("newcomers",0))
	return Names[i] if i<Names.size() and float(c.get("broadcast",0))>=4320. else ""

## Who's waiting to be welcomed: their best job and their level in it, 1 to 5.
func caller() -> Dictionary:
	if not c.has("caller"): c.caller={"talent":["farmer","shipper","guard","logger","miner","botanist","recruiter"].pick_random(),"level":randi_range(1,5)}
	return c.caller

## Top of the Hiring page while someone from the radio waits. The next one only sets out once they're in.
func caller_rows() -> Array:
	if arrival()=="": return []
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
	if rate()>0 and arrival()=="" and int(c.get("newcomers",0))<Names.size() and minutes>0 and not t.alarm:
		c.broadcast=float(c.get("broadcast",0))+minutes*rate()
		if arrival()!="":
			g.main.story.say("%s arrived: %s, level %d! Welcome them in L → Hiring."%[arrival(),t.JOB_NAMES[caller().talent],caller().level],8.)
	if cooldown<=0 and g.world.raid.active:
		for id in ["auto_peel"]:   # the hand-fired one is peel_turrets.gd
			for node in structures.get(id,[]):
				if id=="auto_peel" and not live.has(node): continue   # no power, no shots
				for s in g.world.raid.soldiers:
					if not is_instance_valid(s.who) or not s.who.is_alive() or node.global_position.distance_to(s.who.global_position)>17: continue
					if int(c.get("turret_stock",0))<=0:
						if not t.fire_crate("turret"): break
						c.turret_stock=10
					c.turret_stock-=1
					s.who.take_damage(14.,s.who.aim_point(),Vector3.UP,{"defender":true,"source":node,"head":false})
					break
		cooldown=1.8
