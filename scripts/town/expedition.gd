extends Node3D
const VL=preload("res://scripts/world/village_layout.gd")
const Art=preload("res://scripts/town/town_art.gd")
var m
var t
var c:Dictionary:
	get:return t.civic
var camps:Array:
	get:
		if not c.has("camps"): c.camps=[]   # a getter default would be a throwaway copy, losing new camps
		return c.camps
const Road=preload("res://scripts/world/north_road.gd")
const Detail=preload("res://scripts/town/trail_art.gd")
var trail
var bases={}
var troops={}
var escorts={}
var scouts={}
var delay=0.
var loaded={}
var rng=RandomNumberGenerator.new()

func setup(game):
	m=game
	t=m.town_world.town
	t.happened.connect(shop_event)
	m.day.morning.connect(morning)
	m.day.clock.advanced.connect(clock_tick)

func reset():
	for group in troops.values():
		for a in group:
			if is_instance_valid(a): m.director.despawn(a)
	if is_instance_valid(trail): trail.cleanup()
	for n in get_children(): n.queue_free()
	bases.clear()
	troops.clear()
	escorts.clear()
	scouts.clear()
	loaded=c
	trail=preload("res://scripts/town/trail_events.gd").new()
	add_child(trail)
	trail.setup(self)
	if not c.has("camps"):
		c.camps=[]
		c.camp_target=28
		for i in c.camp_target: add_camp(false,"Army" if i in [0,4,8,12,16,20,24,27] else "Bandits")
	for kind in ["Bandits","Army"]:
		if not c.has(kind+"_cleared"):
			c[kind+"_cleared"]=camps.filter(func(b):return b.clear and b.kind==kind).size()
	for i in camps.size():
		# A saved camp may predate the ports. Move only the tent coordinates
		# so references from active requests and remaining troops survive.
		var b=camps[i]
		if b.kind!="Palace" and m.world.terrain.Sites.reserved(at(b),15.):
			if add_camp(false,b.kind)>=0:
				var replacement=camps.pop_back()
				b.x=replacement.x
				b.z=replacement.z
		build(i)
	for i in VL.HUTS.size():
		var hut=m.company.scene.village.get_node_or_null("Hut%d"%i)
		if hut:
			hut.visible=i>=int(c.get("burned_huts",0))
			for n in hut.get_children():
				if n is StaticBody3D: n.collision_layer=1 if hut.visible else 0

func at(b): return Vector2(b.x,b.z)

func obstructed(p:Vector2,clearance:float) -> bool:
	return m.world.terrain.obstructed(p,clearance)

# Divide the playable inland area at its midpoint. The southern ocean extends
# well beyond the last usable clearing, so the map bounds aren't symmetrical.
static func camp_region(p:Vector2)->int:
	return int(p.x>0.)+2*int(p.y> -810.)

func _camp_site(hidden:bool,kind:String)->Vector2:
	var cam=get_viewport().get_camera_3d()
	var land=m.world.terrain
	var league=m.company.competition
	var flags=land.Sites.ORIGINS.duplicate()
	for k in league.VILLAGES.size()+league.POSTS.size():flags.append(league.place(k))
	var best=Vector2.INF
	var score=0.
	var samples=0
	# Prefer clearings with fewer camps of this faction. If a district runs
	# out of safe sites, keep the other districts available as a fallback.
	var counts=[0,0,0,0]
	for b in camps:
		if b.kind==kind:counts[camp_region(at(b))]+=1
	var least=counts.min()
	var sites=[]
	for site in land.glades:
		if counts[camp_region(site)]==least:sites.append(site)
	sites.shuffle()
	var regions=range(4).filter(func(i):return counts[i]==least)
	for attempt in 1500:
		var prepared=attempt<sites.size()
		if attempt==sites.size() and best.is_finite():break
		var p:Vector2
		if prepared:p=sites[attempt]
		else:
			# Mountain districts have fewer prepared glades. Search for natural
			# clearings there before falling back to the entire island.
			var region=regions[rng.randi_range(0,regions.size()-1)] if attempt<1200 else rng.randi_range(0,3)
			p=Vector2(rng.randf_range(0,1110) if region%2 else rng.randf_range(-1110,0),
				rng.randf_range(-810,145) if region>=2 else rng.randf_range(-1800,-810))
		# Sample several clearings so adjacent tents don't monopolize a valley.
		var gap:=350.
		for b in camps:gap=minf(gap,at(b).distance_to(p))
		if gap<175.:continue
		if flags.any(func(pos):return p.distance_squared_to(pos)<100.*100.):continue
		if land.sensitive(p,85.) or land.Sites.reserved(p,29.):continue
		if p.distance_to(VL.RL.CENTER)<175 or p.distance_to(Vector2(142,62))<95:continue
		if c.trails.any(func(q):return at(q).distance_to(p)<38): continue
		if minf(Road.paths(p),Road.track(p))<12 or land.near_water(p.x,p.y,12.) or land.water_depth(p.x,p.y)>.05:continue
		var blocked=false
		var pt=m.company.scene.point(p)
		if not prepared:
			for offset in [Vector2(6,3),Vector2(-6,3),Vector2(0,-8)]:
				if absf(pt.y-m.company.scene.point(p+offset).y)>1.: blocked=true
			if blocked: continue
		if obstructed(p,2.) or obstructed(p+Vector2(-4,0),2.2) or obstructed(p+Vector2(4,0),2.2) or obstructed(p+Vector2(0,-6),2.2): continue
		if hidden and (pt.distance_to(m.survivor.global_position)<90 or cam and cam.is_position_in_frustum(pt)): continue
		if gap>score:
			score=gap
			best=p
		samples+=1
		if gap>=350. or samples==4:break
	return best

