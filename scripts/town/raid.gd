extends Node
## The collection raid: General Bombardon's soldiers come down the north road, blow a bugle, and
## try to walk off with the bananas. How they fight is scripts/combat/alien.gd; this says how
## many come, what each one is after, and when they've had enough. A crate a soldier carries
## drops where he's knocked out, and is only lost if he gets it over the bridge.

signal knockout
signal sighted(count: int)        ## the bugle: they're on the road
signal arrived                    ## first one over the bridge
signal over(report: Dictionary)   ## {sent, knocked_out, ran, stolen, dropped}

const Tactics = preload("res://scripts/town/raid_tactics.gd")
const VL = preload("res://scripts/world/village_layout.gd")
const RL = preload("res://scripts/world/ranch_layout.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")
const Fire = preload("res://scripts/fx/fire_fx.gd")
const Bananas = preload("res://scripts/fx/banana_fx.gd")
const FROM := 58.0                 # metres north of the bridge's foot where they form up
const THINK := 0.25
const REACH := 1.9
const LOOTER_SIGHT := 10.0
const PATIENCE := 32.0             # game minutes of fighting before they all remember the bananas
const TROOP_OFF := 30.0            # game minutes to be gone after the retreat sounds
const ON_BRIDGE := -86.0           # village-local y where the bridge starts
const GONE := 40.0                 # this far past the bridge's foot they're home free

var world: Node3D                  # town_world.gd
var town: RefCounted
var director: Node
var active := false
var retreating := false
var sent := 0
var started_at := 0.0              # game minute
var report := {}
var combat_minutes:=0.
var _turned := 0.0                # when they were called back
var soldiers: Array = []           # {who, want, kind, phase, left, crates}
var _think := 0.0
var _arrived := false
const CARRY_AFTER := 30.0          # seconds a guard or villager can lie there before they're taken
const CARRY_LED := 60.0            # with the Leader skill
const CARRY_WARNING := 0.6         # of that time
const CARRY_LIMIT := 3             # people one raid can take, the plaza falling included
const FETCH_PATIENCE := 25.0       # seconds he spends trying to reach them
const CARRY_PACE := 0.6            # slow enough to catch

func setup(town_world: Node3D, combat_director: Node) -> void:
	world = town_world
	town = world.town
	director = combat_director
	add_to_group("raid")
	director.horde_arrived.connect(_on_arrived)

const Road = preload("res://scripts/world/north_road.gd")
var northern:=false

var targets: Dictionary={}
var reserves: Dictionary={}
var retake:=false
var opening:=false
var front: Node:
	get: return world.main.company.front

# Single-site entry for scripted encounters. The campaign sends a target map.
func start(count: int,near:=false,force_north:=false) -> Array:
	var id:="ridge" if force_north or world.main.company.s.raid_north else "port"
	return begin({id:count},false,near)

const GARRISONS:=["garrison","dock_garrison","forest_garrison"]
var garrison:=false
var river:=false
var forest:=false
var _marched:=0               # how many have set out this raid, to share out the road and the hill
const Pass=preload("res://scripts/world/ranch_pass.gd")
const ROAD_END:=-16.          # hilltop-local: where the road comes out of the cut

## Still marching down the road: leave him to it (alien.gd steers along the bends).
func _on_road(who: Node3D,at: Vector2) -> bool:
	return who.has_meta("road") and who.follow_pass and at.y<ROAD_END and who.errand.is_empty()
func _standalone() -> bool:
	return garrison and town.civic.has("estate")

var _battle_id:=0
var wave_limit:=40

func begin(order: Dictionary,counter:=false,near:=false,resume: Dictionary={},kind:="",initial_size:=0) -> Array:
	if active or order.is_empty(): return []
	active=true
	_battle_id+=1
	garrison=kind in GARRISONS
	forest=kind=="forest_garrison"
	river=kind in ["river","dock_garrison"]
	retake=counter
	opening=not counter and town.civic.accepted and not town.civic.get("first_defense",true)
	retreating=false
	_arrived=false
	targets=order.duplicate()
	northern=targets.has("ridge")
	sent=initial_size if initial_size>0 else front.total(order)
	wave_limit=ceili(sent/(2. if sent<36 else 3.)) if garrison else int(front.rules.simultaneous)
	combat_minutes=0.
	started_at=world.clock.minute
	report={"garrison":garrison,"north":northern,"retake":counter,"local":{},"sent":sent,"knocked_out":0,"ran":0,"stolen":0,"dropped":0,"burned":0,"blasted":0}
	soldiers.clear()
	reserves.clear()
	_marched=0
	var made: Array=[]
	for id in targets:
		var n:=int(targets[id])
		report.local[id]={"held":0,"stolen":0,"burned":0,"blasted":0}
		var roles: Array=front.General.kinds(front.rules,sent,n)
		if garrison and town.civic.has("estate") and not resume.has(id):
			roles.fill("rifle")
			var special = world.main.estate.attackers(world.clock.day)
			for i in mini(special.size(),roles.size()): roles[i]=special[i]
		if _standalone() and not resume.has(id):
			town.threat="forest" if forest else ("dock" if river else "road")
			var routes=world.main.estate.fronts(world.clock.day)
			roles=Tactics.muster(roles,routes)
		elif counter or opening or (river and not garrison): roles.fill("rifle")
		elif n>int(front.rules.simultaneous)/targets.size():
			# Distribute specialists throughout the waves, including the first.
			var rng:=RandomNumberGenerator.new()
			rng.seed=hash("%s/%s/%s"%[id,town.day,n])
			for j in range(roles.size()-1,0,-1):
				var k:=rng.randi_range(0,j)
				var temp=roles[j]
				roles[j]=roles[k]
				roles[k]=temp
		reserves[id]=roles
		if resume.has(id): reserves[id]=resume[id].duplicate()
		if id=="port":
			town.threat="forest" if forest else ("dock" if river else "road")
			town.set_alarm(true)
		else: front.sites[id].town.alarm=true
		made.append_array(reinforce(id,near))
	# (The bugle call is off until it has a better sound.)
	sighted.emit(sent)
	return made

