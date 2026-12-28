extends "res://scripts/player.gd"
const Founder=preload("res://scripts/town/founder.gd")
## Use the founder's weapon timers, trigger, slide and Split Second. HQ owns the
## animated body, sampled ground, shared banana supply and hit resolution.
var fight
var ads=0.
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
	orbit=Node3D.new()
	add_child(orbit)
	spring=SpringArm3D.new()
	add_child(spring)
	spring.set_physics_process_internal(false)
	player_camera=fight.g.camera
	focus=Focus.new()
	add_child(focus)
	focus.setup(self)
	focus.set_process(false)

func reset_gun():
	cancel()
	weapon=weapon_stats("hunting_rifle" if fight.raid.rifle else "38_revolver")
	if Founder.owned(fight.g.s,6):weapon.magazine+=2
	mag=mini(weapon.magazine,fight.g.s.ammo)
	_fire_cooldown=0.
	_reload_left=0.
	_since_shot=1.
	distance=CAM_DISTANCE
	field=CAM_FOV
	eye=CAM_HEIGHT
	ads=0.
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
	for key in ["focus","mark","fire","aim","reload"]:intent[key]=false

func start_reload():
	if reloading() or mag>=weapon.magazine or reserve<=0:return
	_press_left=0.
	_reload_left=weapon.reload
	if Founder.owned(fight.g.s,5):_reload_left*=.75
	if Founder.owned(fight.g.s,8) and fight.hp<25:_reload_left*=.5
	if Founder.owned(fight.g.s,9) and fight.raid.rifle:_reload_left*=.75
	Sfx.play(self,"reload",global_position+Vector3.UP,-6.)

func input_event(event):
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_Q:
				if not focus.active and focus.energy<focus.START_MIN:fight.g.note("Split Second needs to recharge")
				intent.focus=true
			KEY_E:
				if not focus.active:return false
				intent.mark=true
			KEY_R:intent.reload=true
			KEY_X:
				if tucked:tucked=false
				else:
					tucked=near_cover()
					if not tucked:fight.g.note("Stand beside a barricade, wall or building for cover.")
			_:return false
		return true
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_MIDDLE and event.pressed and focus.active:
		intent.mark=true
		return true
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		if _reload_left<=PRESS_BUFFER:_press_left=PRESS_BUFFER+1./30.
		return true
	return false

func near_cover():
	var p=fight.planar(fight.player.position)
	for obstacle in fight.obstacles:
		if obstacle.shape.grow(1.7).has_point(p):return true
	return false

func focus_targets():
	return fight.foes

func focus_blocked(start,spot):
	return fight.obstructed(start,spot-Vector3.UP*1.35,false,true)

func advance(dt):
	position=fight.player.position
	mag=mini(mag,fight.g.s.ammo)
	reserve=fight.g.s.ammo-mag
	_weapon_timers(dt)
	_slide_cooldown=maxf(0.,_slide_cooldown-dt)
	if not fight.player.armed or fight.mount or fight.player_down or fight.g.build.selected:
		if focus.active:cancel()
		aiming=false
		focus.energy=minf(focus.MAX,focus.energy+dt*focus.REGEN)
		return
	if not fight.g.has_method("update_camera"):return
	if _recoil>0. and _since_shot>.048:
		var recover=minf(_recoil,_recoil*(1.-exp(-RECOIL_RECOVER*1.58*dt))+.012*dt)
		_recoil-=recover
		fight.g.pitch=maxf(-1.2,fight.g.pitch-recover)
	orbit.rotation=Vector3(fight.g.pitch,fight.g.yaw,0.)
	spring.spring_length=distance
	intent.fire=Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var volley=focus.firing
	focus.tick(dt)
	if volley:
		fight.g.yaw=orbit.rotation.y
		fight.g.pitch=orbit.rotation.x
	aiming=Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or focus.active
	if tucked and (not near_cover() or fight.motion.air):tucked=false
	if not volley:_handle_weapon()
	intent.reload=false

func view(dt,duck):
	var t=1.-exp(-12.*dt)
	ads=lerpf(ads,1. if aiming else 0.,t)
	var follow=1.-smoothstep(.32,.87,_since_shot)
	var zoom=RIFLE_ADS_FOV if fight.raid.rifle else ADS_FOV
	var armed=fight.player.armed and not fight.motion.sprinting
	var target=CAM_DISTANCE-.29-.31*follow if armed else CAM_DISTANCE
	var fov=SPRINT_FOV if fight.motion.sprinting else (67.-4.*follow if armed else CAM_FOV)
	if tucked:
		target=1.58
		fov=57.
	distance=lerpf(distance,ADS_DISTANCE if aiming else target,t)
	field=lerpf(field,zoom if aiming else fov,t)
	eye=lerpf(eye,CAM_HEIGHT-(.76 if sliding else (.62 if duck else 0.))-.061*fight.motion.landing,1.-exp(-16.*dt))

func fire(mark:={}) -> Dictionary:
	if reloading() or mag<=0 or fight.g.s.ammo<1 or not fight.player.armed:return {}
	if mark.is_empty() and (_fire_cooldown>0. or focus.active or (tucked and not aiming)):return {}
	mag-=1
	_fire_cooldown=1./float(weapon.rate)
	_since_shot=0.
	fight.release_shot(mark)
	if not mark and fight.g.has_method("update_camera"):
		var kick=minf(RECOIL_KICK*(1.72 if fight.raid.rifle else 1.),maxf(0.,.55-fight.g.pitch))
		_recoil+=kick
		fight.g.pitch+=kick
	return mark