func add_camp(hidden=true,kind=""):
	if kind=="":kind="Bandits" if camps.size()%2 else "Army"
	var p=_camp_site(hidden,kind)
	if not p.is_finite():return -1
	var index=camps.size()
	camps.append({"x":p.x,"z":p.y,"clear":false,"seen":false,"kind":kind,"left":rng.randi_range(4,6)+int(t.day/3)})
	var b=camps.back()
	if b.kind=="Bandits": b.left=[4,6,10][camps.filter(func(row):return row.kind=="Bandits").size()%3]
	if hidden: build(index)
	return index

func close_gate():
	var i=camps.find_custom(func(b):return b.kind=="Palace")
	if i<0: return
	for a in troops.get(i,[]):
		if is_instance_valid(a): m.director.despawn(a)
	troops.erase(i)
	camps[i].clear=true
	camps[i].left=0
	bases[i].queue_free()
	build(i)

func open_gate():
	var gate=Road.branch(0,Road.FORKS.min())+Vector2(0,-11)
	var i=camps.find_custom(func(b):return b.kind=="Palace")
	if i<0:
		i=camps.size()
		camps.append({})
	else:
		for a in troops.get(i,[]):
			if is_instance_valid(a): m.director.despawn(a)
		troops.erase(i)
		bases[i].queue_free()
	camps[i]={"kind":"Palace","x":gate.x,"z":gate.y,"seen":true,"left":16,"size":3,"clear":false,"loot":"empty","searched":true}
	build(i)
	c.waypoint=[gate.x,gate.y]

func build(i):
	var b=camps[i]
	var n=Node3D.new()
	add_child(n)
	bases[i]=n
	n.position=m.company.scene.point(at(b))
	n.visible=n.position.distance_to(m.survivor.global_position)<250.
	if not b.has("size"): b.size=clampi(int(b.left)/3,1,3)
	if b.clear and not b.has("cleared_on"): b.cleared_on=t.day
	if not b.has("loot"):
		var roll=rng.randf()
		b.loot="civilian" if roll<.2 else ("crate" if roll<.48 else "cash")
		b.hidden_cash=rng.randi_range(5,15)
		b.searched=false
	if b.kind=="Palace":
		for side in [-1,1]:
			var x=side*6
			Art._box(n,Vector3(8,5,4),"efd8aa",Vector3(x,2.4,-5))
			Art._box(n,Vector3(8.5,.45,4.5),"b94830",Vector3(x,5,-5))
			for dx in [-3,-1,1,3]:
				Art._box(n,Vector3(.9,1.9,.2),"34403e",Vector3(x+dx,3,-2.95))
				Art._box(n,Vector3(.38,5,.45),"fff2cb",Vector3(x+dx-.8,2.5,-2.7))
		Art._box(n,Vector3(5,1.4,4),"eaca74",Vector3(0,4.6,-5))
		m.company.scene.words(n,"PRESIDENTIAL GATE",7.,110.)
	var color="b83732" if b.kind in ["Army","Palace"] else ["34736d","bd6c32","446185"][i%3]
	for j in int(b.size):
		var x=[-4.,4.,0.][j]
		var tent=Node3D.new()
		n.add_child(tent)
		tent.global_position=m.company.scene.point(at(b)+Vector2(x,-6 if j==2 else 0))
		Detail.tent(tent,color)
		if j==0 and b.clear and not b.searched:
			var cargo=Node3D.new()
			tent.add_child(cargo)
			cargo.position=Vector3(0,.15,1.3)
			Detail.planks(Art._box(cargo,Vector3(.92,.54,.62),"754a29",Vector3.UP*.27))
			for strap in [-.31,.31]:
				Art._box(cargo,Vector3(.055,.57,.65),"e6b04b",Vector3(strap,.27,0))
			m.company.scene.words(tent,"Invite" if b.loot=="civilian" else "Search",2.95,23.).modulate=Color("a2ffd1")
			if b.loot=="civilian":
				cargo.hide()
				var npc=preload("res://scripts/town/bystander.gd").new()
				tent.add_child(npc)
				npc.setup("Prisoner","villager_b","fab553",Vector3(0,.15,1.),0.,m.survivor)
	var hearth=Node3D.new()
	n.add_child(hearth)
	hearth.global_position=m.company.scene.point(at(b)+Vector2(0,3.5))
	Detail.fire(hearth,not b.clear)
	var barrels=Node3D.new()
	n.add_child(barrels)
	barrels.global_position=m.company.scene.point(at(b)+Vector2(1.,-1.6))
	Detail.gear(barrels,b.kind=="Army")
	Art._tube(n,.1,.07,5,"53301b",Vector3.UP*2.5)
	Detail.canvas(Art._box(n,Vector3(1.7,1,.045),color,Vector3(.85,2.4 if b.clear else 4.5,0)),"799797" if b.clear else color,true)
	for part in n.get_children():
		if part is MeshInstance3D: part.visibility_range_end=135.
		elif part is Node3D:
			for detail in part.get_children():
				if detail is MeshInstance3D and detail.visibility_range_end==0.: detail.visibility_range_end=100.
	m.company.scene.words(n,b.kind+"   •   Camp "+str(i+1)+("   •   "+("Cleared" if b.searched else "Search tent") if b.clear else ""),5.7,62.)

