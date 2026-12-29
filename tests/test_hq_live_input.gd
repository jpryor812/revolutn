extends "res://tests/test_hq_controls.gd"
## Send hardware-style input through Godot rather than setting shooter intent
## or invoking fire(). The GUI and game have to agree about focus and capture.
func frames(n):
	for i in n:await process_frame

func press_key(code,down,physical_only=false):
	var event=InputEventKey.new()
	event.physical_keycode=code
	if not physical_only:event.keycode=code
	event.pressed=down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code,physical_only=false):
	press_key(code,true,physical_only)
	await frames(2)
	press_key(code,false,physical_only)
	await frames(2)

var buttons=0
func mouse(which,down):
	var event=InputEventMouseButton.new()
	var mask=1<<(which-1)
	buttons=buttons|mask if down else buttons&~mask
	event.button_index=which
	event.button_mask=buttons
	event.position=root.get_visible_rect().size*.5
	event.global_position=event.position
	event.pressed=down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/hq.tscn").instantiate()
	g.auto_path="user://test-live-auto.save"
	g.save_path="user://test-live-manual.save"
	root.add_child(g)
	current_scene=g
	await frames(5)
	await click(button(g.ui.pop,"Start in management"))
	await tap(KEY_L)
	await tap(KEY_TAB)
	var c=g.combat
	var gun=c.shooter
	verify(g.third and not g.frozen() and c.player.armed,"Tab enters live third person with a pistol")
	c.player.position=c.free_spot(Vector2(0,27))
	g.yaw=0
	g.pitch=-.07
	await frames(10)
	var start=g.camera.fov
	await tap(KEY_X)
	verify(gun.crouching,"X crouches away from a wall")
	await tap(KEY_X)
	verify(not gun.crouching,"X returns to standing")
	await tap(KEY_C)
	verify(gun.crouching,"C still toggles crouch")
	await tap(KEY_C)
	press_key(KEY_CTRL,true)
	await frames(4)
	verify(gun.crouching,"Holding Control crouches")
	press_key(KEY_CTRL,false)
	await frames(4)
	verify(not gun.crouching,"Releasing Control stands")
	mouse(MOUSE_BUTTON_RIGHT,true)
	await frames(12)
	verify(gun.aiming and g.camera.fov<start-9. and gun.distance<1.7 and gun.shot_spread()==0.,"Holding right mouse narrows FOV, moves the camera forward and steadies aim")
	var rounds=gun.mag
	var stock=g.s.ammo
	mouse(MOUSE_BUTTON_LEFT,true)
	await frames(24)
	verify(gun.aiming and gun.mag==rounds-1 and g.s.ammo==stock-1,"Holding fire with right mouse down uses one revolver round")
	mouse(MOUSE_BUTTON_LEFT,false)
	mouse(MOUSE_BUTTON_RIGHT,false)
	await frames(16)
	verify(not gun.aiming and g.camera.fov>gun.ADS_FOV+6.,"Release right mouse to restore hip view")
	press_key(KEY_V,true,true)
	await frames(12)
	verify(gun.aiming and g.camera.fov<start-9. and gun.shot_spread()==0.,"Physical V is the trackpad alternative to right mouse")
	press_key(KEY_V,false,true)
	await frames(12)
	verify(not gun.aiming,"Release V to return from ADS")
	await tap(KEY_R,true)
	verify(gun.reloading(),"Physical R starts a reload")
	await frames(85)
	verify(gun.mag==rounds and g.s.ammo==stock-1,"Reload preserves available ammunition")
	await tap(KEY_Q,true)
	verify(gun.focus.active and Engine.time_scale<1.,"Physical Q activates Split Second")
	await tap(KEY_Q,true)
	verify(not gun.focus.active and is_equal_approx(Engine.time_scale,1.),"Q returns from Split Second")
	await tap(KEY_L)
	var before=g.s.ammo
	mouse(MOUSE_BUTTON_RIGHT,true)
	mouse(MOUSE_BUTTON_LEFT,true)
	await frames(4)
	mouse(MOUSE_BUTTON_LEFT,false)
	mouse(MOUSE_BUTTON_RIGHT,false)
	verify(not gun.aiming and g.s.ammo==before,"Journal input never spends a round")
	await tap(KEY_ESCAPE)
	await frames(4)
	verify(g.third and not g.page and g.s.ammo==before,"No delayed shot on the return to third person")
	# Keep one known soldier steady while testing a real Q → E → trigger
	# sequence. No camera.look_at(), fire() or manual focus ticks.
	g.start_home("infantry",3)
	c.next_ai=100.
	g.yaw=0.
	g.pitch=-.075
	var foe=c.foes.front()
	foe.position=c.player.position+Vector3(.52,0.,-6.)
	foe.face(c.player.position)
	await frames(12)
	await tap(KEY_Q)
	verify(gun.focus.active and g.battle and gun.aiming,"Q in a live raid slows time and raises the pistol")
	await tap(KEY_E)
	verify(gun.focus.marks.size()==1 and g.ui.quickshot.points.size()==1,"E paints the target under the crosshair")
	var hp=foe.hp
	rounds=gun.mag
	stock=g.s.ammo
	mouse(MOUSE_BUTTON_LEFT,true)
	await frames(2)
	mouse(MOUSE_BUTTON_LEFT,false)
	await frames(40)
	verify(foe.hp<hp and gun.mag==rounds-1 and g.s.ammo==stock-1,"Left click releases one marked shot in the live raid")
	verify(not gun.focus.active and is_equal_approx(Engine.time_scale,1.),"Marked shot restores normal time")
	# The same raid must work without any slow motion or assist.
	var next=c.foes[1]
	g.yaw=0.
	g.pitch=-.072
	next.position=c.player.position+Vector3(gun.ADS_SHOULDER,0.,-12.)
	foe.position.x+=4.
	mouse(MOUSE_BUTTON_RIGHT,true)
	await frames(14)
	var center=root.get_visible_rect().size*.5
	var at=g.camera.unproject_position(next.position+Vector3.UP*1.2)
	verify(gun.aiming and absf(g.camera.fov-gun.ADS_FOV)<.15 and absf(at.x-center.x)<1.,"Raid ADS centers the shoulder sight at the original field of view")
	hp=next.hp
	stock=g.s.ammo
	mouse(MOUSE_BUTTON_LEFT,true)
	await frames(2)
	mouse(MOUSE_BUTTON_LEFT,false)
	mouse(MOUSE_BUTTON_RIGHT,false)
	await frames(4)
	verify(next.hp==hp-1 and g.s.ammo==stock-1,"A trigger press through the sights hits the soldier under the reticle")
	# A low barricade must not hide an exposed torso from the focus ray.
	await frames(16)
	g.yaw=0.
	g.pitch=-.075
	var front=c.player.position
	foe.position=front+Vector3(gun.ADS_SHOULDER,0.,-7.)
	next.position=front+Vector3(gun.ADS_SHOULDER,0.,-8.).rotated(Vector3.UP,.35)
	c.add_obstacle(Rect2(c.planar(front)+Vector2(-3,-4),Vector2(6,.4)),{"kind":"barricade","hp":50})
	await tap(KEY_Q,true)
	await frames(26)
	await tap(KEY_E,true)
	g.yaw=.35
	await frames(4)
	await tap(KEY_E,true)
	verify(gun.focus.active and gun.focus.marks.size()==2 and g.ui.quickshot.points.size()==2 and g.ui.quickshot.is_visible_in_tree(),"E marks two exposed soldiers with visible crosses beyond a low barricade")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://hq-Marked.png")
	var sounds=preload("res://scripts/fx/sfx.gd")
	var impacts=[]
	g.child_entered_tree.connect(func(node):
		if node is AudioStreamPlayer and node.stream==sounds.stream("splat"):impacts.append(node.get_instance_id()))
	sounds.muted=false
	stock=g.s.ammo
	rounds=gun.mag
	mouse(MOUSE_BUTTON_LEFT,true)
	await frames(2)
	mouse(MOUSE_BUTTON_LEFT,false)
	await frames(17)
	sounds.muted=true
	verify(impacts.size()==2,"Both banana hits play the original fruit plop at the listener")
	verify(foe.hp==0 and next.hp==0 and gun.mag==rounds-2 and g.s.ammo==stock-2,"One trigger press rapidly fires both marks without an extra shot")
	verify(not gun.focus.active and g.ui.quickshot.points.is_empty() and is_equal_approx(Engine.time_scale,1.),"Volley clears both crosses and restores the clock")
	gun.focus.stop()
	for i in 100:
		if foe.birds:break
		await process_frame
	verify(foe.birds.size()==3 and foe.rig.bareheaded,"Birds circle the knocked-out, hatless soldier")
	if DisplayServer.get_name()!="headless":
		await frames(6)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://hq-Knockout.png")
	for i in 180:
		if foe.fleeing:break
		await process_frame
	verify(foe.fleeing and foe.rig.bareheaded and not foe.birds,"Soldier recovers and flees without hat")
	# The headless audio driver finishes on wall time, independently of fixed FPS.
	var deadline=Time.get_ticks_msec()+1200
	while sounds._voices and Time.get_ticks_msec()<deadline:await process_frame
	g.queue_free()
	await frames(4)
	print("SUMMARY ",failures," errors")
	quit(failures)
