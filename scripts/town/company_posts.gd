extends Node3D
## Real locations for the three simulated companies. No second economy.
const D=preload("res://scripts/town/district_art.gd")
const Guest=preload("res://scripts/town/bystander.gd")
const Sites=preload("res://scripts/world/rival_sites.gd")
const Yard=preload("res://scripts/town/company_yard.gd")
const Ships=preload("res://scripts/world/industrial_ships.gd")
const VL=Sites.VL
const COLORS=["","bd543e","e4a438","268d89"]
const AGENTS=["","Inés Costa","Tomás Sierra","Rosa Vega"]
const UNIT=["","DISPATCH","RAIL & LAND","NURSERY"]
var g
var places={}
var posts={}
var timer:=0.

func reset(game):
	g=game
	for child in get_children():
		remove_child(child)
		child.queue_free()
	posts.clear()
	places.clear()
	if not g.active:return
	for i in range(1,4):
		var f=g.s.firms[i]
		# office_at is also migrated for already discovered single-building offices.
		var at=Sites.world(i,VL.ELDER)
		f.office_at=[at.x,at.y]
		places[i]=at
	timer=0.

# Bystander already drives the walk cycle from velocity. Pause for a count
# at either stop, and skip the route entirely outside the animation radius.
func _physics_process(dt):
	if not g or not g.active or not g.co.main.exploring:return
	for row in posts.values():
		if row.worker.position.distance_squared_to(g.co.main.survivor.global_position)>55.*55.:continue
		row.time=fmod(row.time+dt,12.)
		row.worker.position=row.start.lerp(row.end,smoothstep(1.,5.,row.time)-smoothstep(7.,11.,row.time))

func _process(dt):
	if g and g.co.main.standalone:return
	if not g or not g.active or not g.co.main.exploring:return
	timer-=dt
	if timer>0:return
	timer=.32
	for i in places:
		var distance=places[i].distance_to(g.co.here)
		if distance>(335 if posts.has(i) else 305):
			if posts.has(i):
				posts[i].root.queue_free()
				posts.erase(i)
			continue
		if not posts.has(i):build(i)
		var f=g.s.firms[i]
		if Sites.reserved(g.co.here,5.) and distance<145. and not f.get("visited_office",false):
			f.visited_office=true
			g.print_news("Headquarters discovered • "+g.firm(i)+"   /   E to speak with "+AGENTS[i],true)
		var row=posts[i]
		moor(row,f)
		var count=activity(i)
		if row.count!=count:
			row.count=count
			row.board.text=metric(i,count)
		row.units.visible_instance_count=clampi(count,0,row.units.instance_count)
		row.halo.visible=g.co.main.world.village.glow_node.visible
		row.lamp.light_energy=g.co.main.world.village.lamps[0].light_energy
		row.lamp.visible=g.co.main.world.village.lamps[0].visible

func activity(i):
	var f=g.s.firms[i]
	if i==1:return fleet_count(f)
	if i==2:return g.s.villages.filter(func(v):return v.owner==i).size()
	return g.Lab.state(f).known.size()

func fleet_count(f):
	return f.fleet.size() if f.get("fleet",[]) else int(f.get("boats",1))

func metric(i,count=-1):
	if count<0:count=activity(i)
	var title=["","SHIP","PARTNER","VARIETY"] if count==1 else ["","SHIPS","PARTNERS","VARIETIES"]
	return "%d %s"%[count,title[i]]