func morning(day):
	if not c.has("camps"): return
	if is_instance_valid(trail): trail.new_day(day)
	var active=camps.filter(func(b):return not b.clear)
	var baseline:=int(c.get("camp_target",12))
	if day%2==1 and active.size()<baseline-2 and camps.size()<baseline+4: add_camp()
	if not active.any(func(b):return b.kind=="Army"):
		for depot in camps:
			if depot.kind=="Army" and depot.clear and day-depot.get("cleared_on",0)>=5:
				if not depot.searched and depot.loot=="civilian": continue
				if bases[camps.find(depot)].position.distance_to(m.survivor.global_position)<95: continue
				if c.trails.any(func(q):return q.stage==1 and q.get("camp",-1)==camps.find(depot)): continue
				if m.company.competition.s.villages.any(func(v):return v.owner==-1 and v.get("tasks",[]).any(func(q):return not q.done and q.get("camp",-1)==camps.find(depot))): continue
				depot.clear=false
				depot.erase("remaining")
				depot.erase("loot")
				depot.left=8
				depot.erase("scaled")
				bases[camps.find(depot)].queue_free()
				build(camps.find(depot))
				break
	for i in camps.size():
		var b=camps[i]
		if not b.clear or b.kind!="Bandits" or day<int(b.get("cleared_on",day))+5: continue
		if not b.searched and b.loot=="civilian": continue
		if c.trails.any(func(q):return q.stage==1 and q.get("camp",-1)==i): continue
		var league=m.company.competition
		if league.active and league.s.villages.any(func(v):return v.owner==-1 and v.get("tasks",[]).any(func(q):return not q.done and q.get("camp",-1)==i)): continue
		var near_partner=league.active and league.s.villages.any(func(v):return v.owner==0 and league.place(3+league.s.villages.find(v)).distance_to(at(b))<120)
		if bases[i].position.distance_to(m.survivor.global_position)<95 or rng.randf()>(.08 if near_partner else .32): continue
		b.clear=false
		b.left=int(b.size)*3+1
		b.erase("lead")
		b.erase("loot")
		b.erase("remaining")
		bases[i].queue_free()
		build(i)
	if day%3==2 and t.count("store") and active.any(func(b):return b.kind=="Bandits"):
		t._move(t.crates_at("store")[0],"stolen")
		m.company.competition.print_news("Bandits took a crate from storage overnight.",true)

var organizer
func union_check():
	if c.get("union","") in ["training","dividends"] or not m.exploring: return
	if c.get("union","")=="":
		if t.present().size()<25: return
		c.union="arriving"
		c.union_due=t.trade.now()+5.
		m.story.wire.notice("ORGANIZER ARRIVING","The dockworkers’ union is coming by boat. Workers want a share of export sales.")
	if c.union in ["arriving","pending"]:
		if not is_instance_valid(organizer):
			organizer=Node3D.new()
			add_child(organizer)
			var berth=VL.RL.to_world(Vector2(5.4,124))
			var point=Vector3(berth.x,VL.RL.SEA,berth.y)
			organizer.rotation.y=PI*.5
			organizer.position=point+Vector3(18,0,0) if c.union=="arriving" else point
			Detail.planks(Art._box(organizer,Vector3(1.8,.42,4.4),"906238",Vector3.ZERO))
			for x in [-1.,1.]: Detail.planks(Art._box(organizer,Vector3(.14,.55,4.4),"906238",Vector3(.86*x,.32,0)))
			var rep=preload("res://scripts/town/bystander.gd").new()
			organizer.add_child(rep)
			rep.setup("Union organizer","villager_b","ac3932",Vector3.UP*.23,PI,m.survivor)
			organizer.create_tween().tween_property(organizer,"position",point,4.)
		if t.trade.now()<c.union_due: return
		c.union="pending"
	if m.story.card.is_open or m.town_world.raid.active or m.story.sleeping or m.survivor.dead: return
	if t.trade.now()<c.get("union_prompt_after",0): return
	c.union_prompt_after=t.trade.now()+60
	m.story.card.open(func():return {"title":"The workers organize","who":"PLATANERA   /   25 CITIZENS",
		"text":"Our labor fills every hold. Will you give the workforce a share of each completed contract?",
		"items":[{"text":"Accept   •   Permanent 3% worker dividend","note":"One collective share of gross contract income, paid when the buyer pays.","do":union_choice.bind(true)},
		{"text":"Refuse   •   Workers lose two levels","note":"Minimum level 1. Recover one level per five working paydays.","do":union_choice.bind(false)}],"close":"Remind me in an hour"})

