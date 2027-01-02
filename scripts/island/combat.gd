extends Node3D
## Fighting is never instanced. Every raid runs on its target's actual land.
## Agents run the campaign's sight, cover, movement, firing and knockout code.
const Alien=preload("res://scripts/combat/alien.gd")
const Tactics=preload("res://scripts/town/raid_tactics.gd")
const Uniform=preload("res://scripts/anim/army_uniform.gd")
const Bananas=preload("res://scripts/fx/banana_fx.gd")
const RAID_DURATION=108.
var g
var waves={}
var bags=[]
var crew_hitboxes={}
var next_tick=0.
var data={"next_theft":1780.,"next_patrol":1680.,"raids":{},"ammo":0.}
var active:bool:
	get:
		if waves: return true
		for i in range(1,5):
			if angry(g.firms[i]) and nearby(i): return true
		return false

# The workers retain their animated world representations. A body exists only
# during contact, so casualties and available jobs reference the same employee.
class Defender extends StaticBody3D:
	var combat
	var worker
	var firm
	var hp=58.
	func aim_point():return global_position+Vector3.UP*1.18
	func head_point():return global_position+Vector3.UP*1.63
	func is_alive():return hp>0. and not is_queued_for_deletion()
	func take_damage(n,_p=Vector3.ZERO,_v=Vector3.ZERO,info={}):
		if not is_alive():return
		if info.get("source")==combat.g.survivor:
			if not firm.id or not combat.can_hit(firm): return
			combat.provoke(firm)
		hp-=n
		if hp<=0.:
			collision_layer=0
			worker.down=combat.time()+45.
			combat.g.notify(worker.name+" knocked down",firm.id)
			Bananas.splat(self,aim_point(),Vector3.UP,true)

func setup(game):
	g=game
	process_mode=Node.PROCESS_MODE_PAUSABLE
	for f in g.firms:
		f.merge({"hostile_until":0.,"retaliate":0.,"robbed_until":0.,"heat":0,"defenses":0,"raided":0})
		if f.id: f.merge({"founder_unit":{"id":0,"job":"guard","name":f.name}})

func time():
	return g.turns.time() if g.get("turns") else g.now

func nearby(i):
	var p=g.survivor.global_position
	return g.land.center(i).distance_to(p)<48. or g.land.owned(g.firms[i],g.land.cell(i,p))

# The player can join any port's defense. On leaving it, stop even soldiers
# hunting the last known position or firing from cover from following along.
func sync_target(i,present):
	var group="port_"+str(i)
	if g.survivor.is_in_group(group)==present:return
	if present:
		g.survivor.add_to_group(group)
		return
	g.survivor.remove_from_group(group)
	if not waves.has(i):return
	for a in waves[i].soldiers:
		if not is_instance_valid(a) or not a.is_alive() or a.target!=g.survivor:continue
		a.target=null
		a._release_spot()

func angry(f):
	return f.hostile_until>time()

func provoke(f):
	if not f.id:return
	if g.get("turns") and g.turns.ally==f.id:
		g.turns.ally=-1
		g.notify("Alliance broken")
	if not angry(f):
		g.notify(f.name+" • Guards alerted. Expect a reprisal.")
		f.heat+=1
		if not f.retaliate: f.retaliate=time()+randf_range(110.,230.)
	f.hostile_until=time()+260.
	g.changed()

func can_hit(f):
	return not g.get("turns") or (g.turns.phase=="Offensive" and g.turns.target==f.id)

func damage_building(f,b,amount,player_hit=true):
	if b.hp<=0. or amount<=0.:return
	if player_hit:
		if not f.id or not can_hit(f):return
		provoke(f)
	b.hp=maxf(0.,b.hp-amount)
	if b.hp==0.:
		g.land.revision+=1
		g.notify(g.land.title(b)+" disabled  •  Repair in Build",f.id)
		Bananas.splat(self,g.land.point(f,b)+Vector3.UP*.6,Vector3.UP,true)
	g.changed()

