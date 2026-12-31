extends RefCounted
## One local expedition inside an untimed day. Progress belongs to the
## council's saved tasks and works. The scene and its soldiers are transient.
const Card=preload("res://scripts/estate/village_council_card.gd")
var game
var index:=-1
var host:Node3D
var home:Vector3
var home_view:Vector3
var elapsed:=0.
var flag:Vector2

func active():
	return index>=0

func fighting():
	return active() and game.league._fights.has(index)

func request_title(v):
	var g=game.league
	if g.requests_done(v): return "Ready to defend"
	if not v.get("tasks",[]): return "Visit the council"
	return g.REQUESTS[v.tasks[0].key]

func enter(i):
	var m=game.m
	var g=game.league
	if active() or not game.planning() or m.management.building or i<0 or i>=g.s.villages.size(): return
	var v=g.s.villages[i]
	if not v.seen[0]: return
	if m.town_world.carried>0 or m.campaign.turrets.gun:
		m.management.message("Set down the crate or leave the turret before travelling.")
		return
	if v.owner<0 and not v.get("tasks",[]): g.draw_tasks(v)
	m.story.card.close()
	if m.management.active: m.management.leave(true)
	if m.build_mode.enabled: m.build_mode.set_enabled(false)
	index=i
	m.story.wire.acknowledge_visit(v.name)
	m.hud.set_build_mode(false,[],0)
	home=m.survivor.global_position
	home_view=m.survivor.orbit.rotation
	flag=g.place(index+3)
	host=Node3D.new()
	host.name="CouncilVisit"
	m.world.add_child(host)
	var terrain=m.world.terrain
	terrain.visit_ground(flag,host)
	g.build_world(index+3)
	g.Square.approaches(terrain,g._square_lots)
	game.t.Freight.draw_road(game.t,v.get("site",""),host,terrain)
	g.labels[0].text=v.name+"   •   Council   E"
	for j in 3: g.displays[0][j].visible=j in v.built
	landscape(terrain)
	relocate(g.co.scene.point(flag+Vector2(0,3.5))+Vector3.UP*.25,Vector3.ZERO)
	g.refresh()
	show_council()

func landscape(terrain):
	# The local-only world skips the frontier foliage pass. Batch just
	# this visit's trees beyond the square, leaving the ambush lane open.
	var rng=RandomNumberGenerator.new()
	rng.seed=hash(flag)
	var g=game.league
	var approach=g.raid_approach(g.s.villages[index])
	var groups={}
	for i in 1650:
		var p=flag+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(24.,171.)
		if not terrain.REGION.has_point(p) or terrain.near_water(p.x,p.y,1.) or g.Road.paths(p)<3.5: continue
		if Geometry2D.get_closest_point_to_segment(p,flag,flag+approach).distance_to(p)<11.: continue
		var kind=["mango_1","palm_1_1","raintree_1","flametree_1","bush_1","wildbanana_1"][rng.randi()%6]
		if not groups.has(kind): groups[kind]=[]
		var size=rng.randf_range(.74,1.32)
		groups[kind].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*size),g.co.scene.point(p)-Vector3.UP*.08))
	for kind in groups:
		var plants=terrain._make_multimesh(kind,terrain.jungle._mesh(kind),terrain.foliage_material,groups[kind],0,205)
		plants.reparent(host)

func show_council():
	if not active() or game.m.survivor.dead: return
	if game.m.build_mode.enabled: game.m.build_mode.set_enabled(false)
	game.league.notices.clear()
	game.m.story.card.open(sheet)

func sheet():
	if not active(): return {}
	var g=game.league
	var v=g.s.villages[index]
	var items=[{"custom":Card.present.bind(self,index)}]
	if fighting():
		items.append({"say":"Retreat ends this attempt. The council keeps your completed work."})
	elif v.owner<0:
		if game.state.pact==index:
			items.append({"say":"Your existing pledge will be settled at home tonight."})
		elif not g.requests_done(v):
			var q=v.tasks[0]
			items.append({"say":g.needs(v,q)})
			if g.BUILDS.has(q.key):
				items.append({"text":g.REQUESTS[q.key],"do":build.bind(q)})
			else:
				var need=g.donation_size(q)
				var why="Bring %d fresh crates from home."%need if g.donation_stock().size()<need else ""
				if not g.co.near(flag,14.): why="Return to the village flag."
				items.append({"text":g.REQUESTS[q.key],"off":why,"do":give.bind(v,q)})
		else:
			items.append({"say":"The column will approach from the "+g.bearing(g.raid_approach(v)).to_lower()+". Prepare defenses with B. Win here to secure the pact."})
			items.append({"text":"Defend "+v.name,"do":fight.bind(v)})
	elif v.owner==0:
		items.append({"say":"Visit Logistics at home to build a road and send a cart. Invite residents under Republic → Villages."})
	else:
		items.append({"say":"Use local works and competing offers under Republic → Villages to win the council over."})
	items.append({"text":"Retreat to Platanera" if fighting() else "Return to Platanera","do":leave})
	return {"title":v.name,"who":"Village council","items":items,"width":1040.,"close":"Back to the square"}

