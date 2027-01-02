extends Node3D
## The day is player-controlled. Minutes are internal freight simulation steps.
## Physics, camera and weapons keep their native rate.
const SLOT="user://saves/island_five.bin"
const VERSION=1
const COLORS=["ffe05b","fe704d","56cef0","b8ec84","e49bf8"]
const COMPANIES=["Going Bananas","Imperial Fruit","Bluewater Line","Verde Estates","Crown & Cane"]
const STRATEGIES=[["farmer","sales"],["sales","farmer"],["guard","miner"],["botanist","farmer"],["recruiter","scout"]]
const names=["Inés Ruiz","Julián Ortiz","Luz Herrera","Alma Vega","Félix del Mar","Julia Mora","René Valle","Rosa Flores","Camilo Sol","Ana Rivera","Tomás Ríos","Beto Pérez","Nico Díaz","Vera Navarro","Alba Luna","Ciro Calle","Lola Santos","Jacinto Reyes","Mara Vidal","Ramón Cano","Gabriel Costa","Pedro Lima"]
const jobs=["farmer","guard","botanist","scout","sales","recruiter","logger","miner"]
var turns
var firms=[]
var day=1
var minute=360.
var now=360.
var night=false
var started=false
var paused=false
var speed=1.
var logs=[]
var events=[]
var ui_dirty=true
var land
var island
var economy
var market
var builder
var crew
var ai
var outreach
var combat
var hud
var desk
var survivor
var title
var campaign=null
var sun:DirectionalLight3D
var world_environment:WorldEnvironment
var panorama=Camera3D.new()
var preview_names=[]
var last_safe:Vector3
var time_to_ui=0.
var panorama_time=0.
var last_result=-1
var winner=-1
var founder="El Capitán"
var _restore={}
var _next_light=0.
var _booted=false
var overlook=false
var watched_port=-1
var watch_worker=-1
var watch_zoom=1.
var watch_center=Vector3.ZERO
var reviewed_today={}
var reviewed_day=0

func module(file):
	var obj=load("res://scripts/island/"+file+".gd").new()
	if obj is Node:
		add_child(obj)
	obj.setup(self)
	return obj

func _ready():
	get_window().title="Banana Company   •   Five Shores"
	process_mode=Node.PROCESS_MODE_ALWAYS
	preview_names=names.duplicate()
	preview_names.shuffle()
	_build_lighting()
	land=load("res://scripts/island/land.gd").new()
	if land.has_method("setup"): land.setup(self)
	for i in 5: firms.append(make_firm(i))
	island=module("island")
	survivor=load("res://scripts/player.gd").new()
	survivor.name="Survivor"
	survivor.start_unarmed=false
	survivor.process_mode=Node.PROCESS_MODE_PAUSABLE
	survivor.position=land.dock(0)+Vector3.UP*.15
	add_child(survivor)
	survivor.hide()
	survivor.process_mode=Node.PROCESS_MODE_DISABLED
	survivor.on_wake=wake
	last_safe=survivor.position
	panorama.fov=48
	panorama.far=1800
	add_child(panorama)
	panorama.current=true
	flyover(0.)
	lighting()
	title=module("arrival")
	_booted=true
	var args=OS.get_cmdline_user_args()
	if get_tree().get_meta("resume_island",false) or ("--load" in args and has_save()):
		get_tree().remove_meta("resume_island")
		restore()
	elif "--play" in args or "--quick-start" in args: start()

func make_firm(i):
	var f={"id":i,"name":COMPANIES[i],"color":Color(COLORS[i]),"cash":2500,"workers":[],"levels":{},"level":1,"xp":0.,"points":0,"bonus":{},"crates":0,"dock_crates":0,"cart":0,"ships":[{"kind":"schooner","back":0.}],"wood":0,"stone":0,"metal":0,"stats":{"grown":0,"shipped":0,"sales":0,"spent":0,"earned":0,"kills":0,"stolen":0}}
	f.merge(land.create(i),true)
	for job in jobs: f.levels[job]=2 if job in STRATEGIES[i] else 1
	for k in 2:
		f.workers.append(make_worker(k+1,preview_names[i*2+k],"farmer","village" if k==0 else "specialist"))
	return f

func make_worker(id,worker_name,job,focus="village"):
	if job=="driver": job="farmer"
	var levels={}
	for key in jobs: levels[key]=2 if key==job else 1
	return {"id":id,"name":worker_name,"job":job,"levels":levels,"focus":focus,"xp":0.}

func add_worker(f,job,worker_name=""):
	var id=1
	for w in f.workers: id=maxi(id,w.id+1)
	if worker_name=="":
		for offset in names.size():
			var candidate=names[(f.id*3+id+8+offset)%names.size()]
			if not f.workers.any(func(person):return person.name==candidate):
				worker_name=candidate
				break
		if worker_name=="": worker_name="Crew %d"%id
	var w=make_worker(id,worker_name,job,"specialist" if id%2==0 else "village")
	f.workers.append(w)
	changed()
	return w

