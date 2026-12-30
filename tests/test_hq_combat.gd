extends SceneTree
const Combat=preload("res://scripts/hq/combat.gd")
class Home extends Node3D:
	var s={"seed":3,"week":1,"people":[],"buildings":[],"ammo":60,"cash":1500,"metal":10,"wood":20,"kills":0}
	var mission=""
	var third=true
	var page=""
	var battle=false
	var paused=false
	var economy
	var land
	var combat
	var camera=Camera3D.new()
	var yaw=0.
	var build={"selected":""}
	var stamp=12.
	var revision=0
	var notice=""
	var last=""
	var result=false
	var stock=12
	func now():return stamp
	func _ready():
		economy=self
		land=self
		add_child(camera)
		camera.position=Vector3(0,4,17)
		combat=Combat.new()
		add_child(combat)
		combat.setup(self)
	func refresh():pass
	func pos(b):return Vector2(b.x,b.z)
	func ground(v):return Vector3(v.x,0,v.y)
	func height_at(_v):return 0.
	func aim_point():return camera.position-camera.global_basis.z*80
	func sites(kind):return s.buildings.filter(func(b):return b.kind==kind and b.hp>0 and b.progress>=1)
	func workers(role):return s.people.filter(func(p):return p.role==role and p.status=="active")
	func power(role):return workers(role).size()
	func note(words):last=words
	func show_page(key):page=key
	func earn(_n):pass
	func pay(n):
		if n>s.cash:return false
		s.cash-=n
		return true
	func consume_crates(n):
		var take=mini(stock,n)
		stock-=take
		return take
	func pause_event(title,_body,_actions):notice=title
	func start_home(kind,count):
		battle=true
		combat.start(kind,count)
	func finish_battle(won):
		result=won
		battle=false
	func add_building(kind,x,z):
		var b={"id":s.buildings.size()+1,"kind":kind,"x":x,"z":z,"progress":1.,"hp":100.}
		s.buildings.append(b)
		return b

var fails=0
func check(ok,words):
	print("PASS " if ok else "FAIL ",words)
	if not ok:fails+=1

