extends Node3D
## Presentation only. The manifest remains the single source of truth for freight.
const Paths=preload("res://scripts/town/freight_paths.gd")
const Freight=preload("res://scripts/town/freight.gd")
var paths
var rigs={}
var queue_tail={}
var lane_traffic={}
# A coast route runs through a one-lane gate and along a single shelf.
# Keep right of way until the previous convoy has cleared the throat.
var coast_direction=0
var coast_owners={}
var t
var world
var timer=0.
const VL=preload("res://scripts/world/village_layout.gd")
var yard_revision=0
var parking={}
# Same player-only collision layer as the handcart. Keep shots, footpath
# rebuilding and the game's authoritative delivery scheduler independent.
const CART_LAYER=8
const HALF_LENGTH={"pack":1.22,"small":2.72,"large":3.16,"truck":2.78,"train":2.67}
var probe=PhysicsShapeQueryParameters3D.new()
var box=BoxShape3D.new()

func setup(w):
	world=w
	t=w.town
	probe.shape=box
	if world is Node and world.main.standalone:
		# Purchases and construction can both happen with the clock stopped.
		process_mode=Node.PROCESS_MODE_ALWAYS
		world.main.build_grid.shelter_changed.connect(func(): yard_revision+=1)

func first_cart():
	for scene in rigs.values():
		if scene.spec[0]=="small" and scene.units and scene.units[0].visible:
			return scene.units[0]
	return null

func _process(dt):
	# The first planning turn may pause before TownWorld's first physics tick.
	if not world.live and not (world is Node and world.main.standalone and world.main.exploring): return
	if get_tree().paused: dt=0.
	var routes=t.civic.get("routes",{})
	if not paths and (routes or t.civic.get("track",{}) or Freight.has(t,"station")):
		paths=Paths.new()
		paths.setup(world._terrain,self)
	if not paths:return
	var cam=get_viewport().get_camera_3d()
	if not cam:return
	var eye=cam.global_position
	timer-=dt
	if timer<=0:
		timer=.45
		paths.update_tracks(t)
	paths.build_nearest(eye)
	for key in rigs.keys():
		if not routes.has(key) or rigs[key].spec!=[routes[key].kind,routes[key].get("cars",1)]:
			yard_revision+=1
			park_offscreen(rigs[key])
			for body in rigs[key].units:body.queue_free()
			rigs.erase(key)
	# Freight can hold several loads by the warehouse until space is freed.
	# Stage them in order of arrival in their respective lanes. The queue is
	# presentation only and never changes a dispatch or unload time.
	parking.clear()
	queue_tail.clear()
	lane_traffic.clear()
	coast_direction=0
	for key in coast_owners:
		if routes.has(key) and routes[key].driver!="" and routes[key].step==coast_owners[key][0]:
			coast_direction=coast_owners[key][1]
			break
	coast_owners.clear()
	var ordered=routes.keys()
	ordered.sort_custom(func(a,b):
		if routes[a].next==routes[b].next:return String(a)<String(b)
		return routes[a].next<routes[b].next)
	for key in ordered:
		show_trip(key,routes[key],eye,dt)