func on_duty(worker):
	return worker.get("down",0.)<=(turns.time() if turns else now)

func skill(f,job):
	var n=int(f.levels.get(job,1))+int(f.bonus.get(job,0))
	for w in f.workers:
		if w.job==job and on_duty(w): n+=int(w.levels.get(job,1))
	return n

func worker(f,job):
	for w in f.workers:
		if w.job==job and on_duty(w): return w
	return {}

func count(f,key):
	var n=0
	for b in f.buildings:
		if b.key==key and b.hp>0 and (key!="cottage" or not land.next_piece(b)): n+=1
	return n

func value(f):
	var result=f.cash+(f.crates+f.dock_crates)*5+f.cart*100-f.get("back_pay",0)
	# Freight is still an asset until the buyer settles. Mark it at the
	# same cost as warehouse inventory, never at an optimistic quote.
	for order in f.get("orders",[]):
		if order.state=="sailing": result+=5*order.crates
	for price in f.plots.values(): result+=price
	for b in f.buildings:
		result+=roundi((land.invested(b)+int(b.get("planted",false))*5)*b.hp/b.max_hp)
	for ship in f.ships:
		if market and ship.kind in market.ships: result+=market.ships[ship.kind].price
	return int(result)

func level_up(f,job):
	if f.points<=0 or job not in jobs or f.levels[job]>=10: return false
	f.points-=1
	f.levels[job]+=1
	changed()
	return true

func award(f,xp):
	f.xp+=xp
	while f.xp>=20*f.level:
		f.xp-=20*f.level
		f.level+=1
		f.points+=1
		var unlocks=[]
		for spec in land.specs.values():
			if spec.level==f.level: unlocks.append(spec.title)
		notify("Level %d  •  %s"%[f.level,", ".join(unlocks) if unlocks else "New founder skill point"],f.id)
	changed()

func pay(f,amount,reason):
	var cost=ceili(amount)
	if cost<0 or cost>f.cash: return false
	f.cash-=cost
	f.stats.spent+=cost
	record(f,-cost,reason)
	return true

func credit(f,amount,reason):
	var earned=roundi(amount)
	if earned<=0: return
	f.cash+=earned
	f.stats.earned+=earned
	record(f,earned,reason)

func record(f,amount,reason):
	events.push_front({"day":day,"minute":minute,"company":f.id,"amount":amount,"reason":reason})
	if events.size()>750: events.pop_back()
	if not f.has("accounts"): f.accounts={}
	if not f.accounts.has(day):
		f.accounts[day]=[0,0]
		for d in f.accounts.keys():
			if d<day-4: f.accounts.erase(d)
	f.accounts[day][0 if amount>0 else 1]+=amount
	changed()

func clock_text():
	if turns: return turns.phase
	return "%02d:%02d"%[int(minute/60.),int(minute)%60]

func changed():
	ui_dirty=true

func notify(message,company=0):
	if company!=0: return
	logs.push_front("D%d  %s   %s"%[day,clock_text(),message])
	if logs.size()>80: logs.pop_back()
	if hud: hud.toast(message)
	changed()
func _build_lighting() -> void:
	world_environment = WorldEnvironment.new()
	world_environment.name = "WarmDaylight"
	var environment := Environment.new()
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("2676cb")
	sky_material.sky_horizon_color = Color("bedff0")
	sky_material.ground_bottom_color = Color("608a88")
	sky_material.ground_horizon_color = Color("bedff0")
	sky_material.sky_curve = 0.18
	sky_material.sun_angle_max = 12
	sky_material.sun_curve = 0.12
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_color = Color("b8dbff")
	environment.ambient_light_energy = 0.27
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 0.85
	environment.ssao_enabled = true
	environment.ssao_radius = 0.85
	environment.ssao_intensity = 1.35
	environment.ssao_power = 1.4
	environment.glow_enabled = true
	environment.glow_intensity = 0.22
	environment.glow_bloom = 0.03
	environment.fog_enabled = true
	environment.fog_light_color = Color("a1c9dc")
	environment.fog_light_energy = 0.8
	environment.fog_density = 0.0011
	environment.fog_sky_affect = 0.25
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.16
	environment.adjustment_contrast = 1.03
	world_environment.environment = environment
	add_child(world_environment)
	sun = DirectionalLight3D.new()
	sun.name = "LateAfternoonSun"
	sun.rotation_degrees = Vector3(-49, -35, 0)
	sun.light_color = Color("fff0cf")
	sun.light_energy = 1.1
	sun.light_angular_distance = 2.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 130
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.0
	add_child(sun)

