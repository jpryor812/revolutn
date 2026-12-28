extends Node3D
## Settlement campaign. No dependencies on the open world's save, clock or input.
const Catalog=preload("res://scripts/hq/catalog.gd")
const ROLES=["idle","farmer","builder","guard","scout","miner","lumberjack","salesperson","botanist","recruiter"]
const HOURS_PER_SECOND=168./720.
var save_path="user://estate-v1.save"
var s={}
var land
var build
var combat
var economy
var council
var town
var race
var ui
var page=""
var return_on_foot=false
var foot_yaw=0.
var third=false
var paused=false
var speed=1.
var mission=""
var battle=false
var pending=[]
var camera=Camera3D.new()
var yaw=0.
var pitch=-.13
var zoom=162.
var center=Vector2(-10,14)
var dragging=false
var pointer=Vector2.ZERO
var carry=0.
var ready_game=false
var intro=true
var lit_hour=-1.
var last_save=0.
var auto_path="user://estate-auto.save"
var sun=DirectionalLight3D.new()
var env=Environment.new()
var landing=preload("res://scripts/hq/landing.gd").new()
var wildlife=preload("res://scripts/hq/estate_wildlife.gd").new()
var evening=preload("res://scripts/hq/estate_light.gd").new()

func now():
	return (s.week-1)*168.+s.hour

func clock_text():
	return "%s %02d:%02d"%[["Mon","Tue","Wed","Thu","Fri","Sat","Sun"][floori(s.hour/24.)%7],int(s.hour)%24,int(s.hour*60.)%60]

func goal():return 20+10*s.level

func earn(n):
	s.xp+=n
	while s.xp>=goal():
		s.xp-=goal()
		s.level+=1
		var choices=[]
		for k in Catalog.ITEMS:
			var d=Catalog.ITEMS[k]
			if d.level==s.level:choices.append(d.title)
		note("Level %d   •   "%s.level+(", ".join(choices) if choices else "Company reputation increased"))

func pay(n):
	n=ceili(n)
	if n<0 or s.cash<n:return false
	s.cash-=n
	s.expenses+=n
	return true

func reward(key,n):
	if key=="crates":return economy.add_crates(int(n))
	n=roundi(n)
	s[key]=s.get(key,0)+n
	if key=="cash":s.revenue+=n
	return n

func make_worker(person_name,role,level,special=false):
	var skills={}
	for i in ROLES.size():
		var job=ROLES[i]
		skills[job]=1 if job=="idle" else (2 if (s.next_id+i*3)%7==0 else 1)
	skills[role]=level
	var p={"id":s.next_id,"name":person_name,"role":role,"level":level,"special":special,"status":"active","skills":skills}
	s.next_id+=1
	return p

func add_worker(person_name,role,level,special=false):
	var p=make_worker(person_name,role,level,special)
	s.people.append(p)
	return p

func workers(role):
	return s.people.filter(func(p):return p.role==role and p.status=="active")

func population():return s.people.filter(func(p):return p.status!="captured").size()

func power(role):
	var total=0
	for p in workers(role):total+=int(p.level)
	return total

func wages():
	var sum=0
	for p in s.people:
		if p.status!="captured":sum+=p.get("salary",2+int(p.level))
	return sum

func need():return mini(80,25+floori(population()*.45))
func condition_line():return town.condition_line()
func sites(kind):return s.buildings.filter(func(b):return b.kind==kind and b.hp>0 and b.progress>=1.)
func pos(b):return Vector2(b.x,b.z)

func place(kind,p,progress=1.):
	var b={"id":s.next_id,"kind":kind,"x":p.x,"z":p.y,"hp":100.,"progress":progress,"turn":0}
	if kind=="farm":b.strain="Gros Michel"
	s.next_id+=1
	s.buildings.append(b)
	return b

