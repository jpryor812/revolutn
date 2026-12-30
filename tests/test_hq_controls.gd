extends SceneTree
## Dispatch through the viewport, including GUI focus and unhandled gameplay keys.
var g
var failures=0
func _initialize():run.call_deferred()
func verify(value,label):
	print("PASS " if value else "FAIL ",label)
	if not value:failures+=1
func key(code):
	for down in [true,false]:
		var event=InputEventKey.new()
		event.keycode=code
		event.pressed=down
		root.push_input(event,true)
	await process_frame
func scroll_belt(code):
	for down in [true,false]:
		var event=InputEventMouseButton.new()
		event.button_index=code
		event.position=root.get_visible_rect().size*.5
		event.pressed=down
		root.push_input(event,true)
	await process_frame

func button(parent,prefix):
	for widget in parent.find_children("*","Button",true,false):
		if widget.is_visible_in_tree() and widget.text.begins_with(prefix):return widget
	if parent==g.ui.body and g.ui.lesson_panel.visible:return button(g.ui.lesson_body,prefix)
	return null
func click(widget):
	if not widget:
		verify(false,"button missing")
		return
	if g.ui.lesson_body.is_ancestor_of(widget):
		g.ui.lesson_scroll.ensure_control_visible(widget)
		for i in 2:await process_frame
	if g.ui.body.is_ancestor_of(widget):
		g.ui.scroll.ensure_control_visible(widget)
		for i in 2:await process_frame
	var move=InputEventMouseMotion.new()
	move.position=widget.get_global_rect().get_center()
	root.push_input(move,true)
	for down in [true,false]:
		var event=InputEventMouseButton.new()
		event.position=move.position
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		root.push_input(event,true)
	for i in 3:await process_frame
