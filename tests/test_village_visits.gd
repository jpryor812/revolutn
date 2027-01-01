extends SceneTree
var errors=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	if DisplayServer.get_name()=="headless": load("res://scripts/fx/sfx.gd").muted=true
	play.call_deferred()

func play():
	var m=load("res://scenes/standalone.tscn").instantiate()
	m.save_path="user://visit_test.json"
	root.add_child(m)
	current_scene=m
	for i in 8: await physics_frame
	m._enter_settlement(true)
	var e=m.estate
	var g=e.league
	var t=e.t
	var trip=e.visits
	var home=m.survivor.global_position
	m.survivor.orbit.rotation=Vector3(-.87,.82,0.)
	var view=m.survivor.orbit.rotation
	var start=e.clock.minute
	var panel=m.management.panel
	var card=m.story.card
	trip.enter(0)
	check(not trip.active(),"No visit before scouting")
	e.report("Village","Rosa")
	var v=g.s.villages[0]
	for j in 3: t._new_crate("ship",Vector2.ZERO)
	panel.open("Villages")
	var travel=panel.body.find_children("*","Button",true,false).filter(func(b):return b.text=="Visit "+v.name)
	if travel: travel[0].pressed.emit()
	check(trip.active() and card.is_open and not m.management.active and g.co.near(trip.flag,6.),"Visit opens original council art at a real flag")
	var wire=m.story.wire
	check(not wire.visible or v.name not in wire.body.text,"Arrival clears the matching scout report")
	if not trip.active():
		quit(1)
		return
	check(m.survivor.orbit.rotation.is_zero_approx(),"Visit faces the flag regardless of home camera pitch")
	check(card.choose("Blight relief") and g.requests_done(v) and not g.donation_stock(),"Fresh crates are donated just once")
	check(card.choose("Defend ") and not paused and g.defending(0).size()==8,"Eight real soldiers attack the first village")
	for j in 20: await physics_frame
	check(not m.town_world.raid.active and e.clock.minute==start and e.planning()==false,"Ambush is separate from home raid and time stays frozen")
	e.end_day()
	check(not m.town_world.raid.active,"Cannot advance the turn away from home")
	for a in g.defending(0): a.take_damage(10000.)
	for j in 5: await process_frame
	check(v.owner==0 and card.is_open and v.has("site") and not t.Freight.road_open(t,v.site),"Local defense earns a partner without a free road")
	check(card.choose("Return to Platanera") and m.management.active and panel.page=="Villages" and m.survivor.global_position.distance_to(home)<.2,"Return to same day and original position")
	check(m.survivor.orbit.rotation.is_equal_approx(view),"Home camera restored")
	e.report("Village","Rosa")
	trip.enter(1)
	var other=g.s.villages[1]
	var q=other.tasks[0]
	for key in g.BUILDS[q.key].cost: t.stock.add(key,20)
	check(card.choose("Build a turret") and m.build_mode.enabled and not m.build_mode.job.is_empty(),"Real village construction opens")
	var b=m.build_mode
	var at=g.co.scene.point(g.job_site(1,q))
	b.target={"slot":"job","key":null,"transform":Transform3D(Basis.IDENTITY,at),"reason":""}
	b.place()
	check(q.done and other.get("works",[]).size()==1,"Completed work belongs to the village")
	var input=InputEventKey.new()
	input.pressed=true
	input.physical_keycode=KEY_TAB
	m._unhandled_input(input)
	check(card.is_open and not m.management.active,"Tab reopens the council after a local build")
	card.choose("Defend ")
	check(g.defending(1).size()==10,"Second defense scales to ten")
	g.defending(1)[0].take_damage(10000.)
	input.physical_keycode=KEY_T
	m._unhandled_input(input)
	check(card.is_open and not m.management.active,"T offers local retreat while the home turn is locked")
	card.choose("Retreat")
	check(not trip.active() and not g._fights and other.owner==-1,"Retreat keeps work without awarding a pact")
	m.management.leave(true)
	m.save_settlement()
	m.load_settlement()
	trip.enter(1)
	check(g.s.villages[1].tasks[0].done and g._turrets.size()==1,"Built turret survives reload and revisit")
	card.close()
	m.save_settlement()
	m.load_settlement()
	check(not trip.active() and m.survivor.global_position.distance_to(home)<.2,"Reload in Platanera after saving from a village")
	trip.enter(1)
	card.choose("Defend ")
	check(g.defending(1).size()==9,"Retreat cannot regenerate defeated soldiers or their loot")
	m.survivor.take_damage(10000.)
	for i in 6: await physics_frame
	check(not trip.active() and not g._fights and not m.director.wave_active and g.s.villages[1].owner==-1,"Knockout clears ambush and leaves council independent")
	m.story._down=m.story.WAKE_AFTER
	m.story.wake_player()
	check(m.survivor.is_alive() and m.survivor.global_position.distance_to(home)<1.,"Wake on home terrain")
	check(g._turrets.is_empty() and e.planning() and e.clock.minute==start,"Home planning resumes, no combat left behind")
	print("VISIT FAILURES ",errors)
	quit(errors)