func fresh(seed_value):
	s={"format":1,"week":1,"hour":6.,"level":1,"xp":0,"cash":8000,"wood":120,"metal":45,"stone":60,"ammo":200,
		"happy":50,"food":14,"water":14,"beds":12,"built":0,"short_since":-1.,"people":[],"buildings":[],"next_id":1,
		"seed":seed_value,"kills":0,"wins":0,"vehicles":[],"villages":[],"recruits":[],"rivals":[],"effects":{},"history":[],
		"cleared":{},"clearing":[],"bonus":1.,"varieties":["Gros Michel"],"sales":0,"orders":0,"revenue":0,"expenses":0,"books":[]}
	for name in ["Imperial Fruit","El Dorado","Paradise Produce"]:
		s.rivals.append({"name":name,"score":0,"partners":0,"orders":0,"cash":8000})
	var names=["Chencho","Tomás","Lupe","Beto","Nico","Nena","Celia","Inés","Paloma","Bruno","Luz","Emilio"]
	var jobs=["farmer","farmer","guard","guard","farmer","builder","salesperson","lumberjack","miner","builder","scout","farmer"]
	for i in names.size(): add_worker(names[i],jobs[i],3 if i in [0,2] else 2)
	place("office",Vector2.ZERO)
	for x in [16,28]:
		for z in [0,13]:place("cottage",Vector2(x,z))
	if not intro:established_estate()
	for i in [["well",13,24],["coop",31,26],["lumber",-28,-24],["packing",-24,7],["stable",16,40],["dock",0,70]]:
		place(i[0],Vector2(i[1],i[2]))
	for z in range(8,61,4):place("dirt",Vector2(0,z))
	for x in range(-12,0,4):place("dirt",Vector2(x,28))

func established_estate():
	for x in [-46,-64]:
		for z in [0,18]:place("farm",Vector2(x,z))
	place("warehouse",Vector2(-21,28))

func module(file):
	var obj=load("res://scripts/hq/"+file+".gd").new()
	add_child(obj)
	return obj

func _ready():
	fresh(randi()%999999)
	lighting()
	add_child(camera)
	camera.current=true
	camera.far=1700.
	get_viewport().msaa_3d=Viewport.MSAA_2X
	land=module("land")
	build=module("build")
	economy=module("economy")
	combat=module("combat")
	town=module("citizens")
	council=module("council")
	race=module("race")
	ui=module("journal")
	for node in [land,build,council,town,economy,combat,race,ui]:node.setup(self)
	town.stats()
	add_child(evening)
	evening.setup(self)
	land.add_child(wildlife)
	land.add_child(landing)
	landing.setup(self)
	time_of_day()
	ready_game=true
	set_third(false)
	center=Vector2(-12,40)
	update_camera()
	if intro:
		var opts=[["Land at the dock",begin],["Start in management   •   Skip introductions",quick_start]]
		if FileAccess.file_exists(auto_path):opts.append(["Resume last morning",load_game.bind(auto_path)])
		if FileAccess.file_exists(save_path):opts.push_front(["Continue saved campaign",load_game])
		pause_event("Banana Company   /   Puerto Platanera","Captain Hale is bringing you to the growers’ dock. Meet Doña Remedios, plant the first grove and prove you can protect the village.",opts)

func begin():
	paused=false
	landing.start()

func quick_start():
	if not sites("farm"):
		established_estate()
		land.refresh()
		economy.offers()
		economy.recompute()
	paused=false
	show_page("Ledger")

func lighting():
	var sky=WorldEnvironment.new()
	sky.environment=env
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	var mat=ProceduralSkyMaterial.new()
	mat.sky_top_color=Color("387ba9")
	mat.sky_horizon_color=Color("f6edd1")
	env.sky.sky_material=mat
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("f7f1dd")
	env.ambient_light_energy=.5
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.fog_enabled=true
	env.fog_density=.00068
	env.fog_light_color=Color("b0dede")
	add_child(sky)
	sun.rotation_degrees=Vector3(-52,-35,0)
	sun.light_energy=1.24
	sun.light_color=Color("fff2d2")
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=240
	sun.shadow_bias=.06
	add_child(sun)

func time_of_day():
	var h=fposmod(s.hour+carry,24.)
	var height=0. if third else zoom
	if absf(h-lit_hour)<.01 and height==evening.view_height:return
	lit_hour=h
	evening.hour(h,height)

func note(words):
	s.history.push_front("W%d %s   •   "%[s.week,clock_text()]+str(words))
	if s.history.size()>180:s.history.pop_back()
	if ui:ui.flash(words)

func pause_event(title,body,actions):
	if not actions:actions=[["Continue",Callable()]]
	pending.append([title,body,actions])
	if ui and not battle:next_event()

func next_event():
	if not battle and not ui.pop.visible and pending:
		combat.shooter.cancel()
		var ev=pending.pop_front()
		ui.modal(ev[0],ev[1],ev[2])
	cursor()

func frozen():return ui.skills!=null or paused or ui.pop.visible or (third and page!="") or (mission!="" and not battle)