# Scatter each wave between the wooded slopes above and below the plaza
# on both sides. Test the real navigation grid, including player buildings.
func _forest_entries(count:int) -> Array[Vector2]:
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash("flanks/%d/%d/%d"%[world.main.day.river_seed,town.civic.estate.night,reserves.port.size()])
	var points:Array[Vector2]=[]
	var player:=_local(world.player)
	var first:=rng.randi_range(0,3)
	# The director assigns support and rushers to alternate slots. Cycle
	# round the compass so each pair of opposites shares a role, instead
	# of sending every rusher down one flank and every rifle team down the other.
	const SECTORS:=[0,1,3,2]
	for i in count:
		var sector:int=SECTORS[(i+first)%4]
		var side:=-1 if sector%2==0 else 1
		var end:=-1 if sector<2 else 1
		var best:=Vector2.INF
		var gap:=INF
		for attempt in 36:
			var at:=VL.PLAZA+Vector2(side*rng.randi_range(35,40),end*rng.randi_range(16,48))
			if not world.nav.is_open(at) or points.any(func(p): return p.distance_to(at)<2.5): continue
			if attempt<24 and at.distance_to(player)<16.: continue
			var path:PackedVector2Array=world.nav.path(at,VL.PLAZA)
			# A completely walled plaza returns a partial route. Let soldiers
			# approach the barrier and use their normal breach behavior.
			var distance:=path[-1].distance_to(VL.PLAZA)
			if distance<gap:
				best=at
				gap=distance
			if gap<2. or attempt>=8: break
		if not best.is_finite():
			best=Vector2(world.nav._open_near(VL.PLAZA+Vector2(side*34,end*30)))
		points.append(best)
	return points

func reinforce(id: String,near:=false) -> Array:
	var group: Array=reserves[id]
	var limit:=mini(wave_limit,maxi(1,int(front.rules.simultaneous)/targets.size()))
	var engaged:=remaining(id)-group.size()
	var count:=clampi(limit-engaged,0,group.size())
	# Reload the exact survivors of the current wave before deploying reserves.
	if group.is_empty(): return []
	var restoring:bool=group[0] is Dictionary and group[0].has("pos")
	if restoring: count=group.filter(func(row):return row is Dictionary and row.has("pos")).size()
	if count==0: return []
	var from:=VL.at(Vector2(0,-47 if opening else -76))
	var route:Array=[VL.at(Vector2(0,-21))]
	var goal:Vector3=world.home
	if id!="port":
		var plaza: Vector2=front.sites[id].plaza
		from=VL.at(plaza+Vector2(0,-16 if retake else -48))
		route=[]
		goal=VL.at(plaza)
	var orders:Array=[]
	var primary:="forest" if forest else ("dock" if river else "road")
	var routes=[]
	for i in count:
		var saved:Dictionary=group[i] if group[i] is Dictionary else {"kind":group[i]}
		routes.append(saved.get("approach",primary))
		if _standalone(): orders.append(saved)
	var entries:Array[Vector2]=[]
	if "forest" in routes and not restoring:
		entries=_forest_entries(routes.count("forest"))
		for j in mini(2,entries.size()): world.main.nights.flare(world._on_ground(entries[j]),goal)
	var port:=Vector3.ZERO
	if "dock" in routes:
		port=world._on_ground(VL.DOCK)
		world.main.expedition.boat(port)
		world.main.nights.flare(port,goal)
	if "road" in routes: world.main.nights.flare(from,goal)
	if forest:
		route=[]
		goal=VL.at(VL.PLAZA)
		if restoring:
			var pos:Array=group[0].pos
			from=Vector3(pos[0],pos[1],pos[2])
		elif not entries.is_empty(): from=world._on_ground(entries[0])
	elif river:
		route=[]
		from=port
	var made: Array=director.start_party(count,from,route,goal,forest,orders)
	var dock_rank:=0
	var road_rank:=0
	for i in made.size():
		var a: Node3D=made[i]
		var approach:String=routes[i]
		if approach=="forest":
			a.column=false
			a.follow_pass=false
			a.route=[]
			a.goal=VL.at(VL.PLAZA)
			if not restoring: a.global_position=world._on_ground(entries.pop_front())+Vector3.UP*.15
		elif approach=="dock":
			a.follow_pass=false
			a.route=[]
			a.global_position=port+Vector3((dock_rank%3-1)*2,.3,-2*(dock_rank/3))
			dock_rank+=1
		elif id=="port":
			# Most march down the road. One in four cuts over the hill.
			var back:float=(-47. if opening else -76.)-2.*(road_rank/3)
			var side:=0.
			a.lane_offset=(road_rank%3-1)*1.36
			a.follow_pass=_marched%4!=2
			if a.follow_pass:
				a.route=[]
				a.set_meta("road",true)
				side=Pass.x_at(back+RL.CENTER.y)+a.lane_offset
			else: side=(road_rank%3-1)*1.8
			_marched+=1
			road_rank+=1
			a.global_position=world._on_ground(Vector2(side,back))+Vector3.UP*.15
		if id!="port":
			a.set_meta("ridge",true)
			a.follow_pass=false
			a.errand=[goal]
		var slot:=sent-group.size()
		var role=group.pop_front()
		var saved: Dictionary=role if role is Dictionary else {"kind":role}
		var s:={"site":id,"who":a,"want":{},"phase":"in","left":0.,"crates":[],"kind":saved.kind,"looter":river and not garrison and i%2==1,"bottles":saved.get("bottles",2),"reload":3.,"revived":saved.get("revived",false)}
		if opening:
			s.looter=false
			a.set_meta("first_party",true)
			s.guard_slot=saved.get("slot",i if i<2 else -1)
		if s.kind!="rifle":
			s.looter=s.kind=="thief"
			_equip(s)
		if not town.civic.get("first_defense",true) or town.day==1:
			a.health.max_health=float(town.data().raid.first_health)
			a.health.health=a.health.max_health
		var punches: Array=town.data().raid.punch
		a.punch=float(punches[clampi(town.day-1,0,punches.size()-1)])
		if _standalone():
			s.approach=approach
			s.assignment=saved.get("assignment",Tactics.duty(s.kind,slot))
			s.looter=s.assignment=="raider"
			s.reload=saved.get("reload",s.reload)
			a.assignment=s.assignment
			a.role="support" if s.assignment=="support" else "rush"
			a._strafe_sign=1. if slot%4<2 else -1.
			if s.kind=="saboteur" and saved.has("fuse"):
				s.fuse=saved.fuse
				var xyz:Array=saved.bomb_at
				s.bomb_at=Vector3(xyz[0],xyz[1],xyz[2])
				s.bomb.position=Vector3(.28,.35,.36)
				a.hold=true
				a.busy=true
		if s.looter: a.blinkers=LOOTER_SIGHT
		soldiers.append(s)
		a.died.connect(_on_knocked_out.bind(s))
		world.main.nights.lantern(a)
		if saved.has("pos"):
			a.global_position=Vector3(saved.pos[0],saved.pos[1],saved.pos[2])
			a.health.health=float(saved.hp)
			a.errand=[]
			if saved.get("arrived",false):
				a.arrived=true
				a.route=[]
			if saved.get("returning",false):
				_go_home(s)
				s.taken=saved.get("taken",false)
				if saved.get("captive","")!="":
					front.pick_up(s,saved.captive)
					if _standalone(): a.set_meta("pace",CARRY_PACE)
			# A raider may still be looking for a second crate. Restore the
			# first one now, before anybody else can claim it on the ground.
			if _standalone() or saved.get("returning",false):
				for crate in saved.get("crates",[]):
					var c: Dictionary=town.crate(int(crate))
					if not c.is_empty():
						town._move(c,"soldier")
						c.soldier=a
						s.crates.append(int(crate))
			if _standalone() and saved.has("grab") and s.phase=="in":
				var grab:Dictionary=saved.grab
				var want={"kind":grab.kind,"id":int(grab.id),"pos":Vector2(grab.x,grab.y)}
				if _still_there(want):
					s.want=want
					s.phase="grab"
					s.left=grab.left
					a.hold=true
		if approach=="forest" and s.phase=="in" and not a.arrived and not a.hold:
			a.errand=path_for("port",_local(a),VL.PLAZA)
	return made