func flyover(dt):
	panorama_time+=dt
	var angle=.28+.13*sin(panorama_time*.085)
	panorama.position=Vector3(0,78,182).rotated(Vector3.UP,angle)
	panorama.look_at(Vector3(-46,13,15).rotated(Vector3.UP,angle))

func lighting():
	night=minute<360. or minute>=1350.
	var p=(minute-360.)/990.
	if turns:
		night=turns.phase not in ["Planning","Shipping"]
		p=1. if night else (.86 if turns.phase=="Shipping" else .32)
	var brightness=smoothstep(-.05,.1,p)*(1.-smoothstep(.89,1.04,p))
	var sunset=clampf(4.*brightness*(1.-brightness),0.,1.)
	sun.rotation_degrees=Vector3(-18.-47.*sin(clampf(p,0.,1.)*PI),-65+130.*p,0.)
	sun.light_energy=lerpf(.42,1.16,brightness)
	sun.light_color=Color("87b6ff").lerp(Color("fff6e2"),brightness).lerp(Color("ffb063"),sunset*.72)
	var env=world_environment.environment
	var sky=env.sky.sky_material
	sky.sky_top_color=Color("0b1734").lerp(Color("2474c5"),brightness)
	sky.sky_horizon_color=Color("445681").lerp(Color("caf1ff"),brightness).lerp(Color("ffd18f"),sunset*.75)
	sky.ground_horizon_color=sky.sky_horizon_color
	env.fog_density=.00009 if overlook else .00076
	env.fog_light_color=sky.sky_horizon_color
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("839ecb").lerp(Color("e9f5ff"),brightness)
	env.ambient_light_energy=lerpf(.46,.62,brightness)
	env.tonemap_exposure=1.0

func start(chosen=["farmer","sales","farmer","guard"],company_name="",founder_name=""):
	if started: return
	var f=firms[0]
	if company_name.strip_edges()!="": f.name=company_name.strip_edges().left(24)
	if founder_name.strip_edges()!="": founder=founder_name.strip_edges().left(22)
	for job in jobs: f.levels[job]=2 if job in chosen.slice(0,2) else 1
	for i in 2: f.workers[i]=make_worker(i+1,f.workers[i].name,chosen[i+2],f.workers[i].focus)
	title.hide()
	title.queue_free()
	panorama.current=false
	survivor.show()
	survivor.process_mode=Node.PROCESS_MODE_PAUSABLE
	survivor.set_active(true)
	survivor.first_person=false
	survivor.orbit.rotation.x=-.12
	economy=module("economy")
	outreach=module("outreach")
	market=module("market")
	for firm in firms:
		economy.prepare(firm)
		outreach.prepare(firm)
		market.prepare(firm)
	if _restore:
		restore_state()
	builder=module("builder")
	survivor.build_mode=builder
	ai=module("ai")
	combat=module("combat")
	crew=module("crew")
	if _restore:
		for key in ["ai","market","combat","outreach"]:
			if _restore.has(key): get(key).data=_restore[key]
		_restore={}
	turns=module("turns")
	if now==360. and minute==360. and not firms[0].has("turn"):
		now=0.
		minute=0.
	hud=module("hud")
	survivor.hud=hud
	desk=module("desk")
	builder.sync()
	started=true
	lighting()
	notify("Five companies ashore   •   B  Build     T  Next step" if now==0 else "Welcome back, "+founder)
	hud.refresh()

func wake():
	var f=firms[0]
	var loss=mini(f.cash,50)
	pay(f,loss,"Recovery")
	survivor.respawn()
	last_safe=survivor.position
	survivor.add_ammo("bananas",18)
	notify("Back at the dock   •   Recovery $%d"%loss)

func advance(dt,settle=false):
	while dt>0.00001:
		var part=minf(dt,minf(2.,1440.-minute))
		now+=part
		minute+=part
		dt-=part
		night=minute>=1350. or minute<360.
		work(part)
		if not settle: combat.tick(part)
		if minute>=1439.999999:
			close_books()
	if not settle and now>=_next_light:
		_next_light=now+1.
		lighting()

func work(part):
	ai.tick(part)
	economy.tick(part)
	if island and island.has_method("log_trees"): island.log_trees(part)
	outreach.tick(part)
	market.tick(part)

func close_books():
	now=day*1440.
	minute=1440.
	economy.closing=true
	for f in firms:
		market.midnight(f)
		economy.midnight(f)
		outreach.midnight(f)
	economy.move_departures()
	day+=1
	minute=0.
	now=(day-1)*1440.
	notify("Day %d   •   Books closed   •   $%d on hand"%[day,firms[0].cash])
	check_race()