func cursor():
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if third and not paused and not ui.skills and not ui.pop.visible and page=="" else Input.MOUSE_MODE_VISIBLE

func toggle_page(key):
	if page==key:close_page()
	else:show_page(key)

func show_page(key):
	if landing.opening and key!=landing.required_page() and key!="Ledger":return
	if (mission!="" or battle) and key!="Defense":
		note("Return to headquarters to manage the estate." if mission!="" else "Finish the raid to resume estate management.")
		return
	if build.selected:build.cancel()
	if key=="Skills":
		combat.shooter.cancel()
		ui.open_skills()
		return
	if third and not battle and not mission:
		foot_yaw=yaw
		set_third(false)
		return_on_foot=true
		center=Vector2(-12,25)
		zoom=110.
	page=key
	ui.refresh()
	cursor()

func close_page():
	page=""
	ui.refresh()
	if return_on_foot:
		return_on_foot=false
		yaw=foot_yaw
		set_third(true)
	cursor()

func draw_panel(book,key):
	if landing.opening and key!="Ledger":
		landing.panel(book)
		return
	match key:
		"Production","Market","Shipping","Manifest","Logistics","Fleet":economy.panel(book,key)
		"Build","Works":build.panel(book,key)
		"Villages":council.panel(book,key)
		"Defense":combat.panel(book,key)
		"Hiring","Settlement","Research":town.panel(book,key)
		"Republic","Recruiting","Competition":race.panel(book,key)
		"Ledger":
			var flow=economy.summary()
			book.sidebar.estate_ledger()
			if landing.opening:
				book.action("Return to introduction",close_page)
				return
			book.heading("Now   /   Week %d   •   %s"%[s.week,clock_text()])
			book.table(["Revenue","Spent","Net","Cash"],[["$%d"%s.revenue,"$%d"%s.expenses,"$%d"%(s.revenue-s.expenses),"$%d"%s.cash]])
			book.row("Midnight costs","$%d wages   •   $%d fleet"%[wages(),economy.bill()])
			var outstanding=0
			var value=0
			var first=INF
			for order in s.econ.signed:
				outstanding+=order.n-order.delivered
				value+=roundi(order.n*order.price)-roundi(order.delivered*order.price)
			for boat in s.econ.fleet:
				if boat.load:first=minf(first,boat.at)
			if outstanding:
				book.row("Signed orders remaining","%d crates   •   $%d gross"%[outstanding,value])
				book.row("Next payment","In %.1f h"%(first-now()) if is_finite(first) else "Waiting to load")
				for boat in s.econ.fleet:
					if boat.load and boat.at==first:
						for order in s.econ.signed:
							if order.id==boat.order:
								book.row(boat.city+"   •   "+order.fruit,"%d crates   •   $%d gross"%[boat.load,roundi(boat.load*order.price)])
			book.heading("Farm to port   •   %d%% export efficiency"%flow.efficiency)
			book.table(["Picked today","In storage","Sent today","Orders paid to date"],[[flow.picked,"%d / %d"%[flow.stock,flow.capacity],flow.shipped,s.orders]])
			book.text(flow.hint)
			book.buttons([["Production ledger",show_page.bind("Production")],["Shipping",show_page.bind("Shipping")],["Buy supplies",show_page.bind("Market")]])
			book.heading("Estate")
			book.row("Housing and services",condition_line())
			book.row("Defense",combat.summary())
			book.row("Construction","%d waiting   •   %d builders"%[s.buildings.filter(func(b):return b.progress<1).size(),workers("builder").size()])
			book.row("Village partnerships","%d   •   %d%% each of gross contract sales"%[s.villages.filter(func(v):return v.partner).size(),economy.share_rate()])
			book.buttons([["Work queue",show_page.bind("Works")],["Citizen requests",show_page.bind("Hiring")],["Path to the palace",show_page.bind("Republic")]])
			if s.orders==0 and not s.econ.signed:book.text("First sale    •    Sign a contract in Shipping. Your cart collects fruit automatically. Cash arrives at delivery.")
			if not sites("scout") and not s.buildings.any(func(b):return b.kind=="scout"):
				book.action("First partner   •   Plan a scouting office",plan_scout)
			elif not sites("scout"):book.text("Scouts begin searching once the office opens.")
			else:book.action("Village contacts   •   Review scout reports",show_page.bind("Villages"))
			if s.books:
				book.heading("Last seven days")
				book.table(["Day","Revenue","Spent","Net"],s.books)
		"History":
			book.heading("Tasks in progress")
			book.row("Next patrol",combat.summary())
			book.row("Construction","%d unfinished"%s.buildings.filter(func(b):return b.progress<1).size())
			for boat in s.econ.fleet:
				if boat.load:book.row(boat.city+"   •   %d crates"%boat.load,"%.1f h"%(boat.at-now()))
			book.buttons([["Work queue",show_page.bind("Works")],["Manifest",show_page.bind("Manifest")]])
			book.heading("Company wire")
			if not s.history:book.text("No dispatches yet.")
			for message in s.history:book.text(message)