func show_trip(key,r,eye,dt):
	var train=r.kind=="train"
	if not rigs.has(key):
		rigs[key]={"spec":[r.kind,r.get("cars",1)],"units":[],"signature":[],"path":null,"meters":-1.,"target":-1.,"solids":[],"exclude":[]}
	var scene=rigs[key]
	var step=int(r.step)
	var stops=r.stops
	var active=r.driver!="" and not stops.is_empty() and step>=0 and step<=stops.size() and r.next>=0
	if not active:
		if Freight.automatic(t,r) and step==0 and not r.cargo:
			park_cart(scene,r,dt)
		else: park_offscreen(scene)
		return
	scene.erase("parked")
	var a="" if step==0 else stops[step-1]
	var b="" if step>=stops.size() else stops[step]
	var bridge=r.get("north_bridge",t.civic.get("north_bridge",true))
	var signature=[a,b,paths.track_key if train else "",paths.site(t,a),paths.site(t,b),bridge]
	if scene.signature!=signature:
		var legs=paths.itinerary(t,a,b,train)
		scene.signature=signature
		scene.path=paths.route(t,legs,train,bridge) if legs else null
		scene.meters=-1.
	if not scene.path or scene.path.point_count<2:
		park_offscreen(scene)
		return
	var curve:Curve3D=scene.path
	var span=curve.get_baked_length()
	var duration=float(r.duration) if r.has("duration") else Freight.leg(t,r,step)
	var progress=clampf(1.-(r.next-r.get("paused",t.trade.now()))/maxf(.1,duration),0.,1.)
	if r.has("threat"): progress=0.
	var consist=1+int(r.cars) if train else 1
	# Keep the whole consist inside the terminal; reverse the direction of
	# travel on the return trip so the locomotive stays at the same end.
	var spacing=minf(5.6,span/consist)
	var cars_length=(consist-1)*spacing
	var reverse=train and (b=="" or (a!="" and a>b))
	# Ramp up and coast to a halt over the first and last 6% of a leg.
	# Keep the exact same start, midpoint and arrival times.
	var edge=minf(progress,1.-progress)
	var ramp=(edge*edge/.12 if edge<.06 else edge-.03)/.94
	var target=(ramp if progress<=.5 else 1.-ramp)*(span-cars_length)
	# Queue behind the longest rig at each receiving stop, including outlying
	# stations. For trains the first *car* leads when reversing into the yard.
	var lane=[b,train]
	var room=span-cars_length-queue_tail.get(lane,0.)
	if room<0.:
		park_offscreen(scene)
		return
	target=minf(target,room)
	var gap=span-cars_length-target
	if gap<=queue_tail.get(lane,0.)+8.:
		queue_tail[lane]=gap+cars_length+7.25
	var start=scene.meters<0. or target<scene.meters-.01
	var run=target
	var step_limit=0.
	if not start:
		# A yield delays only the model. Regain the timetable at a bounded
		# pace instead of jumping through a bystander on the next frame.
		step_limit=maxf(0.,target-scene.target)
		var catch_up=0. if r.has("paused") else dt*(18. if train else 5.)
		run=minf(target,scene.meters+step_limit+catch_up)
	scene.target=target
	var lead=run+cars_length
	if curve.sample_baked(lead).distance_squared_to(eye)>240.*240.:
		park_offscreen(scene)
		return
	var radius=HALF_LENGTH[r.kind]
	var width=.77 if r.kind=="pack" else 1.12
	ensure_units(scene,r,consist,width,radius)
	# Physics can see a previous frame of a newly instantiated body. Keep a
	# same-frame reservation for simultaneous departures and shared lanes.
	var road=[a,b,train]
	for rear in lane_traffic.get(road,[]):
		if lead>=rear-7.25 and run<rear+7.25:
			lead=rear-7.25
			run=lead-cars_length
	# Hold opposing departures at the station, never nose-to-nose on
	# the beach. The inbound and outbound lanes split again inside town.
	var coast=0
	if a=="bay" and curve.sample_baked(maxf(0.,run)).z>45.:coast=-1
	if b=="bay" and curve.sample_baked(maxf(0.,lead)).z>45.:coast=1
	if coast*coast_direction<0 and not start:
		run=scene.meters
		lead=run+cars_length
		coast=0
	if run<0. or coast*coast_direction<0:
		park_offscreen(scene)
		return
	probe.exclude=scene.exclude
	if start:
		# Don't pop a rig into someone when a leg starts or re-enters
		# view. Try again as its scheduled position advances.
		for j in consist:
			if occupied(curve,lead-spacing*j,width,radius):
				park_offscreen(scene)
				return
	elif run>scene.meters:
		run=clear_distance(curve,scene.meters+cars_length,lead,width,radius)-cars_length
	if coast:
		coast_direction=coast
		coast_owners[key]=[step,coast]
	if not lane_traffic.has(road):lane_traffic[road]=[]
	lane_traffic[road].append(run)
	var speed=0. if start else maxf(0.,run-scene.meters)/maxf(.001,dt)
	scene.meters=run
	var head=run+(0. if reverse else cars_length)
	var cargo=Freight.count(r.cargo)
	for j in consist:
		var body=scene.units[j]
		var at=head+j*spacing*(1. if reverse else -1.)
		var axle=1.83 if train else (1.7 if r.kind=="truck" else 1.35)
		var ahead=curve.sample_baked(minf(at+axle,span))
		var behind=curve.sample_baked(maxf(0.,at-axle))
		if ahead.distance_squared_to(behind)<.001:continue
		var basis=Basis.looking_at(behind-ahead if reverse else ahead-behind,Vector3.UP,true)
		var p=curve.sample_baked(at)
		# Bridge short dips using both axles. Keep the centre fixed at
		# each end of the line even if the front axle is past the buffer.
		if at>=axle and at<=span-axle:
			p.y=(ahead.y+behind.y)*.5
		p.y+=.20 if train else .025
		body.global_transform=Transform3D(basis,p)
		body.show()
		if scene.solids[j].collision_layer!=CART_LAYER:scene.solids[j].collision_layer=CART_LAYER
		if j==0 and body.has_method("set_driver"):body.set_driver(t.person(r.driver))
		var fill=clampf((cargo-150.*(j-1))/150.,0.,1.) if train else cargo/float(Freight.capacity(r))
		body.animate(dt,-speed if reverse else speed,fill)
		if not train and not body.wheels.is_empty() and p.distance_squared_to(eye)<56.*56.:
			suspension(body,curve,at,r.kind=="truck")

