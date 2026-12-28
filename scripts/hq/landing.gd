extends Node3D
## The current task and pending hires travel with the save. Actors, boats and dock
## coordinates are reconstructed against the current working pier.
const Actor=preload("res://scripts/hq/combat_actor.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Coast=preload("res://scripts/town/coastal_art.gd")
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
	"farm":["Plantation   •   40 Gros Michel trees","Plant four ten-tree plots together on the west field. The growers will plant them immediately.",Vector2(-55,9),67.],
	"warehouse":["Warehouse   •   160 crates","Place storage between the packing shed and the pier. The cart needs somewhere to collect the harvest.",Vector2(-21,28),50.],
	"barricade":["Two barricades   •   North road","Cover the bend that leads to the office. Your guards can fire from behind these barricades.",Vector2(5,-14),32.]
}
const PLAZA=Vector2(-3.5,14.)
const DESK=Vector2(1.8,5.4)
var marker

func setup(game):
	g=game
	restore()

func restore():
	reset()
	if not g.s.has("passengers"):g.s.passengers=[]
	opening=g.s.get("landing","")!=""
	g.combat.player.armed=not opening or g.s.get("crafted",false)
	if opening:
		g.set_third(true)
		g.combat.player.rig.set_gun("38_revolver" if g.combat.player.armed else "")
	if opening or g.s.passengers:
		set_stage(g.s.landing if opening else "incoming")
		if opening:
			if stage=="landing":
				g.yaw=0.
				g.pitch=-.18
				frame(0.)
			else:resume_step()

func reset():
	for obj in get_children():obj.free()
	boat=null
	marker=null
	guests.clear()
	berth=null
	stage=""
	elapsed=0.

func start():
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
	if next in PROJECTS:
		mark_site()
		return
	if next=="hiring":return
	if next=="workshop":
		marker=Label3D.new()
		add_child(marker)
		marker.global_position=g.land.ground(DESK)+Vector3.UP*2.7
		marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		marker.no_depth_test=true
		marker.fixed_size=true
		marker.pixel_size=.00086
		marker.font_size=32
		marker.outline_size=7
		marker.modulate=Color("ffdf73")
		return
	if next=="incoming" and opening:g.yaw=-.68
	if next in ["landing","hale"]:
		passenger({"id":-1,"name":"Doña Remedios"})
		guests[0].global_position=g.land.ground(PLAZA)
		marker=Label3D.new()
		add_child(marker)
		marker.global_position=guests[0].global_position+Vector3.UP*3.1
		marker.no_depth_test=true
		marker.fixed_size=true
		marker.pixel_size=.0008
		marker.font_size=30
		marker.outline_size=7
		marker.modulate=Color("ffdf73")
		marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		guests[0].rig.play_gesture("wave")
		if next=="landing":skiff("216b79")
	else:
		skiff("c65732")
		for w in g.s.passengers.slice(0,2):passenger(w)

func go_to_pier():
	if g.battle or g.mission:return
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
		marker.visible=not g.build.selected
		return
	if stage=="workshop":
		var dist=g.combat.planar(g.combat.player.position).distance_to(DESK)
		marker.text="E   Office workbench" if dist<4.5 else "▼   Oficina   •   %d m"%ceili(dist)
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
	if stage in ["landing","hale"]:
		var distance=ceili(hero.position.distance_to(guests[0].global_position))
		marker.visible=stage=="hale" and distance>12
		marker.text="▼   Doña Remedios   •   %d m"%distance
	for a in guests:
		a.face(hero.position-position)
		a.pose(dt,g.camera)
		a.label.visible=g.third and stage in ["meet","hale"] and (a==closest or closest==null)
		a.label.text=("E   " if closest==a else "")+a.person.name

func nearby():
	var best=null
	var dist=4.5
	if stage in ["meet","hale"]:
		for a in guests:
			var d=g.combat.player.position.distance_to(a.global_position)
			if d<dist:
				best=a
				dist=d
	return best

