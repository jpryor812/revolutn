extends Node3D
## Launches finish their approach even when the last passenger has fled.
const Coast=preload("res://scripts/town/coastal_art.gd")
const Art=preload("res://scripts/town/town_art.gd")
const PASSENGERS=25
var boats:=[]
var crew:=[]
var g
var pier:Vector3
var elapsed:=0.

func start(game,at):
	g=game
	pier=at
	elapsed=0
	g.c.landing_size=PASSENGERS
	g.c.boat_loot=int(g.c.get("boat_loot",0)) & int(g.c.get("pier_loot",0))
	for side in [-1,1]:
		var boat=launch(side)
		board(boat)

func launch(side:int)->Dictionary:
	var at=pier
	# Hull, lights and wake are shared with the empty saved launches.
	var b:=StaticBody3D.new()
	add_child(b)
	b.position=Vector3(at.x+side*6,0,at.z+54+(9 if side==1 else 0))
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=Vector3(5,1.4,12)
	b.add_child(shape)
	Coast.launch(b,side)
	preload("res://scripts/town/harbor_life.gd").batch(b,null,220.)
	var lamp:=OmniLight3D.new()
	lamp.light_color=Color("ffe2a5")
	lamp.omni_range=10
	lamp.position.y=4
	b.add_child(lamp)
	var wash:=Node3D.new()
	b.add_child(wash)
	preload("res://scripts/town/bow_wave.gd").attach(wash,5.,12.,-.19)
	var boat={"body":b,"side":side,"wash":wash,"pending":{}}
	boats.append(boat)
	return boat

func board(boat:Dictionary):
	var b=boat.body
	var men=g.main.director.spawn_squad("assault",PASSENGERS,b.position,pier,0.)
	for i in men.size():
		var a=men[i]
		a.set_physics_process(false)
		var offset:=deck_offset(i)
		a.global_position=b.position+offset
		var man={"body":a,"boat":boat,"offset":offset,"hp":2,"state":"aboard","time":0.,"lane":i}
		crew.append(man)
		a.set_meta("landing",hit.bind(man))
		a._look=Vector3.FORWARD

func hit(m):
	if m.hp<=0:return
	m.body._flash=1.
	m.hp-=1
	if m.hp>0:return
	var a=m.body
	a.set_physics_process(false)
	a.collision_layer=0
	a.remove_from_group("aliens")
	a.remove_from_group("combatants")
	m.time=0.
	if m.state=="aboard" or (not m.get("landed",false) and absf(a.global_position.x-pier.x)>3.5):
		m.state="jump"
		m.jump_from=a.global_position
		m.stroke=preload("res://scripts/anim/overboard.gd").new()
		deck_bag(m)
	else:m.state="down"
	a.rig.set_gun("")
	a.rig.bareheaded=true
	a.rig.fabric.set_instance_shader_parameter("outfit",-1.)
	a.visual.rotation.x=0.
	g.main.company.competition.s.kos+=1
	g.main.hud.hitmarker("kill")

func deck_bag(m):
	var bit=slot(m.boat.side,m.lane)
	if int(g.c.get("pier_loot",0)) & bit: return
	g.c.landing_size=PASSENGERS
	g.c.boat_loot=int(g.c.get("boat_loot",0))|bit
	if m.boat.body.position.z<=pier.z-2.:
		leave_bag(m.boat.side,m.lane)
		return
	# Ride with the launch until the bag becomes reachable.
	var token=Node3D.new()
	m.boat.body.add_child(token)
	token.position=deck_offset(m.lane)
	g.works.dress_bag(token,true)
	m.boat.pending[m.lane]=token

func left()->int:
	return crew.filter(func(m):return m.hp>0).size()

func reset():
	for m in crew:
		if is_instance_valid(m.body):g.main.director.despawn(m.body)
	for b in boats:b.body.queue_free()
	boats.clear()
	crew.clear()

func landing_point(side:int,lane:int)->Vector3:
	return Vector3(pier.x+side*(2.54-.55*(lane%3)),pier.y+.02,pier.z+1-floori(lane/3.)*1.12)

func slot(side:int,lane:int)->int:
	return 1<<((lane if lane<10 else 20+lane-10)+(0 if side<0 else (10 if lane<10 else 15)))

func deck_offset(lane:int)->Vector3:
	return Vector3((lane%5-2)*.82,.76,-4.1+floori(lane/5.)*1.92+.38*(lane%2))

func leave_bag(side:int,lane:int):
	var bit:=slot(side,lane)
	var taken:=int(g.c.get("pier_loot",0))
	if taken & bit:return
	g.c.pier_loot=taken|bit
	var pos:=landing_point(side,lane)
	if int(g.c.get("boat_loot",0)) & bit:
		pos=Vector3(pier.x+side*6,0,pier.z-2.)+deck_offset(lane)
	g.drop(Vector2(pos.x,pos.z)-preload("res://scripts/world/ranch_layout.gd").CENTER,pos.y)

# A save made during the retreat must still contain each uncollected bag exactly once.
func restore_loot(game,at):
	g=game
	pier=at
	for side in [-1,1]:
		if not boats.any(func(b):return b.side==side):
			var boat=launch(side)
			boat.body.position.z=pier.z-2.
			boat.wash.hide()
		for i in int(g.c.get("landing_size",10)):leave_bag(side,i)

