extends "res://tests/test_hq_live_input.gd"

func run():
	seed(140)
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/hq.tscn").instantiate()
	g.auto_path="user://test-scope-auto.save"
	g.save_path="user://test-scope-manual.save"
	root.add_child(g)
	current_scene=g
	await frames(5)
	await click(button(g.ui.pop,"Start in management"))
	await tap(KEY_L)
	await tap(KEY_TAB)
	var c=g.combat
	# The mounted-fire fixture needs clear sightlines now that actual
	# trunks and stones stop shells and bullets. Field tactics tests cover.
	for x in [40,50,60]:
		for z in range(-30,41,10):g.land.set_cleared(Vector2(x,z))
	var gatling=g.place("gatling",Vector2(46,35))
	var mortar=g.place("mortar",Vector2(58,35))
	g.land.refresh()
	g.start_home("infantry",5)
	c.next_ai=100.
	c.player.position=c.ground(g.pos(gatling)+Vector2.DOWN*3.5)
	g.yaw=0.
	g.pitch=-.08
	var soldier=c.foes.front()
	soldier.position=c.ground(g.pos(gatling)+Vector2.UP*12.)
	await frames(5)
	await tap(KEY_E,true)
	verify(c.mount==gatling and not c.player.visible and is_equal_approx(g.camera.fov,44.),"Physical E moves the view inside the Gatling")
	verify(c.overlay.sight.is_visible_in_tree() and not c.overlay.reticle.visible,"Original scope supersedes handheld reticle")
	verify(g.camera.position.distance_to(c.ground(g.pos(gatling))+Vector3.UP*2.2)<.7,"Mounted camera is at the barrel")
	var before=g.s.ammo
	mouse(MOUSE_BUTTON_LEFT,true)
	await frames(21)
	verify(soldier.hp==0 and before-g.s.ammo==2 and c.overlay.sight.rounds==g.s.ammo,"Holding Gatling trigger knocks down a soldier and feeds the belt")
	await tap(KEY_E)
	await frames(10)
	verify(before-g.s.ammo==2,"Dismount while firing does not fire the pistol")
	mouse(MOUSE_BUTTON_LEFT,false)
	verify(not c.mount and not c.overlay.sight.visible and c.player.visible and g.camera.fov>60.,"E leaves the mounted sight and restores the founder")
	c.player.position=c.ground(g.pos(mortar)+Vector2.DOWN*3.5)
	g.pitch=-.55
	await tap(KEY_E)
	await frames(10)
	verify(c.mount==mortar and c.scope.arc and c.scope.arc.visible,"Mortar shows the flight arc")
	before=g.s.ammo
	mouse(MOUSE_BUTTON_LEFT,true)
	await frames(3)
	mouse(MOUSE_BUTTON_LEFT,false)
	verify(g.s.ammo==before and not c.scope.shells,"A shot closer than twelve metres leaves ammunition untouched")
	g.pitch=-.09
	await frames(12)
	var target=c.mortar_landing(g.camera.position,-g.camera.basis.z,105.)
	for i in range(1,4):c.foes[i].position=target+Vector3.RIGHT*(i-2)
	mouse(MOUSE_BUTTON_LEFT,true)
	await frames(3)
	mouse(MOUSE_BUTTON_LEFT,false)
	verify(g.s.ammo==before-5 and c.scope.shells.size()==1 and c.foes[1].hp>0,"Mortar launches one airborne shell for five bananas")
	await tap(KEY_D,true)
	verify(not c.mount and not c.scope.arc.visible and c.player.visible,"Moving away leaves the mortar and hides its arc")
	await frames(52)
	verify(not c.scope.shells and c.foes[1].hp==0 and c.foes[2].hp==0 and c.foes[3].hp==0,"Shell lands on the marked ground even after dismounting")
	await tap(KEY_E)
	verify(c.mount==mortar,"Mount again after moving a step")
	mortar.hp=0
	await frames(4)
	verify(not c.mount and not c.scope.arc.visible and not c.overlay.sight.visible and c.player.visible,"Damaged turret releases the camera and overlay")
	print("SUMMARY ",failures," errors")
	quit(failures)
