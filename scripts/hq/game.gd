extends Node3D
const CartLoot=preload("res://scripts/hq/cart_loot.gd")
const Payroll=preload("res://scripts/hq/payroll.gd")
## Settlement campaign. No dependencies on the open world's save, clock or input.
const Catalog=preload("res://scripts/hq/catalog.gd")
const ROLES=["idle","farmer","builder","guard","scout","salesperson","botanist","recruiter"]
var turns=preload("res://scripts/hq/weekly_turn.gd").new()
const office=preload("res://scripts/hq/office_eras.gd")
var save_path="user://weekly-v2.save"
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
var reading_first_sale=false
var night_preview=false
var launch_week=preload("res://scripts/hq/launch_week.gd").new()
var mission=""
var battle=false
var pending=[]
var camera=Camera3D.new()
var bench_layer=CanvasLayer.new()
var workbench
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
var auto_path="user://weekly-auto-v2.save"
var sun=DirectionalLight3D.new()
var env=Environment.new()
var crates=preload("res://scripts/hq/estate_carry.gd").new()
var landing=preload("res://scripts/hq/landing.gd").new()
var wildlife=preload("res://scripts/hq/estate_wildlife.gd").new()
var evening=preload("res://scripts/hq/estate_light.gd").new()

func now():
	return (s.week-1)*24.+s.hour

func clock_text():
	return "Week %d"%s.week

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
	return Payroll.total(s.people)

func need():return 2*population()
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
	s={"format":2,"era":0,"week":1,"hour":0.,"level":1,"xp":0,"cash":8000,"wood":120,"metal":0,"stone":60,"ammo":60,
		"happy":50,"food":14,"water":14,"beds":12,"built":0,"projects":0,"short_since":-1.,"people":[],"buildings":[],"next_id":1,
		"seed":seed_value,"kills":0,"wins":0,"vehicles":[],"villages":[],"recruits":[],"rivals":[],"effects":{},"history":[],
		"cleared":{},"clearing":[],"bonus":1.,"varieties":["Gros Michel"],"sales":0,"orders":0,"revenue":0,"expenses":0,"books":[]}
	for name in ["Imperial Fruit","El Dorado","Paradise Produce"]:
		s.rivals.append({"name":name,"score":0,"partners":0,"orders":0,"cash":8000})
	var names=["Chencho","Tomás","Lupe","Beto","Nico","Nena","Celia","Inés","Paloma","Bruno","Luz","Emilio"]
	var jobs=["farmer","farmer","guard","guard","farmer","builder","salesperson","builder","botanist","builder","scout","farmer"]
	for i in names.size(): add_worker(names[i],jobs[i],2)
	place("office",Vector2(0,Catalog.SHORE_SHIFT))
	for x in [16,28]:
		for z in [0,13]:place("cottage",Vector2(x,z+Catalog.SHORE_SHIFT))
	if not intro:established_estate()
	for i in [["well",13,24],["coop",31,26],["lumber",-28,-24],["packing",-24,7],["stable",16,40],["dock",0,70]]:
		place(i[0],Vector2(i[1],i[2]+(0 if i[0]=="dock" else Catalog.SHORE_SHIFT)))
	for z in range(16,61,4):place("dirt",Vector2(0,z))
	for x in range(-12,0,4):place("dirt",Vector2(x,36))

func established_estate():
	for x in [-46,-64]:
		for z in [0,18]:
			# Management mode starts with fruit already on the trees.
			place("farm",Vector2(x,z+Catalog.SHORE_SHIFT)).first_bloom=now()+1.
	place("warehouse",Vector2(-21,28+Catalog.SHORE_SHIFT))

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
	bench_layer.layer=15
	add_child(bench_layer)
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
		if FileAccess.file_exists(auto_path):opts.append(["Resume last week",load_game.bind(auto_path)])
		if FileAccess.file_exists(save_path):opts.push_front(["Continue saved campaign",load_game])
		pause_event("Banana Company   /   Puerto Platanera","You arrive at Puerto Platanera with $8,000. Meet Doña Remedios in the village, plant your first grove and defend the harvest.\n\nLand at the dock for the guided start. Management opens with a working estate. One turn is one week. Press T to review actions or finish the week. Upgrade headquarters in Company → Ledger.",opts)

