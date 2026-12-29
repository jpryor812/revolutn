extends RefCounted
const Vehicle=preload("res://scripts/town/vehicle_art.gd")
const Hull=preload("res://scripts/world/village.gd")
const Wake=preload("res://scripts/town/bow_wave.gd")
var elapsed=0.
var paused_stamp=null
var carts=[]
var ships=[]

var tracking=-1
var trail:MeshInstance3D
var trail_key=0
var previous_center=Vector2.ZERO
var previous_zoom=0.

func path_for(sim,vehicle):
	if vehicle.partner<0:return sim.road.train_path if vehicle.kind=="train" else sim.road.vehicle_path
	var start=sim.road.first_store
	return [start,Vector2(0,start.y),Vector2(0,9),Vector2(-9,7),Vector2(-9,-8),Vector2(0,-16),Vector2(0,-260)]

func stop_tracking(g):
	if tracking<0:return
	tracking=-1
	if is_instance_valid(trail):trail.hide()
	g.center=previous_center
	g.zoom=previous_zoom

func follow(sim,index):
	var g=sim.g
	if tracking==index:
		stop_tracking(g)
		return
	if tracking<0:
		previous_center=g.center
		previous_zoom=g.zoom
	tracking=index
	g.zoom=23.
	animate(sim,0.)
	update_tracking(sim)

func update_tracking(sim):
	if tracking<0:return
	var g=sim.g
	if g.page not in ["Logistics","Production"] or g.third or tracking>=carts.size() or not carts[tracking].visible:
		stop_tracking(g)
		return
	var cart=carts[tracking]
	g.center=Vector2(cart.position.x,cart.position.z)
	var path=path_for(sim,g.s.vehicles[tracking])
	var key=hash(path)
	if not is_instance_valid(trail):
		trail=MeshInstance3D.new()
		trail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.land.add_child(trail)
	trail.show()
	if key==trail_key:return
	trail_key=key
	var mesh=ImmediateMesh.new()
	var ink=StandardMaterial3D.new()
	ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode=BaseMaterial3D.CULL_DISABLED
	ink.albedo_color=Color("ffcf48")
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,ink)
	for j in range(1,path.size()):
		var dir=path[j]-path[j-1]
		var side=dir.normalized().orthogonal()*.17
		for k in range(0,ceili(dir.length()),2):
			var a=path[j-1]+dir.normalized()*k
			var b=path[j-1]+dir.normalized()*minf(dir.length(),k+1.3)
			for point in [a-side,a+side,b-side,b-side,a+side,b+side]:
				mesh.surface_add_vertex(g.land.ground(point)+Vector3.UP*.23)
	mesh.surface_end()
	trail.mesh=mesh

func reset():
	paused_stamp=null
	tracking=-1
	trail_key=0
	if is_instance_valid(trail):trail.queue_free()
	trail=null
	for item in carts+ships:
		if is_instance_valid(item):item.queue_free()
	carts.clear()
	ships.clear()

func countdown(hours):
	if not is_finite(hours):return "blocked"
	var m=ceili(maxf(0.,hours)*60.)
	return "%dh %02dm"%[m/60,m%60]

func cargo_status(ship,job,carry):
	for i in 3:
		if ship.get_child_count()<=i+1:
			var label=Label3D.new()
			label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			label.fixed_size=true
			label.pixel_size=.0011
			label.no_depth_test=true
			label.outline_size=7
			label.font_size=18
			label.offset.y=22*(2-i)
			label.position.y=ship.mesh.get_aabb().end.y+1.
			ship.add_child(label)
		var tag=ship.get_child(i+1)
		tag.visible=not job.is_empty()
		if not tag.visible:continue
		tag.modulate=Color("9bffae") if job.good else Color("ff8075")
		match i:
			0:tag.text="%s   •   %d/%d crates"%[job.city,job.loaded,job.need]
			1:tag.text="Loaded" if job.loaded>=job.need else ("Full in "+countdown(job.full-carry) if is_finite(job.full) else "Loading blocked")
			2:tag.text="Sails in "+countdown(job.leaves-carry) if job.good else "Deadline in "+countdown(job.cutoff-carry)

func refresh_paused(sim):
	# Signing, staffing and purchasing can all change the forecast while paused.
	var stamp=hash([sim.g.now(),sim.e.signed,sim.e.fleet,sim.g.s.vehicles,sim.insights,sim.road.signature,sim.e.lots])
	if stamp==paused_stamp:return
	animate(sim,0.)
	sim.update_stores()
	paused_stamp=stamp

