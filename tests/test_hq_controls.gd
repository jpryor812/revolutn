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
func button(parent,prefix):
	for widget in parent.find_children("*","Button",true,false):
		if widget.is_visible_in_tree() and widget.text.begins_with(prefix):return widget
	return null
func click(widget):
	if not widget:
		verify(false,"button missing")
		return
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
	await click(button(g.ui.body,"Shipping"))
	verify(g.page=="Shipping","Open shipping from ledger")
	await click(button(g.ui.body,"Sign"))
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
	verify(g.ui.skills.points()==0 and g.economy.price(g.s.econ.offers.front())>base and g.economy.lot_price("wood",10)==26,"Confirmed skills change live estate prices")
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
	motion.horizontal=Vector2(5.,0.)
	for i in 270:motion.fatigue(1./30.,true)
	g.ui.frame(.01)
	verify(motion.exhausted and g.ui.stamina.visible and not motion.sprinting,"Visible sprint meter and exhaustion")
	for i in 100:motion.fatigue(1./30.,false)
	verify(not motion.exhausted and motion.stamina>25.,"Sprint recovers after a delay")
	motion.reset()
	await key(KEY_B)
	verify(g.page=="Build" and not g.third,"Builder from third person")
	await click(button(g.ui.body,"Place "))
	verify(g.build.selected!="" and not g.page and not g.frozen(),"Placement returns control to the player")
	await key(KEY_ESCAPE)
	verify(not g.build.selected and not g.paused,"Escape cancels placement")
	await key(KEY_TAB)
	verify(not g.third,"Return overhead")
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
		var target=null
		var distance=50.
		for foe in c.foes:
			var d=foe.position.distance_to(c.player.position)
			if foe.hp>0 and d<distance:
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
	target.position=before
	g.update_camera()