func remaining(id: String) -> int:
	return reserves.get(id,[]).size()+soldiers.filter(func(s):return s.site==id and is_instance_valid(s.who) and (s.who.is_alive() or s.who.has_meta("rally")) and not s.who.is_queued_for_deletion()).size()

func _on_arrived() -> void:
	if active and not _arrived:
		_arrived=true
		arrived.emit()

func standing() -> int:
	var num:=0
	for id in targets: num+=remaining(id)
	return num

# Retreat and stuck-soldier timers continue during a real-time battle.
func battle_time() -> float:
	return world.clock.minute+combat_minutes

func _physics_process(dt: float) -> void:
	if not active or not world.live: return
	if town.civic.has("estate"): combat_minutes+=dt/world.clock.REAL_SECONDS_PER_GAME_MINUTE
	for s in soldiers:
		if s.phase=="grab": s.left-=dt
		s.reload-=dt
	_think-=dt
	if _think>0.: return
	_think=THINK
	_watch_downed()
	if _standalone(): Tactics.inspire(soldiers)
	for s in soldiers:
		if is_instance_valid(s.who) and s.who.is_alive() and not s.who.is_queued_for_deletion():
			_command(s)
	for id in targets:
		var q: Array=reserves[id]
		if not retreating and not q.is_empty() and remaining(id)==q.size():
			reinforce(id)
		if not retake:
			var near_flag:=false
			for s in soldiers:
				if s.site==id and s.phase!="home" and is_instance_valid(s.who) and s.who.is_alive() and _local(s.who).distance_to(front.sites[id].plaza)<front.rules.contest:
					near_flag=true
					break
			front.check_flag(id,near_flag,THINK)
	var up:=standing()
	var elapsed: float=fposmod(battle_time()-started_at,1440)
	var limit: float=float(town.data().raid.retreat_minutes)
	var broken:=up<=mini(sent,int(front.rules.simultaneous))/4 and reserves.values().all(func(q):return q.is_empty())
	# Don't abort a live flag contest just because the raid clock expired.
	var contest:=targets.keys().any(func(id):return front.state.sites[id].hold>0)
	if not opening and not garrison and not retreating and up>0 and not retake and (broken or (elapsed>limit+50. and not contest)):
		retreat()
	if retake and (not front.co.at_north() or world.main.survivor.dead or world.main.day.imminent()) and not retreating: retreat()
	if retreating and up>0 and fposmod(battle_time()-_turned,1440)>TROOP_OFF:
		for s in soldiers:
			if is_instance_valid(s.who) and s.who.is_alive() and not s.who.is_queued_for_deletion():
				front.relinquish(s,false)
				report.ran+=1
				for crate in s.crates: town.crate_dropped(int(crate),_local(s.who))
				s.crates=[]
				director.despawn(s.who)
		up=0
	if up==0 and not (_standalone() and world.main.estate.siege.pending()): _finish()

func _local(who: Node3D) -> Vector2:
	return Vector2(who.global_position.x, who.global_position.z) - RL.CENTER

func _north_command(s: Dictionary) -> void:
	var co: Node=world.main.company
	var who: Node3D=s.who
	var at:=_local(who)
	if s.phase=="home":
		if who.global_position.z<Road.CENTER.y-45.:
			front.relinquish(s,true)
			if s.get("taken",false):
				if co.s.fruit>0:
					co.take_fruit(1)
					report.local.ridge.stolen+=1
					report.stolen+=1
				elif co.stock.spend({"wood":3}):
					report.local.ridge.stolen+=1
					report.stolen+=1
			report.ran+=1
			director.despawn(who)
		elif who.errand.is_empty(): who.errand=_escape(at)
		return
	var goal: Vector2=co.ORIGIN+Road.DEPOT+Vector2(1.8,1.2)
	if at.distance_to(goal)<2.8 or s.phase=="grab":
		if s.phase!="grab":
			_on_arrived()
			s.phase="grab"
			s.left=float(town.data().raid.grab_seconds)
			who.errand=[]
		elif s.left<=0:
			s["taken"]=true
			_go_home(s)
	elif who.errand.is_empty():
		who.errand=Array(co.nav.path(at,goal)).map(func(p): return VL.at(p))
		if who.errand.is_empty(): who.errand=[VL.at(goal)]

func _escape(at: Vector2) -> Array:
	var co: Node=world.main.company
	var path:=Array(co.nav.path(at,co.ORIGIN+Vector2(0,-40))).map(func(p): return VL.at(p))
	path.append(co.scene.loc(Vector2(0,-56)))
	return path

func carry_after() -> float:
	return CARRY_LED if world.main.campaign.community.rank("Leader")>0 else CARRY_AFTER

