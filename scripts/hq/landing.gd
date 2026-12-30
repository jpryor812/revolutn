extends Node3D
const Payroll=preload("res://scripts/hq/payroll.gd")
## The current task and pending hires travel with the save. Actors, boats and dock
## coordinates are reconstructed against the current working pier.
const Actor=preload("res://scripts/hq/combat_actor.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Coast=preload("res://scripts/town/coastal_art.gd")
const Course=preload("res://scripts/hq/collection_route.gd")
const Letter=preload("res://scripts/ui/letter.gd")
const Wake=preload("res://scripts/town/bow_wave.gd")
var g
var stage=""
var elapsed=0.
var boat
var foam
var guests=[]
var berth=null
var opening=false
var pier_revision=-1
const LAND_PRICE=1000
const PROJECTS={
	"farm":["Plantation   •   40 Gros Michel trees","Plant four ten-tree plots together on the west field. The growers will plant them immediately.",Vector2(-55,18),67.],
	"small_warehouse":["Small warehouse   •   250 crates","Farmers carry packed crates here until a cart takes them to the dock. Without storage, the crew must stop picking. This warehouse starts empty and holds 250 crates. Place it by the cart road south of the sorting tables.",Vector2(-16,36),48.],
	"warehouse":["Warehouse   •   500 crates","Place storage between the packing shed and the pier. The cart needs somewhere to collect the harvest.",Vector2(-21,28),50.],
	"barricade":["Two barricades   •   North road","Stop the collectors before they reach the warehouse. Put one barricade at each gold flag.",Vector2(5,-14),32.]
}
const PLAZA=Vector2(-3.5,14.)
const BENCH_REACH=4.5
var marker
var orders_page
var route
var drill=preload("res://scripts/hq/watch_drill.gd").new()

func destination():
	match stage:
		"workshop","office","guard_workshop":return desk()
		"road","barricade","volunteers","guard_posts":return Course.ROAD
		"investigate":return g.s.defense.dispatch
		"incoming","meet":return berth+Vector2(1,17)
		_:return g.combat.office_pos()+PLAZA

func distance_to_goal():
	return g.combat.planar(g.combat.player.position).distance_to(destination())

func indicator(where,height):
	var label=Label3D.new()
	add_child(label)
	label.global_position=g.land.ground(where)+Vector3.UP*height
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test=true
	label.fixed_size=true
	label.pixel_size=.0008
	label.font_size=35
	label.outline_size=12
	label.outline_modulate=Color("102d26")
	label.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM
	label.modulate=Color("ffdf73")
	return label

func face_goal():
	var delta=destination()-g.combat.planar(g.combat.player.position)
	g.yaw=atan2(-delta.x,-delta.y)
	g.pitch=-.14
	g.set_third(true)

func desk():
	return g.combat.office_pos()+g.Catalog.BENCH

func near_bench():
	return g.third and not g.battle and not g.mission and not g.build.selected and g.combat.planar(g.combat.player.position).distance_to(desk())<BENCH_REACH

func setup(game):
	g=game
	drill.setup(game)
	restore()

func restore():
	reset()
	if not g.s.has("passengers"):g.s.passengers=[]
	opening=g.s.get("landing","")!=""
	g.combat.player.armed=not opening or g.s.get("crafted",false)
	if opening:
		g.set_third(true)
		g.combat.player.rig.set_gun("38_revolver" if g.combat.player.armed else "")
	if g.s.defense.get("tutorial",false):
		# Older preparation saves predate the explicit watch stage.
		opening=true
		set_stage("watch")
		return
	if opening or g.s.passengers:
		if opening and g.s.landing=="volunteers" and g.s.has("intro_position"):
			g.combat.player.position=g.combat.free_spot(g.s.intro_position)
		set_stage(g.s.landing if opening else "incoming")
		if opening:
			if stage=="landing":
				g.yaw=0.
				g.pitch=-.18
				frame(0.)
			elif stage in ["farm","small_warehouse","warehouse","hiring"]:
				if stage=="hiring":
					g.combat.player.position=position+Vector3(0,.95,17.)
					g.s.job_lesson=clampi(g.s.get("job_lesson",0),0,7)
				resume_step()
			else:
				if stage=="barricade":
					g.combat.player.position=g.combat.free_spot(Vector2(3,-10))
				elif g.s.has("intro_position"):
					g.combat.player.position=g.combat.free_spot(g.s.intro_position)
				face_goal()

func reset():
	route=null
	for obj in get_children():obj.free()
	boat=null
	marker=null
	guests.clear()
	berth=null
	stage=""
	elapsed=0.

func start():
	g.s.stone=10 # Leave one stone after the storehouse and well.
	# Two members of the starting roster arrive on the morning ferry.
	for p in [g.s.people[9],g.s.people[11]]:
		g.s.people.erase(p)
		g.s.passengers.append(p)
	g.s.charter=false
	g.s.crafted=false
	g.town.stats()
	g.land.refresh()
	g.economy.recompute()
	opening=true
	g.set_third(true)
	g.combat.player.armed=false
	g.combat.player.rig.set_gun("")
	set_stage("landing")
	g.yaw=0.
	g.pitch=-.18
	g.economy.frame(0.)
	frame(0.)
	g.update_camera()

func passenger(w):
	var a=Actor.new()
	add_child(a)
	a.outfit("matriarch" if w.id==-1 else "villager",w.id,w)
	a.label.modulate=Color("ffdf73")
	a.label.font_size=30
	guests.append(a)

func skiff(color):
	boat=Node3D.new()
	add_child(boat)
	var hull=Node3D.new()
	boat.add_child(hull)
	hull.scale=Vector3(.49,1.,.5)
	Coast.hull(hull,color)
	for z in [-1.85,0.,1.94]:
		Art._box(boat,Vector3(2.,.075,.33),"dfab6a",Vector3(0,.77,z))
	for side in [-1,1]:
		Art._box(boat,Vector3(.1,.09,4.2),"75412a",Vector3(1.17*side,.8,.25))
		Art._tube(boat,.045,.045,1.55,"603826",Vector3(side,.99,2.25))
	Art._box(boat,Vector3(2.19,.1,1.63),"166f66",Vector3(0,1.81,2.29))
	for i in range(-2,3):
		Art._box(boat,Vector3(.2,.12,1.66),"ffe3aa",Vector3(i*.43,1.81,2.29))
	Coast.float_ring(boat,Vector3(0,.83,3.05))
	foam=Node3D.new()
	boat.add_child(foam)
	Wake.attach(foam,2.4,6.7,.08)

func set_stage(next):
	reset()
	stage=next
	if opening:g.s.landing=next
	var docks=g.sites("dock")
	if not docks:return
	berth=g.pos(docks[0])
	position=Vector3(berth.x,0,berth.y)
	if next in drill.STAGES:drill.begin()
	if next in ["road","barricade","guard_workshop","guard_posts"]:
		route=Course.new()
		add_child(route)
		route.show_route(g)
	if next in PROJECTS:
		mark_site()
		return
	match next:
		"hiring":return
		"workshop","office","road","guard_workshop":
			marker=indicator(destination(),3.)
		"investigate":
			marker=indicator(destination(),2.65)
			var paper=Node3D.new()
			add_child(paper)
			paper.global_position=g.land.ground(destination())+Vector3.UP*.14
			paper.rotation=Vector3(-.12,.54,.03)
			Art._box(paper,Vector3(.62,.02,.43),"fff1cd",Vector3.ZERO)
			Art._box(paper,Vector3(.6,.025,.03),"b89b68",Vector3(0,0,.035))
			Art._box(paper,Vector3(.095,.04,.095),"a72913",Vector3(0,.01,.035))
		"landing","hale","protection","pledge":
			passenger({"id":-1,"name":"Doña Remedios"})
			guests[0].global_position=g.land.ground(destination())
			marker=indicator(destination(),2.55)
			guests[0].rig.play_gesture("wave")
			if next=="landing":skiff("216b79")
		"incoming","meet":
			skiff("c65732")
			for w in g.s.passengers.slice(0,2):passenger(w)
			marker=indicator(destination(),3.2)

func go_to_pier():
	if g.battle or g.mission:return
	if g.s.defense.get("tutorial",false):
		g.note("The ferry will dock when the road is safe.")
		return
	if berth==null:
		g.note("Reopen a commercial dock to receive passengers.")
		return
	g.build.cancel()
	g.combat.motion.reset()
	g.paused=false
	g.combat.player.position=position+Vector3(0,.95,21. if stage!="hale" else 26.)
	g.yaw=-.64 if stage=="incoming" else 0.
	g.pitch=-.13
	g.set_third(true)

func enqueue(w):
	g.s.passengers.append(w)
	if not stage:set_stage("incoming")
	g.pause_event("Morning ferry",w.name+" is coming to Puerto Platanera to look for work. Meet at the end of the commercial dock to discuss a job.",[["Meet at the dock",go_to_pier,berth==null],["Later   •   Hiring",Callable()]])

func send_off():
	# Back away from the landing to keep the passenger berth clear.
	if not boat:return
	boat.reparent(g.land)
	var out=boat.transform.basis.z
	var trip=boat.create_tween()
	trip.tween_property(boat,"position",boat.position+out*14.,3.).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	trip.tween_property(boat,"rotation:y",PI,1.5)
	trip.tween_callback(foam.show)
	trip.tween_property(boat,"position",boat.position+out*14.+Vector3.BACK*620.,48.)
	trip.tween_callback(boat.queue_free)
	boat=null

func finish_landing():
	g.combat.player.position=position+Vector3(0,.95,26.)
	g.combat.player.velocity=Vector3.ZERO
	send_off()
	set_stage("hale")
	g.update_camera()

func frame(dt):
	visible=not g.battle and not g.mission
	if not stage or not visible:return
	if not opening and pier_revision!=g.land.revision:
		pier_revision=g.land.revision
		var docks=g.sites("dock")
		var current=g.pos(docks[0]) if docks else null
		if current!=berth:set_stage("incoming")
	if berth==null:return
	if stage in PROJECTS:
		marker.visible=stage=="barricade" or not g.build.selected
		return
	if stage in drill.STAGES:
		drill.frame(dt)
		if stage!="guard_workshop":return
	if stage in ["workshop","guard_workshop","office","investigate","road"]:
		var distance=distance_to_goal()
		match stage:
			"workshop","guard_workshop","office":
				marker.text=("E   Office workbench" if stage!="office" else "E   Open Shipping") if distance<BENCH_REACH else waypoint("Office workbench" if stage!="office" else "Office desk",distance)
			"investigate":
				marker.text="E   Investigate\n▼" if distance<4.5 else waypoint("Dropped orders",distance)
			"road":
				marker.text=waypoint("North road",distance)
				if distance<=8. and g.third and not g.page:
					set_stage("barricade")
					g.note("Press B   •   Build two barricades at the gold flags")
		return
	elapsed+=dt
	var hero=g.combat.player
	if boat:
		boat.rotation.z=.029*sin(elapsed*2.7)
		boat.rotation.x=.013*sin(elapsed*1.9)
		boat.position.y=.055*sin(elapsed*2.2)
	if stage=="landing":
		var t=clampf(elapsed/3.6,0.,1.)
		boat.position.z=31.95+17.*pow(1.-t,1.45)
		foam.visible=t<.94
		var step=smoothstep(3.6,4.42,elapsed)
		hero.position=boat.to_global(Vector3(0,.8,-1.7)).lerp(position+Vector3(0,.95,26.),step)
		hero.position.y+=sin(PI*step)*.38
		hero.velocity=Vector3.FORWARD*4. if step>0 else Vector3.ZERO
		hero.pose(dt,g.camera)
		if elapsed>=4.42:finish_landing()
	elif stage=="incoming":
		var t=clampf(elapsed/4.,0.,1.)
		boat.rotation.y=PI*.5
		boat.position.x=6.82+24.*pow(1.-t,1.45)
		boat.position.z=16.85
		foam.visible=t<.94
		for i in guests.size():
			var a=guests[i]
			var step=smoothstep(4.+i*.56,5.45+i*.56,elapsed)
			var from=boat.transform*Vector3(0,.82,-1.83+i*1.83)
			a.position=from.lerp(Vector3(1.37,.95,15.9+i*1.95),step)
			a.position.y+=sin(PI*step)*.32
			a.velocity=Vector3.LEFT*3. if step>0 and step<1. else Vector3.ZERO
		if elapsed>=6.1:
			stage="meet"
			if opening:g.s.landing=stage
			guests[0].rig.play_gesture("wave")
	elif stage=="meet" and boat:
		boat.rotation.y=PI*.5
		boat.position.x=6.82
		boat.position.z=16.85
		foam.hide()
		for i in guests.size():guests[i].position=Vector3(1.37,.95,15.9+i*1.95)
	var closest=nearby()
	if stage in ["incoming","meet"]:
		marker.visible=distance_to_goal()>12.
		marker.text=waypoint("Meet the ferry",distance_to_goal())
	if stage in ["landing","hale","protection","pledge"]:
		var distance=ceili(hero.position.distance_to(guests[0].global_position))
		marker.visible=stage!="landing" and distance>12
		marker.text=waypoint("Office plaza" if distance>32 else "Doña Remedios",distance)
	for a in guests:
		a.face(hero.position-position)
		a.pose(dt,g.camera)
		a.label.visible=g.third and not marker.visible and stage in ["meet","hale","protection","pledge"] and (a==closest or closest==null)
		a.label.text=("E   " if closest==a else "")+a.person.name

func waypoint(place,distance):
	return "%s   •   %d m\n▼"%[place,ceili(distance)]

func nearby():
	var best=null
	var dist=4.5
	if stage in ["meet","hale","protection","pledge"]:
		for a in guests:
			var d=g.combat.player.position.distance_to(a.global_position)
			if d<dist:
				best=a
				dist=d
	return best

func hint():
	if stage=="volunteers":return "Meet Lupe and Beto at the barricades   •   They’re coming to help."
	if stage=="guard_workshop":return "Office workbench   •   E to craft revolvers for Lupe and Beto   •   %d / 2 ready"%drill.count()
	if stage=="guard_posts":return "E near each guard at the barricades   •   Issue a revolver and choose Front path   •   %d / 2 ready"%(2-drill.remaining().size())
	if stage=="watch":
		if g.battle:return g.combat.summary()
		return "Wait at the barricades    •    "+g.combat.summary()
	if stage=="road":return "Go against the arrows to the two gold flags on the north road. The arrows show the soldiers’ route."
	if stage=="barricade":
		var count=g.s.get("barricades_placed",0)
		if g.page:return "Build   /   Defense   •   Choose Barricade, then aim at a gold flag"
		if g.build.selected:return "%d / 2 built   •   "%count+("Left click at a gold flag to place one barricade" if not g.build.message or g.build.message.begins_with("Barricade") else g.build.message)
		return "%d / 2 barricades   •   Press B to build at the gold flags"%count
	if stage in PROJECTS:
		if g.page:return "Choose a site or use the site with gold flags."
		if g.build.selected:return "Click to place   •   "+g.build.message+"   /   Right click to cancel"
		return PROJECTS[stage][0]+"    •    B to open construction"
	if stage=="investigate":return "Investigate the orders dropped on the road   •   Press E by the letter"
	if stage=="protection":return "Return to Doña Remedios in the plaza   •   Press E to discuss protection"
	if stage=="pledge":return "Take the orders to Doña Remedios   •   Press E to speak by the office"
	if stage=="hiring":
		if not g.page:return "P   Reopen Hiring"
		return "Next   •   Review each highlighted job" if g.s.get("job_lesson",0)<7 else "Keep or change jobs. Confirm when everyone has work."
	if stage=="office":return "Walk to the office   •   Press E at the desk to start shipping"
	if stage=="workshop":return "Walk to the yellow office   •   Press E at the workbench to craft a revolver"
	if stage=="landing":return "Puerto Platanera    •    Coming ashore    /    Space to skip crossing"
	if stage=="hale":return "WASD to walk inland to the office plaza   •   E to speak with Doña Remedios   /   Shift sprint   /   Space jump"
	if stage=="incoming":return "Walk down to the pier   •   Meet the two passengers stepping ashore"
	return "Walk to the two passengers and press E once to welcome both." if opening else "Walk up to the passenger and press E."

func talk():
	if stage=="investigate" and distance_to_goal()<4.5:
		investigate()
		return true
	if near_bench() and stage=="office":
		opening=false
		g.s.landing=""
		g.s.trade_intro="shipping"
		g.land.refresh()
		g.reading_first_sale=true
		g.ui.flash_time=0.
		g.s.erase("intro_position")
		if g.town.shortages:g.s.short_since=g.now()
		reset()
		if not g.s.econ.offers:g.economy.offers()
		g.show_page("Shipping")
		return true
	if near_bench() and (not opening or stage in ["workshop","guard_workshop"]):
		if g.sites("office"):g.open_workbench()
		else:g.note("Repair the office to use its workbench.")
		return true
	if stage=="guard_posts":return drill.talk()
	var a=nearby()
	if not a:return drill.talk() if not opening else false
	if stage=="protection":
		g.pause_event("Doña Remedios   /   Protect the harvest","“Forty trees! Now we have something worth stealing. The General’s men come down that north road and take everything we grow. We need your protection.”\n\n“Put up a little warehouse by the cart road. I’ll find some scrap metal. With that and two pieces of wood, you can make a revolver at the office workbench.”",[["Plan the warehouse",plan_warehouse],["Talk again later",Callable()]])
	elif stage=="pledge":
		if g.s.passengers:
			g.pause_event("Doña Remedios   /   A deal kept","“You paid our families and you kept the General out of our warehouse. Puerto Platanera will work with you.”\n\n“Two more hands are coming in on the ferry. Walk to the end of the dock. They want what we want, work and protection.”",[["I’ll meet them at the dock",meet_arrivals]])
		else:
			g.pause_event("Doña Remedios   /   A deal kept","“The village stands with you. Let’s get the crew ready to ship our first bananas.”",[["Review the crew",start_hiring]])
	elif stage=="hale":
		if not g.s.has("charter"):
			set_stage("incoming") # Original landing saves already own their grove.
			return true
		g.pause_event("Doña Remedios   /   Village matriarch","“The General took our last harvest, right down to the saplings. You want to buy the village and start a company? Pay our families $%d for the land, replant the field and plant forty trees. Then build a warehouse to protect the harvest.”"%LAND_PRICE,[["Buy the village   •   $%d"%LAND_PRICE,buy_land],["Let me look around",Callable()]])
	else:
		var w=a.person
		var line="I heard you’re hiring. Is there a place for me here?"
		if opening and g.s.has("charter"):
			var offers=[]
			for p in g.s.passengers:
				offers.append("%s   •   %s L%d   •   $%d/week"%[p.name,p.role.capitalize(),p.level,Payroll.wage(p)])
			g.pause_event("Bruno & Emilio   /   At the pier","“We heard you stood up to the General. I build, Emilio farms. Is there work for us here?”\n\nOffer work and protection at these starting wages. You can change jobs in Hiring.\n\n"+"\n".join(offers),[["Welcome both   •   Open Hiring",welcome],["Talk later",Callable()]])
			return true
		var opts=[["Welcome aboard   •   Open Hiring",hire_at_dock.bind(w)],["Talk later",Callable()]]
		if not opening:opts.append(["Decline",resolve.bind(w,"")])
		g.pause_event(w.name+"   /   "+w.role.capitalize()+" level "+str(w.level),"“"+line+"”\n\nSpare beds   %d      Food   %d      Water   %d"%[g.s.beds-g.population(),g.s.food-g.population(),g.s.water-g.population()],opts)
	return true

func hire_at_dock(w):
	if opening:
		roles(w) # Legacy tutorial saves from before the charter.
		return
	if w not in g.s.passengers:return
	resolve(w,"idle")
	g.show_page("Hiring")

func roles(w):
	g.pause_event("A job for "+w.name,"Choose a job. Each offer shows skill level and weekly pay. You can reassign workers in Hiring.",[["Back to the pier",Callable()]])
	var grid=GridContainer.new()
	grid.columns=3
	g.ui.dialog.add_child(grid)
	g.ui.dialog.move_child(grid,2)
	for job in g.ROLES:
		if job=="idle":continue
		var level=w.skills[job]
		g.ui.make_button(grid,"%s   L%d   $%d"%[job.capitalize(),level,Payroll.wage(w,level)],g.ui.choose.bind(resolve.bind(w,job)),false,"",true,job==w.role)

func resolve(w,job):
	if not w in g.s.passengers:return
	g.s.passengers.erase(w)
	for a in guests.duplicate():
		if a.person==w:
			guests.erase(a)
			a.queue_free()
	if job:
		w.role=job
		w.level=w.skills[job]
		if job!="idle":w.shift=g.now()
		g.s.people.append(w)
		if job=="scout":g.council.normalize_scouts()
		g.town.stats()
		g.land.refresh()
		g.economy.recompute()
		g.note(w.name+"   •   Choose a job in Hiring." if job=="idle" else w.name+" joined the "+job+" crew.")
	if guests:return
	send_off()
	reset()
	if opening:
		opening=false
		g.s.landing=""
		g.s.frame_estate=true
		g.combat.player.armed=true
		g.combat.player.rig.set_gun("38_revolver")
		g.combat.first_warning()
	elif g.s.passengers:set_stage("incoming")

# Keep the paid placement option and its suggested footprint in sync.
func mark_site():
	if stage=="barricade":
		marker=Node3D.new()
		add_child(marker)
		for p in remaining_posts():
			var v=g.land.ground(p)-position
			Art._box(marker,Vector3(.1,1.8,.1),"694f20",v+Vector3.UP*.9)
			Art._box(marker,Vector3(.62,.45,.06),"ffce43",v+Vector3(.3,1.6,0))
			Art._box(marker,Vector3(1.85,.1,.9),"ffd655",v+Vector3.UP*.1)
		return
	var pt=PROJECTS[stage][2]
	var size={"farm":Vector2(34,34),"barricade":Vector2(4,1)}.get(stage,g.Catalog.ITEMS[stage].size)
	marker=Node3D.new()
	add_child(marker)
	for x in [-1,1]:
		for z in [-1,1]:
			var v=pt+size*Vector2(x,z)*.5
			var corner=g.land.ground(v)-position
			var length=minf(3.,size.y*.4)
			Art._box(marker,Vector3(.14,1.9,.14),"683d28",corner+Vector3.UP*.95)
			Art._box(marker,Vector3(.85,.52,.08),"ffce43",corner+Vector3(x*.39,1.68,0))
			Art._box(marker,Vector3(length,.09,.18),"fff1b4",corner+Vector3(-x*length*.5,.15,0))
			Art._box(marker,Vector3(.18,.09,length),"fff1b4",corner+Vector3(0,.15,-z*length*.5))

func buy_land():
	if stage!="hale" or g.s.charter or not g.pay(LAND_PRICE):return
	g.s.charter=true
	g.note("Village purchase   •   $%d paid to the families"%LAND_PRICE)
	set_stage("farm")
	resume_step()

func plan_warehouse():
	if stage!="protection":return
	set_stage("small_warehouse")
	resume_step()

func required_page():
	if stage in PROJECTS:return "Build"
	if stage=="hiring":return "Hiring"
	return ""

func resume_step():
	g.paused=false
	g.build.cancel()
	if stage=="barricade":
		g.ui.flash("Choose Barricade, then place one at each gold flag.")
		g.show_page("Build")
	elif stage in PROJECTS:
		g.set_third(false)
		g.center=PROJECTS[stage][2]
		g.zoom=PROJECTS[stage][3]
		if stage=="small_warehouse":
			# Frame the new grove and the proposed store in the same view.
			g.center=Vector2(-40,24)
			g.zoom=102.
		g.show_page("Build")
	elif stage=="hiring":
		g.set_third(false)
		g.center=Vector2(-11,24)
		g.zoom=109.
		g.show_page("Hiring")
	else:face_goal()

func panel(ui):
	if stage=="hiring":
		ui.sidebar.hiring_chart()
	elif stage in PROJECTS:
		if stage=="barricade":
			ui.heading("Build   /   Defense")
			ui.text(PROJECTS[stage][1])
			ui.row("Placed","%d / 2"%g.s.get("barricades_placed",0))
			var post=g.Catalog.ITEMS.barricade
			ui.table(["Each post","Materials","Defense"],[["$%d"%g.build.cash_cost(post),"%d wood"%post.wood,"+1"]])
			ui.make_button(ui.body,"➜   Barricade   •   Build on foot",choose_post,false,"",true,true)
			ui.text("Left click when the outline turns green. Your aim shifts to the next flag automatically. Right click to cancel.")
			ui.heading("Hold the road")
			ui.table(["Control","Action"],[["X beside cover","Crouch behind the barricade"],["Hold right click or V","Peek and aim"],["Left click","Fire the revolver"]])
			return
		var info=PROJECTS[stage]
		var n=plots(info[2]).size()
		var item=g.Catalog.ITEMS[stage]
		var first=stage=="farm"
		ui.heading(("1 of 2" if first else "2 of 2")+"   /   "+info[0])
		if stage=="small_warehouse":ui.row("West field   •   Planted","40 Gros Michel trees")
		ui.teach(ui.heading.bind("West field   /   "+("Your first 40 trees" if first else "Your first warehouse")))
		ui.teach(ui.text.bind(info[1]))
		var costs=[]
		for key in ["cash","wood","stone","metal"]:
			var expense=item[key]*n
			if not expense:continue
			var sign="$" if key=="cash" else ""
			costs.append([key.capitalize(),sign+str(g.s[key]),"−"+sign+str(expense),sign+str(g.s[key]-expense)])
		ui.table(["Budget","On hand","Build cost","Left"],costs)
		ui.make_button(ui.body,"Build at the marked site   •   $%d"%(n*g.build.cash_cost(item)),place_here,false,"",true,true)
		ui.action("Choose site   •   Place by hand",g.build.choose.bind(stage))
		ui.teach(ui.text.bind("The gold flags mark the suggested site. Choose site to place it yourself. Zoom with the wheel, pinch or + / −. Left click when the footprint turns green."))
		ui.teach(ui.heading.bind("Next   /   "+("Store the harvest" if first else "Protect the harvest")))
		ui.teach(ui.text.bind("Stay in Build after planting. Next you’ll put up a small warehouse." if first else "Doña Remedios needs your protection, too. She’ll bring scrap metal so you can craft a revolver at the office workbench."))

func place_here():
	g.build.choose(stage)
	g.build.commit(plots(PROJECTS[stage][2]))

func remaining_posts():
	return Course.POSTS.filter(func(p):
		return not g.sites("barricade").any(func(b):return g.pos(b)==p))

func choose_post():
	g.build.choose("barricade")
	var targets=remaining_posts()
	if not targets:return
	g.ui.flash("Aim at the flag. Left click when the footprint turns green.")
	# Look down at the available marker so the first placement works on a
	# controller or trackpad without a second camera mode.
	var to=g.land.ground(targets.front())-(g.combat.player.position+Vector3.UP*1.5)
	g.yaw=atan2(-to.x,-to.z)
	g.pitch=clampf(asin(to.normalized().y),-1.1,-.15)
	g.update_camera()

func plots(p):
	if stage=="farm":return [p+Vector2(-9,-9),p+Vector2(9,-9),p+Vector2(-9,9),p+Vector2(9,9)]
	if stage=="barricade":
		var nearest=p
		var distance=4.
		for target in remaining_posts():
			if target.distance_to(p)<distance:
				distance=target.distance_to(p)
				nearest=target
		return [nearest]
	return [p]

func site_error(points):
	if not stage in PROJECTS or g.build.selected!=stage:return "Choose the current project"
	var p=(points[0]+points[-1])*.5
	if stage=="barricade":
		if distance_to_goal()>10.:return "Walk closer to the north road"
		if points.size()!=1 or p not in remaining_posts():return "Aim down at a gold flag"
		if g.build.turn%2:return "Press R to face the road"
		return ""
	if plots(p)!=points:return "Place the entire project together"
	match stage:
		"farm":
			if p.x> -50. or p.x< -72. or absf(p.y-18.)>15.:return "Use the open west field"
		"small_warehouse":
			if p.x> -12. or p.x< -25. or p.y<27. or p.y>44.:return "Choose land south of the packing shed"
		"warehouse":
			if p.x> -12. or p.x< -25. or p.y<19. or p.y>41.:return "Choose land south of the packing shed"
	return ""

func built():
	g.ui.flash_time=0.
	g.town.stats()
	g.build.cancel()
	g.economy.recompute()
	match stage:
		"farm":
			g.economy.offers()
			set_stage("small_warehouse")
			resume_step()
		"small_warehouse":
			if g.s.get("crafted",false):
				set_stage("road")
				face_goal()
				return
			g.s.metal+=2
			set_stage("workshop")
			g.close_page()
			g.zoom=25.
			g.center=Course.warehouse(g)-Vector2(g.zoom*.26*get_viewport().get_visible_rect().size.aspect(),0)
			g.update_camera()
			g.pause_event("Small warehouse   /   0 of 250 crates","Doña Remedios hands you two pieces of metal.\n\n“The General heard the word ‘corporation’ and sent six collectors. They’ll come down the north road to empty that warehouse.”\n\n“Take the metal and two wood to the yellow office. Make a banana revolver at the workbench.”",[["Walk to the office",face_goal]])
			g.ui.reveal_site()
		"warehouse":
			set_stage("road")
			face_goal()
		"barricade":
			if remaining_posts():
				g.s.barricades_placed=1
				set_stage("barricade")
				choose_post()
				g.note("One down   •   Left click at the last flag")
				return
			g.s.erase("barricades_placed")
			set_stage("volunteers")
			g.yaw=PI
			g.pitch=-.12
			g.note("Two volunteers are coming up the road. Meet them at the barricades.")

func meet_arrivals():
	set_stage("incoming")
	face_goal()

func welcome():
	if stage!="meet":return
	if not g.s.has("arrivals"):g.s.arrivals=[]
	for w in g.s.passengers.duplicate():
		g.s.arrivals.append(w.id)
		g.s.passengers.erase(w)
		g.s.people.append(w)
	g.town.stats()
	g.land.refresh()
	g.economy.recompute()
	send_off()
	start_hiring()

func start_hiring():
	g.s.erase("preview_roster")
	g.s.job_lesson=0
	set_stage("hiring")
	resume_step()

func brief(shortcut=false):
	if stage!="hiring" or g.workers("idle") or g.s.get("job_lesson",0)<7:return
	g.close_page()
	g.s.erase("arrivals")
	g.s.erase("job_lesson")
	if not g.s.crafted: # A saved charter from before the change in sequence.
		g.s.metal=maxi(2,g.s.metal)
		set_stage("workshop")
	else:set_stage("office")
	if shortcut:
		g.combat.motion.reset()
		g.combat.player.position=g.combat.free_spot(desk()+Vector2(0,3))
	face_goal()
	if shortcut:
		g.note("At the office   •   Press E at the desk to begin shipping.")
		return
	g.note("Everyone has a job. Walk to the office to start shipping." if stage=="office" else "Walk to the office to make a revolver.")

func craft():
	if stage!="workshop" or g.s.crafted:return
	var cost=g.Catalog.GUN_COSTS["38_revolver"]
	if g.s.wood<cost.wood or g.s.metal<cost.metal:return
	g.s.wood-=cost.wood
	g.s.metal-=cost.metal
	g.s.crafted=true
	g.combat.player.armed=true
	g.combat.player.rig.set_gun("38_revolver")
	set_stage("road" if g.sites("small_warehouse") or g.sites("warehouse") else "small_warehouse")
	if stage=="road":
		face_goal()
		g.note("Revolver ready. Go around the office, against the arrows, to the gold flags.")
	else:resume_step()

func after_patrol(won):
	var raid=g.s.defense
	raid.erase("tutorial")
	g.s.erase("frame_estate")
	g.set_third(true)
	g.town.stats()
	if g.town.shortages:g.s.short_since=g.now()
	if not won:
		g.pause_event("The patrol broke through",raid.last+"\n\nRegroup at the north road. Press X by a barricade, hold right click or V to aim, and stop the soldiers before they reach your warehouse.",[["Try the defense again",retry_patrol]])
		return
	raid.orders=true
	raid.major=true
	raid.warned=false
	raid.kind="infantry"
	raid["size"]=20
	raid.due=g.now()+24.*(4+int(g.s.seed)%3)
	raid.dispatch=g.combat.planar(g.combat.free_spot(raid.get("dispatch",Course.ROAD)))
	opening=true
	set_stage("investigate")
	face_goal()
	g.note("A soldier dropped a letter   •   Investigate with E")

func retry_patrol():
	g.combat.raid.raids=maxi(0,g.combat.raid.raids-1)
	g.combat.raid.hp=100
	g.combat.hp=100
	g.s.ammo=maxi(g.s.ammo,40)
	g.combat.player.position=g.combat.free_spot(Vector2(3,-10))
	g.combat.first_warning()

func investigate():
	if orders_page:return
	g.combat.shooter.cancel()
	g.ui.pop.get_child(0).hide()
	orders_page=Letter.new().setup(["Captain,","Investigate the new arrival at Puerto Platanera.","Confiscate the bananas. If they resist, send reinforcements in the coming weeks."],"Gen. Bombardón","Return to Doña Remedios by the office.",close_orders)
	g.ui.pop.add_child(orders_page)
	g.ui.pop.show()
	g.cursor()

func _input(event):
	if orders_page and orders_page.key(event):get_viewport().set_input_as_handled()

func close_orders():
	g.ui.pop.hide()
	g.ui.pop.get_child(0).show()
	orders_page.queue_free()
	orders_page=null
	set_stage("pledge")
	face_goal()
	g.next_event()