func remaining(i):
	if not waves.has(i):return 0
	return waves[i].soldiers.filter(func(a):return is_instance_valid(a) and not a.is_queued_for_deletion() and a.is_alive()).size()+waves[i].reserve.size()

func roster(day,major,small):
	var n=mini(16,4+2*day)
	if major:n+=8
	if small:n=3+mini(day/3,4)
	var result=[]
	for spec in [[2,"thief"],[3,"sniper"],[4,"heavy"],[5,"saboteur"],[6,"rocket"],[7,"elite"]]:
		if result.size()<n-1 and day>=spec[0]:
			result.append(spec[1])
	if major:result.append_array(["officer","heavy","saboteur"])
	while result.size()<n:result.append("rifle")
	return result

func raid(i,source=-1,small=false,night=0):
	if waves.has(i): return false
	var f=g.firms[i]
	var day=night if night else g.day
	var major=not small and day%5==0
	var sides=[randi_range(0,3)]
	if major:sides=[0,1,2,3]
	var kinds=roster(day,major,small)
	if not small and f.get("arms_sold",false): kinds.append("rifle")
	if source>=0:kinds[0]="thief"
	var company="Government" if source<0 else g.firms[source].name
	waves[i]={"source":source,"day":day,"soldiers":[],"reserve":Tactics.muster(kinds,sides),"end":time()+(145. if major else RAID_DURATION),"next":time(),"loot":0,"major":major,"start":time()}
	var word="offensive" if major else "raid"
	g.notify("%s %s  •  %s  •  %d attackers"%[company,word,"Your port" if i==0 else f.name,kinds.size()])
	if not i:g.paused=false
	return true

func spawn(i,w,slot):
	var order=w.reserve.pop_front()
	var role=order.kind
	var off=(slot%6-2.5)*2.2
	var p=Vector3(off,0,-34.)
	match order.approach:
		1:p=Vector3(-37.,0,off)
		2:p=Vector3(37.,0,off)
		3:p=Vector3((slot%3-1)*1.55,0,37.-slot%4*1.4)
	var a=Alien.new()
	a.name="Raid_%d_%d"%[i,slot]
	a.position=g.land.center(i)+p.rotated(Vector3.UP,g.land.yaw(i))+Vector3.UP*.2
	a.enemy_group="port_"+str(i)
	a.setup("assault",g.land.center(i))
	a.assignment=order.assignment
	a.role="support" if a.assignment=="support" else "rush"
	a.officer=role=="officer"
	a.punch=clampf(.22+w.day*.058,.28,.94)
	a.set_meta("duty",role)
	a.set_meta("act",time()+randf_range(2.,5.))
	add_child(a)
	if role!="rifle":Uniform.equip(a,role)
	if role=="thief":a.set_meta("pace",1.28)
	if role=="heavy":
		a.set_meta("pace",.72)
		a.health.max_health*=2.
		a.health.protection=.15
	if role=="sniper":
		a.set_meta("marksman",true)
		a.stats=a.stats.duplicate()
		a.stats.merge({"burst":1,"burst_cycle":2.3,"damage":16.},true)
	if w.day==1:a.health.max_health=38.
	a.health.health=a.health.max_health
	if a.assignment=="raider":a.blinkers=5.
	if w.source>=0:
		a.rig.fabric.set_instance_shader_parameter("coat_dye",g.firms[w.source].color)
	if role!="rifle" or w.source>=0:
		tag(a,role.capitalize() if w.source<0 else g.firms[w.source].name,Color("ffbc72"),2.38)
	a.health.died.connect(knockout.bind(a,i))
	w.soldiers.append(a)

func tag(host,words,color,height):
	var l=Label3D.new()
	l.text=words
	l.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size=34
	l.outline_size=8
	l.position.y=height
	l.modulate=color
	l.visibility_range_end=34.
	host.add_child(l)
	return l