## Anyone left lying for half a minute (a whole one with the Leader skill) gets picked up by the nearest soldier with free hands. Never
## you: you come round at home. Not in the first defense, which is there to learn on.
func _watch_downed() -> void:
	if opening or retake: return
	for id in targets:
		for p in front.sites[id].town.present():
			if p.bonked<=0.:
				if p.has("down_for"):
					p.erase("down_for")
					p.erase("down_warned")
				continue
			p.down_for=float(p.get("down_for",0.))+THINK
			var delay:=carry_after()
			var captors:=_standalone() and soldiers.any(func(s):return s.kind=="snatcher" and _free_hands(s))
			if captors: delay*=.5
			if p.down_for>=CARRY_WARNING*delay and not p.has("down_warned") and not retreating and can_take()>0:
				p.down_warned=true
				world.main.story.say("%s is still down! Wake them, or the soldiers will carry them off."%p.name,5.)
			if p.down_for<delay or retreating or can_take()==0: continue
			if soldiers.any(func(s):return s.get("fetch","")==p.id and _free_hands(s)): continue
			var best:={}
			var best_d:=INF
			for s in soldiers:
				if _standalone() and s.assignment!="raider": continue
				if p.down_for<carry_after() and s.kind!="snatcher": continue
				if s.site!=id or not _free_hands(s) or s.get("fetch","")!="" or s.get("gave_up","")==p.id: continue
				var d:=_local(s.who).distance_to(p.pos)
				if d<best_d:
					best_d=d
					best=s
			if best.is_empty(): continue
			if _standalone() and best.phase=="grab":
				best.phase="in"
				best.want={}
			best.fetch=p.id
			best.fetch_left=FETCH_PATIENCE
			best.who.busy=true
			best.who.hold=false
			best.who.errand=[]
			if best.who.cover: best.who._release_spot()

## How many more people this raid may take. Whoever is being carried or fetched counts; freeing them
## opens the place again.
func can_take() -> int:
	var n:=0
	for id in report.get("local",{}): n+=int(report.local[id].held)
	for s in soldiers:
		if is_instance_valid(s.who) and s.who.is_alive() and not s.who.is_queued_for_deletion() and (s.get("captive","") not in ["","player"] or s.get("fetch","")!=""): n+=1
	return maxi(0,CARRY_LIMIT-n)

func _free_hands(s: Dictionary) -> bool:
	return is_instance_valid(s.who) and s.who.is_alive() and not s.who.is_queued_for_deletion() and s.phase!="home" and s.crates.is_empty() and s.get("captive","")=="" and not s.kind in ["cart","saboteur"]

## Walks to the person he's after. False once there's nobody to fetch any more.
func _fetch(s: Dictionary,at: Vector2) -> bool:
	var p: Dictionary=front.sites[s.site].town.person(String(s.fetch))
	s.fetch_left-=THINK
	var gone: bool=p.is_empty() or p.bonked<=0. or p.has("away")
	if gone or s.fetch_left<=0.:
		if not gone: s.gave_up=s.fetch
		s.fetch=""
		s.who.busy=false
		s.who.errand=[]
		return false
	s.phase="in"
	if at.distance_to(p.pos)<REACH:
		s.fetch=""
		p.erase("down_for")
		p.erase("down_warned")
		front.pick_up(s,p.id)
		s.who.set_meta("pace",CARRY_PACE)
		_go_home(s)
	elif s.who.errand.is_empty():
		s.who.errand=path_for(s.site,at,p.pos)
		s.who.errand.append(VL.at(p.pos))
	return true

func _rescue_target(s: Dictionary,at: Vector2) -> bool:
	var site: Dictionary=front.sites[s.site]
	var pos:=Vector2.INF
	var uid:=""
	var best:=INF
	for p in site.town.present():
		if p.bonked<=0: continue
		var d:=at.distance_to(p.pos)
		if d<best:
			best=d
			pos=p.pos
			uid=p.id
	if front.player.dead and front.player_carry=="" and not front.state.get("selecting",false):
		var here: Vector2=front.co.here-RL.CENTER
		if at.distance_to(here)<minf(best,float(front.rules.recall)):
			pos=here
			uid="player"
	if uid=="": return false
	if at.distance_to(pos)<REACH:
		front.pick_up(s,uid)
		_go_home(s)
	else:
		s.who.blinkers=1.
		if s.who.errand.is_empty() or s.get("pursuit","")!=uid:
			s.pursuit=uid
			s.who.errand=path_for(s.site,at,pos)
	return true

func path_for(id: String,at: Vector2,goal: Vector2) -> Array:
	return Array(front.sites[id].nav.path(at,goal)).map(func(p):return VL.at(p))

