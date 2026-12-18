extends Node
const Paper = preload("res://scripts/ui/paper.gd")
const VL=preload("res://scripts/world/village_layout.gd")
const Road=preload("res://scripts/world/north_road.gd")
const Stats=preload("res://scripts/core/settlement_stats.gd")
const Names=["Inés Caldera","Paloma Quiñones","Sol Ortega","Raúl Costa","Maya Vega","Tomé Lara","Iris Montoya","Rosa Vidal","Julián Soto","Lila Ramos","Marco Cano","Elena Cruz"]
const Skills={"Builder":"Unlock dairies and manual turrets, then utilities and soccer fields. Rank 3 unlocks auto turrets.","Negotiation":"Earn $1 more per crate on new contracts per rank.","Recruiting":"Add 3 points per rank to active specialist bids.","Strength":"Reduce incoming damage by 8% per rank.","Gunsmith":"Improve banana burst damage by 15% per rank. Higher ranks will open black-market guns."}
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
		g.main.hud.toast("Level up!   L → Skills   •   Choose a perk")
		c.level_prompt=true   # the skill card opens at the next quiet moment (not mid-raid)

## Shown after a level up: spend the new point now, or later in L → Skills.
func level_card() -> Dictionary:
	var lv:int=progress().level
	return {"title":"Level %d"%lv,"who":"%d skill point%s to spend"%[points(),"" if points()==1 else "s"],
		"items":[{"custom":g.skill_tree}],"close":"Later"}

func badge_text() -> String:
	var p=progress()
	var bonus="   +%s"%str(recent).trim_suffix(".0") if Time.get_ticks_msec()<until else ""
	if g.player.tired: bonus+="\n"+("Exhausted" if g.player.exhausted else "Tired")
	var cd:String=g.main.day.countdown()
	if cd!="": bonus+="\n"+cd
	return "Lv %d   •   %s / %d XP%s"%[p.level,str(p.xp).trim_suffix(".0"),p.goal,bonus]

func _process(_delta:float) -> void:
	if not g or not g.main.exploring: return
	# Headless test runs skip the pop-up; the toast and L → Skills still work there.
	if c.get("level_prompt",false) and points()>0 and DisplayServer.get_name()!="headless" and not g.main.story.card.is_open and not g.main.town_world.raid.active and not g.main.management.active and not g.main.day.imminent():
		c.erase("level_prompt")
		g.main.day.stop_waiting()
		g.main.story.card.open(level_card)
	var words=badge_text()
	if words!=badge.text:
		badge.text=words
		badge.add_theme_color_override("font_color",Color("ff7469") if g.main.day.countdown()!="" and g.main.day.garrison_day()==g.main.day.clock.day else Color("97ffa3") if "+" in words else Color("ffda65"))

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

func scan() -> void:
	structures.clear()
	for obj in g.main.build_grid.furniture.values():
		if Road.north(obj.global_position): continue
		var id:String=obj.def.base_id
		if not structures.has(id): structures[id]=[]
		structures[id].append(obj)
	c.shops={}
	c.owner_level=progress().level
	for id in t.Shops.LIST:
		if not structures.has(id): continue
		var pt=structures[id][0].global_position
		var local=Vector2(pt.x,pt.z)-VL.RL.CENTER
		c.shops[id]=[local.x,local.y]
	wire_up()
	c.radios=count("radio_post")
	c.amenities=count("park")*5+count("pitch")*10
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

func homes() -> Array:
	return g.main.build_grid.homes.filter(func(at):return not Road.north(at))

func levels() -> Array:
	var n:int=t.present().size()
	var food:int=4+4*count("coop")+6*count("dairy")+8*count("butcher")+2*peelers_fed()
	var water:int=6+6*(count("well_house")+count("water_pump"))+12*count("purifier")
	var defense:=Stats.defense(g.main.build_grid,t)
	return [
		["Citizens",n,0,"%d employed   /   %d available"%[t.hired().size(),n-t.hired().size()]],
		["Food",food,n,"Chicken coop +4   •   Another coop $30, +4   •   Dairy cow $40, +6   •   Banana peeler +2"],
		["Water",water,n,"Well +6   •   Pump +6   •   Purifier +12"],
		["Defense",defense,n,"Guards + their level   •   Guard tower +3   •   Turrets +5 / +10"],
		["Happiness",happy(),n,"Church +8   •   Park +5   •   Soccer field +10"],
		["Beds",2*(VL.HUTS.size()-int(c.get("burned_huts",0)))+homes().size(),n,"2 per cottage"]]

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
	return 8+count("park")*5+count("pitch")*10+(4 if int(t.civic.get("bonus_until",0))>=t.day else 0)-(4 if t.owed>0 else 0)