func hint():
	if stage in PROJECTS:
		if g.page:return "Choose your own site or use the site with gold flags. The clock waits while you build."
		if g.build.selected:return "Click to place   •   "+g.build.message+"   /   Right click to cancel"
		return PROJECTS[stage][0]+"    •    B to open construction"
	if stage=="hiring":return "Assign both passengers a job and confirm." if g.page else "P   Reopen Hiring"
	if stage=="workshop":return "Follow the road to the yellow office   •   E at the workbench   /   Shift sprint   /   Space jump   /   P go there"
	if stage not in ["landing","hale"] and (g.combat.player.position-position).distance_to(Vector3(0,1,20))>14.:
		return "The crew is waiting at the dock    •    P to return to the pier"
	if stage=="landing":return "Puerto Platanera    •    Coming ashore    /    Space to skip crossing"
	if stage=="hale":return "Follow the road into the village   •   E to talk to Doña Remedios by the office   /   Shift sprint   /   Space jump"
	if stage=="incoming":return "Look to the right of the pier   •   Wait for the passengers to step ashore"
	return "Walk up to each passenger and press E to welcome them."

func talk():
	if stage=="workshop":
		if g.combat.planar(g.combat.player.position).distance_to(DESK)>=4.5:return false
		g.pause_event("Oficina   /   Workbench","A brass cylinder, a hardwood grip and a barrel just wide enough for a banana.\n\nThe guards share your supply of %d bananas. Save a few for healing with H."%g.s.ammo,[["Craft banana revolver   •   2 wood, 2 metal",craft],["Step away",Callable()]])
		return true
	var a=nearby()
	if not a:return false
	if stage=="hale":
		if not g.s.has("charter"):
			set_stage("incoming") # Original landing saves already own their grove.
			return true
		g.pause_event("Doña Remedios   /   Village matriarch","“The General took our last harvest, right down to the saplings. You want to buy the village and start a company? Pay our families $%d for the land, replant the field and promise to protect us.”\n\n“Start with forty trees. We’ll plant them as soon as you mark the ground.”"%LAND_PRICE,[["Buy the village   •   $%d"%LAND_PRICE,buy_land],["Let me look around",Callable()]])
	else:
		var w=a.person
		var line="I heard you’re hiring. Is there a place for me here?"
		if opening and g.s.has("charter"):
			line="The General’s men took my tools. Keep us safe and I’ll build whatever this village needs." if w.name=="Bruno" else "I know these groves. Give us protection from the soldiers and I’ll work for your company."
			g.pause_event(w.name+"   /   At the pier","“"+line+"”",[["Welcome to the village",welcome.bind(w)],["Talk later",Callable()]])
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
	g.pause_event("A job for "+w.name,"Choose a job. Each offer shows skill level and daily pay. You can reassign workers in Hiring.",[["Back to the pier",Callable()]])
	var grid=GridContainer.new()
	grid.columns=3
	g.ui.dialog.add_child(grid)
	g.ui.dialog.move_child(grid,2)
	for job in g.ROLES:
		if job=="idle":continue
		var level=w.skills[job]
		g.ui.make_button(grid,"%s   L%d   $%d"%[job.capitalize(),level,2+level],g.ui.choose.bind(resolve.bind(w,job)),false,"",true,job==w.role)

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
		w.shift=g.now()
		g.s.people.append(w)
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
	var pt=PROJECTS[stage][2]
	var size={"farm":Vector2(34,34),"warehouse":Vector2(14,12),"barricade":Vector2(4,1)}[stage]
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

func required_page():
	if stage in PROJECTS:return "Build"
	if stage=="hiring":return "Hiring"
	return ""

func resume_step():
	g.paused=false
	g.build.cancel()
	if stage in PROJECTS:
		g.set_third(false)
		g.center=PROJECTS[stage][2]
		g.zoom=PROJECTS[stage][3]
		g.show_page("Build")
	elif stage=="hiring":
		g.set_third(false)
		g.center=Vector2(-11,24)
		g.zoom=109.
		g.show_page("Hiring")
	elif stage=="workshop":
		g.combat.motion.reset()
		g.combat.player.position=g.land.ground(DESK+Vector2(0,3))
		face_office()
	else:go_to_pier()