func check_race():
	if winner>=0: return
	for f in firms:
		if f.cash>=100000 and value(f)>=1000000 and (winner<0 or value(f)>value(firms[winner])):
			winner=f.id
	if winner>=0:
		notify(firms[winner].name+" wins the race to a million!")
		open_page("Companies")

func _process(dt):
	if not _booted: return
	if not started:
		flyover(dt)
		return
	if desk.visible!=get_tree().paused: set_modal(desk.visible)
	if desk.visible: return
	if survivor.dead and builder.active: builder.close()
	if combat.active and overlook and fighting_here(): survey(false)
	turns.tick(dt)
	crew.tick(dt*1.5)
	if watch_worker>=0: follow_worker()
	builder.tick(dt*1.5)
	if island.has_method("tick"): island.tick(dt)
	if land.revision!=last_result:
		last_result=land.revision
		changed()
	time_to_ui-=dt
	if time_to_ui<=0. or (ui_dirty and time_to_ui<.1):
		time_to_ui=.25
		hud.refresh()
		ui_dirty=false

func _physics_process(_dt):
	if not started or get_tree().paused: return
	var pos=survivor.global_position
	if pos.y<12.8 or not island.allowed(pos):
		survivor.global_position=last_safe
		survivor.velocity=Vector3.ZERO
	elif survivor.is_on_floor(): last_safe=pos

func set_modal(on):
	get_tree().paused=on
	survivor.process_mode=Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_PAUSABLE
	if on: survivor.focus.stop()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED
	if hud: hud.visible=not on

func fighting_here():
	for i in combat.waves:
		if i==0 or combat.nearby(i): return true
	for rival in firms:
		if rival.id and combat.angry(rival) and combat.nearby(rival.id): return true
	return false

func survey(on,port=-1):
	if builder.active: builder.close()
	if on and fighting_here():
		notify("Return to the island view after combat")
		return
	overlook=on
	watched_port=port if on else -1
	watch_worker=-1
	crew.watch(watched_port)
	if on:
		survivor.focus.stop()
		survivor.process_mode=Node.PROCESS_MODE_DISABLED
		if port<0:
			panorama.position=Vector3(0,312,33)
			panorama.look_at(Vector3(0,14,0))
			panorama.fov=54
		else:
			watch_zoom=1.
			watch_center=Vector3.ZERO
			frame_port()
		panorama.current=true
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	else:
		survivor.process_mode=Node.PROCESS_MODE_PAUSABLE
		survivor.player_camera.current=true
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	lighting()
	hud.refresh()

# Look across the working road from the open side of each mirrored yard.
# The camera is the only thing that travels. Raids still target the player.
func port_center():
	var side=1. if watched_port%2 else -1.
	return island.axes[watched_port]*Vector3(side,1.3,3.)

func frame_port():
	var side=1. if watched_port%2 else -1.
	var target=port_center()+watch_center
	var offset=island.axes[watched_port].basis*Vector3(46.*side,36.,8.)
	panorama.fov=47.
	panorama.position=target+offset/watch_zoom
	panorama.look_at(target)

func follow_worker():
	var actor=crew.actor(watched_port,watch_worker)
	if not actor:
		watch_worker=-1
		return
	watch_center=actor.position+Vector3.UP-port_center()
	frame_port()

func focus_crew(at):
	var nearest=35.
	watch_worker=-1
	for key in crew.crews:
		if key.x!=watched_port: continue
		var actor=crew.crews[key]
		var point=actor.node.position+Vector3.UP*(2.5 if actor.aboard else 1.7)
		if panorama.is_position_behind(point): continue
		var distance=at.distance_to(panorama.unproject_position(point))
		if distance<nearest:
			watch_worker=key.y
			nearest=distance
	if watch_worker>=0:
		watch_zoom=3.
		follow_worker()
	else:
		watch_zoom=1.
		watch_center=Vector3.ZERO
		frame_port()

func zoom_port(at,factor):
	var before=watch_zoom
	watch_zoom=clampf(before*factor,1.,3.)
	if watch_zoom==before: return
	watch_worker=-1
	# Dolly toward the point under the cursor. Pulling back always restores
	# the whole estate, even if the cursor has since moved.
	if watch_zoom>before:
		var ray=panorama.project_ray_normal(at)
		var floor_point=Plane(Vector3.UP,land.center(watched_port).y).intersects_ray(panorama.position,ray)
		if floor_point!=null:
			watch_center+=(floor_point-port_center()-watch_center)*(1.-before/watch_zoom)
	elif before>1.:
		watch_center*=(1.-1./watch_zoom)/(1.-1./before)
	frame_port()