func union_choice(accept):
	if c.get("union","")!="pending": return
	c.union="dividends" if accept else "training"
	if not accept:
		c.recovery={}
		for p in t.hired(): c.recovery[p.id]=10
		t._assign_dirty=true
	if is_instance_valid(organizer): organizer.queue_free()
	m.story.card.close()
	m.story.wire.notice("UNION VOTE","Workers receive 3% of future contracts." if accept else "Workers lost two levels. See Tasks in progress for recovery.")

func at_home() -> bool:
	var at=m.survivor.global_position
	var local=Vector2(at.x,at.z)-VL.RL.CENTER
	# The pier and the road to it extend beyond the construction boundary.
	return VL.RL.in_claim(at.x,at.z,-.5) or (absf(local.x-VL.DOCK.x)<26 and local.y>=65 and local.y<=VL.DOCK.y+25)

func dispatch_pack():
	if not m.company.s.horse or c.has("pack_eta"): return
	if m.town_world.carried>0 and t.count("pack")<2:
		t._move(t.crate(m.town_world.carried),"pack")
		m.town_world.carried=0
	if not t.count("pack"): return
	if m.company.riding: m.company.mount(false)
	for crate in t.crates_at("pack"): t._move(crate,"donkey")
	c.pack_eta=t.trade.now()+60.
	m.hud.toast("Canela is taking the crates home • 1 h. Collect her back in town.")

func away_events(home):
	if c.has("pack_eta"):
		if t.trade.now()>=c.pack_eta and t.count("donkey"):
			for crate in t.crates_at("donkey"):
				t._move(crate,"spoiled" if t.trade.rotten(crate) else "store",VL.STOREHOUSE)
			m.story.wire.notice("CANELA ARRIVED","Crates delivered. Any overflow is beside the warehouse.")
		if (home or t.learned(17)) and t.trade.now()>=c.pack_eta: c.erase("pack_eta")
	if c.get("bay","race")!="race" or home or m.town_world.raid.active or t.day<3 or t.day%2==0 or c.get("theft_day",0)==t.day: return
	c.theft_day=t.day
	var route="road" if t.day==3 or rng.randf()<.5 else "dock"
	var guards=t.home_guards().filter(func(p):return p.bonked<=0 and t.gun_of(p)!="" and ("road" if p.post!=-1 else p.get("watch","road"))==route)
	var stopped=0
	var stolen=0
	var crates=t.crates_at("store")+t.crates_at("ship")
	crates=crates.filter(func(x):return not t.trade.rotten(x))
	var spot=VL.DOCK if route=="dock" else VL.PLAZA+Vector2(0,-18)
	for i in t.day+1:
		var down=false
		for guard in guards:
			if rng.randf()<t.guard_accuracy(guard):
				down=true
				break
		if down:
			stopped+=1
			m.campaign.drop(spot+Vector2.from_angle(i*2.4)*(1.+i%4))
		elif not crates.is_empty():
			t._move(crates.pop_back(),"stolen")
			stolen+=1
	if stopped and m.company.competition.active:
		m.company.competition.raid_event({"sent":t.day+1,"knocked_out":stopped,"guard_kos":stopped})
	m.story.wire.notice("CRATE RAID   /   "+route.to_upper(),"%d soldiers • %d stopped • %d crates stolen. "%[t.day+1,stopped,stolen]+("No armed guard posted." if guards.is_empty() else "Check the approach for loot." if stopped else "The thieves slipped past."))

