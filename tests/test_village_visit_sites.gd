extends SceneTree
## Load the real destinations, including remote terrain and San Plátano.
var errors=0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	if DisplayServer.get_name()=="headless": load("res://scripts/fx/sfx.gd").muted=true
	play.call_deferred()

func play():
	var m=load("res://scenes/standalone.tscn").instantiate()
	m.save_path="user://council_sites_test.json"
	root.add_child(m)
	current_scene=m
	for i in 8: await physics_frame
	m._enter_settlement(true)
	var e=m.estate
	var g=e.league
	var trip=e.visits
	for i in g.s.villages.size():
		var v=g.s.villages[i]
		g.find_village(v,0)
		trip.enter(i)
		var card=m.story.card
		check(card.is_open and trip.index==i,"Entered "+v.name)
		if trip.index!=i:
			quit(1)
			return
		card.close()
		for j in 24: await physics_frame
		var at=g.co.scene.point(trip.flag+Vector2(0,3.5))
		var delta=m.survivor.global_position-at
		check(absf(delta.y)<1.6 and g.co.near(trip.flag,5.),"Spawn at "+v.name+" "+str(trip.flag)+" delta "+str(delta))
		check(m.interactions.options(g.co.here-g.VL.RL.CENTER).any(func(q):return q.key=="visit_council"),"Council in reach")
		for q in v.tasks:
			if g.BUILDS.has(q.key):
				check(q.has("at") and g.props.has(str(i)+":"+q.key),"Real build marker")
			q.done=true
		trip.fight(v)
		var start=g.defending(i)
		var old=start.map(func(a):return a.global_position)
		for j in 40: await physics_frame
		var moved=0
		for j in start.size():
			var a=start[j]
			if not is_instance_valid(a): continue
			if a.global_position.distance_to(g.co.scene.point(trip.flag))<old[j].distance_to(g.co.scene.point(trip.flag))-1.: moved+=1
		check(moved>=5,"%s • %d of %d soldiers approaching"%[v.name,moved,start.size()])
		trip.leave()
		check(not m.director.wave_active and g._fights.is_empty(),"No local wave at home")
		await process_frame
	print("SITE FAILURES ",errors)
	quit(errors)
