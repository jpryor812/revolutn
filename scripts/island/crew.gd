extends Node3D
## People and traffic follow the simulation. No cargo or time is created here.
const Art=preload("res://scripts/town/town_art.gd")
const Rig=preload("res://scripts/anim/frontier_rig.gd")
const Vehicle=preload("res://scripts/town/vehicle_art.gd")
const Ships=preload("res://scripts/world/industrial_ships.gd")
const Construction=preload("res://scripts/island/construction.gd")
const JOBS={
	"farmer":["dirt"],"botanist":["research_bench","dirt"],
	"sales":["stand","warehouse"],"recruiter":["radio_post","cottage"],"guard":["tower","hand_peel","auto_peel"]}
const COSTUMES=["villager_a","villager_b","villager_c","villager_d"]
var g
var crews={}
var ports={}
var revision=-1
var watched=-1

func watch(port):
	watched=port
	for key in crews:
		crews[key].label.visible=key.x!=watched

func setup(game):
	g=game
	for f in g.firms:
		var pier=Node3D.new()
		pier.position=g.land.center(f.id)
		pier.rotation.y=g.land.yaw(f.id)
		add_child(pier)
		ports[f.id]={"pier":pier,"ships":[],"carts":[],"cargo":_stacks(pier),"stock":-1,"grid":null}
	tick(0.)

func actor(firm_id:int,worker_id:int)->Node3D:
	return crews.get(Vector2i(firm_id,worker_id),{}).get("node")

func tick(dt):
	var live={}
	var seconds=dt/1.5
	for f in g.firms:
		var port=ports[f.id]
		var reroute=revision!=g.land.revision and _refresh_land(port,f)
		var working=f.id and port.work and not (g.combat.angry(f) or g.combat.waves.has(f.id))
		_fleet(port,f)
		var riders=_haul(port,f,seconds)
		var list=f.workers.duplicate()
		if f.id and f.has("founder_unit"): list.append(f.founder_unit)
		for w in list:
			var key=Vector2i(f.id,w.id)
			live[key]=true
			if not crews.has(key): crews[key]=_arrival(f,w,port)
			var a=crews[key]
			var site=_assignment(port,w) if working and not riders.has(w.id) else null
			var changed=not is_same(site,a.build)
			a.build=site
			_worker(f,w,a,port,riders.get(w.id),seconds,reroute or changed)
			# Workers and founders are part of the firm's save record. Keep the
			# world pose there, but rebuild paths against the current buildings.
			w.world_pose=crews[key].node.transform
	for key in crews.keys():
		if not live.has(key):
			crews[key].node.queue_free()
			crews.erase(key)
	revision=g.land.revision

func _costume(i,id):
	return "cast/player" if id==0 else COSTUMES[(i+id-1)%4]

func _arrival(f,w,port):
	var node=Node3D.new()
	add_child(node)
	node.rotation.y=port.pier.rotation.y+PI
	if w.has("world_pose"):
		node.transform=w.world_pose
	elif revision<0 and g.now>360.:
		# Older saves predate persistent poses. Spread the crew inland.
		var seed_num=hash([f.id,w.id])
		node.position=g.land.at(f.id,Vector2i(2+seed_num%12,2+(seed_num>>8)%12))
	elif w.id in [1,2] and revision<0:
		# Flank the player at (-1.5, 28.5), just ahead of the shoulder camera.
		node.position=port.pier.to_global(Vector3(-2.95 if w.id==1 else .45,0,27.4))
	else:
		node.position=port.pier.to_global(Vector3(1.1 if w.id%2 else -.65,0,36.8-w.id%4*1.4))
	var body=Art.person(_costume(f.id,w.id),"")
	body.scale=Vector3.ONE*float(body.get_meta("stature",1.))
	node.add_child(body)
	var rig=Rig.new()
	node.add_child(rig)
	rig.setup(body)
	var label=Label3D.new()
	label.position.y=2.15
	label.font_size=30
	label.pixel_size=.0042
	label.outline_size=9
	label.modulate=f.color
	label.visible=f.id!=watched
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.visibility_range_end=32. if w.id==0 else 16.
	node.add_child(label)
	return {"node":node,"rig":rig,"body":body,"label":label,"job":"","route":[],"down":false,
		"wait":0.,"anim":0.,"stop":"","trip":0,"gesture":"","look":Vector3.ZERO,"aboard":false,
		"build":null,"hammer":null}