func panel(ui):
	if stage=="hiring":
		ui.sidebar.hiring_chart()
	elif stage in PROJECTS:
		var info=PROJECTS[stage]
		var bill=g.build.price(g.Catalog.ITEMS[stage],plots(info[2]).size())
		ui.heading("Build   /   "+info[0])
		ui.text(info[1])
		ui.row("Cost",bill)
		ui.action("Choose site   •   "+info[0],g.build.choose.bind(stage))
		ui.action("Build at the marked site",place_here)
		ui.text("Your neighbors finish these first projects immediately. Later builds take time and need builders.")

func place_here():
	g.build.choose(stage)
	g.build.commit(plots(PROJECTS[stage][2]))

func plots(p):
	if stage=="farm":return [p+Vector2(-9,-9),p+Vector2(9,-9),p+Vector2(-9,9),p+Vector2(9,9)]
	if stage=="barricade":
		var offset=Vector2(0,1) if g.build.turn%2 else Vector2(1,0)
		return [p-offset,p+offset]
	return [p]

func site_error(points):
	if not stage in PROJECTS or g.build.selected!=stage:return "Choose the current project"
	var p=(points[0]+points[-1])*.5
	if plots(p)!=points:return "Place the entire project together"
	match stage:
		"farm":
			if p.x> -50. or p.x< -72. or absf(p.y-9.)>15.:return "Use the open west field"
		"warehouse":
			if p.x> -12. or p.x< -25. or p.y<19. or p.y>41.:return "Choose land south of the packing shed"
		"barricade":
			if p.y> -8. or p.y< -19. or p.x<1. or p.x>12.:return "Cover the north approach beside the bend"
	return ""

func built():
	g.build.cancel()
	g.economy.recompute()
	match stage:
		"farm":
			g.economy.offers()
			g.pause_event("The first forty trees","The field is planted. A skiff is pulling up to the pier with two people looking for work.",[["Meet the arrivals",meet_arrivals]])
		"warehouse":
			set_stage("barricade")
			resume_step()
		"barricade":
			opening=false
			g.s.landing=""
			g.s.frame_estate=true
			reset()
			g.combat.first_warning()

func meet_arrivals():
	set_stage("incoming")
	go_to_pier()

func welcome(w):
	if stage!="meet" or not w in g.s.passengers:return
	if not g.s.has("arrivals"):g.s.arrivals=[]
	g.s.arrivals.append(w.id)
	g.s.passengers.erase(w)
	w.role="idle"
	w.level=1
	g.s.people.append(w)
	for a in guests.duplicate():
		if a.person==w:
			guests.erase(a)
			a.queue_free()
	g.town.stats()
	g.land.refresh()
	if guests:return
	send_off()
	set_stage("hiring")
	g.pause_event("A job for everyone","“You’ve given us a place here. Now tell us where we can help.”\n\nOpen Hiring to see the whole village. Give both new arrivals a job. You can change other assignments here too.",[["Open Hiring   •   All residents",resume_step]])

func brief():
	g.close_page()
	go_to_pier()
	g.s.erase("arrivals")
	set_stage("workshop")
	g.pause_event("Doña Remedios   /   A promise to keep","“The General heard you’d landed. Apparently the word ‘corporation’ carries all the way to the palace. He’s sending six soldiers to take the village back.”\n\n“You’ve paid the families. Now prove you can protect them and we’ll stand with your company. There’s a workbench at the office. Make a revolver, put our harvest under cover and fortify the north road.”",[["Walk to the office",face_office],["Go straight to the workbench",resume_step]])

func face_office():
	g.yaw=0.
	g.pitch=-.1
	g.set_third(true)

func craft():
	if stage!="workshop" or g.s.crafted:return
	g.s.wood-=2
	g.s.metal-=2
	g.s.crafted=true
	g.combat.player.armed=true
	g.combat.player.rig.set_gun("38_revolver")
	g.note("Banana revolver crafted   •   2 wood and 2 metal used")
	set_stage("warehouse")
	resume_step()
