extends SceneTree
const VL = preload("res://scripts/world/village_layout.gd")
var failures := 0
var main: Node
func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ")+what)
	if not ok: failures += 1

func shot(id: String) -> void:
	if DisplayServer.get_name()=="headless": return
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.resize(960,600)
	img.save_jpg("/tmp/banana-"+id+".jpg",.88)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = "/tmp/test_road_%d.json" % OS.get_process_id()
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
	check(not co.unlocked() and co.north.people.size()==6 and not co.s.discovered,"Independent village starts unknown")
	main.story._accept()
	main.day.raided=true
	main.story.beats.raid_1=true
	town.civic.first_defense=true
	for k in ["grove","church","home","pump"]: town.civic.projects[k]=true
	town.civic.briefed=true
	town.person("nico").arrives=1   # Paloma no longer lives here; Nico ships
	town.civic.shipping=true
	for pair in [["chencho","farmer"],["lupe","guard"],["beto","guard"],["nico","shipper"],["tomas","logger"]]: town.hire(pair[0],pair[1])
	town.money=137
	p.global_position=VL.at(VL.ELDER)+Vector3(0,.15,2)
	main.story.talk_elder()
	check(card.choose("Buy Canela") and co.s.horse,"Personal invitation unlocks Canela")
	co.mount(true)
	check(co.riding and p.riding,"Mount")
	p.use_device_input=false
	p.global_position=co.scene.point(co.Road.trail(-38.))+Vector3.UP*.2
	p.orbit.rotation.y=0.
	var old:=0.
	for i in 3850:
		var pos: Vector2=co.here
		if pos.y<=-464.: break
		p.intent.move=(co.Road.trail(pos.y-2.)-pos).normalized()
		if i%240==0:
			print("Road ",i," ",p.global_position)
			if absf(old-pos.y)<1.: break
			old=pos.y
		await physics_frame
	p.intent.move=Vector2.ZERO
	check(co.s.discovered and co.here.y<=-464. and co.riding and not p.dead,"Continuous ride reaches the plaza")
	co.mount(false)
	co.s.signed=true
	co.s.discovered=true
	co.s.fruit=8
	co.s.raid_north=true
	p.global_position=VL.at(VL.ELDER)+Vector3.UP*.15
	world.raid.start(4)
	for i in 11200:
		if not world.raid.active: break
		if i%600==0:
			for x in world.raid.soldiers:
				if is_instance_valid(x.who): print("Raid ",i," ",x.who.global_position," ",x.phase)
		await physics_frame
	print("Raid report ",world.raid.report)
	check(not world.raid.active and world.raid.report.stolen>0 and co.s.fruit<8,"Unstaffed northern depot exposed while player is in capital")
	print("ROAD FAILURES ",failures)
	quit(1 if failures else 0)