func survey_input(event,code):
	if code==KEY_ESCAPE:
		survey(false)
	elif code>=KEY_1 and code<=KEY_5:
		survey(true,code-KEY_1)
	elif code==KEY_SPACE:
		survey(true)
	elif code==KEY_Y: open_page("Night")
	elif event is InputEventMouseButton and event.pressed:
		if watched_port<0 and event.button_index==MOUSE_BUTTON_LEFT:
			for co in firms:
				var spot=panorama.unproject_position(land.center(co.id))
				if event.position.distance_to(spot)<=68. or hud.port_label(co.id,spot).has_point(event.position):
					survey(true,co.id)
					break
		elif watched_port>=0 and event.button_index==MOUSE_BUTTON_LEFT:
			focus_crew(event.position)
		elif watched_port>=0 and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_port(event.position,1.28 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.28)

func open_page(page):
	if overlook: survey(false)
	if builder.active: builder.toggle()
	desk.open(page)
	set_modal(true)

func _input(event):
	if not started: return
	if route_input(event): get_viewport().set_input_as_handled()

func route_input(event):
	var pressed=event is InputEventKey and event.pressed and not event.echo
	var code=event.physical_keycode if pressed else 0
	if turns.phase=="Shipping": return true
	if desk.visible:
		if code==KEY_ESCAPE:
			desk.close()
			set_modal(false)
			return true
		return desk.handle(event)
	if survivor.dead: return false
	if pressed and code==KEY_TAB:
		survey(not overlook)
		return true
	if not builder.active and code in [KEY_LEFT,KEY_RIGHT]:
		var dir=1 if code==KEY_RIGHT else -1
		var port=posmod(maxi(watched_port,0)+dir,firms.size())
		if port==0: port=posmod(dir,firms.size())
		survey(true,port)
		return true
	if overlook:
		survey_input(event,code)
		return true
	if pressed:
		match code:
			KEY_F5: save_game()
			KEY_F9: reload_save()
			KEY_Y,KEY_P: open_page("Night")
			KEY_T: next_step()
			KEY_L: open_page("Ledger")
			KEY_K,KEY_I,KEY_M: open_page("Scouts")
			KEY_J: open_page("Staff")
			KEY_N: open_page("Companies")
			KEY_O: open_page("Contracts")
			KEY_U: open_page("Research")
			KEY_F: open_page("Fleet")
			KEY_ESCAPE:
				if builder.active: builder.toggle()
				else: open_page("Help")
			KEY_B: builder.toggle()
			_:
				if hud.handle(event): return true
				if builder.active: return builder.handle(event)
				return combat.handle(event)
		changed()
		return true
	if builder.active: return builder.handle(event)
	return combat.handle(event)

func suggestion():
	var f=firms[0]
	for b in f.buildings:
		if b.hp<b.max_hp*.6: return ["Repair "+land.title(b),"Land","repair"]
	for b in f.buildings:
		if b.key!="cottage": continue
		var bit=land.next_piece(b)
		if bit and bit!=16 and b.get("stories",0): return ["Enclose the upper floor","Shelter","house_wall"]
		if bit==1: return ["Place a doorway   •   Q / E to turn","Shelter","doorway"]
		if bit==16: return ["Add a roof or upper floor","Shelter","roof"]
		if bit: return ["Place wall %d of 3"%(land.walls_built(b)+1),"Shelter","house_wall"]
	for a in [["cottage","Shelter"],["well","Water"],["coop","Food"]]:
		if not count(f,a[0]): return ["Build a "+land.specs[a[0]].title.to_lower(),a[1],a[0]]
	var growing=0
	var bare=0
	for b in f.buildings:
		if b.key=="dirt":
			if b.planted: growing+=1
			else: bare+=1
	if growing+bare<12: return ["Lay out banana plots   %d / 12"%(growing+bare),"Production","dirt"]
	if bare: return ["Plant your empty plots   •   %d left"%bare,"Production","tree"]
	if not economy.capacity(f): return ["Build a warehouse by the dock","Storage","warehouse"]
	if not economy.route(f):
		return ["Connect your store to the dock","Vehicles","road"]
	if f.cart<1: return ["Buy a donkey cart","Vehicles","cart"]
	if not worker(f,"farmer"): return ["Assign a farmer to run carts","Staff",""]
	# Once the first route is built T can skip an optional decision without
	# declining an offer, spending a point, or forcing a purchase.
	var tasks=[]
	if count(f,"tower") and not worker(f,"guard"):
		tasks.append(["Staff your towers with a guard","Staff",""])
	if count(f,"auto_peel") and not count(f,"generator"):
		tasks.append(["Power your automatic turrets","Utilities","generator"])
	if f.offers.any(func(o):return not market.problem(f,o)):
		tasks.append(["Review today's contracts","Contracts",""])
	if not count(f,"generator"): tasks.append(["Build a generator","Utilities","generator"])
	elif not count(f,"radio_post"): tasks.append(["Build a recruiting beacon","Utilities","radio_post"])
	if f.points: tasks.append(["Spend a founder skill point","Staff",""])
	for c in f.villages+f.specialists:
		if not c.signed and not outreach.problem(f,c):
			tasks.append(["Scout report   •   "+c.name,"Scouts",""])
			break
	if not count(f,"hand_peel") and not count(f,"tower") and not count(f,"auto_peel"):
		tasks.append(["Defend your port","Defense","hand_peel"])
	if not count(f,"research_bench"):
		tasks.append(["Build a research lab","Utilities","research_bench"])
	elif f.research<0 and f.completed.size()<outreach.projects.size():
		tasks.append(["Choose a research project","Research",""])
	if f.bids.any(func(o):return o.discount<0 and not market.problem(f,o)):
		tasks.append(["Review competitive bids","Contracts",""])
	for task in tasks:
		if reviewed_day!=day or not reviewed_today.has(task[1]): return task
	return ["Review your company","Ledger",""]

