extends Node3D
## Only the interview queue belongs in a save. Actors, boat motion and dock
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

func setup(game):
	g=game
	restore()

func restore():
	reset()
	if not g.s.has("passengers"):g.s.passengers=[]
	opening=g.s.get("landing","")!=""
	g.combat.player.armed=not opening
	if opening:
		g.set_third(true)
		g.combat.player.rig.set_gun("")
	if opening or g.s.passengers:
		set_stage(g.s.landing if opening else "incoming")
		if opening:go_to_pier()

func reset():
	for obj in get_children():obj.free()
	boat=null
	guests.clear()
	berth=null
	stage=""
	elapsed=0.

func start():
	# Two members of the starting roster arrive on the morning ferry.
	for p in [g.s.people[9],g.s.people[11]]:
		g.s.people.erase(p)
		g.s.passengers.append(p)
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
	a.outfit("villager",w.id,w)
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
	if next=="incoming" and opening:g.yaw=-.68
	if next in ["landing","hale"]:
		passenger({"id":3,"name":"Captain Hale"})
		guests[0].position=Vector3(1.14,.95,21.95)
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
	g.paused=false
	g.combat.player.position=position+Vector3(0,.95,21. if stage!="hale" else 26.)
	g.yaw=-.64 if stage=="incoming" else 0.
	g.pitch=-.13
	g.set_third(true)

func enqueue(w):
	g.s.passengers.append(w)
	if not stage:set_stage("incoming")
	g.pause_event("Morning ferry",w.name+" is coming to Puerto Platanera to look for work. Meet at the end of the commercial dock to discuss a job.",[["Meet at the dock",go_to_pier,berth==null],["Later   •   Crew",Callable()]])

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
	if stage!="landing" and (g.combat.player.position-position).distance_to(Vector3(0,1,20))>14.:
		return "The crew is waiting at the dock    •    P to return to the pier"
	if stage=="landing":return "Puerto Platanera    •    Coming ashore    /    Space to skip crossing"
	if stage=="hale":return "WASD to walk   •   Mouse to look   •   Walk over to Captain Hale and press E"
	if stage=="incoming":return "Look to the right of the pier   •   Wait for the passengers to step ashore"
	return "Walk up to each passenger and press E to welcome them and choose a job."

func talk():
	var a=nearby()
	if not a:return false
	if stage=="hale":
		g.pause_event("Captain Hale   /   Puerto Platanera","“Welcome ashore! The growers have forty banana trees, one schooner and a general who thinks he owns both. Keep the crew paid and the soldiers out, and the harvest is yours to sell.”\n\n“Here comes the early boat. Bruno and Emilio heard you were hiring. There are two spare beds in town.”",[["I’ll meet them here",set_stage.bind("incoming")]])
	else:
		var w=a.person
		var line="I heard you’re hiring. Is there a place for me here?"
		if opening:
			line="I built those green shutters up the hill. I can put up a whole cottage if you’ve got the wood." if w.name=="Bruno" else "I grew up in the groves. I know when to pick a bunch so it ripens on the voyage."
		var opts=[["Welcome aboard   •   Choose a job",roles.bind(w)],["Talk later",Callable()]]
		if not opening:opts.append(["Decline",resolve.bind(w,"")])
		g.pause_event(w.name+"   /   "+w.role.capitalize()+" level "+str(w.level),"“"+line+"”\n\nSpare beds   %d      Food   %d      Water   %d"%[g.s.beds-g.population(),g.s.food-g.population(),g.s.water-g.population()],opts)
	return true

func roles(w):
	g.pause_event("A job for "+w.name,"Choose a job. Each offer shows skill level and daily pay. You can reassign workers in Crew.",[["Back to the pier",Callable()]])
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
		g.note(w.name+" joined the "+job+" crew.")
	if guests:return
	send_off()
	reset()
	if opening:
		opening=false
		g.s.landing=""
		g.s.frame_estate=true
		g.combat.player.armed=true
		g.combat.player.rig.set_gun("38_revolver")
		g.pause_event("Captain Hale   /   First sailing","“Now you’ve got a crew. Your farmers pick the fruit and the cart takes it to the dock. You still need a buyer. Sign an order in Shipping and the customer pays when the ship arrives.”\n\nTab switches to the builder view. B opens construction. L opens your books. Press E here to buy supplies.",[["Open Shipping",g.show_page.bind("Shipping")],["Stay on the pier",Callable()]])
	elif g.s.passengers:set_stage("incoming")
