extends "res://scripts/player.gd"
const Founder=preload("res://scripts/town/founder.gd")
## Use the founder controller for shooting, animation, turning and camera motion.
## Bridge its ray queries and ammo accounting to the settlement simulation.
var fight
var distance=CAM_DISTANCE
var eye=CAM_HEIGHT
var field=CAM_FOV
var tucked=false
var camera_reach=INF

func _ready():
	set_physics_process(false)
	set_process(false)
	set_process_unhandled_input(false)
	collision_layer=0
	collision_mask=0
	fight=get_parent()
	visual=fight.player
	body_pivot=visual.get_node("BodyModel")
	rig=fight.player.rig
	_shoulder_probe.shape=SphereShape3D.new()
	_shoulder_probe.shape.radius=.18
	_shoulder_probe.collision_mask=1
	orbit=Node3D.new()
	add_child(orbit)
	spring=SpringArm3D.new()
	orbit.add_child(spring)
	spring.set_physics_process_internal(false)
	player_camera=fight.g.camera
	focus=Focus.new()
	add_child(focus)
	focus.setup(self)
	focus.set_process(false)

func stats_for(id):
	var stats=weapon_stats(id)
	var mods=fight.raid.get("mods",{}).get(id,[])
	if Founder.owned(fight.g.s,6):stats.magazine+=2
	if "capacity" in mods:stats.magazine+=2
	if "spring" in mods:stats.reload*=.8
	return stats

func reset_gun():
	cancel()
	weapon=stats_for("hunting_rifle" if fight.raid.rifle else "38_revolver")
	mag=mini(weapon.magazine,fight.g.s.ammo)
	_fire_cooldown=0.
	_reload_left=0.
	_since_shot=1.
	distance=CAM_DISTANCE
	field=CAM_FOV
	eye=CAM_HEIGHT
	spring.position.x=CAM_SHOULDER
	spring.spring_length=distance
	orbit.position.y=eye
	bloom=0.
	sliding=false
	_slide_cooldown=0.

func cancel():
	focus.stop()
	_recoil=0.
	crouch_toggled=false
	sliding=false
	_press_left=0.
	_fire_held_last=false
	aiming=false
	tucked=false
	fight.motion.release_cover(self)
	intent.swap=-1
	_pad_sprint=false
	for key in ["focus","mark","fire","aim","reload","jump","crouch_toggle","cover"]:intent[key]=false

func start_reload():
	if reloading() or mag>=weapon.magazine or reserve<=0:return
	_press_left=0.
	_reload_left=weapon.reload
	if Founder.owned(fight.g.s,5):_reload_left*=.75
	if Founder.owned(fight.g.s,8) and fight.hp<25:_reload_left*=.5
	if Founder.owned(fight.g.s,9) and fight.raid.rifle:_reload_left*=.75
	Sfx.play(self,"reload",global_position+Vector3.UP,-6.)

# Called only while the estate owns the controls. Keep short taps between frames
# alongside the same physical-key, controller, mouse and trackpad sample as Player.
func read_controls(dt):
	active=true
	var pending_cover=intent.cover
	var pending_crouch=intent.crouch_toggle
	var pending_focus=intent.focus
	var pending_mark=intent.mark
	var pending_reload=intent.reload
	var pending_swap=intent.swap
	_read_device(true)
	# The first trigger input puts down a load or gets off the donkey.
	if riding or burdened:
		var pad=Pad.device()
		intent.aim=Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_physical_key_pressed(KEY_V) or Pad.trigger(pad,Pad.L2)
		intent.fire=Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Pad.trigger(pad,Pad.R2)
	intent.cover=intent.cover or pending_cover
	intent.crouch_toggle=intent.crouch_toggle or pending_crouch
	intent.focus=intent.focus or pending_focus
	intent.mark=intent.mark or pending_mark
	intent.reload=intent.reload or pending_reload
	var pick=pending_swap if pending_swap>=0 else intent.swap
	intent.swap=-1
	if pick>=0 and not _building() and not fight.mount and not focus.active:
		fight.pick_gun(pick)
	var game=fight.g
	orbit.rotation=Vector3(game.pitch,game.yaw,0.)
	_pad_look(dt/maxf(Engine.time_scale,.01),Pad.right(Pad.device()))
	game.pitch=orbit.rotation.x
	game.yaw=orbit.rotation.y
	return intent.move.limit_length()

func input_event(event):
	if event is InputEventKey or event is InputEventMouseButton:last_input="mouse"
	elif event is InputEventJoypadButton:last_input="pad"
	if event is InputEventJoypadButton and event.button_index==Pad.L1 and event.pressed:
		intent.cover=true
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		var key=event.physical_keycode if event.physical_keycode else event.keycode
		if key==KEY_X or key==KEY_C:
			intent["cover" if key==KEY_X else "crouch_toggle"]=true
			return true
		if _building():return false
		match key:
			KEY_Q:
				if not focus.active and focus.energy<focus.START_MIN:fight.g.note("Split Second needs to recharge")
				intent.focus=true
			KEY_E:
				if not focus.active:return false
				intent.mark=true
			KEY_R:intent.reload=true
			KEY_1,KEY_2,KEY_3:intent.swap=key-KEY_1
			KEY_9,KEY_0:intent.swap=98 if key==KEY_9 else 99
			_:return false
		return true
	if event is InputEventMouseButton and event.pressed and not _building():
		match event.button_index:
			MOUSE_BUTTON_MIDDLE:intent.mark=focus.active
			MOUSE_BUTTON_LEFT:
				if _reload_left<=PRESS_BUFFER:_press_left=PRESS_BUFFER+1./30.
			MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:intent.swap=98 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 99
			_:return false
		return true
	return false