func next_step():
	if turns:
		turns.next()
		return
	var task=suggestion()
	if reviewed_day!=day or task[1]=="Ledger":
		reviewed_day=day
		reviewed_today.clear()
	reviewed_today[task[1]]=true
	if task[2]: builder.open(task[1],task[2])
	else: open_page(task[1])
	changed()

# Serialize data, never Nodes or resources. The old campaign saves live separately.
func has_save():
	return FileAccess.file_exists(SLOT)

func save_game():
	if not started: return false
	if survivor.dead or combat.active or (turns and turns.busy()):
		notify("Finish the skirmish before saving")
		return false
	if turns: turns.snapshot()
	var data={"version":VERSION,"firms":firms,"now":now,"day":day,"minute":minute,"founder":founder,"logs":logs,"events":events,"winner":winner,"position":survivor.position,"view":survivor.orbit.rotation,"hp":survivor.health.health,"kit":survivor.kit_state()}
	data.last_safe=last_safe
	data.first_person=survivor.first_person
	data.armor=survivor.health.armor
	data.reviewed_today=reviewed_today
	data.reviewed_day=reviewed_day
	for key in ["ai","market","combat","outreach"]:
		if get(key).get("data") is Dictionary: data[key]=get(key).data
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://saves"))
	var file=FileAccess.open(SLOT+".tmp",FileAccess.WRITE)
	if not file:
		notify("Could not open the island save")
		return false
	file.store_var(data,false)
	file.flush()
	var ok=file.get_error()==OK
	file.close()
	if not ok or not _read_save(SLOT+".tmp") or DirAccess.rename_absolute(ProjectSettings.globalize_path(SLOT+".tmp"),ProjectSettings.globalize_path(SLOT))!=OK:
		notify("Save failed. Previous save retained.")
		return false
	notify("Island saved   •   Day %d"%day)
	return true

# Match the required fields against a fresh record. Arrays with variable
# membership (crew, buildings and bookings) are checked separately below.
func _matches(value,sample):
	if sample is float:
		return (value is float or value is int) and is_finite(value)
	if typeof(value)!=typeof(sample): return false
	if sample is Dictionary:
		for key in sample:
			if not _matches(value.get(key),sample[key]): return false
	return true

