extends Node3D
## Save small records in the town. Only stage encounters near the player.
const Road=preload("res://scripts/world/north_road.gd")
const VL=preload("res://scripts/world/village_layout.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Local=preload("res://scripts/town/bystander.gd")
const JOBS=["Lost donkey","Broken wheel","Highway robbery","Missing brother","Informant","Lost traveler","Banana thief","Farm under siege"]
const LOCALS=["Elena • mule driver","Rafa • wheelwright","Paz • coffee grower","Julián • ferryman","Nico • telegraph clerk","Luz • schoolteacher","Rosa • fruit seller","Mateo • tenant farmer"]
const OFFERS=[
	"Mariposa heard the bugle and took off with my good saddle. Will you lead her back? She’ll follow anyone who stands still long enough.",
	"That last rut shook the pin right out. Hold the wheel steady while I fit a new one and we’ll both be on our way.",
	"Bandits have blocked the road. I’ve got a cart full of coffee and a buyer who won’t wait. Can you clear the way?",
	"My brother went out to mend a ferry rope and never came back. The bandits took him to their camp. I can show you roughly where.",
	"I copied the quartermaster’s wire before he pulled the plug. Want the route and the size of today’s escort?",
	"I promised the children I’d be back for the afternoon lesson. Walk me to the junction and I can find my way from there.",
	"Some thief made off with my bananas. Four hoofprints, two long ears. Bring that donkey back before she finishes the lot.",
	"Collectors are here for the whole harvest. Help us keep our crop and two crates are yours."]
const REWARDS=["1 crate","2 wood","2 crates","1 crate","Route information","10 bananas","1 crate and 10 bananas","2 crates"]
func reward(i):
	if i not in [2,7]: return REWARDS[i]
	var q=data.trails[i]
	if not q.has("strength"):
		q.strength=ex.rng.randi_range(3,8) if q.stage==0 else maxi(3,int(q.left))
		q.trinket=["watch","necklace"].pick_random()
		if q.stage==0: q.left=q.strength
	return "2 crates"+(" + watch and necklace" if q.strength>=7 else (" + "+q.trinket if q.strength>=5 else ""))

const BRIEF=[
	"My donkey bolted! Check the yellow circle on M, then bring her back for a crate.",
	"The axle came loose. Hold E beside my cart to fix it for wood.",
	"Bandits have the road! Find the ambush inside the yellow circle on M. Clear it, then return.",
	"My brother was taken to a bandit camp. Clear it, then come back for a crate.",
	"The General moves confiscated goods each afternoon. I've marked today's crossing on M.",
	"Take me to the north road junction marked on M. I'll share my bananas.",
	"A hungry donkey ran off with my fruit. Find it inside the yellow circle and come back for a crate and ten bananas.",
	"The collectors are taking our crop. Find them in the yellow circle on M and drive them off."]
const LOADS=["Banana","Supply","Payroll","Prisoner"]
var ex
var m
var t
var data
var staged={}
var owners={}
var guards={}
var wagon
var harness
const Rig=preload("res://scripts/anim/horse_rig.gd")
func mount_rig(body):
	var rig=Rig.new()
	body.add_child(rig)
	rig.name="TrailRig"
	rig.setup(body)
	return rig

var signs=[]
var cargo_guards=[]
var refresh_in=0.

func setup(owner_ex):
	ex=owner_ex
	m=ex.m
	t=ex.t
	data=t.civic
	for q in data.get("trails",[]):
		if q.job in [2,7] and q.stage==1 and destination(q).distance_to(pos(q))<50:
			q.tx=q.x+(-90 if q.x>0 else 90)
			q.tz=q.z
		for key in ["job","left","stage","camp"]:
			if q.has(key): q[key]=int(q[key])
	if data.has("convoy"):
		for key in ["kind","route","dir","left"]: data.convoy[key]=int(data.convoy[key])
	if not data.has("trails"):
		data.trails=[]
		var spots=roadside_spots()
		spots.shuffle()
		for i in mini(spots.size(),JOBS.size()):
			var p=spots[i]
			data.trails.append({"x":p.x,"z":p.y,"job":i,"stage":0,"seen":false,"left":3 if i in [2,7] else 0})
	build_signs()

func roadside_spots():
	var spots=[]
	for z in Road.FORKS:
		for x in [-169.,-135.,-60.,69.,132.,172.]:
			var p=Road.branch(x,z)+Vector2(0,4)
			if Road.track(p)<16 or Road.LOT.grow(20).has_point(p) or m.world.terrain.water_depth(p.x,p.y)>.1: continue
			spots.append(p)
	return spots

# Reopen at most one small job per morning, at another bend and out of view.
func new_day(day):
	if not m.company.competition.active: return
	var spots=roadside_spots()
	spots.shuffle()
	for i in [1,2,5,6,7,0]:
		if i>=data.trails.size(): continue
		var q=data.trails[i]
		if q.stage!=3 or day<int(q.get("completed",0))+3: continue
		for p in spots:
			if p.distance_to(here())<110 or p.distance_to(pos(q))<95: continue
			if data.trails.any(func(row):return p.distance_to(pos(row))<30): continue
			if ex.camps.any(func(camp):return p.distance_to(pos(camp))<38): continue
			refresh(i)
			data.trails[i]={"x":p.x,"z":p.y,"job":i,"stage":0,"seen":false,"left":3 if i in [2,7] else 0}
			return

func build_signs():
	for z in Road.FORKS:
		var p=Road.branch(Road.lane(z),z)
		var sign=Node3D.new()
		add_child(sign)
		sign.position=point(p+Vector2(5,5))
		signs.append(p+Vector2(5,5))
		Art._tube(sign,.1,.085,3.4,"694028",Vector3.UP*1.7)
		for j in 2:
			ex.Detail.planks(Art._box(sign,Vector3(2.5,.46,.14),"b66d32",Vector3(.3 if j else -.3,2.9-.6*j,0)))
		var names=["← Santa Esperanza    /    La Ceiba →","← Valle de Oro    /    Las Brisas →","← San Plátano    /    Piedra Alta →"]
		m.company.scene.words(sign,names[Road.FORKS.find(z)],3.65,33.)

func point(p): return m.company.scene.point(p)
func pos(q): return Vector2(q.x,q.z)
func destination(q): return Vector2(q.tx,q.tz)
func here(): return Vector2(m.survivor.global_position.x,m.survivor.global_position.z)
func time(): return t.trade.now()

func dismiss(group):
	for a in group:
		if is_instance_valid(a) and a.is_alive(): m.director.despawn(a)
	group.clear()

func cleanup():
	dismiss(cargo_guards)
	for group in guards.values(): dismiss(group)

func stage(i,q):
	var node=Node3D.new()
	add_child(node)
	node.position=point(pos(q))
	staged[i]=node
	var npc=Local.new()
	node.add_child(npc)
	npc.setup(("!  " if q.stage==0 else ("✓  " if q.stage==2 else "•  "))+JOBS[i],"villager_b" if i%2 else "villager_a","e9a93b",Vector3.ZERO,0.,m.survivor)
	if i in [2,3,4,5]:
		var prop=m.company.scene.village._place(["cart","bench","lamp","pot"][i-2],point(pos(q)+Vector2(-1.8,.7)),.45,80.)
		prop.reparent(node,true)
	if i==1:
		var cart=Art.cart()
		node.add_child(cart)
		cart.position.x=2.4
		cart.rotation.z=.23
	if i==7:
		for x in [-4,4]:
			var hut=m.company.scene.village._place("hut_a",point(pos(q)+Vector2(x,6)))
			hut.reparent(node,true)
	if i in [0,6] and q.stage==1:
		var mule=Art.horse()
		node.add_child(mule)
		mule.global_position=point(destination(q))
		m.company.scene.words(mule,"Lost donkey",2.4,18.)

func offer(i):
	m.story.card.open(func():
		var active=data.trails.filter(func(row):return row.stage in [1,2]).size()
		var reason="Finish one request first." if active>=2 and i!=4 else ""
		if i==4 and (not data.has("convoy") or data.convoy.done): reason="Come back when a shipment is due."
		return {"title":JOBS[i],"who":LOCALS[i],"corner":"%d / 2 requests"%active,
			"text":OFFERS[i],"items":[{"text":"Read the wire" if i==4 else "Accept   •   "+reward(i),
			"off":reason,"note":"%d enemies • search the yellow circle on M"%data.trails[i].strength if i in [2,7] else "Follow the yellow marker on M.",
			"do":accept.bind(i)}],"close":"Maybe later"})

func accept(i):
	m.story.card.close()
	start(i)

func directions(index):
	var routes=[["Santa Esperanza","La Ceiba"],["Valle de Oro","Las Brisas"],["San Plátano","Piedra Alta"]]
	var v=gather_directions(index,routes[index])
	m.story.card.open(func():return {"title":["South crossing","Central crossing","North crossing"][index],
		"who":"NORTH ROAD   /   WAYFINDER","text":"Choose a bearing for the cyan marker on your minimap. Visit the flag to meet the council.",
		"items":v,"close":"Keep walking"})

func gather_directions(index,names):
	var rows=[]
	var league=m.company.competition
	for village in names:
		var k=league.VILLAGES.find(village)
		var dest=league.place(k+3)
		var known=league.s.villages[k].seen[0]
		var bearing="West" if dest.x<signs[index].x else "East"
		var goal=dest if known else Road.branch(dest.x,Road.FORKS[index])
		rows.append({"text":bearing+"   •   "+village,"note":"Village flag" if known else "Follow the road, then look for a gold flag.","do":track.bind(goal)})
	for row in data.trails:
		if row.stage==3 or abs(row.z-Road.FORKS[index])>20: continue
		var east=row.x>signs[index].x
		rows.append({"text":("East" if east else "West")+"   •   "+JOBS[row.job],"note":"Collect reward" if row.stage==2 else reward(row.job),"do":track.bind(pos(row))})
	rows.append({"text":"Return route   •   Home","do":track.bind(VL.RL.CENTER)})
	return rows

func track(goal):
	data.waypoint=[goal.x,goal.y]
	m.story.card.close()
	m.hud.toast("Follow the cyan marker on your minimap")

func start(i):
	var q=data.trails[i]
	if q.stage!=0: return
	if i!=4 and data.trails.filter(func(job):return job.stage in [1,2]).size()>=2:
		m.story.say("Finish one of your two trail requests first. Check M.")
		return
	q.seen=true
	var goal=pos(q)
	reward(i)
	match i:
		2,7:
			var lane=Road.FORKS[0]
			for z in Road.FORKS:
				if abs(q.z-z)<22: lane=z
			var direction=-1. if q.x>0 else 1.
			for distance in [94.,106.,83.,115.,76.]:
				goal=Road.branch(q.x+direction*distance,lane)
				if Road.track(goal)>17 and not ex.obstructed(goal,3.) and data.trails.all(func(other):return pos(other).distance_to(goal)>24): break
		0,6:
			for j in 16:
				goal=pos(q)+Vector2.from_angle(j*.39)*46.
				if m.world.terrain.water_depth(goal.x,goal.y)<.1 and Road.paths(goal)>5 and not ex.obstructed(goal,1.6): break
		3:
			var index=ex.target("Bandits")
			if index<0:
				m.story.say("The bandits fled. No camp remains.")
				q.stage=3
				return
			q.camp=index
			ex.camps[index].marked=true
		4:
			if data.get("convoy",{}).is_empty() or data.convoy.done:
				m.story.say("Come back tomorrow for the next route.")
				return
			data.convoy.intel=true
		5: goal=Road.branch(Road.lane(q.z),Road.FORKS.min() if q.z< -450 else (-385 if q.z< -345 else -300))
	q.tx=goal.x
	q.tz=goal.y
	q.stage=3 if i==4 else 1
	refresh(i)
	if i==4:
		var cart=data.convoy
		m.story.say("%s wagon • %d guards • %s road, heading %s from 2 to 9 pm. Route on M."%[LOADS[cart.kind],cart.left,["south","middle","north"][cart.route],"east" if cart.dir>0 else "west"],10.)
	else: m.story.say(BRIEF[i],8.)

func refresh(i):
	if owners.has(i):
		owners[i].queue_free()
		owners.erase(i)
	if staged.has(i):
		staged[i].queue_free()
		staged.erase(i)

func finish(i):
	var q=data.trails[i]
	if q.stage!=2: return
	var prize=reward(i)
	data.road_jobs=int(data.get("road_jobs",data.trails.filter(func(row):return row.stage==3 and row.job!=4).size()))+1
	q.stage=3
	q.completed=t.day
	var crates=[1,0,2,1,0,0,1,2][i]
	var pack=mini(crates,maxi(0,2-t.count("pack")-int(m.town_world.carried>0)))
	if pack>0: ex.recover(pack,"pack")
	if pack<crates:
		ex.recover(crates-pack,"store")
		prize+=" • %d to storage"%(crates-pack)
	if i in [5,6]: m.survivor.ammo.bananas=int(m.survivor.ammo.get("bananas",0))+10
	if i==1: t.stock.add("wood",2)
	if i in [2,7]:
		for key in ["watch","necklace"]:
			if q.strength>=7 or (q.strength>=5 and q.trinket==key): data[key]=int(data.get(key,0))+1
	if i==3:
		if ex.free_beds()>0: ex.rescue()
		else: m.hud.toast("The brothers are reunited.")
	m.story.say(JOBS[i]+" complete   •   "+prize)
	refresh(i)

func recover(i):
	var q=data.trails[i]
	if q.stage!=1: return
	q.stage=2
	refresh(i)
	if i==1: finish(i)
	else: m.story.say("Found! Lead the donkey back to its owner on M.")

func interactions(add):
	if m.company.competition.active:
		for j in signs.size():
			add.call("directions"+str(j),"Read sign • local routes and requests",signs[j]-VL.RL.CENTER,4.,0.,directions.bind(j))
	for i in data.trails.size():
		var q=data.trails[i]
		if not m.company.competition.active or q.stage==3: continue
		var at=pos(q)-VL.RL.CENTER
		if q.stage==0: add.call("trail"+str(i),"Talk • "+JOBS[i],at,4.,0.,offer.bind(i))
		elif q.stage==2: add.call("reward"+str(i),"Collect reward • "+JOBS[i],at,4.,0.,finish.bind(i))
		elif i in [0,6,1]:
			add.call("find"+str(i),"Repair wheel" if i==1 else "Lead donkey home",destination(q)-VL.RL.CENTER,4.,2. if i==1 else .4,recover.bind(i))
		elif i!=5: add.call("hint"+str(i),"Review • "+JOBS[i],at,4.,0.,remind.bind(i))
	if is_instance_valid(wagon) and data.convoy.left==0:
		add.call("seize","Inspect intercepted wagon",pos(data.convoy)-VL.RL.CENTER,5.,0.,inspect)

func remind(i): m.story.say(BRIEF[i])

func fallen(who,q):
	m.campaign.drop_from(who)
	q.left=maxi(0,q.left-1)
	m.campaign.community.gain(1.)
	if q.left==0:
		if q.has("job"):
			q.stage=2
			refresh(q.job)
			m.story.say("Road clear! Return to the traveler for your reward.")
		else: m.story.say("Wagon secured! Press E beside it to recover the shipment.")

func squad(q,at):
	var troops=m.director.spawn_squad("assault",int(q.left),at,at,5.)
	for a in troops:
		a.died.connect(fallen.bind(q))
		m.nights.lantern(a)
	return troops

func update_jobs():
	for i in data.trails.size():
		var q=data.trails[i]
		var d=pos(q).distance_to(here())
		if d<40: q.seen=true
		if q.stage==1 and i==3 and ex.camps[int(q.camp)].clear:
			q.stage=2
			refresh(i)
			m.story.say("The camp is clear. Return to Julián for a crate.")
		if i==5 and q.stage==1 and destination(q).distance_to(here())<6:
			q.stage=2
			finish(5)
		if (i in [0,6] and q.stage==2) or (i==5 and q.stage==1):
			if i!=5 and not owners.has(i):
				var owner_npc=Local.new()
				add_child(owner_npc)
				owner_npc.setup("Collect reward • "+JOBS[i],"villager_a","e9a93b",point(pos(q)),0.,m.survivor)
				owners[i]=owner_npc
			if not staged.has(i):
				var friend
				if i==5:
					friend=Local.new()
					add_child(friend)
					friend.setup("Traveler","villager_b","e9a93b",m.survivor.global_position,0.,m.survivor)
				else:
					friend=Art.horse()
					add_child(friend)
					mount_rig(friend)
					friend.position=m.survivor.global_position
				staged[i]=friend
			continue
		if i in [2,7] and q.stage==1:
			var gap=destination(q).distance_to(here())
			if gap<46 and q.left>0 and not guards.has(i): guards[i]=squad(q,point(destination(q)))
			if gap>115 and guards.has(i):
				dismiss(guards[i])
				guards.erase(i)
			if d>105:
				refresh(i)
				continue
		if q.stage==3 or d>105:
			refresh(i)
			if guards.has(i):
				dismiss(guards[i])
				guards.erase(i)
			continue
		if not staged.has(i): stage(i,q)

func schedule():
	var kind=(t.day-2)%4
	var route=ex.rng.randi_range(0,2)
	var side=[1,-1].pick_random()
	data.convoy={"day":t.day,"kind":kind,"route":route,"dir":side,"start":(t.day-1)*1440+840,"left":[3,4,6,5][kind],"seen":false,"done":false,"intel":false,"x":-208*side,"z":Road.FORKS[route]}

func crossing(row): return Road.branch(0,Road.FORKS[int(row.route)])

func update_convoy():
	var q=data.get("convoy",{})
	if q.is_empty() or (q.day!=t.day and (q.done or q.left>0)):
		if is_instance_valid(wagon): wagon.queue_free()
		dismiss(cargo_guards)
		schedule()
		q=data.convoy
	if q.done: return
	var age=time()-q.start
	if not q.intel and age>=-60 and age<250:
		q.intel=true
		m.story.wire.notice("GOVERNMENT   /   "+LOADS[q.kind].to_upper()+" CART","Heading %s across the %s road. Check M for the route. Clear the escort and press E at the wagon."%["east" if q.dir>0 else "west",["southern","middle","northern"][q.route]])
	if age<0: return
	if age>=420 and q.left>0:
		q.done=true
		dismiss(cargo_guards)
		if is_instance_valid(wagon): wagon.queue_free()
		return
	if q.left>0 and cargo_guards.is_empty():
		var p=Road.branch((age-210.)*q.dir,Road.FORKS[int(q.route)])
		q.x=p.x
		q.z=p.y
	var d=here().distance_to(pos(q))
	if d>125:
		if is_instance_valid(wagon): wagon.queue_free()
		dismiss(cargo_guards)
		return
	if not is_instance_valid(wagon):
		wagon=Art.cart()
		add_child(wagon)
		var animal=Art.horse()
		wagon.add_child(animal)
		animal.position.z=m.town_world.horse_ahead
		harness=mount_rig(animal)
		for key in ["wheel_l","wheel_r"]:
			var wheel=wagon.find_child(key,true,false)
			if wheel: harness.wheels.append(wheel)
		for i in 2:
			var box=Art._crate() if q.kind==0 else Node3D.new()
			wagon.add_child(box)
			box.position=Vector3(0,.85,i*.62-.42)
			if q.kind!=0: Art._box(box,Vector3(1.1,.68,.55),"985633" if q.kind==1 else "695839",Vector3.UP*.34)
		wagon.position=point(pos(q))
		Art._tube(wagon,.06,.06,3.4,"643727",Vector3(.65,1.7,0))
		Art._box(wagon,Vector3(.08,.7,1.1),"b6392c",Vector3(.65,3,-.5))
		m.company.scene.words(wagon,LOADS[q.kind]+" wagon",3.9,55.)
	var tangent=Road.branch(q.x+q.dir,Road.FORKS[int(q.route)])-pos(q)
	wagon.rotation.y=atan2(tangent.x,tangent.y)
	if d<60:
		q.seen=true
		if q.left>0 and cargo_guards.is_empty(): cargo_guards=squad(q,wagon.position)

func inspect():
	var q=data.convoy
	m.story.card.open(func():return {"title":LOADS[q.kind]+" wagon","who":"GOVERNMENT PROPERTY","text":["Four crates. Send all to storage or pack two and send the rest.","Six wood, four stone and four metal.","The district payroll contains $35.","A prisoner needs a bed in your village."][q.kind],"items":[{"text":["Send all to storage • 1 hour","Recover materials","Take payroll","Invite prisoner"][q.kind],"do":claim.bind(false)}]+([{"text":"Carry two • send the rest","do":claim.bind(true)}] if q.kind==0 else [])})

func claim(pack):
	var q=data.convoy
	if q.done or q.left>0: return
	match int(q.kind):
		0:
			var take=mini(2-t.count("pack")-int(m.town_world.carried>0),2) if pack else 0
			if take>0: ex.recover(take,"pack")
			data.freight={"due":time()+60,"n":4-maxi(0,take)}
		1:
			for item in ["wood","stone","scrap_metal"]: t.stock.add(item,6 if item=="wood" else 4)
		2: t.book(35,"finds","Intercepted payroll")
		3:
			if not ex.rescue(): return
	q.done=true
	if m.company.competition.active: m.company.competition.race.action("convoy")
	m.story.card.close()
	if is_instance_valid(wagon): wagon.queue_free()
	m.hud.toast("Shipment recovered")

func _process(dt):
	if not m.exploring or not is_same(t.civic,data): return
	for i in staged:
		var q=data.trails[i]
		if (i in [0,6] and q.stage==2) or (i==5 and q.stage==1):
			var friend=staged[i]
			var target=m.survivor.global_position
			if i!=5: friend.get_node("TrailRig").update(6. if friend.position.distance_to(target)>2. else 0.,dt)
			if friend.position.distance_to(target)>2:
				friend.position=friend.position.move_toward(target,dt*16)
				friend.position.y=m.world.terrain.ground_height(friend.position.x,friend.position.z)
				friend.rotation.y=atan2(target.x-friend.position.x,target.z-friend.position.z)
	if is_instance_valid(wagon) and not wagon.is_queued_for_deletion():
		var dest=point(pos(data.convoy))
		var speed=clampf(wagon.position.distance_to(dest)*6.,0.,5.)
		wagon.position=wagon.position.lerp(dest,1.-exp(-dt*9.))
		harness.update(speed,dt)
	refresh_in-=dt
	if refresh_in>0: return
	refresh_in=.28
	if data.has("freight") and time()>=data.freight.due:
		ex.recover(int(data.freight.n),"store")
		data.erase("freight")
		m.hud.toast("Recovered fruit reached the warehouse")
	if not m.company.competition.active: return
	update_jobs()
	if t.day>=2: update_convoy()