func _refresh_land(port,f):
	# Crop stages bump the global revision. Only changes to this firm's
	# walkable area invalidate paths. Index work sites once for all workers.
	var blocks=[]
	port.sites={}
	port.work=[]
	for b in f.buildings:
		if f.id and Construction.active(b,g.now): port.work.append(b)
		if b.key=="road": continue
		if b.key!="dirt": blocks.append(Rect2i(b.x,b.z,b.w,b.h))
		if b.hp<=0: continue
		if not port.sites.has(b.key): port.sites[b.key]=[]
		port.sites[b.key].append(b)
	var plots=f.plots.keys()
	if port.grid and port.blocks==blocks and port.plots==plots: return false
	port.blocks=blocks
	port.plots=plots
	var grid=AStarGrid2D.new()
	grid.region=Rect2i(-12,-4,40,20)
	grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	# Only walk on cleared land. Unpurchased lots can still be full of trees.
	for x in range(-12,28,4):
		for z in range(-4,16,4):
			if not g.land.owned(f,Vector2i(x,z)): grid.fill_solid_region(Rect2i(x,z,4,4))
	for block in blocks: grid.fill_solid_region(block)
	port.grid=grid
	return true

# Split the first projects between the three arrivals. This changes only
# where they walk. A farmer with a real load always takes the cart instead.
func _assignment(port,w):
	if w.get("down",0.)>g.now: return null
	for b in port.work:
		if not Construction.active(b,g.now): continue
		match b.key:
			"road","warehouse":
				if w.job=="farmer": return b
			"well","coop","dirt":
				if w.job=="farmer": return b
			_:
				if w.id==0: return b
	return null

func _clear_cell(grid,here):
	# A new building can cover the square where an employee was standing.
	if not grid.is_point_solid(here): return here
	var best=Vector2i(7,15)
	for x in range(grid.region.position.x,grid.region.end.x):
		for z in range(grid.region.position.y,grid.region.end.y):
			var cell=Vector2i(x,z)
			if here.distance_squared_to(cell)<here.distance_squared_to(best) and not grid.is_point_solid(cell):
				best=cell
	return best

func _entrance(grid,here,b):
	# Check the entire perimeter. A wall can leave a single side entrance.
	var side=[]
	for x in range(b.x,b.x+b.w):
		side.append(Vector2i(x,b.z+b.h))
		side.append(Vector2i(x,b.z-1))
	for z in range(b.z,b.z+b.h):
		side.append(Vector2i(b.x-1,z))
		side.append(Vector2i(b.x+b.w,z))
	side.sort_custom(func(u,v):return here.distance_squared_to(u)<here.distance_squared_to(v))
	for spot in side:
		if grid.is_in_boundsv(spot) and not grid.is_point_solid(spot) and grid.get_id_path(here,spot):
			return spot
	return null

