extends Node3D
## A compact coastal prologue. Only checkpoints and crew choices persist.
const Coast=preload("res://scripts/town/coastal_art.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Guest=preload("res://scripts/town/bystander.gd")
const VL=preload("res://scripts/world/village_layout.gd")
const Emilio=Vector3(56,1.15,66)
const Radio=Vector3(156,1.15,55)
const Nest=Vector3(156,1.15,66)
const Dock=Vector3(156,1.15,98)
const CREW=[["Nico","shipper","Sales"],["Nena","farmer","Farming"],["Paco","guard","Guard"],["Lola","logger","Wood"],["Inés","miner","Mining"]]
var g
var c:Dictionary:
	get:return g.town.civic
var phase:String:
	get:return c.get("bay","")
	set(v):c.bay=v
var gun
var watch:=[]
var fleet:=preload("res://scripts/town/landing.gd").new()
var supplies:=Node3D.new()
var pennant
var prepared:=false
var retry:=false
var guests:=Node3D.new()

func setup(game):
	g=game
	add_child(fleet)
	add_child(supplies)
	add_child(guests)

func restore():
	if not prepared:return
	if g.turrets.gun==gun and gun!=null:g.turrets.leave()
	fleet.reset()
	for a in watch:
		if is_instance_valid(a):g.main.director.despawn(a)
	watch.clear()
	for child in get_children():
		if child!=fleet:child.queue_free()
	gun=null
	guests=Node3D.new()
	supplies=Node3D.new()
	add_child(supplies)
	add_child(guests)
	retry=false
	prepared=false

func busy()->bool:
	return phase in ["fish","clear","radio","build","load","ready","fight","choose"]

func step()->Array:
	var target:=Nest
	var tip:=""
	match phase:
		"fish":
			target=Emilio
			tip="Follow the beach east from your dock • E to meet Emilio at Bahía Bonita"
		"clear":
			target=Radio
			tip="Beach patrol • %d left • C crouch • Q Split Second • E mark heads, click to fire"%watch.size()
			for a in watch:
				if is_instance_valid(a) and a.get_meta("boathouse")<3:
					target=a.global_position
					break
			if target==Radio:tip="Boathouse • %d left • Q then E to mark multiple heads before firing"%watch.size()
		"radio":
			target=Radio
			tip="Check the boathouse telegraph • E at the worktable"
		"build": tip="Hold E at the brass ring above the pier to build the Banana Gatling Gun"
		"load": tip="E at the gun • Feed both crates into the belt (%d/2)"%int(c.get("fed",0))
		"ready": tip="E to take the gun • Hold fire • Aim at soldiers, not the hulls"
		"fight": tip="Defend the pier • %d left • E dismount • R reload your revolver"%fleet.left()
		"choose":
			target=Radio
			tip="Return to the boathouse • Choose two people for your company"
	return ["bahia_"+phase,false,tip,target]

func interactions(add:Callable):
	if not prepared:return
	if phase in ["clear","fight"] and g.player.mag+g.player.reserve<=0:
		add.call("spare","Take six spare bananas",Vector2(Radio.x,Radio.z)-VL.RL.CENTER,4.,0.,g.player.add_ammo.bind("bananas",6),-5.)
	var prompt:=""
	var at:=Nest
	match phase:
		"fish":
			at=Emilio
			prompt="Talk to Emilio • The General’s catch"
		"radio":
			at=Radio
			prompt="Listen to the wire"
		"build":prompt="Assemble Banana Gatling Gun • Use Emilio’s parts"
		"load":prompt="Feed one crate • 75 bananas"
		"ready","fight":prompt="Man the Gatling • %d bananas"%gun.rounds
		"choose":
			at=Radio
			prompt="Meet the fishing crew"
		_:return
	add.call("bahia",prompt,Vector2(at.x,at.z)-VL.RL.CENTER,3.8,1. if phase=="build" else 0.,use,-6.)

func use():
	match phase:
		"fish":
			dialog("The General’s catch","YOU   We’re starting a banana company. Interested in paid work?\n\nEMILIO   I’d settle for keeping a fish. The General owns the boats, the catch and, apparently, this conversation. Three sentries along the beach. Three more in the boathouse. Those three stick together.\n\nYOU   We sent his collectors home in their underwear. Let’s see if these six are wearing matching pairs.","Clear the boathouse",begin)
		"radio":
			dialog("Two launches inbound","WIRE   Post silent. Send two launches with 15 men each. Retake the pier.\n\nEMILIO   We have a hand crank, six barrels and five crates of bananas. No weapons. No ammunition.\n\nYOU   Emilio, you just counted a hundred and fifty weapons.\n\nEMILIO   Then build it on the rise. We’ll carry the crates.","Take the parts",build_order)
		"build":
			phase="load"
			place_gun()
		"load":
			c.fed=int(c.get("fed",0))+1
			gun.rounds=75*int(c.fed)
			supplies.get_child(int(c.fed)-1).hide()
			if c.fed==2:
				phase="ready"
				g.main.story.say("Hold fire to crank. Two hits stop a soldier. Steel hulls shrug off bananas. Aim above the rail!",7.)
		"ready","fight":
			g.player.orbit.rotation=Vector3(-.035,PI,0)
			g.turrets.man(gun)
			if phase=="ready" and g.turrets.gun==gun:
				phase="fight"
				fleet.start(g,Dock)
		"choose":g.main.story.card.open(choices)

func dialog(title,body,button,action):
	g.main.story.card.open(func():return {"title":title,"who":"BAHÍA BONITA","text":body,"items":[{"text":button,"do":action}]})

func begin():
	g.main.story.card.close()
	phase="clear"
	g.player.add_ammo("bananas",18)
	g.main.story.say("Take the three beach sentries one at a time. C to crouch. Sprint + X slides into cover. Q slows time, E marks a head. One headshot knocks them out.",10.)

func build_order():
	g.main.story.card.close()
	phase="build"
	supplies.position=Nest+Vector3(2,0,0)

func choices()->Dictionary:
	var items:=[]
	var picks:=[]
	for i in CREW.size():
		var data=CREW[i]
		picks.append({"name":data[0]+" del Mar","on":i in c.get("crew",[]),"star":false,"levels":{data[1]:3}})
	g.main.company.competition.ui.volunteers(items,{"seats":2,"picks":picks},self)
	return {"title":"Our first partnership","who":"BAHÍA BONITA   /   %d%% OF CONTRACT SALES"%g.town.trade.partner_percent(),"text":"Choose two villagers to join your workforce. Confirming makes Bahía Bonita your first partner. The village keeps %d%% of every contract payment before expenses, even when you sell fruit grown at home.\n\nPartners keep their own farms. Send a driver to collect their harvest and protect their fields. Use Logistics to send a cart for fruit and fishing supplies. Build your new hires a cottage, then assign jobs in Settlement → Hiring."%g.town.trade.partner_percent(),"items":items,"width":870.}

func pick(i:int):
	if not c.has("crew"):c.crew=[]
	if phase!="choose":return
	if i in c.crew:c.crew.erase(i)
	elif c.crew.size()<2:c.crew.append(i)
	g.main.story.card.refresh()

func welcome():
	if phase!="choose" or c.get("crew",[]).size()!=2:return
	g.main.story.card.close()
	phase="home"
	guests.hide()
	c.shipping=true
	apply_crew()
	g.main.company.competition.refresh()
	g.community.earn("Bahía Bonita",15)
	g.main.story.wire.notice("BAHÍA BONITA   /   PARTNERS","%d%% share • Fishing supplies available in Logistics. Meet your two new hires by the bench in your plaza."%g.town.trade.partner_percent())

func apply_crew():
	for j in 2:
		var p=g.town.person(["nico","nena"][j])
		var data=CREW[int(c.crew[j])]
		p.name=data[0]+" del Mar"
		g.town.arrive_with(p,data[1],3)

func place_gun():
	if is_instance_valid(gun):return
	gun=preload("res://scripts/build/buildable.gd").new()
	add_child(gun)
	gun.position=Nest
	gun.setup(preload("res://scripts/build/piece_catalog.gd").get_def("hand_peel"))
	gun.head.rotation.y=PI
	gun.player_built=false
	gun.rounds=75*int(c.get("fed",0))

func _physics_process(dt):
	if not g or phase=="" or not g.world.live:return
	if not prepared:
		village()
		prepared=true
		if phase=="fight":
			phase="ready"
			g.main.story.say("Pier checkpoint • Mount the Gatling to retry the landing.",5.)
		if phase in ["load","ready","choose","home","race"]:place_gun()
		if phase in ["choose","home","race"] and c.has("pier_defended"):fleet.restore_loot(g,Dock)
		if phase in ["build","load"]:supplies.position=Nest+Vector3(2,0,0)
		for i in int(c.get("fed",0)):supplies.get_child(i).hide()
		if phase in ["home","race"]:
			for j in 2:g.town.person(["nico","nena"][j]).name=CREW[int(c.crew[j])][0]+" del Mar"
	if phase=="home":
		# The cottage opens the world. Crew move-in and raid protection have separate deadlines.
		var company=g.main.company
		var settled=g.quests.done("alcazar")
		if not company.competition.active and (settled or g.capital_beds().size()>=2):
			company.s.invited=true
			company.competition.launch()
			g.main.story.wire.notice("COTTAGE BUILT   /   THE ROAD IS OPEN","Meet the crew. Build a warehouse, buy a donkey cart and assign a farmer to the dock route. Three rival companies are on the move.")
		if settled and g.town.trade.contracts.any(func(o):return o.state=="done"):
			g.main.day.release_prologue()
			phase="race"
	guests.visible=phase in ["radio","choose"]
	if not busy() and fleet.crew.is_empty() and not fleet.boats.any(func(b):return b.wash.visible):return
	if g.player.dead:
		if phase in ["clear","fight"]:
			retry=true
			if phase=="fight":
				g.turrets.leave()
				fleet.reset()
				phase="ready"
				gun.rounds=150
				gun.health=gun.max_health
		return
	if retry:
		retry=false
		g.player.global_position=Nest+Vector3(0,.4,-2) if phase=="ready" else Emilio+Vector3(1,1,-2)
		g.player.add_ammo("bananas",12)
	if phase=="clear":
		if watch.is_empty():
			for i in 6:
				if int(c.get("coast_done",0)) & (1<<i):continue
				var spot:Vector3=[Vector3(81,1.3,62),Vector3(106,1.3,55),Vector3(131,1.3,64),Vector3(151.5,1.3,56.5),Vector3(156,1.3,57),Vector3(160,1.3,54)][i]
				var a=g.main.director.spawn_squad("assault",1,spot,spot,0.)[0]
				a.global_position=spot
				a.hold=true
				a._look=Vector3.BACK if i%2==0 else Vector3.RIGHT
				a.set_meta("boathouse",i)
				a.died.connect(sentry_down.bind(i))
				g.main.nights.lantern(a)
				watch.append(a)
		watch=watch.filter(func(a):return is_instance_valid(a) and a.is_alive())
		if watch.is_empty():
			phase="radio"
			g.main.story.wire.notice("BOATHOUSE   /   INCOMING SIGNAL","Someone is tapping on the line. Check the worktable.")
	fleet.advance(dt)
	if phase=="fight" and fleet.left()==0:
		g.turrets.leave()
		phase="choose"
		c.pier_defended=true
		pennant.material_override.set_shader_parameter("free_port",true)
		g.main.story.say("Bahía Bonita is free! Search the boats and pier for loot. Meet the crew at the worktable.",6.)

func sentry_down(a,i):
	g.main.company.competition.s.kos+=1
	c.coast_done=int(c.get("coast_done",0)) | (1<<i)
	g.drop_from(a)
	if i>=3:
		for other in watch:
			if is_instance_valid(other) and other.is_alive() and other.get_meta("boathouse")>=3:
				other._set_target(g.player)
				other.last_seen=g.player.global_position

func solid(at:Vector3,size:Vector3,color:String):
	var b:=StaticBody3D.new()
	add_child(b)
	b.position=at
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=size
	b.add_child(shape)
	Art._box(b,size,color,Vector3.ZERO)

func village():
	var harbor=preload("res://scripts/town/harbor_life.gd").new()
	add_child(harbor)
	harbor.workshop()
	harbor.net(128.,55.,5.3)
	harbor.net(166.,57.,4.)
	harbor.net(94.,61.,5.)
	harbor.pier()
	harbor.birds()
	for i in CREW.size():
		var visitor:=Guest.new()
		guests.add_child(visitor)
		visitor.setup(CREW[i][0],"villager_c" if i%2==0 else "villager_d",["be6839","f2af38","367658","bf5f76","417891"][i],Vector3(152+i*2,1.15,52.5),0,g.player)
	guests.hide()
	var guest:=Guest.new()
	add_child(guest)
	# Drying racks with silver catch, striped floats and a skiff at the strand.
	for x in [139,169]:
		for dx in [-2,2]:Art._tube(self,.065,.065,2.6,"603b26",Vector3(x+dx,2.42,59))
		Art._box(self,Vector3(4.4,.085,.085),"945a35",Vector3(x,3.5,59))
		for i in 7:
			var fish:=Vector3(x-1.6+.53*i,3.05+.1*sin(i),59)
			Art._tube(self,.14,.025,.8,"99c7cc",fish,Vector3(0,0,.14))
			Art._tube(self,.02,.16,.18,"457886",fish+Vector3(-.06,.41,0))
			Art._tube(self,.025,.025,.32,"724732",fish+Vector3(0,.45,0))
	for i in 4:
		var skiff:=Node3D.new()
		add_child(skiff)
		skiff.position=[Vector3(84,-.21,79),Vector3(137,-.21,79),Vector3(182,-.16,82),Vector3(118,-.14,99)][i]
		skiff.rotation.y=[.52,1.23,1.,-.73][i]
		skiff.scale=Vector3(.46,.87,.61)
		Coast.hull(skiff,"2f898e")
		for j in 3:Art._box(skiff,Vector3(4.6,.2,.6),"efcf89",Vector3(0,.96,-3+j*3))
		harbor.sail(skiff,i)
	var p=g.town.person("chencho")
	guest.setup("Don Emilio",p.art,"398c89",Emilio,0.,g.player)
	guest.fishing=preload("res://scripts/anim/angler.gd").new(guest.rig.sk)
	for x in [140,170,108]:
		var color="48a6a1" if x==140 else ("d67940" if x==108 else "e8b849")
		solid(Vector3(x,2.65,49),Vector3(6,3,5),color)
		Coast.cottage(self,x,49,color)
	solid(Vector3(156,3,51),Vector3(12,4,.25),"337d81")
	for side in [-1,1]:
		solid(Vector3(156+6*side,3,55),Vector3(.23,4.,8.),"388988")
		solid(Vector3(156+4*side,3.,59),Vector3(4,4,.23),"337d81")
		solid(Vector3(156+2*side,2.85,59.1),Vector3(.18,3.45,.26),"ffdca1")
		for j in 4:
			Art._box(self,Vector3(.13,3.67,.09),"2d7374",Vector3(156+side*(2.7+.82*j),3.,59.15))
		for z in [51,55,59]:
			solid(Vector3(156+6*side,3,z),Vector3(.32,4,.32),"633b29")
			Coast.beam(self,Vector3(156+6*side,3.55,z),Vector3(156+4.45*side,5,z),.17,"daa562")
		Art._box(self,Vector3(7.2,.28,10),"ba4331",Vector3(156+3.3*side,6,55),Vector3(0,0,-side*.32))
		for j in 10:
			Art._box(self,Vector3(7.2,.12,.08),"ec824d",Vector3(156+3.3*side,6.17,50.5+j),Vector3(0,0,-side*.32))
		Coast.beam(self,Vector3(156,7.2,60),Vector3(156+6.7*side,5,60),.25,"ffda91")
		for z in [70,75,82,101]:
			Art._tube(self,.2,.19,4,"6a4533",Vector3(156+3.45*side,.05,z))
			Art._tube(self,.22,.22,.18,"edc376",Vector3(156+3.45*side,1.85,z))
		Coast.rope(self,Vector3(156+3.45*side,1.8,70),Vector3(156+3.45*side,1.8,75))
		Coast.float_ring(self,Vector3(156+6*side,2.9,59.2))
		var start:=Vector3(156+6*side,4.65,59)
		var end:=Vector3(156+14*side,4.,52)
		Coast.rope(self,start,end,.7)
		for i in range(1,8):
			var t:=i/8.
			var pt:=start.lerp(end,t)-Vector3.UP*(2.8*t*(1.-t)+.28)
			Art._tube(self,.018,.31,.57,["ffbf38","1b9b96","ef5835"][i%3],pt,Vector3(0,t,0),3)
		harbor.lantern(Vector3(156+5.52*side,3.92,59.95))
	harbor.lantern(Vector3(156,4.14,55.72))
	Art._box(self,Vector3(12.5,.25,.31),"71412b",Vector3(156,4.96,59))
	Art._box(self,Vector3(7.4,1.13,.24),"15464b",Vector3(156,5.43,59.47))
	var signboard:=Label3D.new()
	add_child(signboard)
	signboard.text="BAHÍA BONITA"
	signboard.font_size=68
	signboard.pixel_size=.010
	signboard.modulate=Color("ffdf92")
	signboard.position=Vector3(156,5.48,59.64)
	solid(Vector3(156,4.63,59),Vector3(4,.82,.28),"276b65")
	for i in 9:
		for z in [51.,59.]:
			Art._box(self,Vector3(12.-1.3*i,.26,.18),"266c6a",Vector3(156,5.06+.225*i,z))
	solid(Vector3(156,1.72,55),Vector3(3,1.14,1),"97562f")
	Art._box(self,Vector3(.85,.55,.45),"26343b",Vector3(156,2.57,55))
	for pos in [Vector3(71,1.9,62),Vector3(76,1.9,58),Vector3(97,1.9,56),Vector3(119,1.9,63),Vector3(125,1.9,58),Vector3(143,1.9,64),Vector3(147,1.9,56),Vector3(158,1.9,60)]:
		solid(pos,Vector3(1.6,1.5,2.6),"ae703e")
		harbor.fish_crate(pos)
	solid(Vector3(156,.92,83.5),Vector3(7,.45,37),"75432a")
	preload("res://scripts/world/pier_timber.gd").deck(self,Vector3(156,1.14,83.5),Vector3(7,.045,37),118)
	for i in 24:
		var a:=i*TAU/24.
		Art._box(self,Vector3(.46,.07,.12),"ffcf39",Nest+Vector3(sin(a)*1.8,.05,cos(a)*1.8),Vector3(0,a,0))
	supplies.position=Radio+Vector3(2,0,0)
	for i in 2:Coast.crate(supplies,Vector3(0,0,i))
	Art._tube(self,.09,.07,9,"574338",Vector3(162,5.5,59))
	pennant=Coast.ensign(self,phase in ["choose","home","race"])
	harbor.batch(harbor)
	harbor.batch(self,pennant,185.)