func knockout(info,a,i):
	a.set_meta("gallery",true) # use the existing leave-after-recovery animation
	var me=info.get("source")==g.survivor
	if not me and not info.get("defender",false):return
	var f=g.firms[0 if me else i]
	f.stats.kills+=1
	g.award(f,1.)
	if me or i==0:
		var bag=Node3D.new()
		add_child(bag)
		bag.position=a.position+Vector3.UP*.12
		preload("res://scripts/town/town_art.gd")._box(bag,Vector3(.58,.32,.34),"b6803e",Vector3.ZERO)
		tag(bag,"E  •  Supplies",Color("fff597"),.48)
		bags.append({"node":bag,"until":time()+180.})

func plan_night(night):
	var start=(night-1)*1440.
	var rivals=[1,2,3,4]
	rivals.shuffle()
	# Home first, then one rival per window. Even a full fifth-night
	# defense leaves time to reach the last fight before dawn.
	for i in 5:
		if g.firms[i].raided>=night or data.raids.has(i):continue
		var at=randf_range(1350.,1410.) if not i else 1410.+70.*rivals.find(i)+randf_range(0.,70.)
		data.raids[i]={"night":night,"at":start+at}

func schedule():
	var night=g.day if g.minute>=1350. else g.day-1
	if (g.minute>=1350. or g.minute<360.) and night>0 and data.get("planned",0)<night:
		plan_night(night)
		data.planned=night
	for f in g.firms:
		# A late theft may still be in progress at midnight. Keep the
		# government's original roster and landing until the port clears.
		var pending=data.raids.get(f.id)
		if pending and time()>=pending.at and raid(f.id,-1,false,pending.night):
			f.raided=pending.night
			data.raids.erase(f.id)
	# Day patrols must clear before the first scheduled landing.
	if time()>=data.next_patrol and g.minute>=360. and g.minute<1350.-RAID_DURATION:
		if raid(randi()%5,-1,true):data.next_patrol=time()+randf_range(720.,2100.)
	if g.minute>=1350.-RAID_DURATION and g.firms[0].raided<g.day:return
	if time()>=data.next_theft:
		if raid(0,randi_range(1,4),true):data.next_theft=time()+randf_range(1200.,3300.)
	for f in g.firms:
		if f.retaliate>0. and time()>=f.retaliate and raid(0,f.id,true):f.retaliate=0.

func tick(_minutes,automatic=true):
	if time()<next_tick:return
	next_tick=time()+.32
	if automatic: schedule()
	for i in waves.keys():
		var w=waves[i]
		if time()>=w.end or not remaining(i):
			finish(i,w)
			continue
		if w.reserve and time()>=w.next and remaining(i)-w.reserve.size()<8:
			w.next=time()+1.4
			spawn(i,w,w.soldiers.size())
		for a in w.soldiers:
			if is_instance_valid(a) and not a.is_queued_for_deletion() and a.is_alive(): act(g.firms[i],w,a)
	for f in g.firms:
		var present=nearby(f.id)
		sync_target(f.id,present)
		var battle=waves.has(f.id) or (f.id and angry(f) and present)
		sync_crew(f,battle or (present and f.id!=0))
		if battle:defend(f)
	for j in range(bags.size()-1,-1,-1):
		if bags[j].until<time() and not g.get("turns"):
			bags[j].node.queue_free()
			bags.remove_at(j)

func finish(i,w):
	var f=g.firms[i]
	var held=remaining(i)==0 and w.loot==0
	if held:
		f.defenses+=1
		g.award(f,5.)
	for a in w.soldiers:
		if is_instance_valid(a) and a.is_alive():a.queue_free()
	waves.erase(i)
	if i==0 or nearby(i):
		var outcome="Held" if held else "Raiders withdrew"
		if i==0: data.outcome=outcome+" • %d crates lost"%w.loot
		var text="%s   •   %d crates lost"%[outcome,w.loot]
		if i==0:
			var report=g.land.damage_report(f)
			if report.damaged: text+="   •   Repairs $%d   [L]"%report.cash
		else: text=f.name+"   •   "+text
		g.notify(text)