func _command(s: Dictionary) -> void:
	var who=s.who
	var at:=_local(who)
	if opening and s.phase!="home":
		var guards: Array=town.home_guards()
		var slot:int=s.get("guard_slot",-1)
		var preferred: Node3D=null
		if slot>=0 and slot<guards.size(): preferred=world.bodies[guards[slot].id]
		who.priority_guard=preferred
		if at.y>=-88. and who.errand.is_empty() and not _on_road(who,at):
			var goal: Vector2=guards[slot].pos if preferred and preferred.is_alive() else VL.BOULDER+Vector2(-3,-3)
			if at.distance_to(goal)>3.: who.errand=path_for("port",at,goal)
			who.hold=at.distance_to(goal)<=3.
		if at.distance_to(VL.BOULDER)<22.: _on_arrived()
		return
	if retake and s.phase!="home":
		if who.errand.is_empty(): who.errand=[VL.at(front.sites[s.site].plaza)]
		return
	if s.phase=="home":
		if s.site=="ridge":
			_north_command(s)
			return
		# Stuck on the way out (a jam at the bridge) and well out of your sight: he's gone.
		# "Stuck" is no headway: standing still, or jiggling on the same spot, for six game minutes.
		var jammed:=false
		var here:=Vector2(who.global_position.x,who.global_position.z)
		# On the bridge, weaving across the road does not count as progress toward the exit.
		var previous:Vector2=s.get("still_at",here)
		var progress:=previous.y-here.y if at.y< -84. else here.distance_to(previous)
		if not s.has("still") or progress>2.:
			s.still=battle_time()
			s.still_at=here
		jammed=battle_time()-float(s.still)>6. and who.global_position.distance_to(world.player.global_position)>40.
		# At close range a blocked retreat must not grant a theft or a
		# capture. Release the hostage and leave the loot at the blockage.
		if _standalone() and not jammed and battle_time()-float(s.still)>36.:
			front.relinquish(s,false)
			for id in s.crates:
				town.crate_dropped(int(id),at)
				report.dropped+=1
			s.crates=[]
			report.ran+=1
			director.despawn(who)
			return
		# Already over the bridge and out of sight: no need to watch him walk the last stretch.
		var over: bool = who.global_position.z<RL.bridge_foot().y and who.global_position.distance_to(world.player.global_position)>60.
		# With one of your people over his shoulder he only has to reach the bridge.
		var away_with: bool = s.get("captive","")!="" and at.y<ON_BRIDGE
		if who.global_position.z<RL.bridge_foot().y-GONE or jammed or over or away_with:
			front.relinquish(s,true)
			for id in s.crates:
				town.crate_lost(int(id))
				report.stolen+=1
				report.local.port.stolen+=1
			s.crates=[]
			report.ran+=1
			director.despawn(who)
		elif who.errand.is_empty(): who.errand=_home_from(at)
		return
	if _standalone() and Tactics.blocked(self,s,at):
		_go_home(s)
		return
	if garrison and at.distance_to(VL.PLAZA)<10.: _on_arrived()
	if not front.owned(s.site):
		_go_home(s)
		return
	if s.get("fetch","")!="" and _fetch(s,at): return
	# Standing about with nowhere to go, nobody to fight and you nowhere near: after a while
	# they get bored and march home rather than wait in the village for ever.
	if who.errand.is_empty() and not who.hold and Vector2(who.velocity.x,who.velocity.z).length()<.3 and s.phase!="grab":
		if not s.has("still"): s.still=battle_time()
		elif battle_time()-float(s.still)>12. and battle_time()-started_at>PATIENCE and _idle_site(s.site) and who.global_position.distance_to(world.player.global_position)>25.:
			_go_home(s)
			return
	else:
		s.erase("still")
	if _on_road(who,at): return
	var site: Dictionary=front.sites[s.site]
	var rec: Dictionary=front.state.sites[s.site]
	if s.kind=="saboteur" and _standalone():
		if Tactics.sabotage(self,s,at): return
	elif s.kind=="saboteur":
		var gens=world.main.campaign.community.structures.get("generator",[])
		if gens.size() and is_instance_valid(gens[0]):
			var dest=_local(gens[0])
			who.blinkers=2.
			if at.distance_to(dest)<3.5:
				world.main.build_mode.destroy_piece(gens[0])
				front.log_event("Generator destroyed • Rebuild in Utilities")
				s.kind="rifle"
			elif who.errand.is_empty(): who.errand=path_for("port",at,dest)
			return
	if s.kind=="sergeant":
		for ally in soldiers:
			if ally.site!=s.site or ally.revived or not is_instance_valid(ally.who) or ally.who.is_alive() or ally.who.leaving: continue
			if at.distance_to(_local(ally.who))<front.rules.revive_radius:
				ally.revived=true
				ally.who.set_meta("rally",true)
				break
	if s.site=="port" and at.y< -88.: return
	var empty: bool=front.co.s.fruit==0 if s.site=="ridge" else town.count("loose")+town.count("store")+town.count("cart")==0
	if s.crates.is_empty() and s.kind=="snatcher" and not _standalone() and can_take()>0 and _rescue_target(s,at): return
	if s.has("pursuit"):
		s.erase("pursuit")
		who.blinkers=LOOTER_SIGHT
		who.errand=[]
	if rec.fire>front.co.now() and rec.damage>=front.rules.depot_hp and not front.rallied(site):
		who.hold=false
		if at.distance_to(site.plaza)<front.rules.contest: who.hold=true
		elif not s.get("taking",false) or who.errand.is_empty(): who.errand=path_for(s.site,at,site.plaza)
		s.taking=true
		return
	if s.erase("taking"): who.hold=false
	if s.kind=="torch":
		who.blinkers=2.
		if s.site=="port": _torch_command(s,at)
		else: _ridge_fire(s,at)
		return
	if s.kind=="rocket":
		who.blinkers=2.
		_rocket_command(s,at)
		return
	var seek_guard:bool=not s.looter or (not _standalone() and s.kind in ["cart","sergeant","snatcher"])
	if s.phase=="grab" and _standalone():
		# Pause to pick up the crate. Breaking away to engage a nearby
		# guard or losing access to the stock cancels the interaction.
		if who.state!="advance" or at.distance_to(s.want.pos)>=REACH or not _still_there(s.want):
			who.hold=false
			s.phase="in"
			s.want={}
	if s.looter and _standalone() and not s.crates and not _still_there(s.want):
		s.phase="in"
		s.want=_pick(at)
		if not s.want.is_empty():
			who.blinkers=LOOTER_SIGHT
			who.errand=_walk(at,s.want.pos)
		else:
			# No loot or target on the ground. Reinforce the assault.
			who.blinkers=0.
			seek_guard=true
	if seek_guard:
		# Approach the guards or the flag. Sight checks still pick the actual opponent.
		if who.errand.is_empty():
			var goal: Vector2=site.plaza
			var nearest:=INF
			var exposed=garrison and not site.town.home_guards().any(func(guard):return guard.bonked<=0)
			for p in ([] if exposed else site.town.present()):
				if p.bonked>0 or p.state in ["hauling","driving"]: continue
				if _standalone() and p.job!="guard": continue
				var d:=at.distance_to(p.pos)
				if d<nearest:
					nearest=d
					goal=p.pos
			if at.distance_to(goal)>2.: who.errand=path_for(s.site,at,goal)
		return
	if s.site=="ridge":
		_north_command(s)
		return
	if at.y < -88.0 or not who.state in ["advance", "grab"]:
		if s.phase == "grab":
			s.phase = "in"
		return
	if s.phase == "grab":
		who.velocity.x = 0.0
		who.velocity.z = 0.0
		if s.left <= 0.0:
			_take(s, at)
		return
	if not _still_there(s.want):
		s.want = _pick(at)
		who.errand = _walk(at, s.want.pos) if not s.want.is_empty() else []
		if s.want.is_empty() and not s.crates.is_empty():
			_go_home(s)
	if not s.want.is_empty():
		if at.distance_to(s.want.pos) < REACH:
			s.phase = "grab"
			if _standalone(): who.hold=true
			s.left = float(town.data().raid.grab_seconds)
			who.errand = []
		elif who.errand.is_empty():
			who.errand = _walk(at, s.want.pos)

func _take(s: Dictionary, at: Vector2) -> void:
	if _standalone(): s.who.hold=false
	s.phase = "in"
	var want: Dictionary = s.want
	s.want = {}
	var id := 0
	if want.kind == "crate" and town.steal_crate(int(want.id)):
		id = int(want.id)
	elif want.kind == "plant":
		id = town.strip_plant(int(want.id))
	if id > 0:
		s.crates.append(id)
		town.crate(id)["soldier"] = s.who
		Sfx.play(world, "pluck", s.who.global_position, -4.0, 0.1, 40.0)
	if s.crates.size() >= int(town.data().raid.soldier_carry):
		_go_home(s)
	elif not s.crates.is_empty():
		# The second only if it's close by; greed has its limits.
		var next := _pick(at)
		if next.is_empty() or at.distance_to(next.pos) > 14.0:
			_go_home(s)

# ---------------------------------------------------------------- torch men and rocket men