func animate(sim,dt):
	paused_stamp=null
	var g=sim.g
	if g.mission!="" or not g.land.visible:return
	elapsed+=dt
	var dock=sim.road.first_pier
	while ships.size()<sim.e.fleet.size():
		var hull=MeshInstance3D.new()
		var kind=sim.e.fleet[ships.size()].kind
		hull.mesh=Hull.mesh_of("boat_"+kind)
		var foam=Node3D.new()
		hull.add_child(foam)
		var extent=hull.mesh.get_aabb().size
		Wake.attach(foam,extent.x,extent.z,.1)
		g.land.add_child(hull)
		ships.append(hull)
	var jobs={}
	for item in sim.loading_plan():jobs[item.boat]=item
	for i in ships.size():
		var boat=sim.e.fleet[i]
		var offset=0.
		var visual_hour=g.now()+g.carry
		if boat.load>0:offset=clampf(.5*minf(visual_hour-boat.start,boat.at-visual_hour),0.,1.)
		var ship=ships[i]
		ship.visible=offset<1. and sim.road.docks>0
		if not ship.visible:continue
		var side=1. if i%2 else -1.
		var tide=elapsed*1.44+i*1.27
		var easing=offset*offset
		var reach=ship.mesh.get_aabb().size.z*.5+4.8
		var returning=boat.load>0 and boat.at-visual_hour<visual_hour-boat.start
		# Finish turning while still offshore, leaving the bow facing out.
		var turn=side*PI*smoothstep(.08,.28,easing) if returning else 0.
		ship.rotation=Vector3(sin(tide+.5)*.006,-side*PI*.5+turn,sin(tide)*.022)
		ship.position=Vector3(dock.x+side*(reach+easing*240.),.063*sin(tide),maxf(93.,dock.y+23.)+int(i/2)*12.)
		ship.get_child(0).visible=offset>.04
		cargo_status(ship,jobs.get(i,{}),g.carry)
	while carts.size()<g.s.vehicles.size():
		var cart=Vehicle.new()
		g.land.add_child(cart)
		cart.setup(g.s.vehicles[carts.size()].kind)
		carts.append(cart)
	var workers=g.workers("farmer")
	for i in mini(carts.size(),sim.route_data.size()):
		var vehicle=g.s.vehicles[i]
		var cart=carts[i]
		var path=path_for(sim,vehicle)
		var d=int(sim.route_data[i].driver)
		cart.visible=path.size()>1 and d>=0 and d<workers.size()
		if not cart.visible:continue
		cart.set_driver({"id":str(workers[d].id)})
		var len=0.
		for j in range(1,path.size()):len+=path[j-1].distance_to(path[j])
		# Interpolate between quarter-hour supply ticks without changing inventory.
		var idle=vehicle.partner<0 and not sim.needs_cart(sim.e)
		var pct=fposmod(float(vehicle.travel)+g.carry/sim.route_data[i].hours,1.)
		# A home delivery posts when the cart reaches the dock, the end of
		# the loaded leg. A village pickup posts on return to our store.
		if vehicle.partner<0:pct=fposmod(pct+.5,1.)
		if idle and float(vehicle.travel)+g.carry/sim.route_data[i].hours>=.5:pct=0.
		var goal=len*(1.-absf(2.*pct-1.))
		for j in range(1,path.size()):
			var dir=path[j]-path[j-1]
			if dir.length_squared()<.001:continue
			if goal>dir.length():
				goal-=dir.length()
				continue
			var last=cart.position
			cart.position=g.land.ground(path[j-1]+dir.normalized()*goal)
			cart.rotation.y=atan2(dir.x,dir.y)+(PI if pct>=.5 else 0.)
			var speed=cart.position.distance_to(last)/maxf(dt,.001)
			var load=0
			if vehicle.partner<0 and sim.e.signed:
				var ready=sim.staged(sim.e)
				load=mini(sim.stock(sim.e)-sim.e.reserve-ready,sim.insights.demand-ready)
			if vehicle.partner>=0:load=vehicle.get("last_load",0)
			var fill=clampf(float(load)/sim.Routes.RIGS[vehicle.kind][2],0.,1.) if (pct<.5)==(vehicle.partner<0) else 0.
			cart.animate(dt,minf(4.6,speed),fill)
			break