func clock_tick():
	union_check()
	if m.exploring and not m.survivor.dead:
		away_events(at_home())
	if m.day.prologue() or not m.exploring or m.day.clock.day!=m.day.FIRST_GARRISON-1 or m.day.clock.minute<360 or c.get("envoy",false): return
	c.envoy=true
	c.intel=maxi(2,int(c.get("intel",0)))   # even if you never found their orders, now you know
	var n=preload("res://scripts/town/bystander.gd").new()
	add_child(n)
	n.setup("","envoy","717656",m.town_world._on_ground(VL.PLAZA+Vector2(0,-18)),0.,m.survivor)
	Art._tube(n,.04,.04,3,"673b22",Vector3(.4,1.5,0))
	Art._box(n,Vector3(1.35,.82,.06),"ffffff",Vector3(1.05,2.55,0))
	m.company.scene.words(n,"ARMY ENVOY   •   TRUCE",3.5,60.)
	var tw=n.create_tween()
	var start=n.position
	tw.tween_property(n,"position",m.town_world._on_ground(VL.PLAZA),6.)
	tw.tween_callback(func():m.story.say("GENERAL BOMBARDÓN   •   Surrender your harvest or face 24 soldiers tomorrow at 11 pm!",9.))
	tw.tween_interval(8)
	tw.tween_property(n,"position",start,6.)
	tw.tween_callback(n.queue_free)

func boat(point):
	var n=Node3D.new()
	add_child(n)
	n.position=point+Vector3(0,-.6,22)
	Art._box(n,Vector3(2,.45,5),"914825",Vector3.ZERO)
	for x in [-1,1]: Art._box(n,Vector3(.15,.5,5),"c18143",Vector3(x,.32,0))
	Art._tube(n,.07,.06,3,"432715",Vector3.UP*1.5)
	Art._box(n,Vector3(1.4,.8,.08),"cc4129",Vector3(.7,2.55,0))
	var tw=n.create_tween()
	tw.tween_property(n,"position",point+Vector3(0,-.5,3),3.)
	tw.tween_interval(50)
	tw.tween_callback(n.queue_free)

func move_scouts():
	var league=m.company.competition
	var live=[]
	if league.active:
		for q in league.race.state.get("scouts",[]):
			var point=league.race.scout_point(q)
			if point.distance_to(league.co.here)>75: continue
			var key=int(q.key)
			live.append(key)
			var pos=m.company.scene.point(point)
			if not scouts.has(key):
				var scout=preload("res://scripts/town/bystander.gd").new()
				add_child(scout)
				scout.setup(league.firm(int(q.firm))+" scout","villager_b",["","ab3734","e8a534","40916c"][q.firm],pos,0.,m.survivor)
				scouts[key]=scout
			scouts[key].position=pos
	for k in scouts.keys():
		if not k in live:
			scouts[k].queue_free()
			scouts.erase(k)

func _process(dt):
	if not m.exploring or m.company.competition.mine.inside: return
	if not is_same(c,loaded): reset()
	move_scouts()
	var player=m.survivor.global_position
	for uid in m.company.front.state.held.keys():
		var row=m.company.front.state.held[uid]
		if not row.get("escort",false): continue
		if not escorts.has(uid):
			var body=preload("res://scripts/town/bystander.gd").new()
			add_child(body)
			body.setup(row.name,"villager_a","e6ae55",player+Vector3.RIGHT*2,0.,m.survivor)
			escorts[uid]=body

		var n=escorts[uid]
		if n.position.distance_to(player)>2.:
			n.position=n.position.move_toward(player,dt*7)
			n.position.y=m.world.terrain.ground_height(n.position.x,n.position.z)
		for spot in m.campaign.travel_spots():
			if player.distance_to(spot[1])<14:
				m.company.front.release(uid)
				n.queue_free()
				escorts.erase(uid)
				break
	delay-=dt
	if delay>0: return
	delay=.55
	for i in bases.keys():
		var b=camps[i]
		var p=bases[i].position
		var d=p.distance_to(player)
		bases[i].visible=d<250.
		if d<62 and not b.seen:
			b.seen=true
			m.hud.toast("%s camp %d marked on M"%[b.kind,i+1])
		if b.clear: continue
		if d<48 and not troops.has(i):
			if b.kind=="Army" and not b.has("scaled"):
				b.scaled=true
				b.left+=m.company.competition.race.pressure()*2
			troops[i]=m.director.spawn_squad("assault",int(b.left),p,p,5.)
			for a in troops[i]:
				a.died.connect(down.bind(i))
				m.nights.lantern(a)
		if d>120 and troops.has(i):
			for a in troops[i]:
				if is_instance_valid(a): m.director.despawn(a)
			troops.erase(i)