func plan_scout():
	build.category="Company"
	show_page("Build")

func status():
	if landing.opening:
		if paused:return "Paused    •    Space to resume"
		return landing.hint()
	if third and not battle and not mission and landing.nearby():return "E   Talk to "+landing.nearby().person.name
	if build.selected:return build.message+"    •    R rotate   /   Right click ends"
	if mission=="village" and not battle:return "Approach the chair   •   E to negotiate   •   Esc to go home"
	return combat.summary()+("   •   Tab overhead" if third and not battle else "")

func step(h):
	var day=floori(now()/24.)
	s.hour+=h
	if s.hour>=168.:
		s.hour-=168.
		s.week+=1
	if floori(now()/24.)!=day:
		s.books.push_front([day+1,"$%d"%s.revenue,"$%d"%s.expenses,"$%d"%(s.revenue-s.expenses)])
		s.books=s.books.slice(0,7)
		s.revenue=0
		s.expenses=0
		town.daily()
		race.daily()
	build.tick(h)
	land.tick(h)
	town.tick(h)
	council.tick(h)
	economy.tick(h)
	race.tick(h)
	combat.tick(h)
	if intro and floori(now()/24.)!=day and not frozen() and not battle and not mission:write_save(auto_path)

func _notification(what):
	if not ready_game or DisplayServer.get_name()=="headless":return
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		combat.shooter.cancel()
		Engine.max_fps=10
		paused=true
		cursor()
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN:
		Engine.max_fps=30
		if paused and not ui.pop.visible:note("Paused while away   •   Space to resume")

func _process(dt):
	if not ready_game:return
	var active=not frozen()
	var visit_walk=mission=="village" and not battle and not paused and not ui.pop.visible and page==""
	if active and not landing.opening:
		var factor=.1 if battle else (.25 if third else speed)
		carry+=minf(.25,dt)*HOURS_PER_SECOND*factor
		while carry>=.25 and not frozen():
			carry-=.25
			step(.25)
	if active:
		land.frame(dt)
		economy.frame(dt)
		landing.frame(dt)
	time_of_day()
	var axis=Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W))).normalized()
	if ui.pop.visible or ui.skills:axis=Vector2.ZERO
	if not third and not landing.opening:
		center+=axis*zoom*dt*.57
		center=center.clamp(Vector2(-400,-680),Vector2(400,120))
	combat.move_dir=Vector3(axis.x,0,axis.y).rotated(Vector3.UP,yaw) if third else Vector3.ZERO
	var moving=(active or visit_walk) and landing.stage!="landing"
	if not third or not moving or combat.player_down:update_camera()
	if moving:combat.frame(minf(.1,dt))
	if build.selected and not ui.pop.visible:build.frame(dt)
	evening.sync(self)
	wildlife.update(self)
	ui.frame(dt)

func update_camera():
	# Keep depth precision over roads and boardwalks at survey heights.
	camera.near=.12 if third else maxf(.5,zoom*.08)
	if third:
		var gun=combat.shooter
		var eye=combat.player.position+Vector3.UP*gun.eye
		var dir=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)
		camera.position=combat.camera_point(eye,eye+dir*Vector3(gun.CAM_SHOULDER,0.,gun.distance))
		camera.rotation=Vector3(pitch,yaw,0)
	else:
		var p=land.ground(center)
		if page:
			p.x-=zoom*.26*get_viewport().get_visible_rect().size.aspect()
		camera.position=p+Vector3(0,zoom,zoom*.56)
		camera.look_at(p)
	camera.fov=combat.shooter.field if third else 49