func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	seed(140)
	g=load("res://scenes/hq.tscn").instantiate()
	g.auto_path="user://test-home-auto.save"
	g.save_path="user://test-home-manual.save"
	root.add_child(g)
	current_scene=g
	for i in 5:await process_frame
	await click(button(g.ui.pop,"Start in management"))
	verify(g.page=="Ledger" and not g.frozen(),"Begin from welcome screen")
	await click(g.ui.sidebar.sections.Commerce)
	verify(g.page=="Shipping","Open shipping from ledger")
	await click(button(g.ui.body,"Sign at risk"))
	verify(g.ui.pop.visible and not g.s.econ.signed,"No vehicle requires a risk confirmation")
	await click(button(g.ui.dialog,"Sign anyway"))
	verify(g.s.econ.signed.size()==1,"Sign the first order through UI")
	await key(KEY_L)
	verify(g.page=="Ledger","L opens ledger from other pages")
	await key(KEY_L)
	verify(not g.page,"L closes ledger")
	g.earn(g.goal()*3)
	var base=g.economy.price(g.s.econ.offers.front())
	await key(KEY_U)
	verify(g.ui.skills and g.frozen() and g.ui.skills.points()==2,"Original founder board opens on U and uses campaign XP")
	await key(KEY_SPACE)
	await key(KEY_DOWN)
	await key(KEY_SPACE)
	verify(g.ui.skills.pending==[0,1] and g.economy.price(g.s.econ.offers.front())==base,"Skill selection requires confirmation")
	await key(KEY_ENTER)
	verify(g.ui.skills.points()==0 and g.economy.price(g.s.econ.offers.front())>base and g.economy.lot_price("wood",10)==255,"Confirmed skills change live estate prices")
	g.s.level=7
	var cash=g.s.cash
	var receipts=g.s.revenue
	for skill in ["2","3","4","4"]:g.ui.skills.learn(skill)
	verify("$2000" in g.ui.skills.skill_effect(4) and g.s.cash==cash+2000 and g.s.revenue==receipts+2000,"Capital injection pays the advertised $2000 only once")
	await key(KEY_U)
	verify(not g.ui.skills and not g.frozen(),"U closes skills and restores play")
	await key(KEY_M)
	verify(g.page=="Villages","M opens scout chart")
	await key(KEY_ESCAPE)
	verify(not g.page,"Escape closes scout chart")
	await key(KEY_TAB)
	verify(g.third,"Tab walks the estate")
	g.yaw=.61
	await key(KEY_L)
	verify(g.page=="Ledger" and not g.third and g.return_on_foot,"On foot ledger opens the overhead view")
	await key(KEY_ESCAPE)
	verify(g.third and is_equal_approx(g.yaw,.61),"Close restores founder view and heading")
	g.yaw=0.
	await key(KEY_C)
	verify(g.combat.shooter.crouch_toggled,"C toggles crouch")
	await key(KEY_C)
	verify(not g.combat.shooter.crouch_toggled,"C returns to standing")
	var motion=g.combat.motion
	var y=g.combat.player.position.y
	await key(KEY_SPACE)
	verify(not g.paused and motion.air and motion.vertical>0.,"Space launches the founder on foot")
	for i in 8:g.combat.step_hero(1./30.)
	var apex=g.combat.player.position.y
	motion.jump()
	for i in 16:g.combat.step_hero(1./30.)
	verify(apex>y+1.1 and apex<y+1.4 and not motion.air and is_equal_approx(y,g.combat.player.position.y),"Original jump arc, no midair jump, lands on terrain")
	g.combat.move_dir=Vector3.RIGHT
	motion.jump()
	for i in 6:g.combat.step_hero(1./30.)
	verify(motion.air and g.combat.player.rotation.y<-.15 and is_zero_approx(g.yaw),"Jump turns the founder toward travel without dragging the camera")
	g.combat.move_dir=Vector3.ZERO
	for i in 20:g.combat.step_hero(1./30.)
	verify(absf(g.combat.player.rotation.y)<.02,"Return to the sights on landing")
	motion.horizontal=Vector2(5.,0.)
	for i in 270:motion.fatigue(1./30.,true)
	g.ui.frame(.01)
	verify(motion.exhausted and g.ui.stamina.visible and not motion.sprinting,"Visible sprint meter and exhaustion")
	for i in 100:motion.fatigue(1./30.,false)
	verify(not motion.exhausted and motion.stamina>25.,"Sprint recovers after a delay")
	motion.reset()
	await key(KEY_B)
	verify(g.build.belt.visible and g.third and g.build.selected=="cottage","On-foot builder opens at the cottage")
	await key(KEY_F)
	verify(g.build.instant() and g.build.selected=="cottage" and "$240" in g.build.price(g.Catalog.ITEMS.cottage,1),"On-foot instant mode updates the active quote")
	await key(KEY_F)
	verify(not g.build.instant(),"On-foot mode returns to normal prices")
	await key(KEY_RIGHT)
	await process_frame
	if DisplayServer.get_name()!="headless":
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://hq-BuildBelt.png")
	verify(g.build.selected=="duplex" and g.build.preview!=null,"Browse a model in the same row")
	await key(KEY_DOWN)
	await process_frame
	verify(g.build.selected=="farm" and is_instance_valid(g.build.preview) and g.build.preview.visible,"Browse a different category and see its hologram")
	for direction in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
		await scroll_belt(direction)
		verify(g.build.selected==("dirt" if direction==MOUSE_BUTTON_WHEEL_DOWN else "farm"),"Mouse wheel browses construction rows")
	await scroll_belt(MOUSE_BUTTON_WHEEL_RIGHT)
	verify(g.build.selected=="nursery","Horizontal wheel moves to next item")
	await scroll_belt(MOUSE_BUTTON_WHEEL_LEFT)
	verify(g.build.selected=="farm","Horizontal wheel returns to previous item")
	await key(KEY_UP)
	await key(KEY_LEFT)
	verify(g.build.selected=="clear","Navigate to clearing from the first card")
	await key(KEY_RIGHT)
	verify(g.build.selected!="" and not g.page and not g.frozen(),"Placement returns control to the player")
	await key(KEY_ESCAPE)
	verify(not g.build.selected and not g.paused,"Escape cancels placement")
	await key(KEY_TAB)
	verify(not g.third,"Return overhead")
	g.build.choose_overhead("well")
	await process_frame
	var anchor=root.get_visible_rect().size*Vector2(.67,.43)
	var target=g.aim_point(anchor)
	var height=g.zoom
	var pinch=InputEventMagnifyGesture.new()
	pinch.position=anchor
	pinch.factor=1.35
	root.push_input(pinch,true)
	await process_frame
	verify(g.zoom<height and g.build.selected=="well" and target.distance_to(g.aim_point(anchor))<.1,"Pinch zoom keeps the placement target under the pointer")
	await scroll_belt(MOUSE_BUTTON_WHEEL_DOWN)
	verify(g.zoom>height/1.35 and g.build.selected=="well","Wheel zoom preserves the overhead plan")
	await click(g.build.belt.timing)
	verify(g.build.instant() and g.build.belt.timing.text.begins_with("Queue"),"Overhead placement switches cash and timing without reopening Build")
	await key(KEY_F)
	verify(not g.build.instant(),"Overhead F restores queue pricing")
	await key(KEY_ESCAPE)
	await key(KEY_SPACE)
	verify(g.paused,"Pause time")
	await key(KEY_SPACE)
	g.s.defense.due=g.now()+.5
	g.step(.25)
	verify(g.ui.pop.visible and g.frozen(),"Raid warning interrupts management")
	for i in 3:await process_frame
	await click(button(g.ui.pop,"Prepare"))
	verify(g.page=="Defense" and g.paused,"Plan defenses on a stopped clock")
	await key(KEY_SPACE)
	g.step(.25)
	verify(g.battle and not g.frozen() and g.third,"Raid enters combat mode")
	check_focus()
	await defend_patrol()
	verify(not g.battle and g.s.wins==1 and g.s.kills>=6,"Repel the opening raid with live shooting and guards")
	print("SUMMARY ",failures," errors")
	quit(failures)