func give(v,q):
	if not active() or fighting() or not game.league.co.near(flag,14.): return
	game.league.finish_task(v,q,false)
	game.league.notices.clear()

func build(q):
	if not active() or q.done or fighting(): return
	var v=game.league.s.villages[index]
	if v.owner!=-1 or not v.tasks.has(q): return
	game.m.story.card.close()
	game.league.start_job(index,q)

func can_defend(v):
	return active() and game.league.s.villages[index]==v and not fighting() and game.state.pact!=index and game.m.survivor.is_alive()

func fight(v):
	if not can_defend(v): return
	game.m.story.card.close()
	elapsed=0.
	game.league.buy_village(v)

func victory(v):
	v.erase("paid")
	v.erase("defenders")
	v.erase("fight_started")
	game.secure(v)
	show_council.call_deferred()

func tick(dt):
	var m=game.m
	var g=game.league
	if m.survivor.dead:
		cleanup()
		return
	if fighting():
		elapsed+=dt
		g._village_fights()
	var delta=g.co.here-flag
	if delta.length()>85.:
		m.survivor.global_position=g.co.scene.point(flag+delta.limit_length(81.))+Vector3.UP*.35
		m.survivor.velocity=Vector3.ZERO
		m.hud.toast("Tab   •   Return to the village council")

func objective():
	var g=game.league
	var v=g.s.villages[index]
	var location=g.co.scene.point(flag)
	var text=v.name+"   •   E at the flag   •   Tab for council or return"
	if fighting():
		var status=g.fight_status()
		if status: return ["ambush",false,status[0],status[1]]
	elif v.owner<0 and not g.requests_done(v):
		var q=v.tasks[0]
		text=request_title(v)+"   •   Tab for council or return"
		if g.BUILDS.has(q.key): location=g.co.scene.point(g.job_site(index,q))
	return ["council",false,text,location]

func interactions(add):
	var g=game.league
	var v=g.s.villages[index]
	var center=g.VL.RL.CENTER
	add.call("visit_council","Talk to the council   •   "+v.name,flag-center,5.,0.,show_council,-2.)
	if v.owner!=-1: return
	for q in v.get("tasks",[]):
		if g.BUILDS.has(q.key) and not q.done:
			add.call("visit_work",g.REQUESTS[q.key],g.job_site(index,q)-center,7.,0.,build.bind(q))

func leave():
	if not active(): return
	var m=game.m
	m.story.card.close()
	cleanup()
	m.campaign.open_tab("Villages")

func relocate(at,heading):
	# The player can switch views halfway through a mantle. Its landing
	# point and any cover anchor belong to the previous terrain.
	var player=game.m.survivor
	player.mantling=false
	player.climbing=false
	player.sliding=false
	player._leave_cover()
	player.global_position=at
	player.velocity=Vector3.ZERO
	player.orbit.rotation=heading
	player.reset_physics_interpolation()

func cleanup():
	if not active(): return
	var g=game.league
	var m=game.m
	if m.campaign.turrets.gun: m.campaign.turrets.leave()
	if m.build_mode.enabled: m.build_mode.set_enabled(false)
	if fighting():
		for actor in g.defending(index): m.director.despawn(actor)
		g._fights.erase(index)
		var v=g.s.villages[index]
		# Do not respawn the same defeated soldiers (or their loot) on
		# repeated visits. If the player fell too, the flag still needs saving.
		v.defenders=maxi(1,int(v.defenders))
		for field in ["paid","claim","fight_started","defense_at"]: v.erase(field)
		g.print_news("Withdrew from "+v.name+". Return to defend the village again.")
		if m.survivor.dead: m.story._loss="Defense of "+v.name+" interrupted. Council work saved."
	relocate(home,home_view)
	index=-1
	m.hud.set_build_mode(false,[],0)
	g.notices.clear()
	for n in g.markers+g.props.values():
		if is_instance_valid(n): n.queue_free()
	for list in [g.markers,g.labels,g.huts,g.displays,g.props,g._square_lots]: list.clear()
	g.Square.approaches(m.world.terrain,{})
	g.draw_works()
	host.queue_free()
	host=null