func sync_crew(f,visible_party):
	var i=f.id
	if not crew_hitboxes.has(i):crew_hitboxes[i]={}
	var bodies=crew_hitboxes[i]
	var seen=[]
	if visible_party and g.crew and g.crew.has_method("actor"):
		var list=f.workers.duplicate()
		if i:list.append(f.founder_unit)
		for w in list:
			if w.get("down",0)>time():continue
			var actor=g.crew.actor(i,w.id)
			if not is_instance_valid(actor) or not actor.visible:continue
			seen.append(w.id)
			if not bodies.has(w.id):
				var proxy=Defender.new()
				proxy.combat=self
				proxy.firm=f
				proxy.worker=w
				# The revolver traces world + layer 4. Army rifles also trace
				# layer 2, so friendly workers stay out of the player's sights.
				proxy.collision_layer=4 if i else 2
				proxy.collision_mask=0
				var shape=CollisionShape3D.new()
				shape.shape=CapsuleShape3D.new()
				shape.shape.radius=.35
				shape.shape.height=1.78
				shape.position.y=.89
				proxy.add_child(shape)
				add_child(proxy)
				proxy.add_to_group("port_"+str(i))
				bodies[w.id]=proxy
			bodies[w.id].global_position=actor.global_position
	for id in bodies.keys():
		if id not in seen:
			bodies[id].queue_free()
			bodies.erase(id)

func defend(f):
	var i=f.id
	var foes=[]
	if i and angry(f) and not g.survivor.dead and nearby(i):foes.append(g.survivor)
	if waves.has(i):
		for a in waves[i].soldiers:
			if is_instance_valid(a) and not a.is_queued_for_deletion() and a.is_alive():foes.append(a)
	if foes.is_empty():return
	for body in crew_hitboxes[i].values():
		var w=body.worker
		if w.job=="guard" and body.is_alive():
			guard_fire(w,body.aim_point(),foes,30.,15.+g.skill(f,"guard")*2.,2.1,body)
	var staffed=g.worker(f,"guard")
	for b in f.buildings:
		if b.hp<=0. or b.key not in ["tower","hand_peel","auto_peel","mortar"]:continue
		if b.key=="auto_peel" and not g.count(f,"generator"):continue
		if b.key=="tower" and not staffed:continue
		var site=g.builder.sites.get("%d/%d"%[i,b.id])
		if not is_instance_valid(site):continue
		var from=g.land.point(f,b)+Vector3.UP*(site.get_meta("height",2.)+.25)
		var dmg={"tower":28.,"hand_peel":18.,"auto_peel":35.,"mortar":90.}[b.key]
		var rate={"tower":2.2,"hand_peel":2.9,"auto_peel":1.4,"mortar":6.}[b.key]
		guard_fire(b,from,foes,g.land.DEFENSE_RANGE[b.key],dmg,rate*b.max_hp/maxf(b.hp,1.),site)

func guard_fire(unit,from,foes,reach,power,delay,body):
	if time()<unit.get("ready_at",0.):return
	var nearest=null
	var arc=unit.get("key","")=="mortar"
	for a in foes:
		if not a.is_alive():continue
		var d=from.distance_to(a.aim_point())
		if d>=reach or (arc and d<g.land.MORTAR_MIN):continue
		var hit=ray(from,a.aim_point(),body)
		if not arc and hit:continue
		nearest=a
		reach=d
	if nearest:
		unit.ready_at=time()+delay
		if unit.has("job"): unit.aim_at=nearest.aim_point()
		Bananas.shot(self,from,nearest.aim_point())
		nearest.take_damage(power,nearest.aim_point(),Vector3.UP,{"source":body,"defender":true})