func aim_point(pointer_at=null):
	var screen=get_viewport().get_visible_rect().size*.5 if third else (get_viewport().get_mouse_position() if pointer_at==null else pointer_at)
	var ray=camera.project_ray_normal(screen)
	var start=camera.project_ray_origin(screen)
	if third and not build.selected:return start+ray*180.
	if ray.y>-.015:return start+ray*30.
	var dist=(start.y-1.8)/-ray.y
	for i in 6:
		var p=start+ray*dist
		dist=(start.y-land.height_at(Vector2(p.x,p.z)))/-ray.y
	return start+ray*clampf(dist,0.,38. if third else 1600.)

func switch_view():
	if mission!="" or battle or landing.opening:return
	set_third(not third)
	if not third and s.get("frame_estate",false):
		center=Vector2(-12,40)
		s.erase("frame_estate")

func set_third(value):
	return_on_foot=false
	third=value
	Engine.max_fps=30
	if third:
		combat.shooter.camera_reach=INF
		close_page()
	else:
		if combat:combat.shooter.cancel()
		if combat:center=Vector2(combat.player.position.x,combat.player.position.z)
		yaw=0.
	zoom=clampf(zoom,15.,650.)
	cursor()
	update_camera()

func focus(p):
	if mission!="":return
	close_page()
	set_third(false)
	center=p
	zoom=45.

func _unhandled_input(event):
	if not ready_game or ui.pop.visible:return
	if ui.skills:
		ui.skills.keys(event)
		return
	if landing.opening and event is InputEventKey and event.keycode==KEY_P and event.pressed and not event.echo and landing.stage!="landing":
		landing.resume_step()
		return
	if landing.stage=="landing" and not paused:
		if event is InputEventKey and event.pressed and event.keycode==KEY_SPACE and not event.echo:landing.finish_landing()
		return
	if third and event is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		var sensitivity=combat.shooter.MOUSE_SENS*combat.shooter._zoom_scale(combat.shooter.ADS_SENS_SCALE)
		yaw-=event.relative.x*sensitivity
		var delta=-event.relative.y*sensitivity*.85
		combat.shooter._recoil=maxf(0.,combat.shooter._recoil+minf(0.,delta))
		pitch=clampf(pitch+delta,-1.2,.55)
		return
	if build.selected and build.input(event):return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if page:close_page()
				elif mission and not battle:leave_site()
				else:
					combat.shooter.cancel()
					paused=not paused
					cursor()
			KEY_SPACE:
				if third and not paused:
					if not page and not combat.player_down and not combat.mount:combat.motion.jump()
				else:paused=not paused;cursor()
			KEY_TAB:switch_view()
			KEY_L:toggle_page("Ledger")
			KEY_U:toggle_page("Skills")
			KEY_M:toggle_page("Villages")
			KEY_B:
				if landing.opening and landing.required_page()=="Build":landing.resume_step()
				else:toggle_page("Build")
			KEY_F5:save_game()
			KEY_F9:load_game()
			KEY_E:
				if mission=="village" and not battle and not combat.shooter.focus.active:council.interact()
				elif not battle and third and not page and not paused:
					if combat.shooter.focus.active:combat.input(event)
					elif not landing.talk() and not landing.opening:inspect_near()
				else:combat.input(event)
			_:
				if not frozen():combat.input(event)
		return
	if not third:
		if landing.opening:return
		if event is InputEventMouseButton and event.pressed:
			if event.button_index==MOUSE_BUTTON_WHEEL_UP:zoom=maxf(15.,zoom*.86)
			if event.button_index==MOUSE_BUTTON_WHEEL_DOWN:zoom=minf(650.,zoom*1.16)
			if event.button_index==MOUSE_BUTTON_LEFT and not build.selected:
				var p=aim_point()
				for b in s.buildings:
					if build.rect(b).has_point(Vector2(p.x,p.z)):
						build.pin=b.id
						show_page("Works")
						return
		if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			center-=event.relative*zoom*.0012
	elif not frozen():combat.input(event)

func inspect_near():
	var p=Vector2(combat.player.position.x,combat.player.position.z)
	var best=null
	var range_left=5.
	for b in s.buildings:
		var box=build.rect(b)
		if b.kind=="dock" and b.hp>0 and b.progress>=1. and Rect2(b.x-3,b.z,6,28).has_point(p):
			best=b
			break
		var dist=p.distance_to(p.clamp(box.position,box.end))
		if dist<range_left:
			best=b
			range_left=dist
	if not best:
		note("Approach a building and press E.")
		return
	build.pin=best.id
	show_page({"dock":"Market","office":"Ledger","scout":"Villages","lab":"Research","farm":"Production","packing":"Production","warehouse":"Production","radio":"Recruiting","stable":"Logistics","garage":"Logistics","station":"Logistics","tower":"Defense"}.get(best.kind,"Works"))