func _plan(f,w,a,port):
	var grid=port.grid
	var here=g.land.cell(f.id,a.node.position)
	a.stop=""
	a.site=null
	a.tree=null
	a.look=Vector3.ZERO
	a.trip+=1
	if here.y>15:
		var gate=Vector2i(clampi(here.x,7,8),15)
		if grid.is_point_solid(gate): gate.x=15-gate.x
		a.route=[g.land.at(f.id,gate)]
		return
	if not grid.is_in_boundsv(here): return
	var sites=[]
	for kind in JOBS.get(w.job,[]):
		sites.append_array(port.sites.get(kind,[]))
	var seed_num=hash([f.id,w.id,a.trip])
	var goal=Vector2i(2+seed_num%12,2+(seed_num>>8)%12)
	if a.build:
		var b=a.build
		a.look=g.land.point(f,b)
		if b.key in ["road","dirt"]:
			goal=Vector2i(b.x,b.z)
			a.stop="plant" if b.key=="dirt" else "hoe"
		else:
			var spot=_entrance(grid,here,b)
			if spot!=null:
				goal=spot
				a.stop="hammer"
	elif w.job in ["logger","miner","scout"]:
		goal=Vector2i(1+seed_num%14,0)
		a.stop="wipe_brow"
		if w.job=="logger" and g.island:
			a.tree=g.island.logger_target(f)
			if a.tree!=null:
				goal=g.land.cell(f.id,a.tree)
				a.look=a.tree
				a.stop="hoe"
	elif sites and (w.job!="guard" or a.trip%2):
		var b=sites[seed_num%sites.size()]
		a.look=g.land.point(f,b)
		if b.key=="dirt":
			a.site=b
			a.stop="pick" if b.get("ripe",0)>0 else "hoe"
			goal=Vector2i(b.x,b.z)
		else:
			var spot=_entrance(grid,here,b)
			if spot!=null:
				goal=spot
				a.stop={"sales":"count_coins","recruiter":"wave","botanist":"hip"}.get(w.job,"")
	if not grid.is_in_boundsv(goal) or grid.is_point_solid(goal):
		goal=Vector2i(seed_num%16,(seed_num>>5)%16)
		a.stop=""
		a.look=Vector3.ZERO
	var path=grid.get_id_path(here,goal,true)
	for i in range(1,path.size()): a.route.append(g.land.at(f.id,path[i]))
	if not path or path[-1]!=goal:
		a.stop=""
		a.site=null
	if a.stop=="hammer":
		var stand=g.land.at(f.id,goal)
		var nearest=Vector2i(clampi(goal.x,a.build.x,a.build.x+a.build.w-1),clampi(goal.y,a.build.z,a.build.z+a.build.h-1))
		a.look=g.land.at(f.id,nearest)
		a.route.append(stand.move_toward(a.look,.68))
	elif a.stop in ["hoe","pick","plant"]:
		var offset=(a.node.position-a.look).normalized()
		if path.size()>1: offset=(g.land.at(f.id,path[-2])-a.look).normalized()
		if a.route: a.route.pop_back()
		a.route.append(a.look+offset*1.12)