func ray(from,to,body):
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,1,[body.get_rid()]))

# Routine patrols fight the defenders and breach fortifications. Troops
# looking for cargo head to storage. Save indiscriminate destruction for
# the fifth-night offensive. Sabotage can still cause collateral damage.
func raid_objective(key,major,role,looter):
	if key=="dirt": return false
	if major or key in g.land.DEFENSE_RANGE or key in ["wall","stone_wall","generator"]: return true
	if key=="road": return role=="saboteur"
	return looter and key in g.land.STORE_TYPES

func act(f,w,a):
	if a.global_position.y<12. or not g.island.allowed(a.global_position):
		a.global_position=g.land.dock(f.id)+Vector3.UP*.15
		a.velocity=Vector3.ZERO
	if time()<a.get_meta("act"):return
	a.set_meta("act",time()+1.7)
	var role=a.get_meta("duty")
	var looter=a.assignment=="raider" or w.source>=0
	var best=INF
	var victim={}
	for b in f.buildings:
		if b.hp<=0. or not raid_objective(b.key,w.major,role,looter):continue
		var priority=0.
		if role=="saboteur":
			if b.key in ["generator","road","tower"]:priority=-48.
		elif looter and b.key in g.land.STORE_TYPES:priority=-80.
		var distance=g.land.point(f,b).distance_to(a.position)+priority
		if distance<best:
			victim=b
			best=distance
	if not victim:
		a.errand=[]
		a.goal=g.land.center(f.id)
		return
	var goal=g.land.point(f,victim)
	a.goal=goal
	# Normal marching stops four metres short, beyond both grabbing and
	# breaching range for small buildings and roads.
	a.errand=[goal]
	var target=goal+Vector3.UP*.95
	var start=a.aim_point()
	var hit=ray(start,target,a)
	if hit:
		if not hit.collider.has_meta("building_id") or hit.collider.get_meta("firm_id")!=f.id:return
		victim=hit.collider.site
		if not raid_objective(victim.key,w.major,role,looter): return
		target=hit.position
	var d=start.distance_to(target)
	if looter and role!="saboteur" and victim.key in g.land.STORE_TYPES and d<2.7:
		var taken=steal(f,w.source,3)
		if taken:
			w.loot+=taken
			a.queue_free()
			return
	if role=="saboteur" and d<2.4:
		Bananas.splat(self,target,Vector3.UP,true)
		for b in f.buildings:
			if b.id==victim.id or g.land.point(f,b).distance_to(target)<5.:damage_building(f,b,105.,false)
		a.take_damage(500.)
		return
	if d<2.7:
		damage_building(f,victim,14.,false)
		Bananas.shot(self,start,target)
	elif role=="rocket" and d<32.:
		a.set_meta("act",time()+10.)
		a.launcher_target=target
		a.launcher_pose=1.3
		Bananas.shot(self,start,target,Callable(),2.)
		damage_building(f,victim,65.,false)
		Bananas.splat(self,target,Vector3.UP,true)

func steal(f,who,limit):
	var n=mini(limit,maxi(0,f.crates-f.cart_load)+f.dock_crates)
	if who>=0:
		var destination=g.firms[who]
		n=mini(n,maxi(0,g.economy.capacity(destination)-destination.crates-destination.dock_crates))
		destination.stats.stolen+=n
		g.economy.consume(f,n,destination)
	else:
		g.economy.consume(f,n)
	g.changed()
	return n