func _valid_firm(f,i,template):
	const Market=preload("res://scripts/island/market.gd")
	const Outreach=preload("res://scripts/island/outreach.gd")
	if not _matches(f,template) or f.id!=i or f.level<1 or f.xp<0 or f.xp>=20.*f.level: return false
	if not _matches(f,{"hostile_until":0.,"retaliate":0.,"robbed_until":0.,"heat":0,"defenses":0,"raided":0}): return false
	if f.cart<0 or f.cart>4096 or f.work_time>=1. or f.outreach_elapsed>=1.: return false
	if f.cash<0 or f.crates<0 or f.dock_crates<0 or f.cart_load<0 or f.cart_load>f.crates: return false
	if f.cart_progress<0. or f.cart_progress>=1. or f.progress<0. or f.progress>=1.: return false
	if f.research< -1 or f.research>=Outreach.projects.size(): return false
	if f.strain not in Outreach.Lab.VARIETIES or f.strain not in f.tree.known: return false
	if f.research>=0 and f.tree.target!=Outreach.projects[f.research]: return false
	if f.has("turn"):
		if not _matches(f.turn,{"phase":"","step":0,"ally":0,"attacked":false,"recap":"","preview":0.}): return false
		if f.turn.phase not in ["Planning","After battle"] or f.turn.step not in range(6) or f.turn.ally not in [-1,1,4]: return false
	if not f.get("fruit",[]) is Array: return false
	for lot in f.get("fruit",[]):
		if not _matches(lot,{"strain":"","n":0,"age":0.}) or lot.strain not in Outreach.Lab.VARIETIES or lot.n<=0: return false
	if not f.get("accounts",{}) is Dictionary: return false
	if not _matches(f.get("logging_minutes",0.),0.) or not f.get("cleared_trees",{}) is Dictionary: return false
	if f.get("logging_minutes",0.)<0. or f.get("logging_minutes",0.)>=preload("res://scripts/island/woodland.gd").MINUTES: return false
	for tree in f.get("cleared_trees",{}):
		if not tree is int or not f.cleared_trees[tree] is bool: return false
	for d in f.get("accounts",{}):
		var row=f.accounts[d]
		if not d is int or not row is Array or row.size()!=2 or not row[0] is int or not row[1] is int: return false
	for project in f.completed:
		if not project is int or project<0 or project>=Outreach.projects.size(): return false
	for n in f.bonus.values()+f.plots.values():
		if not n is int or n<0: return false
	var ids={}
	for w in f.workers:
		if not _matches(w,template.workers[0]) or w.job not in jobs or w.id<=0 or ids.has(w.id): return false
		if not w.get("job_xp",{}) is Dictionary: return false
		for xp in w.get("job_xp",{}).values():
			if not _matches(xp,0.): return false
		ids[w.id]=true
	if i and not _matches(f.get("founder_unit"),{"id":0,"job":"","name":""}): return false
	for w in f.workers+([f.founder_unit] if i else []):
		if not _matches(w.get("down",0.),0.) or not _matches(w.get("ready_at",0.),0.): return false
		if w.has("world_pose") and (not w.world_pose is Transform3D or not w.world_pose.is_finite()): return false
	for b in f.buildings:
		if not _matches(b,{"id":0,"key":"","x":0,"z":0,"w":0,"h":0,"rot":0,"hp":0.,"max_hp":0.,"born":0.}): return false
		if b.key not in land.specs or b.max_hp<=0 or not land.available(i,Vector2i(b.x,b.z)): return false
		var spec=land.specs[b.key]
		if b.w!=(spec.h if b.rot%2 else spec.w) or b.h!=(spec.w if b.rot%2 else spec.h): return false
		if not _matches(b.get("ready_at",0.),0.): return false
		if b.key=="dirt" and not _matches(b,{"planted":false,"grow":0.,"ripe":0}): return false
		if b.key=="cottage" and (not b.get("parts",31) is int or b.get("parts",31) not in (range(16)+[31] if b.get("stories",0) else [0,1,3,5,7,9,11,13,15,31]) or not b.get("stories",0) is int or b.get("stories",0) not in range(4) or not b.get("paid",0) is int): return false
	for contact in f.villages+f.specialists:
		if not _matches(contact,{"signed":false,"name":"","cost":0,"kind":"","job":"","benefit":""}): return false
		if contact.kind not in Outreach.KINDS or (contact.kind=="village" and not contact.get("supply") is int): return false
		if contact.has("accepted") and (contact.kind!="village" or not contact.accepted is int or contact.accepted<0 or contact.accepted>contact.supply): return false
	if not f.ships and not f.get("sunk",false): return false
	for ship in f.ships:
		if not _matches(ship,template.ships[0]) or ship.kind not in Market.ships: return false
	for o in f.offers+f.bids+f.orders+f.history:
		if not _matches(o,template.offers[0]) or o.kind not in Market.ships: return false
	for o in f.orders:
		if o.state=="signed" and o.ship==-1 and f.get("sunk",false): continue
		if o.state not in ["signed","sailing"] or o.ship<0 or o.ship>=f.ships.size(): return false
	for o in f.history:
		if o.state=="paid" and not o.get("paid") is int: return false
	return true