func down(who,i):
	m.campaign.drop_from(who)
	var b=camps[i]
	if b.clear: return
	m.campaign.community.gain(1.)
	if b.kind in ["Army","Palace"]:
		var league_state=m.company.competition.s
		league_state.kos+=1
		if is_instance_valid(who) and who.get_meta("defender_ko",false): league_state.guard_kos=int(league_state.get("guard_kos",0))+1
	b.left-=1
	if b.left>0: return
	b.clear=true
	b.seen=true
	b.cleared_on=t.day
	c[b.kind+"_cleared"]=int(c.get(b.kind+"_cleared",0))+1
	bases[i].queue_free()
	build(i)
	troops.erase(i)
	var league=m.company.competition
	league.check_requests()
	if b.kind=="Palace":
		if league.active: league.race.action("gate")
		m.story.wire.notice("GATE SECURED","Keep payroll current and deliver a contract by the deadline. Check L → Revolution.")
		return
	if league.active and b.kind=="Army":
		league.race.action("camp")
	var reward=[8,16,30][int(b.size)-1]+i%5
	t.book(reward,"finds","Camp spoils")
	c.watch=int(c.get("watch",0))+1
	c.necklace=int(c.get("necklace",0))+1
	var note="Camp cleared • $%d, watch and necklace • Search the tent"%reward
	if i%3==0 and not m.survivor.weapons.any(func(w):return w.id=="hunting_rifle"):
		m.survivor.give_weapon("hunting_rifle",false)
		note+=" • Banana Repeater"
		m.story.wire.notice("CAMP SPOILS","Banana Repeater recovered from the cleared camp.")
	for row in m.company.front.state.held.values():
		if row.get("camp",-1)==i:
			row.escort=true
			note+=" • Escort "+row.name+" to a travel point"
	m.story.say(note,9.)

const SEARCH_RADIUS:=62.
## The big yellow circles on the maps: somewhere inside each is a camp you've been asked to clear, or
## one holding your people. Centred off to one side, so you still have to look.
func rings() -> Array:
	var wanted:={}
	var league=m.company.competition
	if league.active:
		for v in league.s.villages:
			if v.owner!=-1: continue
			for q in v.get("tasks",[]):
				if q.has("camp") and league.tracking(v,q): wanted[int(q.camp)]=v.name
	for row in m.company.front.state.held.values():
		if row.has("camp") and not row.get("escort",false): wanted[int(row.camp)]="Prisoners"
	var out:=[]
	for i in wanted:
		if i<0 or i>=camps.size() or camps[i].clear: continue
		if camps[i].seen:
			if wanted[i]!="Prisoners": out.append({"at":at(camps[i]),"r":15.,"for":wanted[i]})
			continue
		var turn:=float(absi(hash("ring%d"%i))%628)/100.
		out.append({"at":at(camps[i])+Vector2.from_angle(turn)*36.,"r":SEARCH_RADIUS,"for":wanted[i]})
	for q in c.get("trails",[]):
		if q.stage!=1: continue
		if q.job in [2,7]: out.append({"at":Vector2(q.tx+8,q.tz-7),"r":26.,"for":"Patrol • %d left"%q.left})
		if q.job in [0,6]: out.append({"at":Vector2(q.tx+6,q.tz-8),"r":19.,"for":"Donkey"})
		if trail.escort(q.job): out.append({"at":Vector2(q.tx,q.tz),"r":22.,"for":"Traveler’s village"})
		if q.job==3 and not camps[q.camp].seen: out.append({"at":at(camps[q.camp])+Vector2(20,-18),"r":45.,"for":"Brother"})
	return out+league.quest_rings()

func target(kind):
	var choices=[]
	for i in camps.size():
		if not camps[i].clear and camps[i].kind==kind: choices.append(i)
	if choices.is_empty():
		for j in camps.size():
			if not camps[j].clear and not camps[j].seen and not camps[j].get("marked",false) and not troops.has(j):
				camps[j].kind=kind
				bases[j].queue_free()
				build(j)
				return j
		return add_camp(true,kind)
	return choices.pick_random()

func defeat():
	var i=target("Army")
	if i<0: return
	var burned=0
	for q in t.plants():
		if t.burn_plot(q.i): burned+=1
		if burned==2: break
	var homes=m.campaign.community.structures.get("cottage",[])
	if homes.size(): m.build_mode.destroy_piece(homes[0])
	else: c.burned_huts=mini(VL.HUTS.size(),int(c.get("burned_huts",0))+1)
	var people=t.present().filter(func(p):return p.state!="driving")
	people.shuffle()
	for p in people.slice(0,mini(clampi(people.size()-1,0,2),m.town_world.raid.can_take())):
		m.company.front.hold("port",p)
		m.company.front.state.held[p.id].camp=i
	m.company.front.exchange.visible=m.company.front.has_exchange()
	m.campaign.community.allocate()
	m.company.front.log_event("Garrison razed homes and trees. Search the yellow zone on M.")
	loaded={}

func shop_event(kind,info):
	if kind=="collector":
		m.hud.toast("Rum inspection • $5 fine or a barrel seized")
	if kind!="customer" or m.story.sleeping: return
	var shops=m.campaign.community.structures.get(info.shop,[])
	if shops.is_empty() or not is_instance_valid(shops[0]): return
	var end=shops[0].global_position+Vector3.BACK*1.8
	var start=Vector3(0,end.y,end.z+12)
	var guest=preload("res://scripts/town/bystander.gd").new()
	add_child(guest)
	guest.setup(info.product,["villager_a","villager_b","villager_c"].pick_random(),"ffd153",start,PI,m.survivor)
	var tw=guest.create_tween()
	tw.tween_property(guest,"position",end,5.)
	tw.tween_interval(2.)
	tw.tween_property(guest,"position",start,5.)
	tw.tween_callback(guest.queue_free)

