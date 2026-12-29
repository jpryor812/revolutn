extends "res://tests/test_hq_combat.gd"

class Estate extends Home:
	var pitch=0.
	func update_camera():pass
	func ground(v):return Vector3(v.x,1.,v.y)
	func height_at(_v):return 1.

func advance(c,count):
	for i in count:c.step_hero(1./30.)

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	var g=Estate.new()
	root.add_child(g)
	current_scene=g
	var c=g.combat
	var gun=c.shooter
	var m=c.motion
	c.player.position=Vector3(0,1,6)
	c.player.armed=false
	gun.intent.cover=true
	advance(c,6)
	check(gun.crouching and not gun.cover and gun.crouch_amount>.75,"Unarmed X crouches in the open")
	gun.intent.cover=true
	advance(c,4)
	check(not gun.crouching,"X stands up")
	gun.intent.crouch_toggle=true
	advance(c,4)
	check(gun.crouching,"C toggles crouch")
	gun.intent.crouch_toggle=true
	gun.intent.crouch_hold=true
	advance(c,4)
	check(gun.crouching,"Hold crouch")
	gun.intent.crouch_hold=false
	c.move_dir=Vector3.FORWARD
	gun.intent.sprint=true
	advance(c,14)
	check(m.sprinting and m.stamina<100.,"Sprint consumes stamina")
	gun.intent.cover=true
	advance(c,2)
	check(gun.sliding and not gun.cover,"Crouch into free slide")
	gun.intent.sprint=false
	gun.intent.jump=true
	advance(c,5)
	check(m.air and not gun.sliding and not gun.crouch_toggled and c.player.position.y>1.2,"Jump breaks slide")
	c.move_dir=Vector3.ZERO
	advance(c,42)
	check(not m.air and is_equal_approx(c.player.position.y,1.),"Jump lands")
	c.player.armed=true
	var b=g.add_building("barricade",0,0)
	c.rebuild()
	c.player.position=Vector3(0,1,6)
	c.move_dir=Vector3.FORWARD
	gun.intent.sprint=true
	advance(c,10)
	gun.intent.cover=true
	advance(c,2)
	check(gun.cover and gun.tucked and gun._cover_slide>0.,"Sprinting X slides to cover")
	gun.intent.sprint=false
	c.move_dir=Vector3.ZERO
	advance(c,18)
	check(gun.cover and c.player.position.z>1. and c.player.position.z<1.3,"Tucked at barricade")
	gun.intent.aim=true
	advance(c,12)
	check(gun.peeking and gun._cover_ready() and gun.aiming,"Aim peeks over barricade")
	gun.intent.aim=false
	advance(c,4)
	check(gun.tucked and gun.crouching,"Release aim returns to cover")
	b.hp=0
	advance(c,2)
	check(not gun.cover,"Ruined cover releases")
	b.hp=100
	c.player.position=Vector3(0,1,1.1)
	c.move_dir=Vector3.FORWARD
	gun.intent.jump=true
	gun.intent.jump_held=true
	advance(c,3)
	check(gun.mantling,"Jump and hold to vault low cover")
	advance(c,34)
	check(not gun.mantling and c.player.position.z<-.8 and not m.air,"Vault lands on other side")
	gun.intent.jump_held=false
	g.add_building("tower",10,0)
	c.rebuild()
	m.reset()
	c.player.position=Vector3(10,1,2.55)
	advance(c,14)
	check(gun.climbing and c.player.position.y>1.75,"Climb a watchtower")
	advance(c,80)
	check(c.player.tower and not gun.climbing and c.player.position.y>5.,"Reach the deck")
	c.move_dir=Vector3.BACK
	advance(c,104)
	check(not c.player.tower and not gun.climbing and c.can_walk(c.planar(c.player.position)),"Climb down and leave")
	g.add_building("wall",20,0)
	c.rebuild()
	m.reset()
	c.player.position=Vector3(20,1,1.4)
	c.move_dir=Vector3.ZERO
	gun.intent.cover=true
	advance(c,8)
	gun.intent.aim=true
	advance(c,30)
	check(gun.cover and gun.peeking and gun._cover_ready() and absf(c.player.position.x)>1.,"Step to a corner to aim around tall cover")
	gun.intent.cover=true
	advance(c,2)
	check(not gun.cover and not gun.crouching,"X exits cover")
	gun.intent.aim=false
	c.player.position=Vector3(0,1,20)
	g.add_building("stable",32,32)
	m.ride(c)
	c.move_dir=Vector3.FORWARD
	gun.intent.sprint=true
	advance(c,25)
	check(gun.riding and gun.rig.gesture=="ride" and gun.body_pivot.position.y>.8,"G keeps the founder seated through a sprint")
	check(m.horizontal.length()>14. and not gun.rig.gun.visible,"Canela moves at mounted speed with weapon stowed")
	m.ride(c)
	check(not gun.riding and gun.rig.gun.visible and gun.body_pivot.position.y==0.,"G dismounts and restores the weapon")
	m.ride(c)
	m.reset()
	check(not gun.riding and not m.donkey.pony.visible,"Combat reset dismounts")
	gun.burdened=true
	m.ride(c)
	advance(c,4)
	check(not gun.riding and not m.sprinting,"Carrying a crate prevents riding and sprinting")
	gun.burdened=false
	m.stamina=100.
	gun.tired=true
	advance(c,6)
	check(is_equal_approx(100.-m.stamina,.2*m.Player.STAMINA_DRAIN*1.65),"Tired sprinting uses original fatigue penalty")
	m.recovery=0.
	var prev=m.stamina
	gun.intent.sprint=false
	advance(c,6)
	check(is_equal_approx(m.stamina-prev,.2*m.Player.STAMINA_REGEN*m.Player.TIRED_REGEN),"Tired regeneration matches original slower rate")
	check(c.hp==100,"Ordinary jumping and vaulting stay below the injury threshold")
	c.move_dir=Vector3.ZERO
	c.player.position=Vector3(0,1.05,6)
	m.air=true
	m.vertical=-17.
	advance(c,1)
	var fall=m.Player.CombatData.fall()
	var dmg=roundi((gun.last_landing_speed-fall.safe_speed)*fall.per_mps)
	check(c.hp==100-dmg and dmg>0 and not m.air,"Hard landing uses original speed threshold and damage")
	c.hp=1
	c.player.position=Vector3(0,1.05,6)
	m.air=true
	m.vertical=-17.
	advance(c,1)
	check(c.hp==0 and c.player_down>0.,"Hard landing can knock the founder out")
	for i in 310:c.frame(1./30.)
	check(c.hp>0 and c.player_down==0. and c.can_walk(c.planar(c.player.position)),"Recover near the office after a fall outside battle")
	print("SUMMARY ",fails," errors")
	g.queue_free()
	await process_frame
	await process_frame
	quit(fails)