func begin():
	town.founding_village()
	paused=false
	landing.start()

func quick_start():
	town.founding_village()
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
	var h=23. if night_preview else fposmod(10.+(6.-s.get("prep",6.)),24.)
	var height=0. if third else zoom
	if absf(h-lit_hour)<.01 and height==evening.view_height:return
	lit_hour=h
	evening.hour(h,height)

func note(words):
	s.history.push_front(clock_text()+"   •   "+str(words))
	if s.history.size()>180:s.history.pop_back()
	if ui:ui.flash(words)

func pause_event(title,body,actions):
	if not actions:actions=[["Continue",Callable()]]
	if mission and not battle and not ui.pop.visible:
		ui.modal(title,body,actions)
		cursor()
		return
	pending.append([title,body,actions])
	if ui and not battle and not turns.resolving:next_event()

func next_event():
	if not battle and not mission and not race.specialists.card.is_open and not ui.pop.visible and pending:
		combat.shooter.cancel()
		var ev=pending.pop_front()
		ui.modal(ev[0],ev[1],ev[2])
	cursor()

func open_workbench():
	if workbench:return
	ui.site_prompt.hide()
	combat.shooter.cancel()
	workbench=load("res://scripts/hq/estate_workbench.gd").new()
	bench_layer.add_child(workbench)
	workbench.launch(self,land.ground(landing.desk()))
	cursor()

func close_workbench():
	if not workbench:return
	bench_layer.remove_child(workbench)
	workbench.queue_free()
	workbench=null
	cursor()

func frozen():return (race and race.specialists.card.is_open) or reading_first_sale or workbench!=null or ui.skills!=null or paused or ui.pop.visible or (third and page!="") or (mission!="" and not battle)

func cursor():
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if third and not workbench and not paused and not ui.skills and not ui.pop.visible and page=="" else Input.MOUSE_MODE_VISIBLE

func toggle_page(key):
	if page==key:close_page()
	else:show_page(key)

func show_page(key,operation=""):
	if race.specialists.card.is_open:race.specialists.back_list()
	if turns.preparing(self) and key in ["Republic","Villages","Recruiting"]:
		note("Finish the defense before starting another mission.")
		return
	if key=="Market":
		build.show_materials()
		return
	if key!="Hiring":ui.coach.review=-1
	if landing.opening and key!=landing.required_page() and key!="Ledger":return
	if (mission!="" or battle) and key!="Defense":
		note("Return to headquarters to manage the estate." if mission!="" else "Finish the raid to resume estate management.")
		return
	if build.selected or build.belt.visible:build.cancel()
	if third and key=="Build" and landing.stage=="barricade":
		close_page()
		build.belt.start(true)
		return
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
	if key!="Logistics":economy.visuals.stop_tracking(self)
	if key in ["Logistics","Production"]:
		economy.view.expanded="Logistics" if key=="Logistics" else operation
		ui.sidebar.pending_y=0
	if s.get("trade_intro","") and not page:reading_first_sale=true
	page=key
	ui.reviewed(key)
	ui.refresh()
	if key=="Recruiting":race.specialists.open_selected()
	cursor()