## A lit torch or a banana launcher on the shoulder, so you can tell who to bonk first.
func _equip(s: Dictionary) -> void:
	var who: Node3D = s.who
	var holder: Node3D = who.get("visual") if who.get("visual") else who
	var colors={"fast":"ffd13e","heavy":"27344c","sniper":"20714d","second":"bb55df","thief":"292022","saboteur":"ed6b23"}
	if _standalone():
		colors.officer="e8a930"
		colors.elite="762339"
	if colors.has(s.kind):
		var title=front.co.scene.words(who,("TWO LIVES" if s.kind=="second" else s.kind.to_upper()),2.35,48.)
		preload("res://scripts/town/town_art.gd")._box(holder,Vector3(.61,.48,.42),colors[s.kind],Vector3(0,1,0))
		if s.kind in ["fast","thief"]: who.set_meta("pace",1.65)
		if s.kind=="heavy":
			who.set_meta("pace",.72)
			who.health.max_health*=2
			who.health.health=who.health.max_health
		if s.kind=="sniper": who.set_meta("marksman",true)
		if _standalone() and s.kind in ["heavy","sniper","elite"]:
			# CombatData is shared. Preserve the specialist's own kit when
			# a medic revives them without changing the next rifleman.
			who.stats=who.stats.duplicate()
			if s.kind=="sniper":
				who.stats.burst=1
				who.stats.burst_cycle=2.3
				who.stats.damage=16.
			if s.kind=="heavy":
				who.health.protection=.15
				who.stats.protection=.15
				who.stats.health=who.health.max_health
		if _standalone() and s.kind=="saboteur":
			s.label=title
			s.bomb=Tactics.bundle(holder)
		if s.kind=="elite":
			who.set_meta("pace",1.2)
			who.health.max_health*=1.4
			who.health.health=who.health.max_health
			who.stats.health=who.health.max_health
	elif s.kind in ["snatcher","sergeant","cart"]:
		front.co.scene.words(who,{"snatcher":"CAPTOR","sergeant":"MEDIC","cart":"ARMOURED CART"}[s.kind],2.35,50.)
		if s.kind=="cart":
			var cart:=preload("res://scripts/town/town_art.gd").cart()
			holder.add_child(cart)
			cart.scale*=.72
			who.health.max_health=float(front.rules.cart_health)
			who.health.health=who.health.max_health
			who.set_meta("pace",front.rules.cart_speed)
			who.died.connect(func(_a):cart.hide())
		else:
			var art=preload("res://scripts/town/town_art.gd")
			art._box(holder,Vector3(.5,.48,.24),"de972e" if s.kind=="snatcher" else "9f2926",Vector3(0,1,-.24))
	elif s.kind == "torch":
		var t := Fire.torch()
		t.position = Vector3(0.32, 1.05, 0.25)
		t.rotation = Vector3(0.5, 0.0, -0.25)
		holder.add_child(t)
	else:
		var tube := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.11
		c.bottom_radius = 0.11
		c.height = 1.3
		tube.mesh = c
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("3f5a2e")
		tube.material_override = m
		var mouth := MeshInstance3D.new()
		var b: Mesh = Bananas.banana()
		mouth.mesh = b
		mouth.scale = Vector3.ONE * 1.6
		mouth.position = Vector3(0, 0.7, 0)
		tube.add_child(mouth)
		tube.position = Vector3(0.22, 1.62, 0.05)
		tube.rotation = Vector3(PI * 0.5, 0, 0)
		holder.add_child(tube)
	who.set_meta("raider", s.kind)

## Torch men walk to the field and throw a fire bottle at a growing plant, twice, then run.
func _ridge_fire(s: Dictionary,at: Vector2) -> void:
	var co: Node=front.co
	if s.bottles<=0:
		_go_home(s)
		return
	var target:=-1
	var best:=INF
	for i in co.s.grove.size():
		if co.s.grove[i]<0 or co.s.grove[i]>co.now()+240.: continue
		var d:=at.distance_to(co.ORIGIN+Road.plot(i))
		if d<best:
			best=d
			target=i
	if target<0:
		_go_home(s)
		return
	var goal: Vector2=co.ORIGIN+Road.plot(target)
	if best<7. and s.reload<=0:
		co.s.grove[target]=co.now()+float(front.rules.rebuild_hours)*60.
		Fire.blaze(world,VL.at(goal),9.,1.2)
		report.burned+=1
		report.local.ridge.burned+=1
		front.burn("ridge")
		s.bottles-=1
		s.reload=3.
		s.who.errand=[]
	elif s.get("tree",-1)!=target or s.who.errand.is_empty():
		s.tree=target
		s.who.errand=path_for(s.site,at,goal)
		if s.who.errand.is_empty(): s.who.errand=[VL.at(goal)]

func _torch_command(s: Dictionary, at: Vector2) -> void:
	var who = s.who
	if int(s.bottles) <= 0:
		_go_home(s)
		return
	var want: Dictionary = s.want
	if want.is_empty() or not town.plots[int(want.id)].planted or float(town.plots[int(want.id)].get("due", 0)) > 0:
		want = _pick_plant(at)
		s.want = want
		if want.is_empty():
			s.bottles = 0
			return
		who.errand = _walk(at, want.pos)
	if at.distance_to(want.pos) < 7.0 and float(s.reload) <= 0.0:
		who.errand = []
		var to: Vector3 = VL.at(want.pos) + Vector3.UP * 0.5
		var from: Vector3 = who.global_position + Vector3.UP * 1.6
		var i := int(want.id)
		Bananas.shot(world, from, to, func():
			Fire.blaze(world, to - Vector3.UP * 0.4, 9.0, 1.2)
			Sfx.play(world, "splat", to, -2.0, 0.2, 50.0)
			if town.burn_plot(i):
				report.local.port.burned+=1
				front.burn("port")
				report.burned += 1, 0.6)
		s.bottles = int(s.bottles) - 1
		s.reload = 3.0
		s.want = {}
	elif who.errand.is_empty():
		who.errand = _walk(at, want.pos)

func _pick_plant(at: Vector2) -> Dictionary:
	var taken := soldiers.filter(func(s):return not _standalone() or Tactics.in_ranks(s)).map(func(x): return x.want.get("id", -1) if x.get("kind", "") == "torch" else -1)
	var best := {}
	var best_d := INF
	for q in town.plots:
		if q.planted and float(q.get("due", 0)) <= 0.0 and not taken.has(int(q.i)):
			var d := at.distance_to(q.pos) - 6.0 * float(q.stage)   # the fullest plants first
			if d < best_d:
				best_d = d
				best = {"kind": "burn", "id": int(q.i), "pos": q.pos}
	return best

