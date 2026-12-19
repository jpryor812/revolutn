extends SceneTree
const Sound=preload("res://scripts/fx/sfx.gd")
func _initialize():
	run.call_deferred()
func run():
	var main=load("res://scenes/main.tscn").instantiate()
	main.save_path="/tmp/wire_%d.json"%OS.get_process_id()
	root.add_child(main)
	current_scene=main
	for i in 10: await physics_frame
	main._enter_settlement()
	main.story._accept()
	var day=main.day
	day.clock.minute=day.bugle_minute()
	day._dispatch()
	var wire=main.story.wire
	assert(wire.visible and wire.last_minute==15)
	for i in 65: wire._process(.017)
	assert(wire.pulse==4 and wire.tape.position.x==0)
	assert(Sound.stream("wire_dot").get_length()<Sound.stream("wire_dash").get_length())
	day.clock.minute+=2
	wire._process(.1)
	assert(wire.last_minute==13)
	wire._process(8.)
	assert(not wire.visible)
	print("PASS Telegram, live countdown, paper feed, four pulses, dismissal")
	quit()