func close_page():
	if race.specialists.card.is_open:race.specialists.back_list()
	economy.visuals.stop_tracking(self)
	reading_first_sale=false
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
	if key=="Inspect":
		build.inspection_panel(book)
		return
	book.teach(ui.coach.draw.bind(self,book,key))
	launch_week.draw(self,book,key)
	match key:
		"Production","Shipping","Logistics","Fleet":economy.panel(book,key)
		"Build","Works":build.panel(book,key)
		"Villages":council.panel(book,key)
		"Defense":combat.panel(book,key)
		"Hiring","Settlement":town.panel(book,key)
		"Research":book.sidebar.research_tree()
		"Republic","Recruiting","Competition":race.panel(book,key)
		"Ledger":
			if s.has("week_review"):
				book.buttons([["Last weekly report",turns.Review.show_last.bind(self)],["Auto report  "+("Off" if s.get("quiet_reports",false) else "On"),turns.Review.toggle.bind(self)]])
			elif s.has("report"):book.text("Last week   •   "+s.report)
			book.sidebar.estate_ledger()
			if landing.opening:
				book.action("Return to introduction",close_page)
				return
			office.display(self,book)
			if s.books:
				book.heading("Last seven weeks")
				book.table(["Week","Revenue","Spent","Net"],s.books)
		"History":
			book.heading("Tasks in progress")
			book.row("Next patrol",combat.summary())
			book.row("Construction","%d unfinished"%s.buildings.filter(func(b):return b.progress<1).size())
			for boat in s.econ.fleet:
				if boat.load:book.row(boat.city+"   •   %d crates"%boat.load,"%.1f wk"%((boat.at-now())/24.))
			book.buttons([["Work queue",show_page.bind("Works")],["Shipping",show_page.bind("Shipping")]])
			book.heading("Company wire")
			if not s.history:book.text("No dispatches yet.")
			for message in s.history:book.text(message)

func status():
	if mission=="cart" and not battle:return CartLoot.hint(self)
	if not paused and (not landing.opening or landing.stage in ["workshop","guard_workshop"]) and landing.near_bench():return "E   Use office workbench"
	if build.belt.visible and build.belt.choosing:return "Select the barricade   •   Enter or left click"
	if landing.opening:
		if paused:return "Paused    •    Resume with Esc"
		return landing.hint()
	var handling=crates.hint(self)
	if handling:
		var alternate=build.inspection_hint()
		return handling+("   /   "+alternate if alternate else "")
	if third and not battle and not mission and landing.nearby():return "E   Talk to "+landing.nearby().person.name
	if third and not battle and not mission and not build.selected and landing.drill.nearby():return "E   Guard orders   •   "+landing.drill.nearby().name
	if turns.preparing(self) and not build.selected:return "Prepare defenses   •   B build   •   L journal   •   T fight now"
	if build.selected:return ("Click to place   •   " if build.allowed and build.selected!="clear" else "")+build.message+("    •    Right click ends" if build.selected=="clear" else "    •    R rotate   /   Right click ends")
	var inspection=build.inspection_hint()
	if inspection:return inspection
	if mission=="village" and not battle:return "Approach the matriarch   •   E to talk   •   Esc to go home"
	if not battle and not mission and s.get("trade_intro","") and not build.selected:
		return ui.coach.hint(self)
	return combat.summary()+("   •   Tab overhead" if third and not battle else "")

func step(h):
	town.record_sales_staff(h)
	if landing.opening:
		# Keep fruit and the calendar moving while waiting for the founder.
		# No petitions, departures or unscripted encounters during orientation.
		s.hour+=h
		if s.hour>=24.:
			s.hour-=24.
			s.week+=1
		economy.tick(h)
		if s.defense.get("orders",false) or s.defense.get("tutorial",false):combat.tick(h)
		return
	var previous_day=floori(now()/24.)
	s.hour+=h
	if s.hour>=24.:
		s.hour-=24.
		s.week+=1
	var closing_week=floori(now()/24.)!=previous_day
	if closing_week:
		s.books.push_front([previous_day+1,"$%d"%s.revenue,"$%d"%s.expenses,"$%d"%(s.revenue-s.expenses)])
		s.books=s.books.slice(0,7)
		s.revenue=0
		s.expenses=0
		town.daily()
		race.daily(true)
	var prepaid=minf(s.get("prepaid",0.),h)
	s.prepaid=s.get("prepaid",0.)-prepaid
	if h>prepaid:build.tick(h-prepaid)
	land.tick(h)
	town.tick(h)
	council.tick(h)
	var awaiting_first=s.sales==0
	economy.tick(h)
	# Resolve offers against the final grades, including work, research and
	# deliveries completed on this week's last simulation step.
	if closing_week:
		race.close_round()
		note("New contracts available   •   Commerce → Shipping")
	if awaiting_first and s.econ.get("first_receipt",{}):announce_deposit(s.econ.first_receipt)
	race.tick(h)
	combat.tick(h)
	if not turns.resolving:launch_week.tick(self)
	if closing_week and not turns.resolving:turns.Letters.weekly(self)
	if not turns.resolving and intro and closing_week and not frozen() and not battle and not mission:write_save(auto_path)

