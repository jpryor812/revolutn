extends Node3D
## Local views of company assignments and paid collections. The business clock
## owns their progress, including while neither end of the road is streamed.
const Guest=preload("res://scripts/town/bystander.gd")
const Vehicle=preload("res://scripts/town/vehicle_art.gd")
const D=preload("res://scripts/town/district_art.gd")
const Freight=preload("res://scripts/town/freight.gd")
const CLOTH=["","villager_d","villager_b","villager_c"]
const INITIALS=["","IF","ED","PP"]
var g
var actors={}

func reset():
	for node in actors.values():
		end_meeting(node)
		node.queue_free()
	actors.clear()

# A streamed-out visitor must not leave the chair facing a freed node.
func end_meeting(actor):
	if not actor.get_meta("meeting",false):return
	var chair=actor.watch
	if is_instance_valid(chair) and chair.watch==actor:
		chair.watch=g.co.main.survivor
	actor.set_meta("meeting",false)
	actor.watch=g.co.main.survivor
	actor.rig.stop_gesture()

func flag(marker,k,i):
	if marker.get_meta("company",-1)==i:return
	marker.set_meta("company",i)
	var old=marker.get_node_or_null("Pennant")
	if old:
		marker.remove_child(old)
		old.queue_free()
	if i<=0:return
	var sign=D.node(marker,Vector3(1.55 if k%2==0 else -1.55,2.12,0))
	sign.name="Pennant"
	D.block(sign,Vector3.ZERO,Vector3(1.12,.56,.06),g.posts.COLORS[i])
	D.signpost(sign,INITIALS[i],Vector3(0,0,.04),.008,42.)

func _physics_process(dt):
	if g and g.co.main.standalone:return
	if not g or not g.active or not g.co.main.exploring:
		if actors:reset()
		return
	var at=g.co.now()
	var live={}
	for q in g.s.get("envoys",[]):
		if at>=q.home:continue
		var p=g.missions.point(g,q,at)
		if g.co.here.distance_to(p)>70.:continue
		var i=int(q.firm)
		live[i]=true
		var actor=actors.get(i)
		if not actor:
			actor=Guest.new()
			add_child(actor)
			actor.setup(q.delegate+" • "+g.firm(i),CLOTH[i],g.posts.COLORS[i],g.co.scene.point(p),0.,g.co.main.survivor)
			actor.label.modulate=Color(g.posts.COLORS[i]).lightened(.5)
			actors[i]=actor
		actor.position=g.co.scene.point(p)
		var meeting=at>=q.arrival and at<q.leave and g.markers.size()>int(q.index)+3
		if meeting:
			var chair=g.markers[int(q.index)+3].get_child(0)
			if not actor.get_meta("meeting",false) or actor.watch!=chair:
				end_meeting(actor)
				actor.set_meta("meeting",true)
				actor.watch=chair
				chair.watch=actor
				actor.rig.play_gesture("talk",true)
		else:end_meeting(actor)
	for k in g.s.villages.size():
		var v=g.s.villages[k]
		if v.owner<=0 or not v.has("site"):continue
		var trip=g.t.civic.estates.get(v.site,{}).get("rival_load",{})
		if not trip or trip.firm!=v.owner or trip.rig=="train":continue
		var elapsed=at-trip.start
		if elapsed<0 or elapsed>=1440:continue
		var i=int(v.owner)
		var path=g.missions.road(g,i,k)
		var speed=Freight.RIGS[trip.rig][4]*3.8
		var distance=path.get_baked_length()-elapsed*speed
		if distance<0.:continue
		var p=path.sample_baked(distance)
		if g.co.here.distance_to(p)>96.:continue
		var key=v.site+"_"+trip.rig+"_"+str(i)
		live[key]=true
		var cart=actors.get(key)
		if not cart:
			cart=Vehicle.new()
			add_child(cart)
			cart.setup(trip.rig)
			cart.set_driver({"id":key,"art":CLOTH[i],"tint":g.posts.COLORS[i]})
			D.block(cart,Vector3(.65,1.84,-.6),Vector3(.05,1.65,.05),D.WOOD)
			D.block(cart,Vector3(.96,2.44,-.6),Vector3(.62,.39,.05),g.posts.COLORS[i])
			D.signpost(cart,INITIALS[i],Vector3(.96,2.44,-.56),.005)
			actors[key]=cart
		cart.position=g.co.scene.point(p)
		var facing=path.sample_baked(maxf(0,distance-1.))-path.sample_baked(distance+1.)
		cart.rotation.y=atan2(facing.x,facing.y)
		cart.animate(dt,speed,float(trip.n)/Freight.RIGS[trip.rig][3])
	for key in actors.keys():
		if not live.has(key):
			end_meeting(actors[key])
			actors[key].queue_free()
			actors.erase(key)

func interactions(add):
	for q in g.s.get("envoys",[]):
		if g.co.now()>=q.home:continue
		var p=g.missions.point(g,q,g.co.now())
		add.call("envoy"+str(q.firm),"Meet "+q.delegate+" • "+g.firm(q.firm),p-g.VL.RL.CENTER,3.,0.,talk.bind(q),-1.)

func talk(q):
	if q not in g.s.get("envoys",[]) or not g.co.near(g.missions.point(g,q,g.co.now()),4.):return
	g.co.main.day.stop_waiting()
	var i=int(q.firm)
	var target=q.village if g.s.villages[int(q.index)].seen[0] else "a council up the road"
	g.co.card.open(func():
		var detail="I’m talking terms with %s. We close talks %s."%[target,g.ui.when(q.leave)]
		if q.outcome!="": detail="I’m on my way back to headquarters. "+q.outcome
		return {"title":q.delegate,"who":g.firm(i)+"    /    COUNCIL ENVOY","text":detail,
			"items":[{"text":"Discuss trade","do":g.co.main.management.panel.meet_firm.bind(i)}],"close":"Back to the road"})