## Rocket men stop within range of something built and fire a banana rocket every few seconds:
## your towers and walls first, then the storehouse.
func _rocket_command(s: Dictionary, at: Vector2) -> void:
	var who = s.who
	var k: Dictionary = town.data().raid.kinds
	var aim := _rocket_target(at,s.site)
	if _standalone() and aim.is_empty():
		# With no buildings left, fire at an exposed defender. No tracking
		# through cover or homing after the round has left the tube.
		var nearest:float=float(k.rocket_range)
		for target in [world.player]+world.bodies.values():
			if not is_instance_valid(target) or not target.is_alive(): continue
			if target!=world.player and target.person.job!="guard": continue
			var gap:=at.distance_to(_local(target))
			if gap>nearest or gap<5. or who._sight_point(target)==null: continue
			nearest=gap
			aim={"pos":_local(target),"at":target.aim_point(),"site":s.site}
	if aim.is_empty():
		who.hold = false
		# The player can choose to leave the yard empty. Join the flag
		# assault when there is no structure to bombard.
		var plaza: Vector2=front.sites[s.site].plaza
		if who.errand.is_empty() and at.distance_to(plaza)>2.:
			who.errand=path_for(s.site,at,plaza)
		return
	if at.distance_to(aim.pos) > float(k.rocket_range):
		who.hold = false
		if who.errand.is_empty():
			who.errand = path_for(s.site,at,aim.pos)
		return
	who.hold = true
	who.errand = []
	if float(s.reload) > 0.0:
		return
	s.reload = float(k.rocket_reload)
	var to: Vector3 = aim.at
	var from: Vector3 = who.global_position + Vector3.UP * 1.7
	Sfx.play(world, "rifle", from, 2.0, 0.1, 80.0)
	if _standalone():
		var wall=world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,1))
		if wall: to=wall.position
		aim.battle_id=_battle_id
	Bananas.shot(world, from, to, _rocket_land.bind(to, aim), 3.2)

func _warehouse_door(at: Vector2) -> Vector2:
	var nearest:=Vector2.INF
	for door in town.storage_sites:
		if at.distance_squared_to(door)<at.distance_squared_to(nearest):
			nearest=door
	return nearest

func _rocket_target(at: Vector2,id:="port") -> Dictionary:
	var best := {}
	var best_d := INF
	var grid = world.main.get("build_grid") if world.get("main") else null
	if grid:
		for piece in grid.all_pieces():
			if not is_instance_valid(piece) or not piece.visible or float(piece.get("health")) <= 0.0:
				continue
			var p: Vector3 = piece.global_position
			if Road.north(p)!=(id=="ridge") or not piece.player_built: continue
			if _standalone() and not piece.track_damage: continue
			var d := at.distance_to(Vector2(p.x, p.z) - RL.CENTER)
			if d < best_d:
				best_d = d
				best = {"pos": Vector2(p.x, p.z) - RL.CENTER, "at": p + Vector3.UP, "piece": piece}
	var store: Vector2 = _warehouse_door(at) if id=="port" and town.civic.has("estate") else front.sites[id].depot
	if store.is_finite() and (best.is_empty() or at.distance_to(store) + 10.0 < best_d):
		best = {"pos": store, "at": VL.at(store) + Vector3.UP * 2.0, "store": true}
	if not best.is_empty(): best["site"]=id
	return best

func _rocket_land(to: Vector3, aim: Dictionary) -> void:
	var k: Dictionary = town.data().raid.kinds
	if _standalone():
		if not active or aim.get("battle_id",_battle_id)!=_battle_id: return
		report.blasted+=1
		report.local.port.blasted+=1
		world.main.estate.blast(to,float(k.rocket_radius),42.,"rocket")
		return
	Fire.boom(world, to, 1.3)
	Sfx.play(world, "impact_wood", to, 6.0, 0.1, 90.0)
	var id: String=aim.get("site","port")
	if not active or not report.local.has(id): return
	report.blasted += 1
	report.local[id].blasted+=1
	if aim.get("store", false):
		front.damage(id)
		if id=="port": town.blast_store()
		else: front.co.take_fruit(2)
	var grid = world.main.get("build_grid") if world.get("main") else null
	if grid:
		for piece in grid.all_pieces():
			if is_instance_valid(piece) and piece.global_position.distance_to(to) < float(k.rocket_radius):
				piece.take_damage(float(k.rocket_damage), to, Vector3.UP, {"source": "rocket"})
	for p in front.sites[id].town.present():
		if p.state != "bonked" and VL.at(p.pos).distance_to(to) < 2.5:
			front.sites[id].town.bonk(String(p.id))

func _still_there(want: Dictionary) -> bool:
	if want.is_empty():
		return false
	if want.kind == "crate":
		var c: Dictionary = town.crate(int(want.id))
		if _standalone() and c.get("at","")=="store" and not town.storage_sites.has(want.pos): return false
		return town.lootable(c)
	var q: Dictionary = town.plots[int(want.id)]
	return q.planted and q.get("due",0) <= 0 and int(q.stage) >= 2

## The nearest thing worth stealing that nobody else has their eye on.
func _pick(at: Vector2) -> Dictionary:
	var taken := soldiers.filter(func(s):return not _standalone() or Tactics.in_ranks(s)).map(func(s): return [s.want.get("kind", ""), s.want.get("id", -1)])
	var best := {}
	var best_d := INF
	var door:=_warehouse_door(at) if town.civic.has("estate") else Vector2.INF
	for c in town.crates:
		if not town.lootable(c) or taken.has(["crate", int(c.id)]):
			continue
		var pos: Vector2 = town.cart_pos() if c.at == "cart" else c.pos
		if c.at=="store" and town.civic.has("estate"):
			if not door.is_finite(): continue
			pos=door
		var d := at.distance_to(pos)
		if d < best_d:
			best_d = d
			best = {"kind": "crate", "id": int(c.id), "pos": pos}
	for q in town.plots:
		if q.planted and q.get("due",0) <= 0 and int(q.stage) >= 2 and not taken.has(["plant", int(q.i)]):
			var d: float = at.distance_to(q.pos) + 8.0   # cutting a bunch is work; crates first
			if d < best_d:
				best_d = d
				best = {"kind": "plant", "id": int(q.i), "pos": q.pos}
	return best

func _walk(from: Vector2, to: Vector2) -> Array:
	return Array(world.nav.path(from, to)).map(func(p): return VL.at(p))

func _home_from(at: Vector2) -> Array:
	var out: Array = []
	if at.y > -84.0:
		out = _walk(at, Vector2(0.0, -86.0))
	var foot := RL.bridge_foot()
	if at.y > foot.y - RL.CENTER.y:
		out.append(Vector3(foot.x, 0.0, foot.y))
	out.append(Vector3(foot.x, 0.0, foot.y - GONE - 12.0))
	return out