func _initialize():run.call_deferred()

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	var g=Home.new()
	root.add_child(g)
	current_scene=g
	var c=g.combat
	g.s.people=[{"id":1,"role":"guard","level":3,"name":"Elena","status":"active"},{"id":2,"role":"farmer","level":1,"name":"Rafa","status":"active"}]
	check(c.hp==100 and c.warning_hours()==.5,"Default patrol warning")
	g.add_building("tower",3,-8)
	check(c.warning_hours()==2,"Watchtower")
	g.add_building("radio",-8,6)
	check(c.warning_hours()==6,"Radio")
	g.stamp=c.raid.due-5
	c.tick(.2)
	check(g.notice=="Government wire" and not c.running,"Advance wire")
	c.prepare_defenses()
	check(g.paused and g.page=="Defense" and "Space" in g.last,"Preparing defenses pauses and explains how to resume")
	g.paused=false
	g.page=""
	g.stamp=c.raid.due
	c.tick(.25)
	check(c.remaining()==6 and c.running and c.friends[0].tower,"Infantry arrive and a guard staffs the tower")
	for i in 20:c.frame(.033)
	check(c.foes[0].position.z>-79,"Soldiers advance")
	var rifle=c.foes[1]
	var old_pos=rifle.position
	var player_pos=c.player.position
	var friends=c.friends
	c.friends=[]
	c.player.position=Vector3(90,0,65)
	rifle.position=Vector3(90,0,21)
	rifle.tracking_founder=true
	rifle.cooldown=0.
	c.decide_enemy(rifle)
	check(rifle.cooldown==1. and c.RIFLE_ACCURACY==.33,"Regular infantry fire at 44 m with 33% base accuracy")
	check(not rifle.support and rifle.velocity.z>0.,"The vanguard keeps advancing while shooting")
	for frame in 29:rifle.pose(1./30.,g.camera)
	check(rifle.cooldown>0.,"Rifle cannot fire early")
	rifle.pose(1./30.,g.camera)
	check(rifle.cycling_rifle and rifle.cooldown==0.,"Rifle can fire again after 30 frames at 30 FPS")
	rifle.position=old_pos
	var rear=c.foes.back()
	var rear_pos=rear.position
	var rear_lane=rear.column_lane
	var clock=c.elapsed
	var cover=false
	var volley=false
	c.add_obstacle(Rect2(89.,22.,2.,2.),{},2.1)
	c.player.position=Vector3(90,0,40)
	rear.position=Vector3(87,0,21)
	rear.column_lane=0.
	rear.tracking_founder=true
	for frame in 240:
		c.elapsed+=1./30.
		if frame%4==0:c.decide_enemy(rear)
		c.march(rear,1./30.)
		rear.pose(1./30.,g.camera)
		if rear.tactics.phase=="duck" and c.obstructed(rear.position,c.player.position):cover=true
		if cover and rear.tactics.phase=="fire" and rear.recoil>0.:
			volley=true
			break
	check(rear.support and cover and volley,"Rear infantry shelter behind a boulder and emerge to provide covering fire")
	rear.tactics.release(c)
	rear.position=rear_pos
	rear.column_lane=rear_lane
	c.elapsed=clock
	c.hp=100
	c.rebuild()
	c.friends=friends
	c.player.position=player_pos
	var person=c.friends[1]
	c.damage(person,100)
	c.player.position=person.position
	var event=InputEventKey.new()
	event.keycode=KEY_E
	event.pressed=true
	c.input(event)
	check(person.person.status=="active" and person.hp==60,"Revive before capture")
	c.damage(person,100)
	c.rescue_clock(person,26)
	check(person.person.status=="down" and person.visible,"Time alone can never take a resident")
	var supporters=c.foes.filter(func(a):return a.support)
	check(supporters.size()==2,"Two of six provide covering fire")
	# Isolate one collector. Verify acquisition, motion under fire, escape
	# with the original actor and interception before reaching the road.
	for attempt in 2:
		var collector=c.foes[attempt]
		collector.position=person.position+Vector3(0,0,-9)
		collector.column_lane=0.
		collector.cooldown=0.
		collector.tracking_founder=true
		collector.exit_point=c.planar(person.position)+Vector2(0.,-20.)
		c.player.position=person.position+Vector3(3,0,0)
		c.decide_enemy(collector)
		check(collector.velocity.length()>0. and collector.recoil>0. and not collector.captive,"Approach the resident while shooting")
		for i in 125:
			c.elapsed+=.033
			if i%4==0:c.decide_enemy(collector)
			c.march(collector,.033)
			if collector.captive:break
		var pickup=person.position
		for i in 64:
			c.elapsed+=.033
			c.decide_enemy(collector)
			c.march(collector,.033)
			collector.pose(.033,g.camera)
			if collector.captive:c.Party.attach(c,collector)
		check(collector.captive==person and person.carrier==collector and person.visible and person.position.distance_to(pickup)>2 and person.position.y>.9 and not c.aid_target(),"Collector lifts the actual resident and runs away")
		if not attempt:
			c.damage(collector,2)
			check(person.person.status=="active" and not person.carrier and person.visible,"Intercepting the carrier releases the resident")
			c.damage(person,100)
			c.rescue_clock(person,6.)
		else:
			for i in 320:
				if not collector.hp:break
				c.elapsed+=.033
				c.decide_enemy(collector)
				c.march(collector,.033)
				if collector.captive:c.Party.attach(c,collector)
			check(person.person.status=="captured" and not person.visible and not collector.visible,"Only reaching the escape point completes a capture")
	var target=c.foes[2]
	target.position=Vector3(66,0,0)
	for y in [1.16,1.7]:
		check(c.shot_target(Vector3(66.27,y,3),Vector3(66.27,y,-3)).get("collider")==target,"A centered torso or head shot connects")
		check(not c.shot_target(Vector3(66.36,y,3),Vector3(66.36,y,-3)),"A 36 cm near miss no longer hits")
	var before=[g.s.cash,g.s.metal,g.s.wood,g.s.ammo,g.stock]
	for a in c.foes:c.damage(a,2)
	check(before==[g.s.cash,g.s.metal,g.s.wood,g.s.ammo,g.stock],"Knockouts grant no money, materials, ammo or crates")
	var last=c.foes.back()
	var at=last.position
	for i in 52:c.frame(.033)
	check(c.running and c.remaining()==0 and last.rig.is_down() and last.birds.size()==3,"Last knockout keeps spinning birds and fall visible")
	for i in 95:c.frame(.033)
	check(last.fleeing and last.rig.bareheaded and not last.rig.gun and last.birds.is_empty() and last.position.distance_to(at)>1.,"Soldiers stand back up and run away without hats or guns")
	for i in 55:
		if c.running:c.frame(.033)
	check(g.result and not c.running and c.raid.due>g.stamp,"Successful defense schedules following raid after the retreat")
	g.s.cash=499
	c.ransom(2)
	check(g.s.people[1].status=="captured" and g.s.cash==499,"Exchange requires the full ransom")
	g.s.cash=1500
	c.ransom(2)
	c.ransom(2)
	check(g.s.people[1].status=="active" and g.s.cash==1000,"Prisoner exchange costs $500 once")
	c.equip("ammo")
	check(g.stock==11,"Ammunition spends actual warehouse stock")
	g.add_building("armory",9,20)
	c.equip("rifle")
	check(g.s.wood==15 and g.s.metal==2 and c.raid.rifle,"Craft rifle with armory")
	var barricade=g.add_building("steel_wall",0,0)
	c.rebuild()
	check(c.obstructed(Vector3(0,0,1),Vector3(0,0,-1)),"Wall blocks fire")
	var eye=Vector3(0,1.62,-1.5)
	var camera=c.camera_point(eye,eye+Vector3.BACK*3.5)
	check(camera.z<0.,"Camera retracts before passing through a wall")
	c.break_site(barricade,100)
	check(barricade.hp==60,"Steel absorbs damage")
	c.break_site(barricade,200)
	check(barricade.hp==0 and not c.obstructed(Vector3(0,0,1),Vector3(0,0,-1)),"Ruin opens breach")
	for kind in ["village","cart","palace"]:
		g.mission=kind
		c.arena(kind)
		c.start(kind,8)
		check(c.friends.size()=={"palace":2,"cart":0,"village":1}[kind],"Party in "+kind)
		if kind=="village":
			var foe=c.foes[0]
			foe.position=Vector3(-17,0,-36)
			var goal=Vector3(-17,0,-17)
			for step in 330:
				if step%5==0:c.seek(foe,goal,4.)
				c.march(foe,.033)
				if foe.position.distance_to(goal)<1.:break
			check(foe.position.distance_to(goal)<1.,"Soldier routes around the first cottage")
			var splash=c.mortar_landing(Vector3(0,2,0),Vector3(0,-.1,-1).normalized(),110.)
			check(splash.y==0 and absf(splash.z+20)<1.,"Mortar misses splash on the ground")
		for i in 90:c.frame(.033)
		for a in c.foes:c.damage(a,2)
		for i in 210:
			if c.running:c.frame(.033)
		check(g.result and not c.running,"Victory after retreat in "+kind)
		c.arena("")
		await process_frame
	g.mission="palace"
	c.arena("palace")
	c.start("palace",36)
	for a in c.foes:c.damage(a,2)
	c.frame(.033)
	check(c.running and c.remaining()==18 and c.foes[0].position.x< -30 and c.foes[1].position.x>30,"Palace reserves flank from both gates")
	c.damage(c.player,150)
	for i in 315:
		if c.running:c.frame(.033)
	check(not c.running and not g.result,"Away defeat after recovery window")
	c.arena("")
	g.mission=""
	g.add_building("warehouse",-20,28)
	for kind in ["naval","pincer","thieves","saboteurs"]:
		g.start_home(kind,5)
		for i in 20:c.frame(.033)
		check(c.mode==kind and c.running,"Wave "+kind)
		c.resolve(false)
		await process_frame
	check(not g.result and not c.running and not c.friends and not c.foes,"Clean defeat")
	check(g.s.get("clean_defenses",0)==0,"No clean credit for captures, losses or away fights")
	var emplacement=g.add_building("gatling",8,-9)
	for post in g.sites("tower"):post.hp=0
	g.start_home("infantry",4)
	var gunner=c.friends[0]
	check(gunner.turret==emplacement,"Automatic duty assigns a guard to a Gatling")
	c.foes[0].position=gunner.position+Vector3(0,0,-8)
	var stock=g.s.ammo
	gunner.cooldown=0.
	c.decide_friend(gunner)
	check(g.s.ammo==stock-1 and gunner.cooldown>0,"Manned turret spends one banana")
	emplacement.hp=0
	c.foes[1].position=gunner.position+Vector3(0,0,-6)
	g.s.ammo=0
	gunner.cooldown=0.
	c.decide_friend(gunner)
	check(not gunner.turret and gunner.cooldown>0 and not g.s.ammo,"A guard leaves a destroyed turret and can fire with an empty stockpile")
	c.resolve(true)
	check(g.s.get("clean_defenses",0)==1,"Capture-free home victory counts once")
	print("SUMMARY ",fails," errors")
	g.queue_free()
	await process_frame
	await process_frame
	quit(fails)
