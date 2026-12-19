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
var bases={}
var troops={}
var escorts={}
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
	for n in get_children(): n.queue_free()
	bases.clear()
	troops.clear()
	escorts.clear()
	loaded=c
	if not c.has("camps"):
		c.camps=[]
		for i in 12: add_camp(false)
	for i in camps.size():
		if not camps[i].clear: build(i)
	for i in VL.HUTS.size():
		var hut=m.company.scene.village.get_node_or_null("Hut%d"%i)
		if hut:
			hut.visible=i>=int(c.get("burned_huts",0))
			for n in hut.get_children():
				if n is StaticBody3D: n.collision_layer=1 if hut.visible else 0

func at(b): return Vector2(b.x,b.z)

func add_camp(hidden=true,kind=""):
	var cam=get_viewport().get_camera_3d()
	for attempt in 300:
		var p=Vector2(rng.randf_range(-270,280),rng.randf_range(-547,164))
		if p.distance_to(VL.RL.CENTER)<155 or p.distance_to(m.company.Road.CENTER)<153: continue
		if camps.any(func(b):return at(b).distance_to(p)<77): continue
		var league=m.company.competition
		var blocked=false
		for k in league.VILLAGES.size():
			if p.distance_to(league.place(k+3))<152: blocked=true
		if blocked or m.world.terrain.water_depth(p.x,p.y)>.1: continue
		var pt=m.company.scene.point(p)
		if absf(pt.y-m.company.scene.point(p+Vector2(4,4)).y)>2.: continue
		if hidden and (pt.distance_to(m.survivor.global_position)<90 or cam and cam.is_position_in_frustum(pt)): continue
		var index=camps.size()
		camps.append({"x":p.x,"z":p.y,"clear":false,"seen":false,"kind":kind if kind!="" else ("Bandits" if index%2 else "Army"),"left":rng.randi_range(4,6)+int(t.day/3)})
		if hidden: build(index)
		return index
	return -1

func build(i):
	var b=camps[i]
	var n=Node3D.new()
	add_child(n)
	bases[i]=n
	n.position=m.company.scene.point(at(b))
	var color="ad3732" if b.kind=="Army" else "805434"
	for x in [-4,4]:
		for d in [-1,1]:
			Art._box(n,Vector3(.13,3.4,4.6),color,Vector3(x+d,1.22,0)).rotation.z=d*.67
	Art._tube(n,.1,.07,5,"53301b",Vector3.UP*2.5)
	Art._box(n,Vector3(1.7,1,.08),color,Vector3(.85,4.5,0))
	Art._box(n,Vector3(1,.8,1),"c89b46",Vector3(0,.4,2))
	m.company.scene.words(n,b.kind+"   •   Camp "+str(i+1),5.7,68.)

func morning(day):
	if not c.has("camps"): return
	var active=camps.filter(func(b):return not b.clear)
	if day%2==1 and active.size()<10: add_camp()
	if day%3==2 and t.count("store") and active.any(func(b):return b.kind=="Bandits"):
		t._move(t.crates_at("store")[0],"stolen")
		m.company.competition.print_news("Bandits took a crate from storage overnight.",true)

func clock_tick():
	if not m.exploring or m.day.clock.day!=m.day.FIRST_GARRISON-1 or m.day.clock.minute<360 or c.get("envoy",false): return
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
	tw.tween_callback(func():m.story.say("GENERAL BOMBARDÓN   •   Surrender your harvest or face 25 soldiers tomorrow at 11 pm!",9.))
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

func _process(dt):
	if not m.exploring: return
	if not is_same(c,loaded): reset()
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
		if d<62: b.seen=true
		if d<48 and not troops.has(i):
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
	if b.kind=="Army": m.company.competition.s.kos+=1
	b.left-=1
	if b.left>0: return
	b.clear=true
	bases[i].queue_free()
	bases.erase(i)
	troops.erase(i)
	t.book(12+i%7,"finds","Camp spoils")
	c.watch=int(c.get("watch",0))+1
	c.necklace=int(c.get("necklace",0))+1
	var note="Camp cleared • $%d, watch and necklace"%(12+i%7)
	if i%3==0:
		m.survivor.give_weapon("hunting_rifle",false)
		note+=" • Rifle"
	var league=m.company.competition
	if i%4==1 and league.active:
		for h in league.s.heroes:
			if h.found<0:
				league.discover(h,0)
				note+=" • K to recruit "+h.name
				break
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
				if q.has("camp") and not q.done: wanted[int(q.camp)]=v.name
	for row in m.company.front.state.held.values():
		if row.has("camp") and not row.get("escort",false): wanted[int(row.camp)]="Prisoners"
	var out:=[]
	for i in wanted:
		if i<0 or i>=camps.size() or camps[i].clear: continue
		var turn:=float(absi(hash("ring%d"%i))%628)/100.
		out.append({"at":at(camps[i])+Vector2.from_angle(turn)*36.,"r":SEARCH_RADIUS,"for":wanted[i]})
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