## For a soldier who has just come round (alien.gd).
func way_home(who: Node3D, out: Array) -> void:
	out.append_array(_escape(_local(who)) if who.has_meta("ridge") else _home_from(_local(who)))

## True when no resident of the site is standing to fight.
func _idle_site(id: String) -> bool:
	var site_town: RefCounted=town if id=="port" else front.sites[id].town
	for p in site_town.present():
		if p.get("job","")=="guard" and float(p.get("bonked",0))<=0.: return false
	return true

func _go_home(s: Dictionary) -> void:
	if s.has("bomb"): Tactics.disarm(s)
	s.erase("still")
	s.phase = "home"
	s.want = {}
	s.who.leaving = true
	s.who.cover = null
	s.who._stance(false)
	s.who.hold=false
	s.who.busy=false
	s.fetch=""
	s.who.errand = _escape(_local(s.who)) if s.site=="ridge" else _home_from(_local(s.who))

func retreat() -> void:
	if retreating:
		return
	retreating = true
	for q in reserves.values():
		report.ran+=q.size()
		q.clear()
	_turned = battle_time()
	Sfx.play_ui(self, "retreat", -5.0)
	for s in soldiers:
		if is_instance_valid(s.who) and s.who.is_alive() and s.phase != "home":
			_go_home(s)

func _on_knocked_out(who: Node, s: Dictionary) -> void:
	if s.has("bomb"):
		if s.has("fuse"): world.main.story.say("Saboteur stopped   •   Banana bomb disarmed",2.)
		Tactics.disarm(s)
		s.label.hide()
		s.kind="rifle"
		who.hold=false
		who.busy=false
	if who.get_meta("defender_ko",false): report.guard_kos=int(report.get("guard_kos",0))+1
	if s.kind=="second" and not s.revived and not retreating:
		s.revived=true
		who.set_meta("rally",true)
		report.knocked_out+=1
		return
	front.relinquish(s,false)
	report.knocked_out += 1
	knockout.emit()
	for id in s.crates:
		town.crate(int(id)).erase("soldier")
		town.crate_dropped(int(id), _local(who) + Vector2(0.6, 0.4) * float(s.crates.find(id) + 1))
		report.dropped += 1
	s.crates = []
	world.main.campaign.drop_from(who)
	if s.site=="port" and not report.get("orders_left",false) and town.civic.get("drops",[]):
		var bag=town.civic.drops.back()
		if not bag.has("orders"):
			var day=world.main.day
			var minute=int(day.raid_minute()) if is_finite(day.raid_minute()) else 1380
			bag.next_attack=day.clock.day+minute/1440
			bag.attack_time=minute%1440
			if town.civic.has("estate"):
				bag.attack_route=world.main.estate.route(bag.next_attack)
			else:
				bag.attack_route="River landing" if day.is_river() or (not day.second_pending() and day.dock_wave(bag.next_attack)) else "Plantation road"
		report.orders_left=true

## A soldier who was going to get up and fight, but has had enough (alien.gd): he leaves his bag too.
func bag_for(who: Node) -> void:
	if soldiers.any(func(s): return s.who==who): world.main.campaign.drop_from(who)

func _finish() -> void:
	active = false
	for s in soldiers:
		for id in s.crates:  # he was despawned with it
			town.crate_lost(int(id))
	soldiers.clear()
	if targets.has("ridge"): world.main.company.north.alarm=false
	if targets.has("port"): town.set_alarm(false)
	if garrison and town.civic.has("estate"):
		# A thief can escape with cargo while the flag is still safe.
		report.plaza_held = not town.civic.estate.failed
	over.emit(report)

# ---------------------------------------------------------------- saving

func save_state() -> Dictionary:
	var live: Dictionary={}
	for id in targets:
		live[id]=[]
		for s in soldiers:
			if s.site!=id or not is_instance_valid(s.who) or (not s.who.is_alive() and not s.who.has_meta("rally")) or s.who.is_queued_for_deletion(): continue
			var pos: Vector3=s.who.global_position
			live[id].append({"slot":s.get("guard_slot",-1),"pos":[pos.x,pos.y,pos.z],"hp":s.who.health.health if s.who.is_alive() else s.who.health.max_health*.5,"arrived":s.who.arrived,"kind":s.kind,"revived":s.revived,"bottles":s.bottles,"taken":s.get("taken",false),"returning":s.phase=="home","captive":s.get("captive",""),"crates":s.crates.duplicate()})
			if _standalone():
				var row:Dictionary=live[id].back()
				row.assignment=s.assignment
				row.approach=s.approach
				row.reload=s.reload
				if s.phase=="grab" and s.want:
					row.grab={"kind":s.want.kind,"id":s.want.id,"x":s.want.pos.x,"y":s.want.pos.y,"left":s.left}
				if s.has("fuse"):
					row.fuse=s.fuse
					row.bomb_at=[s.bomb_at.x,s.bomb_at.y,s.bomb_at.z]
		live[id].append_array(reserves[id])
	var kind:="river" if river else ""
	if garrison: kind="forest_garrison" if forest else ("dock_garrison" if river else "garrison")
	return {"raid_kind":kind,"active":active,"north":northern,"standing":standing(),"live":live,"retake":retake,"report":report.duplicate(true),"combat_minutes":combat_minutes,"started_at":started_at,"retreat":retreating,"turned":_turned}

func load_state(s: Dictionary) -> void:
	for x in soldiers:
		if is_instance_valid(x.who): director.despawn(x.who)
	soldiers.clear()
	targets.clear()
	reserves.clear()
	active=false
	northern=false
	retake=false
	front.player.visual.show()
	if not s.get("active",false): return
	# A save between the last knockout and the next AI tick still owes the
	# defense result. Restore its empty garrison so _finish emits it once.
	if int(s.get("standing",0))<=0 and not (town.civic.has("estate") and s.get("raid_kind","") in GARRISONS): return
	var order: Dictionary={}
	for id in s.get("live",{}):
		if s.live[id].size()>0: order[id]=s.live[id].size()
	if order.is_empty(): order["ridge" if s.get("north",false) else "port"]=int(s.standing)
	begin(order,s.get("retake",false),false,s.get("live",{}),s.get("raid_kind",""),int(s.get("report",{}).get("sent",0)))
	combat_minutes=float(s.get("combat_minutes",0.))
	started_at=float(s.get("started_at",world.clock.minute))
	report.merge(s.get("report",{}),true)
	sent=int(report.sent)
	retreating=s.get("retreat",false)
	_turned=float(s.get("turned",0))
	for key in report:
		if typeof(report[key])==TYPE_FLOAT: report[key]=int(report[key])
