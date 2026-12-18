extends SceneTree
## Let a real raid reach an evacuated town while the founder remains at home.
## No injected hits, teleporting attackers or manual flag progress.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var main: Node=load("res://scenes/main.tscn").instantiate()
	main.save_path="/tmp/banana_siege_%d.json"%OS.get_process_id()
	root.add_child(main)
	current_scene=main
	for i in 10: await physics_frame
	main._enter_settlement()
	main.story._accept()
	main.day.first_due=-2.
	main.day.raided=true
	var co: Node=main.company
	co.home.civic.first_defense=true
	co.s.invited=true
	co.s.discovered=true
	co.s.met=true
	co.s.signed=true
	co.s.sign_day=1
	co.s.route=false
	co.s.fruit=8
	co.front.evacuate()
	main.day.clock.advance(80.)
	var raid: Node=main.town_world.raid
	raid.begin({"ridge":15})
	for i in 12000:
		if co.front.occupied or not raid.active: break
		await physics_frame
	var passed: bool=co.front.occupied and not co.front.lost and co.front.state.held.is_empty() and co.north.people.all(func(p):return p.get("away","")=="refuge") and raid.report.burned>0 and raid.report.blasted>=2
	print("SIEGE ", "PASS" if passed else "FAIL", " ",raid.report)
	quit(0 if passed else 1)