func guard_option(p):
	if t.traveling(p):
		return {"text":"Return to village defense","do":toggle_guard.bind(p)}
	var current=t.person(c.get("companion",""))
	var why=""
	if not t.learned(18):why="Learn The Buddy System in Explorer"
	elif not current.is_empty() and t.traveling(current): why=current.name+" is already with you"
	elif t.gun_of(p)=="": why="Issue a gun first"
	elif p.has("turret"): why="Release from turret duty first"
	return {"text":"Come with me   •   −%d village defense"%t.guard_defense(p),"note":"One armed guard can travel with you. Talk again to send them home.","off":why,"do":toggle_guard.bind(p)}

func toggle_guard(p):
	if t.traveling(p):
		c.erase("companion")
		p.pos=VL.PLAZA
		m.hud.toast(p.name+" returned to duty")
	else:
		if p.job!="guard" or not p.hired or guard_option(p).off!="": return
		t.assign(p.id,"guard")
		c.companion=p.id
		m.hud.toast(p.name+" is following you. Village defense reduced.")
	p.task={}
	p.path=PackedVector2Array()
	p.moving=true
	m.story.card.close()

func free_beds():
	return int(m.campaign.community.levels()[-1][1])-t.present().size()

func rescue(source:Dictionary,camp:=-1):
	if not source.has("candidate"):
		source.candidate={"name":["Celia","Mateo","Julia","Bruno","Lola"].pick_random()+" "+["Valle","Díaz","Cruz","Paz"].pick_random(),
			"job":["logger","guard","farmer","shipper","miner","botanist","recruiter"].pick_random(),"level":rng.randi_range(2,4)}
	var who=source.candidate
	var league=m.company.competition
	var items=[{"text":"Invite home","note":"One bed • Assign a job in Hiring","off":"No spare bed" if free_beds()<1 else "","do":place_rescue.bind(source,camp,-1)}]
	if t.civic.get("bay","") in ["home","race"] and t.civic.get("estates",{}).has("bay"):
		items.append({"text":"Send to Bahía Bonita","note":"Lives locally • +1 plantation defense","do":place_rescue.bind(source,camp,-2)})
	for k in league.s.villages.size():
		var v=league.s.villages[k]
		if v.owner==0 and v.has("site"):
			items.append({"text":"Send to "+v.name,"note":"Lives locally • +3 loyalty, up to 100","do":place_rescue.bind(source,camp,k)})
	m.story.card.open(func():return {"title":who.name,"who":"Freed civilian","text":"%s level %d   •   All other trades level 1"%[t.JOB_NAMES[who.job],who.level],"items":items,"close":"Leave here"})
	return false

func place_rescue(source,camp,k):
	if source.get("searched",false): return
	var who=source.candidate
	if k==-2:
		var bay=t.civic.estates.bay
		if not bay.has("refugees"):bay.refugees=[]
		bay.refugees.append(who.duplicate())
		bay.defense=int(bay.get("defense",0))+1
		m.story.say(who.name+" settled in Bahía Bonita.")
	elif k<0:
		if free_beds()<1: return
		var p=t.add_resident(who.name,VL.PLAZA)
		t.arrive_with(p,who.job,int(who.level))
		p.about="Rescued on the frontier."
		p.line="Thank you for getting me out of there."
		m.town_world.spawn_worker(p)
		m.campaign.community.allocate()
		m.town_world.sync()
		m.story.say(who.name+" reached the plaza. Open Hiring to assign work.")
	else:
		var league=m.company.competition
		var v=league.s.villages[k]
		if v.owner!=0: return
		var site=t.civic.estates[v.site]
		if not site.has("refugees"): site.refugees=[]
		site.refugees.append(who.duplicate())
		site.loyalty=mini(100,int(site.loyalty)+3)
		v.support[0]=site.loyalty
		m.story.say(who.name+" settled in "+v.name+".")
	source.searched=true
	m.story.card.close()
	if camp==-2: trail.finish_convoy()
	if camp>=0:
		bases[camp].queue_free()
		build(camp)

func recover(n,where):
	c.grown=t.crates_grown()
	for i in n: t._new_crate(where,VL.STOREHOUSE)

func search(i):
	var b=camps[i]
	if not b.clear or b.searched: return
	if b.loot not in ["cash","civilian","crate"]: b.loot="crate"
	match b.loot:
		"civilian":
			rescue(b,i)
			return
		"crate":
			var stock=int(b.get("remaining",2))
			var n=mini(2-t.count("pack")-int(m.town_world.carried>0),stock)
			if n<=0:
				m.story.say("Pack full. Unload at the dock or storehouse first.")
				return
			recover(n,"pack")
			b.remaining=stock-n
			if b.remaining>0:
				m.story.say("Packed one crate. Unload and return for the other.")
				return
			m.story.say("%d crates packed. "%n+("Step away and press E to send Canela home." if m.company.s.horse and not c.has("pack_eta") else "Press E near the dock or storehouse to unload."))
		"cash":
			t.book(int(b.hidden_cash),"finds","Money in a tent")
			m.story.say("Found $%d under the cot."%b.hidden_cash)
	b.searched=true
	bases[i].queue_free()
	build(i)