func focus_targets():
	return fight.foes

func focus_blocked(start,spot):
	# A chest above a low barricade is visible. A flat navigation rectangle
	# used to swallow E even when an ordinary shot would have hit.
	return not fight.trace_shot(start,spot,false).is_empty()

func advance(dt):
	position=fight.player.position
	mag=mini(mag,fight.g.s.ammo)
	reserve=fight.g.s.ammo-mag
	_weapon_timers(dt)
	_slide_cooldown=maxf(0.,_slide_cooldown-dt)
	if _building() or fight.mount or fight.player_down or climbing or mantling:
		_press_left=0.
		intent.reload=false
		intent.focus=false
		intent.mark=false
		if focus.active:cancel()
		aiming=false
		focus.energy=minf(focus.MAX,focus.energy+dt*focus.REGEN)
		return
	if not fight.g.has_method("update_camera"):return
	orbit.rotation=Vector3(fight.g.pitch,fight.g.yaw,0.)
	spring.spring_length=distance
	var volley=focus.firing
	focus.tick(dt)
	if volley:
		fight.g.yaw=orbit.rotation.y
		fight.g.pitch=orbit.rotation.x
	aiming=intent.aim or focus.active
	fight.motion.peek(self)
	if not volley:
		# Include the latest mouse delta in the ray even on a fast flick.
		if _press_left>0. or intent.fire:fight.g.update_camera()
		_handle_weapon()
	intent.reload=false

func _grounded() -> bool:
	return not fight.motion.air

func _building() -> bool:
	return not fight.player.armed or riding or burdened or fight.g.build.selected!=""

func view(dt,duck):
	if not fight.g.has_method("update_camera"):return
	position=fight.player.position
	velocity=fight.player.velocity
	sprinting=fight.motion.sprinting
	exhausted=fight.g.s.get("rest",0)==2
	crouching=duck
	_land_impact=fight.motion.landing
	orbit.rotation=Vector3(fight.g.pitch,fight.g.yaw,0.)
	var moving=fight.move_dir
	if not climbing and not mantling:_face(moving,dt)
	# Let a sideways leap turn the body without pulling the sights off target.
	if not climbing and not mantling and not _grounded() and not aiming and not sprinting and not _building() and _since_shot>.6 and moving.length_squared()>.01:
		var offset=clampf(angle_difference(fight.g.yaw,atan2(-moving.x,-moving.z)),-.7,.7)
		visual.rotation.y=lerp_angle(visual.rotation.y,fight.g.yaw+offset,1.-exp(-18.*dt))
	_update_camera(dt)
	distance=spring.spring_length
	eye=orbit.position.y
	field=player_camera.fov
	fight.g.pitch=orbit.rotation.x

# This terrain uses a height map in place of a physics floor.
func _scuff() -> void:
	if riding or fight.motion.traversal.active():return
	var at=fight.ground(fight.planar(fight.player.position))
	if (not fight.site and at.y<0.) or absf(at.y-fight.player.position.y)>.15:return
	var dust=DustBurst.new()
	dust.effect="skid" if sliding else "step"
	dust.top_level=true
	dust.transform=Transform3D(Basis.looking_at((Vector3.UP*2.-Vector3(velocity.x,0,velocity.z)).normalized()),at+Vector3.UP*.046)
	fight.add_child(dust)

func _crosshair_point() -> Vector3:
	var cam=player_camera.get_camera_transform()
	var far=cam.origin-cam.basis.z*150.
	# Aim the rig along the camera line. The full terrain query runs on fire.
	var hit=fight.shot_target(cam.origin,far)
	return hit.get("position",far)

func _bullet_ray(origin:Vector3,end:Vector3) -> Dictionary:
	return fight.trace_shot(origin,end)

func _apply_bullet(shot:Dictionary,mark:Dictionary) -> void:
	var target=shot.collider
	if not target or not target.is_alive():return
	var head=mark.head if mark and target==mark.alien else shot.position.y-target.position.y>1.56
	fight.hit_soldier(target,head)
	hit_target.emit(target,weapon.damage)
	var kind="kill" if not target.is_alive() else ("head" if head else "hit")
	fight.overlay.hitmarker(kind)
	Sfx.play_ui(self,kind if kind!="hit" else "hitmarker",-7.5 if kind=="kill" else -10.,0. if kind=="kill" else .06)

func fire(mark:={}) -> Dictionary:
	if fight.g.s.ammo<1 or not fight.player.armed or fight.mount or fight.player_down:return {}
	if mark.is_empty() and (_fire_cooldown>0. or focus.active or (tucked and not aiming)):return {}
	var loaded=mag
	var result=super.fire(mark)
	if mag!=loaded:
		fight.alert_escort()
		fight.g.s.ammo-=1
		fight.player.cooldown=_fire_cooldown
		fight.player.recoil=.2
		fight.g.pitch=orbit.rotation.x
	return result
