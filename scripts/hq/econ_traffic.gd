extends RefCounted
const Vehicle=preload("res://scripts/town/vehicle_art.gd")
const Hull=preload("res://scripts/world/village.gd")
const Wake=preload("res://scripts/town/bow_wave.gd")
var elapsed=0.
var carts=[]
var ships=[]

func reset():
	for item in carts+ships:
		if is_instance_valid(item):item.queue_free()
	carts.clear()
	ships.clear()

func animate(sim,dt):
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
	while carts.size()<g.s.vehicles.size():
		var cart=Vehicle.new()
		g.land.add_child(cart)
		cart.setup(g.s.vehicles[carts.size()].kind)
		carts.append(cart)
	var workers=g.workers("farmer")
	for i in mini(carts.size(),sim.route_data.size()):
		var vehicle=g.s.vehicles[i]
		var cart=carts[i]
		var path=sim.road.track[1] if vehicle.kind=="train" else sim.road.chain[1]
		if vehicle.partner>=0:
			var start=sim.road.first_store
			path=[start,Vector2(0,start.y),Vector2(0,9),Vector2(-9,7),Vector2(-9,-8),Vector2(0,-16),Vector2(0,-260)]
		var d=int(sim.route_data[i].driver)
		cart.visible=path.size()>1 and d>=0 and d<workers.size()
		if not cart.visible:continue
		cart.set_driver({"id":str(workers[d].id)})
		var len=0.
		for j in range(1,path.size()):len+=path[j-1].distance_to(path[j])
		# Interpolate between quarter-hour supply ticks without changing inventory.
		var pct=fposmod(float(vehicle.travel)+g.carry/sim.route_data[i].hours,1.)
		var goal=len*(1.-absf(2.*pct-1.))
		for j in range(1,path.size()):
			var dir=path[j]-path[j-1]
			if dir.length_squared()<.001:continue
			if goal>dir.length():
				goal-=dir.length()
				continue
			cart.position=g.land.ground(path[j-1]+dir.normalized()*goal)
			cart.rotation.y=atan2(dir.x,dir.y)+(PI if pct>=.5 else 0.)
			cart.animate(dt,3.,1. if (pct<.5)==(vehicle.partner<0) else 0.)
			break