func unload(pier):
	for x in t.crates_at("pack"):
		if t.trade.rotten(x): t._move(x,"spoiled")
		elif pier: t.trade.receive(x)
		else: t._move(x,"store",VL.STOREHOUSE)
	m.hud.toast("Pack unloaded. Spoiled fruit discarded.")

func interactions(add):
	if not is_instance_valid(trail): return
	for i in bases:
		var b=camps[i]
		if b.clear and not b.searched:
			add.call("tent"+str(i),"Invite freed civilian" if b.loot=="civilian" else "Search the tent",at(b)+Vector2(-4,0)-VL.RL.CENTER,3.6,.45,search.bind(i),-2.)
	if t.count("pack"):
		var at=m.survivor.global_position
		if m.company.s.horse and not c.has("pack_eta") and not at_home():
			add.call("send_pack","Send %d crates home with Canela   •   1 h"%t.count("pack"),Vector2(at.x,at.z)-VL.RL.CENTER,2.,0.,dispatch_pack,5.)
		for pier in [false,true]:
			add.call("pack"+str(pier),"Unload %d recovered crates"%t.count("pack"),VL.DOCK if pier else VL.STOREHOUSE,7.,0.,unload.bind(pier),-4.)
	trail.interactions(add)

func market_row():
	var left=2-(int(c.hale_sold) if c.get("hale_day",-1)==t.day else 0)
	return {"text":"Sell a fresh crate   •   $5   •   %d left today"%left,"note":"Uses recovered crates, then storehouse, then pier. Check signed orders first.","off":"I've bought my two today." if left<=0 else ("Bring a fresh crate." if sale_stock().is_empty() else ""),"do":sell_one}

func sale_stock():
	return (t.crates_at("pack")+t.crates_at("store")+t.crates_at("ship")).filter(func(x):return not t.trade.rotten(x))

func sell_one():
	if market_row().off!="": return
	if c.get("hale_day",-1)!=t.day:
		c.hale_day=t.day
		c.hale_sold=0
	c.hale_sold+=1
	t._move(sale_stock()[0],"sold")
	t.trade._sold(1)
	t.book(5,"sales","Hale • direct purchase")
	t.trade.changed.emit()

func pins():
	var out=[]
	for i in camps.size():
		var b=camps[i]
		if not b.seen: continue
		var left=int(b.left)
		if b.kind=="Army" and not b.has("scaled"): left+=2*m.company.competition.race.pressure()
		var status="Cleared" if b.clear else "%d enemies left"%left
		if b.clear and not b.get("searched",true): status+=" • Search tent"
		out.append([at(b),"%s %d"%( [b.kind,i+1] ),"9f4331" if not b.clear else "e7e3cd",status])
	var league=m.company.competition
	if league.active:
		for i in league.posts.places:
			if league.s.firms[i].get("visited_office",false):
				out.append([league.posts.places[i],league.firm(i)+" HQ",league.posts.COLORS[i],league.posts.metric(i)])
		for q in league.race.state.get("scouts",[]):
			out.append([league.race.scout_point(q),league.firm(int(q.firm))+" scout","dc794c","Following a lead • "+league.ui.when(q.end)])
			out.append([league.place(int(q.key)),"Scout destination","f8bd50","Beat them here • "+league.ui.when(q.end)])
		for i in league.s.villages.size():
			var v=league.s.villages[i]
			if v.seen[0]:
				out.append([league.place(i+3),v.name,"f1e5c4" if v.owner<0 else ("3bd790" if v.owner==0 else "c19fdc"),"Council" if v.owner<0 else league.firm(v.owner)])
		for i in league.POSTS.size():
			if league.visited(i): out.append([league.place(league.post_key(i)),league.POSTS[i],"67cfff","Specialist post"])
	if is_instance_valid(trail):
		for q in c.trails:
			if q.stage==3 or not q.seen: continue
			var idx=int(q.job)
			var dest=trail.destination(q) if q.stage==1 and trail.escort(idx) else at(q)
			out.append([dest,"! "+trail.JOBS[idx],"fff15d","Collect reward" if q.stage==2 else (trail.BRIEF[idx] if q.stage==1 else "Talk to the traveler")])
		var convoy=c.get("convoy",{})
		if not convoy.is_empty() and not convoy.done and (convoy.intel or convoy.seen):
			var live=convoy.left==0 or trail.here().distance_to(at(convoy))<60
			out.append([at(convoy) if live else trail.crossing(convoy),trail.LOADS[convoy.kind]+" wagon","ff9937","Secure" if convoy.left==0 else ("Moving east" if convoy.dir>0 else "Moving west")+" • 2–9 pm"])
	return out