func visit(kind):
	if battle or mission!="":return
	mission=kind
	paused=false
	build.cancel()
	land.visible=false
	combat.arena(kind)
	yaw=0.
	pitch=-.13
	set_third(true)
	note("Village council   •   Walk to the chair and press E" if kind=="village" else "Prepare for battle")

func leave_site():
	if battle:return
	mission=""
	combat.arena("")
	land.visible=true
	close_page()
	set_third(false)
	land.refresh()

func fight(kind,strength):
	if battle:return
	battle=true
	paused=false
	build.cancel()
	set_third(true)
	combat.start(kind,strength)
	update_camera()

func start_home(kind,strength):
	if mission or battle:return
	# Starting from the books, muster at the threatened approach. A founder
	# already on foot can choose a gun position before the warning expires.
	if not third or s.defense.get("tutorial",false):
		var post={"naval":Vector2(0,47),"thieves":Vector2(-29,23),"saboteurs":Vector2(-29,23)}.get(kind,Vector2(0,-10))
		combat.rebuild()
		combat.player.position=combat.free_spot(post)
	yaw=PI if kind=="naval" else (PI*.5 if kind in ["thieves","saboteurs"] else 0.)
	if kind in ["infantry","pincer"]:yaw=-.54
	pitch=-.12 if kind in ["infantry","pincer"] else -.08
	fight(kind,strength)

func finish_battle(won):
	var visit_kind=mission
	battle=false
	if visit_kind=="":
		if won:
			s.wins+=1
			earn(20)
		set_third(false)
		if s.defense.get("tutorial",false):
			s.defense.erase("tutorial")
			s.erase("frame_estate")
			center=Vector2(-12,40)
			zoom=162.
			speed=1.
			var report="“You paid us, kept your word and sent the General packing. Puerto Platanera is with you. Now let’s find a buyer.”" if won else "“We took a beating. Check Works for repairs and Defense for anyone missing. We’ll stand together at the next attack.”"
			pause_event("Doña Remedios   /   First sailing",s.defense.last+"\n\n"+report+"\n\nSign an order in Shipping. Farmers pick the fruit, the cart takes it to the dock and the buyer pays on delivery.\n\nTab switches views. B opens construction. L opens your books.",
				[["Open Shipping",show_page.bind("Shipping")],["Inspect damage",show_page.bind("Works")],["Check the crew",show_page.bind("Defense")],["Return to the estate",Callable()]])
		else:
			pause_event("After the raid",s.defense.last+"\nCheck Works for damage and Defense for missing citizens and ammunition.",[["Inspect the estate",show_page.bind("Works")],["Defense",show_page.bind("Defense")],["Continue",Callable()]])
	elif visit_kind=="palace":
		leave_site()
		race.conclude(won)
	else:
		council.result(won)
		leave_site()
		next_event()
	town.stats()

func save_game():
	if battle or mission or ui.pop.visible:
		note("Save at headquarters between engagements.")
		return false
	if write_save(save_path):
		note("Campaign saved   •   F9 to load")
		return true
	note("Save failed. Previous campaign kept.")
	return false

func write_save(path):
	var file=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not file:return false
	file.store_var(s,false)
	file.flush()
	var status_code=file.get_error()
	file.close()
	if status_code!=OK:return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))==OK

func load_game(path=""):
	if path=="":path=save_path
	if not FileAccess.file_exists(path):
		note("No campaign saved here yet.")
		return false
	var file=FileAccess.open(path,FileAccess.READ)
	if not file:return false
	var data=file.get_var(false)
	file.close()
	if not data is Dictionary or data.get("format",0)!=1 or not data.has_all(["people","buildings","defense","econ","week","hour"]):
		note("Could not read that settlement save.")
		return false
	pending.clear()
	ui.pop.hide()
	battle=false
	paused=false
	carry=0.
	speed=1.
	leave_site()
	s=data
	time_of_day()
	for node in [build,council,town,economy,combat,race,land]:node.restore()
	town.stats()
	set_third(false)
	landing.restore()
	if s.defense.get("tutorial",false):combat.plan_patrol()
	note("Welcome back to Puerto Platanera.")
	return true

func workers_available():return s.people.filter(func(p):return p.status=="active").size()
