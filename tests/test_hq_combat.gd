extends SceneTree
const Combat=preload("res://scripts/hq/combat.gd")
class Home extends Node3D:
	var s={"seed":3,"week":1,"people":[],"buildings":[],"ammo":200,"cash":1500,"metal":10,"wood":20,"kills":0}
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
	check(c.warning_hours()==12,"Radio")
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
	check(person.person.status=="captured","Capture after timeout")
	var before=[g.s.cash,g.s.metal,g.s.wood,g.s.ammo,g.stock]
	for a in c.foes:c.damage(a,2)
	check(before==[g.s.cash,g.s.metal,g.s.wood,g.s.ammo,g.stock],"Knockouts grant no money, materials, ammo or crates")
	c.frame(.033)
	check(g.result and not c.running and c.raid.due>g.stamp,"Successful defense schedules following raid")
	c.ransom(2)
	check(g.s.people[1].status=="active" and g.s.cash==1300,"Prisoner exchange once")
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
		check(c.friends.size()==(2 if kind=="palace" else 1),"Party in "+kind)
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
		c.frame(.033)
		check(g.result and not c.running,"Victory in "+kind)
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
	print("SUMMARY ",fails," errors")
	g.queue_free()
	await process_frame
	await process_frame
	quit(fails)