func shortages() -> Array:
	return levels().filter(func(row):return row[1]<row[2]).map(func(row):return row[0])

func now() -> float:
	return t.day*1440.+t.minute

func allocate() -> void:
	var slots:Array=homes()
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

func check_needs() -> void:
	if not c.get("briefed",false): return
	if shortages().is_empty():
		c.erase("leave_by")
		return
	if not c.has("leave_by"):
		c.leave_by=now()+2880.
		g.main.hud.toast("Shortage!   L → Settlement   •   Two days to fix it")
	if now()<float(c.leave_by): return
	var residents:Array=t.present()
	var reason:=", ".join(shortages())
	residents.reverse()
	for p in residents:
		if p.state in ["driving","bonked"] or not p.carrying.is_empty() or p.get("special",false): continue
		t.dismiss(p.id)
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
	return maxf(0.,(4320.-float(c.get("broadcast",0)))/float(rate()))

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
	if int(c.get("newcomers",0))>=Names.size(): rows.append({"say":"Nobody else is listening. Everyone who could come has come."})
	elif left<0.: rows.append({"say":"Silent. Assign a resident below to start broadcasting.","color":Paper.LABEL_RED})
	else:
		var hours:=left/60.
		rows.append({"say":"Next settler in about %s   •   %d broadcast point%s a minute"%[("%d h %02d min"%[int(hours),int(left)%60]) if hours>=1. else "%d min"%int(left),rate(),"" if rate()==1 else "s"]})
	rows.append({"say":"A level 1 recruiter brings someone in 3 days, level 2 in 1½ days, level 3+ in 1 day. One recruiter per tower.","color":Paper.PENCIL})
	rows.append({"band":"Residents   •   recruiter level"})
	for p in t.present():
		if not p.hired: continue
		var on:bool=p.job=="recruiter"
		var lv:int=t.level(p,"recruiter")
		var full:bool=not on and t.with_job("recruiter").size()>=count("radio_post")
		var job_now:String="on the radio" if on else String(p.job)
		rows.append({"row":"%s   •   Recruiter level %d"%[p.name,lv],"note":"Now: %s   •   would add %d point%s"%[job_now,t.radio_points(p),"" if t.radio_points(p)==1 else "s"],
			"buttons":[{"text":"Take off the radio" if on else "Put on the radio","on":on,"off":"Every tower is staffed. Take someone off first." if full else "","do":(t.assign.bind(p.id,"idle") if on else t.assign.bind(p.id,"recruiter"))}]})
	return rows

func rate() -> int:
	var power:=0
	for p in staff(): power+=t.radio_points(p)
	return mini(3,power+(t.specialist("Recruiter") if power>0 else 0))

func arrival() -> String:
	var i:=int(c.get("newcomers",0))
	return Names[i] if i<Names.size() and float(c.get("broadcast",0))>=4320. else ""

func welcome(north:bool) -> void:
	var who:=arrival()
	if who=="": return
	var co=g.main.company
	if north:
		if not co.s.signed or co.front.occupied: return
		co.add_arrival(who)
	else:
		var p:Dictionary=t.add_resident(who,VL.PLAZA)
		g.world.spawn_worker(p)
		allocate()
		g.world.sync()
	c.newcomers=int(c.get("newcomers",0))+1
	c.broadcast=0.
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
	if not c.get("briefed",false): return
	check_needs()
	if rate()>0 and arrival()=="" and int(c.get("newcomers",0))<Names.size() and minutes>0 and not t.alarm:
		c.broadcast=float(c.get("broadcast",0))+minutes*rate()
		if arrival()!="":
			for p in staff(): t.practice(p)
			g.main.story.say(arrival()+" arrived! L → Recruiting to choose a permanent home.",8.)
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
					s.who.take_damage(14.,s.who.aim_point(),Vector3.UP,{"source":node,"head":false})
					break
		cooldown=1.8