func _worker(f,w,a,port,cart,sec,reroute):
	var n=a.node
	var grid=port.grid
	var boarding=a.aboard!=(cart!=null)
	var plot=a.get("site")
	if w.job=="logger" and not a.build and revision!=g.land.revision and g.island:
		if g.island.logger_target(f)!=a.get("tree"): reroute=true
	if plot and revision!=g.land.revision:
		if plot.hp<=0 or plot not in port.sites.get("dirt",[]):
			reroute=true
		else:
			a.stop="pick" if plot.get("ripe",0)>0 else "hoe"
	if a.job!=w.job or reroute or boarding:
		a.route.clear()
		a.wait=0.
		if a.job!=w.job:
			a.job=w.job
			a.rig.set_gun("38_revolver" if w.job=="guard" else "")
			a.label.text=w.name+"  ·  "+("Founder" if w.id==0 else w.job.capitalize())
	if boarding:
		a.aboard=cart!=null
		a.body.visible=not a.aboard
		a.label.position.y=2.65 if a.aboard else 2.15
	if a.hammer and a.hammer.mesh.visible and (not a.build or a.stop!="hammer" or a.route):
		a.hammer.mesh.hide()
		if a.rig.gun: a.rig.gun.show()
	var down=w.get("down",0.)>(g.combat.time() if g.get("turns") else g.now)
	if down!=a.down:
		a.down=down
		a.gesture=""
		if down: a.rig.knock_out(Vector3.BACK)
		else: a.rig.get_up()
	if cart:
		n.position=cart.global_position
		return
	if reroute or boarding:
		var here=g.land.cell(f.id,n.position)
		if grid.is_in_boundsv(here) and grid.is_point_solid(here):
			n.position=g.land.at(f.id,_clear_cell(grid,here))
	var velocity=Vector3.ZERO
	var facing=Vector3.ZERO
	var gesture=""
	var firing=not down and w.job=="guard" and w.has("aim_at") and w.get("ready_at",0.)>g.now
	if firing:
		facing=w.aim_at-n.position
	elif not down:
		a.wait-=sec
		if not a.route and a.wait<=0.:
			_plan(f,w,a,port)
			if not a.route:a.wait=2.
		if a.route:
			var delta=a.route[0]-n.position
			var pace=3.3 if a.build else 1.8
			velocity=delta.normalized()*pace
			n.position=n.position.move_toward(a.route[0],pace*sec)
			facing=delta
			if n.position.distance_squared_to(a.route[0])<.01:
				a.route.pop_front()
				if not a.route:
					# Go straight from the pier to work. A new assignment
					# or the end of the current project clears the wait.
					a.wait=3.+w.id%3
					if a.build: a.wait=INF if a.stop else 0.
		else:
			gesture=a.stop
			if a.look!=Vector3.ZERO: facing=a.look-n.position
	if facing.length_squared()>.001:
		n.rotation.y=lerp_angle(n.rotation.y,atan2(facing.x,facing.z),minf(1.,sec*9.))
	var dist=n.position.distance_squared_to(g.survivor.global_position)
	a.anim+=sec
	var interval=.3 if dist>4900. else .09 if dist>900. else .028
	if f.id==watched: interval=.028
	elif f.id in [1,4]: interval=minf(interval,.085)
	if a.anim<interval:return
	if gesture!=a.gesture:
		a.gesture=gesture
		if gesture and gesture!="hammer":a.rig.play_gesture(gesture,true)
		else:a.rig.stop_gesture()
	var pose={"velocity":velocity}
	a.rig.idles=gesture!="hammer"
	if gesture=="hammer":
		if not a.hammer:a.hammer=Construction.Hammer.new(a.body)
		pose.work_pose=a.hammer
	elif a.hammer:
		a.hammer.mesh.hide()
	if firing:
		pose.aim_point=w.aim_at
		pose.aiming=1.
		pose.recoil=clampf((w.ready_at-g.now-1.8)*3.,0.,1.)
	a.rig.update(pose,minf(a.anim,.14))
	a.anim=0.

func _stacks(pier):
	var meshes=[]
	for part in Art.crate_parts():
		var batch=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=part[0]
		batch.instance_count=32
		for j in 32:
			var p=Vector3(2.5+(j%2)*.77,floori(j/16.)*.46,29+((j%16)>>1)*.63)
			batch.set_instance_transform(j,Transform3D(Basis.IDENTITY,p)*part[1])
		var view=MultiMeshInstance3D.new()
		view.multimesh=batch
		view.material_override=part[2]
		view.visibility_range_end=85.
		pier.add_child(view)
		meshes.append(batch)
	return meshes

func _fleet(port,f):
	while port.ships.size()>f.ships.size(): port.ships.pop_back().queue_free()
	if f.dock_crates!=port.stock:
		port.stock=f.dock_crates
		for batch in port.cargo:batch.visible_instance_count=clampi(f.dock_crates,0,32)
	for i in f.ships.size():
		var s=f.ships[i]
		if i>=port.ships.size():
			var hull=MeshInstance3D.new()
			hull.mesh=Ships.model(s.kind)
			# The island survey looks down from 312 m above sea level.
			hull.visibility_range_end=420.
			hull.rotation.y=-PI/2
			port.pier.add_child(hull)
			port.ships.append(hull)
		var ship=port.ships[i]
		if ship.get_meta("kind","")!=s.kind:
			ship.mesh=Ships.model(s.kind)
			ship.set_meta("kind",s.kind)
		var x=0.
		if s.back>g.now:
			var outbound=g.now-s.get("left",0.)
			var inbound=s.back-g.now
			x=3.5*(outbound if outbound<inbound else -inbound)
		ship.visible=absf(x)<145.
		if ship.visible:
			ship.position=Vector3(x,-3.+.07*sin(g.now+i),39.8+Ships.DIMENSIONS[s.kind].x*.5+10*i)
			ship.rotation.z=.014*sin(g.now*.9+i)