func advance(dt:float):
	elapsed+=dt
	for b in boats:
		if not b.wash.visible:continue
		b.body.position.z=move_toward(b.body.position.z,pier.z-2.,dt*2.65)
		b.wash.visible=b.body.position.z>pier.z-2.
		var wave=elapsed*2.35+b.side*1.9
		var swell=smoothstep(0.,7.,b.body.position.z-pier.z+2.)
		b.body.position.y=swell*(.26*sin(wave)+.065*sin(wave*1.7))
		b.body.position.x=pier.x+b.side*6+swell*.65*sin(wave*.59)
		b.body.rotation=Vector3(.049*sin(wave+.8),.025*sin(wave*.59),.085*cos(wave*.78))*swell
		if not b.wash.visible:
			for lane in b.pending:
				b.pending[lane].queue_free()
				leave_bag(b.side,lane)
			b.pending.clear()
	for m in crew.duplicate():
		var a=m.body
		if not is_instance_valid(a):
			crew.erase(m)
			continue
		var b=m.boat
		m.time+=dt
		var pos:Vector3=a.global_position
		var goal:=Vector3(pier.x+b.side*(.55+m.lane%3),pier.y,pier.z-13.-(m.lane/3)*1.35)
		var moored:bool=b.body.position.z<=pier.z-2.
		match m.state:
			"aboard":
				pos=b.body.to_global(m.offset)
				if moored and not m.has("boarded"):m.boarded=m.time
				if moored and m.time>=m.boarded+.45*(m.lane/5):
					m.distance=pos.distance_to(landing_point(b.side,m.lane))
					m.state="dock"
					m.time=0.
			"dock":
				if a.is_physics_processing():continue
				if not m.get("landed",false):
					var foot:=landing_point(b.side,m.lane)
					pos=pos.move_toward(foot,dt*5.)
					var across:=1.-pos.distance_to(foot)/maxf(.01,m.get("distance",1.))
					a.visual.position.y=.32*sin(PI*across)
					if pos.distance_to(foot)<.2:
						m.landed=true
						a.visual.position.y=0.
				else:pos=pos.move_toward(goal,dt*4.6)
				if pos.distance_to(goal)<.2:
					a.velocity=Vector3.ZERO
					a.hold=true
					a._look=Vector3.FORWARD
					a.set_physics_process(true)
			"jump":
				var u:=minf(1.,m.time/.95)
				pos=m.jump_from.lerp(Vector3(pier.x+10*b.side,-1.46,m.jump_from.z+1.),u)
				pos.y+=sin(u*PI)*2.
				a.visual.position.y=0.
				a.visual.rotation.y=lerp_angle(a.visual.rotation.y,-b.side*1.9,1.-exp(-9.*dt))
				a.visual.rotation.x=-1.18*smoothstep(.02,.74,u)+.43*smoothstep(.74,1.,u)
				m.stroke.dive=smoothstep(.0,.45,u)*(1.-smoothstep(.8,1.,u))
				if u>=1.:
					m.state="swim"
					# Keep the wake horizontal as the actor rolls with each stroke.
					m.foam=Node3D.new()
					a.add_child(m.foam)
					m.foam.rotation.y=atan2(-b.side*1.3,-4.3)
					preload("res://scripts/town/bow_wave.gd").attach(m.foam,.59,1.75,0.)
					m.time=0.
			"swim":
				pos+=Vector3(b.side*1.3,0,4.3)*dt
				m.stroke.phase=m.time*6.6
				pos.y=-1.45+.06*sin(m.stroke.phase*2.)
				a.visual.rotation.y=lerp_angle(a.visual.rotation.y,atan2(-b.side*1.3,-4.3),1.-exp(-6.*dt))
				m.foam.position=Vector3(.34*b.side,-.205-pos.y,1.)
				m.foam.scale=Vector3(1.0+1.25*exp(-m.time*4.),1.,1.)
				a.visual.rotation.x=-.65
				a.visual.rotation.z=.15*sin(m.stroke.phase)
				if m.time>=7.:
					g.main.director.despawn(a)
					crew.erase(m)
					continue
			"down":
				a.visual.position.y=0.
				a.visual.rotation.x=-1.5*smoothstep(0.,.32,m.time)*(1.-smoothstep(1.15,1.5,m.time))
				if m.time>=1.5:
					m.state="ashore"
					a.visual.rotation.x=0
					a.leaving=true
			"ashore":
				leave_bag(b.side,m.lane)
				m.state="escape"
				m.route=[Vector3(pier.x+b.side*2.45,1.15,65),Vector3(174,1.15,65-m.lane*.17),Vector3(192,0,22)]
			"escape":
				var way:Vector3=m.route[0]
				way.y=pos.y
				pos=pos.move_toward(way,dt*7.)
				if pos.z<63 or pos.x>174:pos.y=g.world._terrain.ground_height(pos.x,pos.z)
				if Vector2(pos.x-way.x,pos.z-way.z).length()<.25:
					m.route.pop_front()
					if m.route.is_empty():
						g.main.director.despawn(a)
						crew.erase(m)
						continue
		if m.state=="aboard":
			# Relative to the deck their boots are stationary.
			a.velocity=Vector3.ZERO
			a.visual.rotation.z=b.body.rotation.z+.02*sin(elapsed*2.+m.lane*.23)
			m.accum=m.get("accum",0.)+dt
			if m.accum>=.075:
				a._animate(m.accum)
				m.accum=0.
		elif m.state in ["swim","jump"]:
			m.accum=m.get("accum",0.)+dt
			var frame:=Engine.get_process_frames()
			if frame!=m.get("last_frame",-1) and (m.state=="jump" or (frame+m.lane)%2==0 or m.accum>.08):
				a.rig.update({"work_pose":m.stroke},m.accum)
				m.last_frame=frame
				m.accum=0.
		elif m.state!="down":
			a.visual.rotation.z=0.
			a.velocity=(pos-a.global_position)/maxf(dt,.001)
			if a.velocity.length()>.1:a._look=a.velocity.normalized()
			a._animate(dt)
		a.global_position=pos