func announce_deposit(receipt):
	var detail="%s received %d crates.\n\nCash deposited     +$%d\n\n"%[receipt.port,receipt.crates,receipt.net]
	detail+=("%d crates remain on this contract."%receipt.remaining if receipt.remaining else "This contract is paid in full.")
	note("First deposit   •   %s   •   +$%d net"%[receipt.port,receipt.net])
	var choices=[["Continue",Callable()],["See shipments",show_page.bind("Shipping")]]
	var tip=economy.second_ship_tip()
	if tip:
		detail+="\n\n"+tip
		choices.append(["Compare a second ship",show_page.bind("Fleet")])
	pause_event("First export payment",detail,choices)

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
	if not ready_game or workbench:return
	if pending and not ui.pop.visible and not battle and not mission:next_event()
	turns.frame(self,dt)
	var active=not frozen()
	var visit_walk=mission in ["village","cart"] and not battle and not paused and not ui.pop.visible and page==""
	# The opening patrol has its own real-time countdown even before turn one.
	if active and s.defense.get("tutorial",false) and not battle:
		s.defense.due-=dt/turns.SECONDS_PER_HOUR
		if s.defense.due<=now():combat.join_patrol()
	if active:
		land.frame(dt)
		economy.frame(dt)
		landing.frame(dt)
	elif not battle and not mission and not landing.opening:
		economy.visuals.refresh_paused(economy)
	time_of_day()
	var axis=Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W))).normalized()
	if ui.pop.visible or ui.skills or workbench:axis=Vector2.ZERO
	if not third and not landing.opening:
		if axis!=Vector2.ZERO:economy.visuals.stop_tracking(self)
		economy.visuals.update_tracking(economy)
		center+=axis*zoom*dt*.57
		center=center.clamp(Vector2(-400,-680),Vector2(400,120))
	var moving=(active or visit_walk) and landing.stage!="landing"
	if third and moving and not combat.player_down:
		axis=combat.shooter.read_controls(dt)
	combat.move_dir=Vector3(axis.x,0,axis.y).rotated(Vector3.UP,yaw) if third else Vector3.ZERO
	if not third or not moving or combat.player_down:update_camera()
	if moving:combat.frame(minf(.1,dt))
	crates.frame(self)
	if build.selected and not ui.pop.visible:build.frame(dt)
	evening.sync(self)
	wildlife.update(self)
	build.update_timers()
	ui.frame(dt)

func update_camera():
	# Keep depth precision over roads and boardwalks at survey heights.
	camera.near=.12 if third else maxf(.5,zoom*.08)
	if combat.scope.view(self):return
	if third:
		var gun=combat.shooter
		var eye=combat.player.position+Vector3.UP*gun.eye
		var dir=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)
		camera.position=combat.camera_point(eye,eye+dir*Vector3(gun.spring.position.x,0.,gun.distance))
		camera.rotation=Vector3(pitch,yaw,camera.rotation.z)
	else:
		var p=land.ground(center)
		if page:
			p.x-=zoom*.26*get_viewport().get_visible_rect().size.aspect()
		camera.position=p+Vector3(0,zoom,zoom*.56)
		camera.h_offset=0.
		camera.v_offset=0.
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
	if mission!="" or battle:return
	if landing.opening and third:return
	if build.selected:
		build.dragging=false
		build.last=""
		if not third:pitch=minf(pitch,-.32)
	if not third:
		paused=false
		if return_on_foot:yaw=foot_yaw
	set_third(not third)
	if not third and s.get("frame_estate",false):
		center=Vector2(-12,40)
		s.erase("frame_estate")

func set_third(value):
	if not value and build and build.belt.visible:build.belt.hide()
	return_on_foot=false
	third=value
	ui.rival_bar()
	Engine.max_fps=30
	if third:
		combat.shooter.camera_reach=INF
		close_page()
	else:
		if combat:
			combat.motion.dismount()
			combat.shooter.cancel()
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