func _haul(port,f,sec):
	var riders={}
	if not f.cart and not port.carts:return riders
	var shipping=not g.get("turns") or g.turns.phase=="Shipping"
	var cells=g.economy.route(f) if shipping and f.cart and f.cart_progress>0. else []
	var drivers=[]
	if cells and f.get("cart_route",cells)==cells:
		for w in f.workers:
			if w.job=="farmer" and w.get("down",0.)<=g.now: drivers.append(w)
			if drivers.size()==f.cart: break
	if drivers and port.get("cells",[])!=cells:
		port.cells=cells
		port.path=[]
		for cell in cells:port.path.append(g.land.at(f.id,cell))
		var step=Vector3(0,0,3).rotated(Vector3.UP,port.pier.rotation.y)
		for j in 3: port.path.append(port.path[-1]+step)
	var path=port.get("path",[])
	# Leave room for each donkey and cart, plus space to travel.
	var moving=mini(drivers.size(),floori((path.size()-1)/1.5)) if drivers else 0
	var parked=mini(3,f.cart-moving) if not moving or cells[-1].x==8 else 0
	for i in maxi(port.carts.size(),moving+parked):
		if i>=port.carts.size():
			var vehicle=Vehicle.new()
			add_child(vehicle)
			vehicle.setup("small")
			vehicle.scale=Vector3.ONE*.76
			vehicle.position=port.pier.to_global(Vector3(-2.,0.,26.))
			port.carts.append(vehicle)
		var cart=port.carts[i]
		var active=i<moving
		# Leave the left lane open when it is the active road to the pier.
		var spare=i-moving
		cart.visible=active or spare<parked
		var goal=port.pier.to_global(Vector3(-2.5,0.,26.+spare*4.5))
		if not active:
			var road=g.economy.route(f)
			if road:
				goal=g.land.at(f.id,road[mini(spare*2,road.size()-1)])
			else:
				for store in f.buildings:
					if store.key in ["warehouse","extension","depot"] and store.hp>0:
						goal=g.land.point(f,store)+Vector3(spare*3.,0.,store.h*1.5+2.).rotated(Vector3.UP,port.pier.rotation.y+store.get("rot",0)*PI*.5)
						break
		var fill=0.
		if active:
			var rider=drivers[i]
			riders[rider.id]=cart
			cart.set_driver({"id":str(rider.id),"art":_costume(f.id,rider.id)})
			var t=1.-absf(2.*f.cart_progress-1.)
			var interval=1.5
			var along=t*(path.size()-1-interval*(moving-1))+i*interval
			# Smooth the distance along the road, so bends never cut across a site.
			var ongoing=sec>0. and cart.get_meta("cells",[])==cells and cart.has_meta("along")
			if ongoing:
				along=lerpf(cart.get_meta("along"),along,1.-exp(-sec*4.))
			cart.set_meta("cells",cells)
			cart.set_meta("along",along)
			var k=mini(floori(along),path.size()-2)
			goal=path[k].lerp(path[k+1],along-k)
			if not ongoing:
				var direction=(path[k+1]-path[k])*(1. if f.cart_progress<.5 else -1.)
				cart.rotation.y=atan2(direction.x,direction.z)
				cart.position=goal
			fill=clampf((f.cart_load-i*16)/16.,0.,1.)
		else:
			cart.set_driver({})
			if cart.has_meta("along"): cart.remove_meta("along")
			if not cart.visible: continue
		var motion=goal-cart.position
		if not active:
			cart.rotation.y=port.pier.rotation.y
		elif motion.length_squared()>.000001:
			cart.rotation.y=lerp_angle(cart.rotation.y,atan2(motion.x,motion.z),minf(sec*8.,1.))
		cart.position=goal
		if f.id==watched or (active and f.id in [1,4]) or cart.position.distance_squared_to(g.survivor.global_position)<10000.:
			cart.animate(sec,motion.length()/(sec*.76) if active and sec>0. else 0.,fill)
	return riders