func defend_patrol():
	# Play out a real skirmish with a simple aim assist for the test founder.
	var c=g.combat
	for tick in 3600:
		if not g.battle:break
		if g.ui.pop.visible and g.s.get("healing_lesson",false):
			var resume=button(g.ui.pop,"Back to the fight")
			if resume:
				await click(resume)
				verify(not g.frozen(),"Dismiss first-hit advice and resume combat")
		# Prioritize a visible target over one hiding behind solid cover.
		if c.hp>0 and c.hp<=70 and tick%10==0:
			var heal=InputEventKey.new()
			heal.keycode=KEY_H
			heal.pressed=true
			c.input(heal)
		var target=null
		var distance=50.
		for foe in c.foes:
			var d=foe.position.distance_to(c.player.position)
			if foe.hp>0 and d<distance and not c.obstructed(c.player.position,foe.position):
				target=foe
				distance=d
		if target and not c.player_down and c.player.cooldown<=0:
			var dir=(target.position+Vector3.UP*1.1-g.camera.position).normalized()
			g.yaw=atan2(-dir.x,-dir.z)
			g.pitch=asin(dir.y)
			g.update_camera()
			if tick%3==0:c.fire()
		c.frame(1./30.)
		if tick%20==0:await process_frame

func check_focus():
	var c=g.combat
	var gun=c.shooter
	var target=c.foes[0]
	var before=target.position
	target.position=c.player.position+Vector3.FORWARD*6.
	target.pose(.5,g.camera)
	g.camera.look_at(target.rig.sk.to_global(target.rig.pose[1].origin))
	var energy=gun.focus.energy
	var keypress=InputEventKey.new()
	keypress.keycode=KEY_Q
	keypress.pressed=true
	c.input(keypress)
	gun.advance(.01)
	verify(gun.focus.active and Engine.time_scale<1. and gun.focus.energy<energy,"Q slows time and spends Split Second")
	keypress.keycode=KEY_E
	c.input(keypress)
	gun.advance(.005)
	g.ui.frame(.005)
	verify(gun.focus.marks.size()==1 and g.ui.quickshot.points.size()==1,"E marks a visible soldier on the original HUD")
	var hp=target.hp
	var chest=target.position+Vector3.UP*1.15
	var aimed=c.trace_shot(chest+Vector3.BACK*2.,chest+Vector3.FORWARD*2.)
	verify(aimed.get("collider")==target,"Direct body hit resolves on the soldier")
	var panel=Rect2(Vector2(chest.x-.5,chest.z+.8),Vector2(1.,.25))
	c.add_obstacle(panel,{})
	var wall=c.trace_shot(chest+Vector3.BACK*2.,chest+Vector3.FORWARD*2.)
	verify(wall and wall.collider==null and wall.position.z>target.position.z,"Cover stops a shot before the soldier")
	c.rebuild()
	var stock=g.s.ammo
	var round_count=gun.mag
	var press=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.pressed=true
	c.input(press)
	for tick in 40:
		gun.advance(.01)
		if not gun.focus.active:break
	verify(target.hp<hp and gun.mag==round_count-1 and g.s.ammo==stock-1,"Marked shot hits and uses one round")
	verify(Engine.time_scale==1. and not gun.focus.active,"Volley restores game speed")
	gun.cancel()
	keypress.keycode=KEY_R
	c.input(keypress)
	gun.advance(.01)
	verify(gun.reloading(),"Manual reload")
	gun.advance(gun.weapon.reload+.05)
	verify(gun.mag==round_count and g.s.ammo==stock-1,"Reload preserves shared stock")
	# Normal ADS uses the same ray and trigger as the previous campaign.
	target.position=before
	var test_foe=c.foes[1]
	var old_position=test_foe.position
	test_foe.position=c.player.position+Vector3.FORWARD*7.
	g.camera.look_at(test_foe.position+Vector3.UP*1.12)
	gun.aiming=true
	var count=g.s.ammo
	var shot=gun.fire()
	verify(shot.get("collider")==test_foe and test_foe.hp==1 and g.s.ammo==count-1,"Aimed body hit from the weapon muzzle uses one banana")
	verify(gun.bloom>0. and gun._recoil>0. and gun.fire().is_empty() and g.s.ammo==count-1,"A shot kicks, widens the reticle and respects cooldown")
	gun.advance(.75)
	test_foe.position=old_position
	test_foe=c.foes[2]
	old_position=test_foe.position
	test_foe.position=c.player.position+Vector3.FORWARD*7.
	g.camera.look_at(test_foe.position+Vector3.UP*1.81)
	gun.aiming=true
	gun.fire()
	verify(not test_foe.is_alive(),"Aimed headshot knocks out a fresh soldier in one shot")
	test_foe.position=old_position
	g.update_camera()