func zoom_map(factor,at):
	# Hold the target footprint under the cursor while changing height.
	economy.visuals.stop_tracking(self)
	var prior=aim_point(at)
	zoom=clampf(zoom*factor,15.,650.)
	update_camera()
	var delta=prior-aim_point(at)
	center=(center+Vector2(delta.x,delta.z)).clamp(Vector2(-400,-680),Vector2(400,120))
	update_camera()
	if build.selected:build.frame(0.)

func _unhandled_input(event):
	if not ready_game:return
	if ui.pop.visible:
		if ui.healing_popup and event is InputEventKey and event.pressed and not event.echo and KEY_H in [event.keycode,event.physical_keycode]:
			ui.choose(Callable())
			combat.input(event)
		return
	if event is InputEventKey and not event.keycode:
		event=event.duplicate()
		event.keycode=event.physical_keycode
	if event is InputEventJoypadButton and event.pressed and not workbench and not ui.skills:
		var mapped={JOY_BUTTON_Y:KEY_B,JOY_BUTTON_DPAD_UP:KEY_P,JOY_BUTTON_START:KEY_ESCAPE,JOY_BUTTON_DPAD_DOWN:KEY_T,JOY_BUTTON_BACK:KEY_TAB}
		if mapped.has(event.button_index):
			var button=InputEventKey.new()
			button.keycode=mapped[event.button_index]
			button.pressed=true
			event=button
	if workbench:
		workbench.key(event)
		return
	if ui.skills:
		ui.skills.keys(event)
		return
	if landing.opening and (not combat.player.armed or landing.stage=="hiring") and event is InputEventKey and event.keycode==KEY_P and event.pressed and not event.echo and landing.stage!="landing":
		landing.resume_step()
		return
	if landing.stage=="landing" and not paused:
		if event is InputEventKey and event.pressed and event.keycode==KEY_SPACE and not event.echo:landing.finish_landing()
		return
	if third and event is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		var gun=combat.shooter
		gun.active=true
		gun.orbit.rotation=Vector3(pitch,yaw,0.)
		gun._unhandled_input(event)
		yaw=gun.orbit.rotation.y
		pitch=gun.orbit.rotation.x
		return
	if build.belt.visible and build.belt.controls(event):return
	if build.selected and build.input(event):return
	if not third and (not landing.opening or build.selected):
		if event is InputEventMagnifyGesture and event.factor>0.:
			zoom_map(1./event.factor,event.position)
			return
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_map(.86 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1./.86,event.position)
			return
		if event is InputEventKey and event.pressed and event.keycode in [KEY_EQUAL,KEY_PLUS,KEY_KP_ADD,KEY_MINUS,KEY_KP_SUBTRACT]:
			zoom_map(1./.86 if event.keycode in [KEY_MINUS,KEY_KP_SUBTRACT] else .86,get_viewport().get_mouse_position())
			return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode if event.keycode else event.physical_keycode:
			KEY_ESCAPE:
				if page:close_page()
				elif mission=="cart" and not battle:
					pause_event("Leave the wagon?","The supplies will be lost if you leave now.",[["Stay",Callable()],["Abandon cargo",CartLoot.abandon.bind(self)]])
				elif mission and not battle:leave_site()
				else:
					combat.shooter.cancel()
					paused=not paused
					cursor()
			KEY_SPACE:
				if reading_first_sale:
					reading_first_sale=false
				elif third and not paused:
					if not page and not combat.player_down and not combat.mount:combat.motion.jump()
				else:paused=not paused;cursor()
			KEY_TAB:switch_view()
			KEY_J:ui.open_task()
			KEY_L:toggle_page("Ledger")
			KEY_P:
				if third and not paused and not page and not combat.mount and not combat.player_down and not build.selected:ui.open_inventory()
			KEY_G:
				if not landing.opening:combat.motion.ride(combat)
			KEY_O:
				if battle or not landing.opening:crates.open(self)
			KEY_F:
				if not battle and not build.belt.visible:crates.interact(self,true)
			KEY_I:build.inspect_near()
			KEY_K:toggle_page("Recruiting")
			KEY_T:
				if turns.preparing(self):turns.fight(self)
				else:turns.act(self)
			KEY_Z:note("Rest and recovery happen between weeks.")
			KEY_N:
				night_preview=not night_preview
				time_of_day()
			KEY_U:toggle_page("Skills")
			KEY_M:toggle_page("Villages")
			KEY_B:
				if landing.opening and landing.required_page()=="Build":landing.resume_step()
				elif third and not page and not battle and not mission and not paused and not landing.opening and not combat.mount and not combat.shooter.riding:build.belt.start(false)
				else:toggle_page("Build")
			KEY_F5:save_game()
			KEY_F8:load_game(auto_path)
			KEY_F9:load_game()
			KEY_E:
				if combat.shooter.focus.active and not frozen():combat.input(event)
				elif combat.shooter.riding:combat.motion.dismount()
				elif mission=="cart" and not battle:CartLoot.collect(self)
				elif mission=="village" and not battle and not combat.shooter.focus.active:council.interact()
				elif battle and not combat.aid_target() and not combat.near_post() and crates.interact(self):pass
				elif not battle and third and not page and not paused:
					if combat.shooter.focus.active:combat.input(event)
					elif landing.opening:landing.talk()
					else:
						var menu=build.walk_menu()
						if menu:build.open_walk_menu(menu)
						elif s.get("manual_case",{}) and crates.interact(self):pass
						elif not landing.talk():note("Approach a building to open its menu.")
				else:combat.input(event)
			_:
				if not frozen() or mission=="village":combat.input(event)
		return
	if not third:
		if landing.opening:return
		if event is InputEventMouseButton and event.pressed:
			if event.button_index==MOUSE_BUTTON_LEFT and not build.selected:
				var p=aim_point(event.position)
				if build.inspect_at(Vector2(p.x,p.z)):return
				if build.inspect_land(Vector2(p.x,p.z)):return
		if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			economy.visuals.stop_tracking(self)
			center-=event.relative*zoom*.0012
	elif not frozen() or mission=="village":combat.input(event)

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
	note("Village council   •   Walk to the matriarch and press E" if kind=="village" else "Prepare for battle")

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
	if not third:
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
	if visit_kind=="cart" and CartLoot.resolve(self,won):
		town.stats()
		return
	if visit_kind=="":
		if won:
			s.wins+=1
			earn(20)
		if s.defense.get("tutorial",false):
			landing.after_patrol(won)
		elif landing.opening:
			set_third(true)
			landing.resume_step()
		else:
			set_third(false)
			pause_event("After the raid",s.defense.last+"\nCheck the repair queue for damage and Defense for missing citizens and ammunition.",[["Inspect the estate",show_page.bind("Works")],["Defense",show_page.bind("Defense")],["Continue",Callable()]])
	elif visit_kind=="village":
		council.result(won)
		if won and council.c.selected>=0:
			combat.site.await_pact()
		else:
			leave_site()
			next_event()
	elif visit_kind=="palace":
		leave_site()
		race.conclude(won)
	else:
		council.result(won)
		leave_site()
		next_event()
	town.stats()

func save_game():
	if battle or mission or ui.pop.visible or pending or turns.resolving or turns.preparing(self) or s.get("attack_pending",false):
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
	combat.store_gun()
	if landing.opening:s.intro_position=combat.planar(combat.player.position)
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
	if not data is Dictionary or data.get("format",0)!=2 or not data.has_all(["people","buildings","defense","econ","week","hour"]):
		note("Could not read that settlement save.")
		return false
	close_workbench()
	night_preview=false
	pending.clear()
	ui.pop.hide()
	battle=false
	paused=false
	carry=0.
	leave_site()
	s=data
	turns.review.clear()
	turns.prep_clock=0.
	turns.autosave_pending=false
	ui.turn_refresh=0.
	ui.dispatch_stamp=null
	ui.coach.review=-1
	time_of_day()
	for node in [build,council,town,race,economy,combat,land]:node.restore()
	town.stats()
	set_third(false)
	landing.restore()
	if s.defense.get("tutorial",false):combat.plan_patrol()
	note("Welcome back to Puerto Platanera.")
	return true

func workers_available():return s.people.filter(func(p):return p.status=="active").size()