func _valid_save(data):
	if not _matches(data,{"version":VERSION,"firms":[],"now":0.,"day":1,"minute":0.,"founder":"","logs":[],"events":[],"winner":0,
			"position":Vector3.ZERO,"view":Vector3.ZERO,"hp":0.,"kit":{"weapons":[],"ammo":{},"slot":0,"favorites":[]},
			"ai":{"next":[]},"market":{"seq":0,"news":[],"events":{},"auction":0,"next":0.},
			"combat":{"next_theft":0.,"next_patrol":0.,"raids":{},"ammo":0.},"outreach":{"owners":{}}}): return false
	if data.version!=VERSION or data.firms.size()!=5 or data.winner< -1 or data.winner>=5: return false
	if data.day<1 or data.minute<0. or data.minute>=1440. or absf(data.now-((data.day-1)*1440.+data.minute))>.001: return false
	if data.hp<=0. or not data.view.is_finite() or not _matches(data.get("armor",0.),0.): return false
	if not data.get("first_person",false) is bool: return false
	if not data.get("reviewed_today",{}) is Dictionary or not data.get("reviewed_day",0) is int: return false
	var kit=data.kit
	if kit.slot< -1 or kit.slot>=kit.weapons.size(): return false
	for w in kit.weapons:
		if not _matches(w,{"id":"","mag":0}) or w.mag<0 or w.mag>survivor.weapon_stats(w.id).get("magazine",-1): return false
	for key in kit.ammo:
		if not key is String or not kit.ammo[key] is int or kit.ammo[key]<0: return false
	for line in data.logs+data.market.news+kit.favorites:
		if not line is String: return false
	for event in data.events:
		if not _matches(event,{"day":0,"minute":0.,"amount":0,"company":0,"reason":""}): return false
		if event.company<0 or event.company>=5: return false
	for event in data.market.events.values():
		if not _matches(event,{"city":"","event":"","hit":false}): return false
	if data.ai.next.size()!=5 or not _matches(data.combat.get("planned",0),0): return false
	for at in data.ai.next:
		if not _matches(at,0.): return false
	for i in data.combat.raids:
		if not i is int or i<0 or i>=5 or not _matches(data.combat.raids[i],{"night":0,"at":0.}): return false
	for owner in data.outreach.owners.values():
		if not owner is int or owner<0 or owner>=5: return false
	var template=make_firm(0)
	for script in [preload("res://scripts/island/economy.gd"),preload("res://scripts/island/outreach.gd"),preload("res://scripts/island/market.gd")]:
		var part=script.new()
		part.setup(self)
		part.prepare(template)
	for i in 5:
		if not _valid_firm(data.firms[i],i,template): return false
	return true

func _read_save(path=SLOT):
	if not FileAccess.file_exists(path): return {}
	var file=FileAccess.open(path,FileAccess.READ)
	# store_var prefixes a byte count. Reject a truncated or implausible
	# frame before asking the decoder to allocate a buffer for it.
	if not file or file.get_length()<12 or file.get_length()>16*1024*1024: return {}
	if file.get_32()!=file.get_length()-4 or file.get_32()!=TYPE_DICTIONARY: return {}
	file.seek(0)
	var data=file.get_var(false)
	if data is Dictionary and data.get("firms") is Array:
		for f in data.firms:
			if f is Dictionary and f.get("workers") is Array and f.get("levels") is Dictionary and f.levels.has("driver"):
				for w in f.workers+[f]:
					if not w is Dictionary or not w.get("levels") is Dictionary: return {}
					w.levels.farmer=maxi(w.levels.get("farmer",1),w.levels.get("driver",1))
					w.levels.erase("driver")
					if w.get("job")=="driver":
						w.job="farmer"
						if w.get("job_xp") is Dictionary: w.job_xp.erase("farmer")
					if w.get("relief_job")=="driver": w.erase("relief_job")
				if f.get("specialists") is Array:
					for c in f.specialists:
						if c is Dictionary and c.get("job")=="driver":
							c.job="farmer"
							c.benefit="Level 5 farmer"
				for offer_key in ["offers","bids","orders","history"]:
					if not f.get(offer_key) is Array: return {}
					for o in f[offer_key]:
						if not o is Dictionary: return {}
						o.quoted_premium=0
				preload("res://scripts/island/outreach.gd").migrate(f)
	return data if _valid_save(data) else {}

func restore():
	if started: return false
	_restore=_read_save()
	if not _restore: return false
	start()
	return true

func reload_save():
	if not has_save():
		notify("No island save yet   •   F5 to save")
		return
	if not _read_save():
		notify("Cannot read this save. Current game kept.")
		if desk.visible: desk.message.text=logs.front()
		return
	get_tree().set_meta("resume_island",true)
	get_tree().paused=false
	get_tree().reload_current_scene.call_deferred()

func _safe_location(pos):
	return pos is Vector3 and pos.is_finite() and pos.y>=13.99 and pos.y<60. and island.allowed(pos)

func restore_state():
	for key in ["day","minute","now","founder","winner","logs","events"]: set(key,_restore[key])
	reviewed_today=_restore.get("reviewed_today",{})
	reviewed_day=_restore.get("reviewed_day",0)
	for i in 5:
		firms[i].clear()
		firms[i].merge(_restore.firms[i])
	land.revision+=1
	var safe=_restore.get("last_safe",_restore.position)
	last_safe=safe if _safe_location(safe) else land.dock(0)+Vector3.UP*.15
	survivor.position=_restore.position if _safe_location(_restore.position) else last_safe
	survivor.orbit.rotation=_restore.view
	survivor.first_person=_restore.get("first_person",false)
	survivor.health.health=minf(_restore.hp,survivor.health.max_health)
	survivor.health.armor=clampf(_restore.get("armor",survivor.health.max_armor),0.,survivor.health.max_armor)
	survivor.load_kit(_restore.kit)
	if island.has_method("refresh_woodland"): island.refresh_woodland()
	lighting()
