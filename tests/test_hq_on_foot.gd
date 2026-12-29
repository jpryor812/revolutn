extends "res://tests/test_hq_live_input.gd"

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/hq.tscn").instantiate()
	g.auto_path="user://on-foot-auto.save"
	g.save_path="user://on-foot.save"
	root.add_child(g)
	current_scene=g
	await frames(5)
	await click(button(g.ui.pop,"Start in management"))
	verify(g.town.shortages.size()==4,"Management start also inherits a struggling village")
	await tap(KEY_L)
	await tap(KEY_TAB)
	var c=g.combat
	var gun=c.shooter
	c.player.position=c.free_spot(c.office_pos()+g.landing.PLAZA)
	verify(g.ui.minimap.visible and g.ui.compass.visible,"On-foot HUD includes the rotating map and compass")
	var pad=gun.Pad
	pad.forced_device=0
	var aim=InputEventJoypadMotion.new()
	aim.device=0
	aim.axis=pad.L2
	aim.axis_value=1.
	Input.parse_input_event(aim)
	await frames(12)
	verify(gun.aiming and g.camera.fov<58.,"Controller L2 raises sights in the estate")
	var trigger=aim.duplicate()
	trigger.axis=pad.R2
	var loaded=gun.mag
	Input.parse_input_event(trigger)
	await frames(4)
	verify(gun.mag==loaded-1,"Controller R2 fires one round")
	for motion in [aim,trigger]:
		motion.axis_value=0.
		Input.parse_input_event(motion)
	await frames(4)
	pad.forced_device=-1
	g.day.tick(g,19.)
	c.hp=22
	await tap(KEY_Z)
	verify(g.ui.pop.visible and gun.tired,"Tired founder can rest near plaza")
	await click(button(g.ui.pop,"Sleep 7 h"))
	verify(c.hp==100 and not gun.tired and not g.ui.pop.visible,"Full night's rest restores aim, health and sprint")
	await tap(KEY_T)
	verify(g.day.waiting and g.day.rate(g)==16.,"T accelerates only the campaign clock")
	await tap(KEY_T)
	press_key(KEY_F,true,true)
	await frames(4)
	verify(g.day.rate(g)==1.,"F accelerates the quarter-speed walking clock fourfold")
	press_key(KEY_F,false,true)
	await frames(4)
	verify(g.day.rate(g)==.25,"F release resumes walking time")
	await tap(KEY_K)
	verify(g.page=="Recruiting","K opens specialist recruiting")
	await tap(KEY_ESCAPE)
	verify(g.third and not g.page,"Return from recruiting on foot")
	var p=Vector2(0,30)
	g.place("barricade",p)
	g.land.refresh()
	c.rebuild()
	c.player.position=c.ground(p+Vector2(0,1.25))
	g.start_home("infantry",3)
	c.next_ai=100.
	g.yaw=0.
	g.pitch=-.07
	var soldier=c.foes.front()
	soldier.position=c.ground(p+Vector2(gun.ADS_SHOULDER,-8))
	soldier.face(soldier.position+Vector3.FORWARD)
	await frames(10)
	await tap(KEY_X)
	await frames(12)
	verify(gun.tucked and gun.crouching,"X tucks the founder behind nearby cover in a raid")
	verify(g.ui.compass.aliens.size()==3,"Compass tracks all three approaching soldiers")
	var stock=g.s.ammo
	mouse(MOUSE_BUTTON_LEFT,true)
	await frames(3)
	mouse(MOUSE_BUTTON_LEFT,false)
	verify(g.s.ammo==stock,"Tucked fire cannot shoot through a barricade")
	mouse(MOUSE_BUTTON_RIGHT,true)
	await frames(12)
	verify(gun.aiming and gun.peeking and not c.notices_founder(soldier),"Peeking to aim makes no noise behind a soldier")
	mouse(MOUSE_BUTTON_LEFT,true)
	await frames(3)
	mouse(MOUSE_BUTTON_LEFT,false)
	verify(g.s.ammo==stock-1 and soldier.hp<2,"Aimed shot clears the barricade and strikes the target")
	mouse(MOUSE_BUTTON_RIGHT,false)
	await frames(8)
	verify(gun.crouching and gun.tucked,"Releasing aim returns to shelter")
	await tap(KEY_X)
	c.player.position=c.ground(p+Vector2(0,-3))
	soldier.tracking_founder=false
	c.player.velocity=Vector3.FORWARD*4.
	verify(c.notices_founder(soldier),"An upright runner close behind the soldier is audible")
	soldier.tracking_founder=false
	c.player.velocity=Vector3.ZERO
	await tap(KEY_X)
	verify(not c.notices_founder(soldier),"Quiet crouching behind the soldier stays hidden")
	soldier.face(c.player.position)
	verify(c.notices_founder(soldier),"The same soldier notices the founder in front of him")
	c.damage(c.player,11,soldier)
	verify(gun._hurt_left>0. and c.overlay.hurt>0.,"A hit triggers directional damage feedback")
	print("SUMMARY ",failures," errors")
	quit(failures)