func ensure_units(scene,r,consist,width,radius):
	while scene.units.size()<consist:
		var body=preload("res://scripts/town/vehicle_art.gd").new()
		add_child(body)
		body.setup(r.kind if scene.units.is_empty() else "car")
		scene.units.append(body)
		var solid=StaticBody3D.new()
		solid.collision_mask=0
		solid.collision_layer=0
		var hull=CollisionShape3D.new()
		hull.shape=BoxShape3D.new()
		hull.shape.size=Vector3(width*2.,1.95,radius*2.)
		hull.position.y=1.
		solid.add_child(hull)
		body.add_child(solid)
		scene.solids.append(solid)
		scene.exclude.append(solid.get_rid())

# Park in the former rack's place, facing the road. If the player built
# there or already has a cart, use the next clear lane in the same yard.
func yard_slot(exclude,preferred=Vector2.INF):
	box.size=Vector3(2.35,1.5,5.6)
	probe.exclude=exclude
	probe.collision_mask=3|CART_LAYER
	var slots=[]
	for dx in [0.,6.,-6.,12.]:
		for dz in [0.,-3.,3.,-6.,6.,-9.,9.]:
			var slot=VL.STOREHOUSE+Vector2(dx,dz)
			if not parking.has(slot): slots.append(slot)
	if preferred.is_finite():
		slots.sort_custom(func(a,b):return a.distance_squared_to(preferred)<b.distance_squared_to(preferred))
	for slot in slots:
		var center=VL.at(slot,world._terrain.ground_height)
		probe.transform=Transform3D(Basis(Vector3.UP,-PI*.5),center+Vector3.UP*1.1)
		if not blocked(): return slot
	return Vector2.INF

func park_cart(scene,r,dt):
	ensure_units(scene,r,1,1.12,HALF_LENGTH.small)
	var body=scene.units[0]
	if scene.get("parked",-1)!=yard_revision:
		var site=r.get("yard",[])
		var slot=yard_slot(scene.exclude,Vector2(site[0],site[1]) if site.size()==2 else Vector2.INF)
		if slot.is_finite():
			var center=VL.at(slot,world._terrain.ground_height)
			body.global_transform=Transform3D(Basis(Vector3.UP,-PI*.5),center+Vector3.UP*.025)
			body.set_driver({})
			body.show()
			scene.solids[0].collision_layer=CART_LAYER
			scene.meters=-1.
			scene.parked=yard_revision
			scene.slot=slot
		if scene.get("parked",-1)!=yard_revision:
			park_offscreen(scene)
			scene.parked=yard_revision
			return
		body.animate(0.,0.,0.)
	if not body.visible:return
	parking[scene.slot]=true
	if dt<=0.:return
	body.animate(dt,0.,0.)

func park_offscreen(scene):
	scene.erase("parked")
	scene.meters=-1.
	for solid in scene.solids:solid.collision_layer=0
	for unit in scene.units:unit.hide()

func suspension(body,curve,at,truck):
	var steer=0.
	if truck:
		var tangent=curve.sample_baked(minf(at+3.4,curve.get_baked_length()))-body.global_position
		var local=body.global_basis.inverse()*tangent
		if local.z>.1:steer=clampf(atan2(local.x,local.z),-.46,.46)
	for wheel in body.wheels:
		var hub=wheel[0]
		var world_point=body.global_transform*Vector3(hub.position.x,0.,hub.position.z)
		var height=paths.land.ground_height(world_point.x,world_point.z)
		hub.position.y=wheel[1]+clampf(height-world_point.y,-.135,.135)
		if truck and hub.position.z>0.:
			hub.basis=Basis(Vector3.UP,steer)*Basis(Vector3.RIGHT,fposmod(body.distance/wheel[1],TAU))

# Sweep the front bumper in short chords even at fast-forward speed. The
# raised box clears the road surface but catches walls, people and other rigs.
func clear_distance(curve,from,to,width,radius):
	var at=from
	while at<to:
		var next=minf(at+2.,to)
		var span=next-at
		if occupied(curve,(at+next)*.5,width,radius+span*.5,true,span):
			return at
		at=next
	return to

func occupied(curve,at,width,radius,bumper=false,span=0.):
	var center=curve.sample_baked(at)
	var direction=curve.sample_baked(minf(at+1.5,curve.get_baked_length()))-curve.sample_baked(maxf(0.,at-1.5))
	if direction.length_squared()<.001:return false
	var basis=Basis.looking_at(direction,Vector3.UP,true)
	if bumper:
		center+=basis.z*(radius-span*.5)
	box.size=Vector3(width*2.+.12,1.18,span+1.1 if bumper else radius*2.)
	probe.transform=Transform3D(basis,center+Vector3.UP*1.16)
	probe.collision_mask=(3 if bumper else 2)|CART_LAYER
	return blocked()

func blocked():
	# A bank can intersect the outside edge of a probe on switchbacks.
	# Axles already follow that heightfield, so it isn't a solid obstacle.
	for hit in get_world_3d().direct_space_state.intersect_shape(probe,4):
		if not String(hit.collider.name).begins_with("Heightfield_"):return true
	return false