func offer():
	var p=g.survivor.global_position
	for bag in bags:
		if p.distance_to(bag.node.position)<3.4:return ["E  •  Collect supplies",bag]
	var home=g.firms[0]
	var room=g.land.get_at(home,g.land.cell(0,p))
	if room and room.hp>0 and room.get("stories",0)>0:
		var offset=(p-g.land.point(home,room)).rotated(Vector3.UP,-room.rot*PI*.5)
		var level=clampi(floori(offset.y/3.04),0,room.stories)
		if absf(offset.x)<1.6 and absf(offset.z)<2.:
			var next=level+1 if level<room.stories else 0
			return ["E   •   Ladder to floor %d"%(next+1),{"ladder":g.land.point(home,room)+Vector3.UP*(.24+next*3.04)}]
	if p.distance_to(g.land.dock(0))<6.:
		if g.survivor.ammo.get("bananas",0)>=72:return ["Revolver reserve full",{}]
		if time()<data.ammo:return ["Resupply during battle or next day" if g.get("turns") and g.turns.phase=="Planning" else "Dock resupply in %d s"%ceili((data.ammo-time())/1.5),{}]
		return ["E  •  Refill revolver reserve",{}]
	for f in g.firms:
		if not f.id or not can_hit(f):continue
		if g.get("turns"):
			if not g.turns.captured:
				for w in f.workers:
					var actor=g.crew.actor(f.id,w.id)
					if w.get("down",0.)>time() and is_instance_valid(actor) and p.distance_to(actor.position)<3.4:
						return ["E   •   Capture "+w.name,{"prisoner":w,"firm":f}]
			if g.turns.charges>0 and p.distance_to(g.land.dock(f.id))<6.:
				for s in f.ships:
					if s.back<=g.now: return ["E   •   Sink "+g.market.ships[s.kind].title+"   •   One charge",{"sink":s,"firm":f}]
		var near=p.distance_to(g.land.dock(f.id))<5.
		for b in f.buildings:
			if b.key in g.land.STORE_TYPES and p.distance_to(g.land.point(f,b))<2.3+1.6*maxi(b.w,b.h):near=true
		if near:
			if f.robbed_until>time():return ["Port locked down",{}]
			return ["E  •  Rob "+f.name+"   /   Guards will retaliate",f]
	return ["",{}]

func prompt():
	if g.survivor.dead:return "Enter  •  Recover at the dock"
	var text=offer()[0]
	if not text and g.get("island") and g.island.has_method("wood_prompt"): return g.island.wood_prompt()
	return text

func handle(event):
	if g.survivor.dead:return false
	if not (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_E):return false
	var action=offer()
	var item=action[1]
	if not action[0] and g.get("island") and g.island.has_method("chop"): return g.island.chop()
	if not action[0].begins_with("E"):return false
	if item.has("ladder"):
		g.survivor.position=item.ladder
		g.survivor.velocity=Vector3.ZERO
	elif item.has("sink"):
		if g.market.sink(item.firm,item.sink):
			g.turns.charges-=1
			Bananas.splat(self,g.land.dock(item.firm.id)+Vector3.UP,Vector3.UP,true)
			g.notify("Ship sunk   •   Dock cargo exposed")
	elif item.has("prisoner"):
		if g.economy.transfer(item.firm,g.firms[0],item.prisoner):
			g.turns.captured=true
			g.notify(item.prisoner.name+" captured   •   Check beds and supplies")
	elif item.has("node"):
		g.credit(g.firms[0],8,"Raid supplies")
		g.survivor.add_ammo("bananas",8)
		item.node.queue_free()
		bags.erase(item)
		g.notify("+$8   •   +8 bananas")
	elif item:
		provoke(item)
		item.robbed_until=time()+420.
		var n=steal(item,0,6)
		var cash=mini(60,floori(item.cash*.08))
		if cash>0 and g.pay(item,cash,"Robbery"):g.credit(g.firms[0],cash,"Stolen from "+item.name)
		g.notify("Taken   •   $%d and %d crates   •   Guards alerted"%[cash,n])
	else:
		var rounds=mini(36,72-g.survivor.ammo.get("bananas",0))
		g.survivor.add_ammo("bananas",rounds)
		data.ammo=time()+60.
		g.notify("+%d bananas"%rounds)
	return true