# No runtime campaign scripts, groups, inventories or signal connections are
# duplicated. In particular the visitors' ships cannot join the founder's fleet.
func build(i):
	var m=g.co.main
	var home=m.world.village
	var n=D.node(self)
	n.transform=Sites.pose(i)
	n.name="Company"+str(i)
	var village=D.node(n)
	village.name="Village"
	var halo
	var lamp
	for part in home.starter_parts:
		if not is_instance_valid(part) or part.is_in_group("steamship"):continue
		var copy=part.duplicate(0)
		village.add_child(copy)
		copy.visible=true
		if part==home.glow_node:halo=copy
		if part is MeshInstance3D and part.name.begins_with("Hut"):
			var tint=Color(home.PASTELS[str(part.name).trim_prefix("Hut").to_int()])
			copy.set_instance_shader_parameter("tint",tint.lerp(Color(COLORS[i]),.23))
			# A burned house at home cannot disable another company's walls.
			copy.get_node("Solid").collision_layer=1
		if part is OmniLight3D:
			if not lamp:lamp=copy
			else:copy.visible=false
	# The office, well and warehouse originate in a different imported scene.
	var ranch=m.world.ranch_buildings.duplicate(0)
	n.add_child(ranch)
	for light in ranch.find_children("*","Light3D",true,false):light.visible=false
	var field=D.node(n)
	field.name="StarterGrove"
	for x in [14.,18.]:
		for z in [13.625,17.875]:
			var tree=D.node(field,VL.at(Vector2(x,z)))
			tree.rotation.y=x*z
			for part in D.A.plant_parts(3):
				var mesh=MeshInstance3D.new()
				mesh.mesh=part[0]
				mesh.transform=part[1]
				mesh.material_override=part[2]
				mesh.visibility_range_end=140.
				tree.add_child(mesh)
	var paint=COLORS[i]
	var mast=VL.at(Vector2(-5.5,31.))
	D.A._tube(n,.12,.07,11.,D.WOOD,mast+Vector3.UP*5.)
	D.block(n,mast+Vector3(1.8,9.5,0),Vector3(3.6,1.9,.09),paint)
	D.signpost(n,["","IF","ED","PP"][i],mast+Vector3(1.8,9.5,.06),.027,170.)
	D.block(n,mast+Vector3(0,2.45,0),Vector3(4.8,1.45,.2),paint)
	D.signpost(n,g.firm(i).to_upper(),mast+Vector3(0,2.72,.13),.007)
	var board=D.signpost(n,"",mast+Vector3(0,2.2,.13),.005)
	var units=Yard.build(n,i,paint,UNIT[i])
	var porter
	# Bystanders aim in world space. Keep their parent axes unrotated even
	# when the buildings face north.
	var people=D.node(n)
	people.global_transform=Transform3D.IDENTITY
	var facing=PI if Sites.SIGNS[i]<0 else 0.
	var rep=Guest.new()
	people.add_child(rep)
	rep.setup(AGENTS[i],["","villager_d","villager_b","villager_c"][i],paint,n.to_global(VL.at(VL.ELDER)),facing,m.survivor)
	# Local residents are scenery. Only the simulation can pay or hire them.
	var jobs=[Vector2(-10,24),Vector2(6,32),Vector2(11,16),Vector2(14.6,47.3),Vector2(-9,53),VL.DOCK+Vector2(-2,1)]
	for j in jobs.size():
		var worker=Guest.new()
		people.add_child(worker)
		var pos=VL.at(jobs[j],m.world.terrain.ground_height)
		if j==3:porter=worker
		if j==5:pos.y=home.DECK
		worker.setup("",["villager_b","villager_c","villager_a","villager_d"][j%4],paint,n.to_global(pos),facing+j*1.4,m.survivor)
	D.bake(n,190.)
	posts[i]={"root":n,"harbor":D.node(n),"ships":[],"count":-1,"board":board,"units":units,"halo":halo,"lamp":lamp,
		"worker":porter,"time":0.,"start":porter.position,"end":n.to_global(VL.at(Vector2(9.,44.)))}

	moor(posts[i],g.s.firms[i])

# Physical berths stay put when a ship leaves. Sailing and collection dates
# differ on inland orders. The ship is visible again on its sea return.
func moor(row,f):
	var fleet=f.get("fleet",["schooner"])
	var at=g.t.trade.now()
	for j in fleet.size():
		if j>=row.ships.size():
			var ship=MeshInstance3D.new()
			ship.name="Berth"+str(j)
			row.harbor.add_child(ship)
			row.ships.append(ship)
			ship.rotation.y=-PI*.5
			g.co.main.world.village._solid(ship,Vector3.ZERO,Ships.DIMENSIONS[fleet[j]])
		var boat=row.ships[j]
		if boat.get_meta("hull","")!=fleet[j]:
			boat.set_meta("hull",fleet[j])
			boat.mesh=preload("res://scripts/world/village.gd").mesh_of("boat_"+fleet[j])
			var size=Ships.DIMENSIONS[fleet[j]]
			# Opposite liners need extra clearance across the central channel.
			var offset=maxf(16.,size.z*.5+2.)
			boat.position=VL.at(Vector2(offset if j%2==0 else -offset,VL.SHIP.y+floori(j/2.)*16.))
			boat.position.y=VL.RL.SEA
			var collider=boat.get_node("Solid").get_child(0)
			collider.shape.size=size
			collider.position.y=size.y*.5-(.95 if fleet[j] in ["freighter","liner"] else .75)
			boat.get_node("Solid").set_meta("impact_surface","wood" if fleet[j]=="schooner" else "metal")
		boat.visible=not f.has("hull_ids") or f.back[j]<=at
		boat.get_node("Solid").collision_layer=1 if boat.visible else 0
	for j in range(fleet.size(),row.ships.size()):
		row.ships[j].visible=false
		row.ships[j].get_node("Solid").collision_layer=0

func meeting(i):
	if not g.co.near(places[i],5.):return
	g.co.main.day.stop_waiting()
	var f=g.s.firms[i]
	f.visited_office=true
	g.co.card.open(func():
		var greeting=["","You can hear the winches all night. The buyers remember who gets to port first.","We survey every road twice. Once for the rails and once for whoever thinks they own it.","That little green row behind me? Those are tomorrow’s orders."][i]
		var items=[{"line":"Fleet","value":str(fleet_count(f))+(" ship" if fleet_count(f)==1 else " ships")},{"line":"Partner villages","value":str(g.s.villages.filter(func(v):return v.owner==i).size())},{"line":"Varieties grown","value":str(g.Lab.state(f).known.size())},{"line":"Specialists signed","value":str(g.s.heroes.filter(func(h):return h.owner==i).size())}]
		items.push_front({"text":"Negotiate with "+g.firm(i),"do":g.co.main.management.panel.meet_firm.bind(i)})
		return {"title":g.firm(i),"who":AGENTS[i]+"    /    "+UNIT[i],"text":greeting,"items":items,"close":"Leave headquarters"})

func interactions(add):
	for i in places:
		add.call("office"+str(i),"Meet "+AGENTS[i]+" • "+g.firm(i),places[i]-g.VL.RL.CENTER,4.,0.,meeting.bind(i),-3.)
