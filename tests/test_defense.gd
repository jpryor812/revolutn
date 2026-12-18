extends SceneTree
const VL = preload("res://scripts/world/village_layout.gd")
var failures := 0
var main: Node
func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ")+what)
	if not ok: failures += 1

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame

func shot(id: String) -> void:
	if DisplayServer.get_name()=="headless": return
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.resize(960,600)
	img.save_jpg("/tmp/banana-"+id+".jpg",.88)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = "/tmp/test_defense_%d.json" % OS.get_process_id()
	root.add_child(main)
	current_scene = main
	for i in 10: await physics_frame
	main.founder.text = "Mango"
	main.firm.text = "Tropic Express"
	main._enter_settlement()
	var game: Node = main.campaign
	var world: Node3D = main.town_world
	var town: RefCounted = world.town
	var clock: Node = main.day.clock
	var p: Node3D = main.survivor
	var card: CanvasLayer = main.story.card
	await process_frame
	var co: Node=main.company
	var f: Node=co.front
	var raid: Node=world.raid
	main.story._accept()
	main.day.first_due=-2.
	main.day.raided=true
	town.civic.first_defense=true
	main.story.beats.raid_1=true
	co.s.invited=true
	co.s.met=true
	co.s.discovered=true
	co.s.signed=true
	f.state.orders.clear()
	co.s.sign_day=1
	co.s.route=false
	co.s.horse=true
	main.build_grid.north_allowed=true
	town.money=500
	p.global_position=VL.at(VL.PLAZA)
	var seq: Array=[]
	for i in 8: seq.append(f.strength(i+1))
	check(seq==[6,8,11,15,20,26,35,47],"Normal opening and next day")
	check(f.plan(4,true).is_empty() and f.total(f.plan(5,true))==7,"Night starts at 20")
	check(f.total(f.plan(7))==35 and f.plan(7).size()==2,"One shared strength")
	f.choose("Hard")
	check(not "Tomorrow" in f.wire(),"Hard hides tomorrow")
	f.choose("Easy")
	var crate: Dictionary=town._new_crate("store",VL.STOREHOUSE)
	check(not town.lootable(crate),"Easy goat reserve")
	f.choose("Normal")
	check(town.lootable(crate),"Normal exposes last crate")
	var deal: Dictionary=town.trade.offers[0]
	check(town.trade.accept(deal.id,"ridge"),"Choose a source")
	town._sell(crate)
	town.trade._sail()
	check(town.count("ship")==1,"Wrong source stays on pier")
	var fruit: Dictionary=town._new_crate("store",VL.STOREHOUSE)
	fruit.red=true
	town._sell(fruit)
	town.trade._sail()
	check(town.count("sea")==1 and town.count("ship")==1,"Only northern fruit sails")
	main.cables.open_card("board")
	await shot("source")
	card.close()
	raid.begin({"port":6})
	var carrier: Dictionary=raid.soldiers.filter(func(x):return x.kind=="snatcher")[0]
	var worker: Dictionary=town.person("beto")
	town.hire("beto","logger")
	town.bonk("beto")
	carrier.who.global_position=VL.at(worker.pos)
	raid._command(carrier)
	check(carrier.get("captive","")=="beto" and not town.present().has(worker),"Captor carries a downed worker")
	carrier.who.take_damage(10000.)
	check(town.present().has(worker) and worker.bonked==0 and worker.hired,"Interception frees a worker and restores their job")
	for s in raid.soldiers: s.who.take_damage(10000.)
	await create_timer(.4).timeout
	raid.begin({"port":6})
	carrier=raid.soldiers.filter(func(x):return x.kind=="snatcher")[0]
	town.bonk("beto")
	carrier.who.global_position=VL.at(worker.pos)
	raid._command(carrier)
	main.save_settlement()
	main.load_settlement()
	worker=town.person("beto")
	carrier=raid.soldiers.filter(func(x):return x.kind=="snatcher")[0]
	check(carrier.get("captive","")=="beto" and not town.present().has(worker),"Mid-carry save")
	carrier.who.global_position=VL.at(Vector2(0,-200))
	raid._command(carrier)
	check(f.state.held.has("beto") and not worker.hired,"Road exit captures worker")
	await process_frame
	await process_frame
	check(card.is_open and f.state.held.beto.skills.contains("Guard") and f.state.held.beto.role!="Unassigned","Capture notice preserves job and levels")
	card.close()
	for s in raid.soldiers:
		if is_instance_valid(s.who) and not s.who.is_queued_for_deletion(): s.who.take_damage(10000.)
	await create_timer(.4).timeout
	await key(KEY_L)
	check(click_panel(main.management.panel,"Settlement"),"Journal opens settlement tab")
	await shot("defense")
	card.close()
	main.management.leave(true)
	p.global_position=co.scene.point(co.Road.trail(co.Road.CUT))+Vector3.UP
	f.track_exchange()
	await process_frame
	check(f.state.track_exchange,"Compass tracking enabled")
	f.rescue("beto")
	check(not f.state.track_exchange,"Exchange tracking clears")
	check(not f.state.held.has("beto") and town.present().has(worker),"Exchange restores a captured worker")
	f.evacuate()
	clock.advance(80)
	check(co.north.present().is_empty() and co.north.people[0].away=="refuge","Road evacuation reaches capital")
	main.save_settlement()
	main.load_settlement()
	check(co.north.people[0].away=="refuge" and co.bodies[0].visible,"Evacuation survives reload")
	f.recall()
	clock.advance(80)
	check(co.north.present().size()==6,"Return home after evacuation")
	p.global_position=VL.at(VL.PLAZA)
	f.damage("ridge")
	f.damage("ridge")
	f.burn("ridge")
	f.check_flag("ridge",true,31)
	check(not f.occupied,"A standing resident prevents capture")
	for q in co.north.present(): co.north.bonk(q.id,90.)
	f.check_flag("ridge",true,29)
	check(not f.occupied and f.state.sites.ridge.hold==29,"Timed flag warning")
	p.global_position=co.scene.loc(Vector2(1,2))
	f.check_flag("ridge",true,2)
	check(f.state.sites.ridge.hold==0,"Player can rally")
	p.global_position=VL.at(VL.PLAZA)
	co.s.fruit=5
	f.check_flag("ridge",true,31)
	check(f.occupied and co.s.fruit==0 and f.state.held.size()==6 and not f.lost,"Village falls without ending run")
	await process_frame
	await process_frame
	card.close()
	main.save_settlement()
	main.load_settlement()
	check(f.occupied and co.north.present().is_empty() and not main.build_grid.north_allowed,"Occupation and roster persist")
	p.global_position=co.scene.loc(Vector2(1,2))
	f.reclaim()
	check(raid.active and raid.retake,"Challenge local garrison")
	for s in raid.soldiers: s.who.take_damage(10000.)
	await create_timer(.45).timeout
	f.reclaim()
	check(not f.occupied and f.state.held.size()==6 and co.s.grove[5]>co.now(),"Retaking restores burnt fields but leaves captives")
	f.choose("Easy")
	main.day.next_day()
	main.day.next_day()
	check(f.state.held.is_empty() and co.north.present().size()==6,"Easy returns captives after two days")
	f.choose("Normal")
	while clock.day<5: main.day.next_day()
	clock.advance(main.day.raid_minute()-clock.minute+.1)
	await process_frame
	check(raid.active and raid.sent==20 and raid.targets.size()==2,"Day 5 noon shares twenty")
	for s in raid.soldiers: s.who.take_damage(10000.)
	await create_timer(.5).timeout
	clock.advance(18.*60.-clock.minute+.1)
	await process_frame
	check(main.day.night_warned and not raid.active,"Evening bugle")
	clock.advance(21.*60.-clock.minute+.1)
	await process_frame
	check(raid.active and raid.sent==7 and raid.targets.size()==1,"Night raid concentrates seven")
	for s in raid.soldiers: s.who.take_damage(10000.)
	await create_timer(.5).timeout
	raid.begin({"port":24,"ridge":23})
	check(raid.standing()==47 and raid.soldiers.size()==40,"Reserve wave respects active limit")
	for id in raid.targets:
		var group: Array=raid.soldiers.filter(func(x):return x.site==id)
		for i in 4: group[i].who.take_damage(10000.)
	await create_timer(.5).timeout
	check(raid.standing()==39 and raid.reserves.port.is_empty() and raid.reserves.ridge.is_empty(),"Reinforcements arrive as space opens")
	for s in raid.soldiers:
		if is_instance_valid(s.who) and s.who.is_alive(): s.who.take_damage(10000.)
	await create_timer(.5).timeout
	p.global_position=co.scene.point(co.Road.trail(-290.))
	p.health.apply(9999)
	await process_frame
	await process_frame
	check(p.dead and not f.state.held.has("founder") and not card.is_open,"Away knockout: nobody is captured for good")
	main.story._down=main.story.WAKE_AFTER
	main.story._process(0.1)
	check(not p.dead,"You come round at home after the revive time")
	for q in town.present(): town.bonk(q.id,100.)
	p.global_position=co.scene.loc(Vector2.ZERO)
	f.damage("port")
	f.damage("port")
	f.burn("port")
	f.check_flag("port",true,61)
	await process_frame
	check(f.lost and card.is_open and paused,"Capital loss pauses with retry")
	if card.is_open: card.choose("Resume last manual save")
	check(not f.lost and not paused,"Retry restores playable save")
	print("DEFENSE FAILURES ",failures)
	quit(failures)

func click_panel(panel, words:String) -> bool:
	for b in panel.find_children("*","Button",true,false):
		if b.text.strip_edges().begins_with(words) and not b.disabled:
			b.pressed.emit()
			return true
	return false
